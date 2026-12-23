defmodule Randogeddon.Tracker.Web.LiveRoutesTest do
  # A session's live state through the real endpoint (Bandit on a free port: its streams are read over a plain TCP
  # connection), against a real PostgreSQL (without TEST_DATABASE_URL left out) and a fake gateway (Req's `plug:`)
  # whose game server sleeps: its members read its summary, a slot's details and its stream; its share link shows
  # it without the accounts, until the link is off; an address with its streams used up gets an empty one; nobody
  # else sees it. The endpoint's configuration and the live sessions are the application's: not async
  use ExUnit.Case, async: false

  import Phoenix.ConnTest, only: [build_conn: 0, dispatch: 5]
  import Plug.Conn, only: [get_resp_header: 2, put_req_header: 3]

  alias Plug.Conn
  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.SessionRoles
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Tracker.Accounts.BridgeKeys
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.LoginAttempts
  alias Randogeddon.Tracker.Accounts.MailLimits
  alias Randogeddon.Tracker.Accounts.PasswordHasher
  alias Randogeddon.Tracker.Accounts.PasswordResets
  alias Randogeddon.Tracker.Accounts.PendingLogins
  alias Randogeddon.Tracker.Accounts.SecretBox
  alias Randogeddon.Tracker.Accounts.SingleSignOn
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Endpoint
  alias Randogeddon.Tracker.Live.Trackers
  alias Randogeddon.Tracker.Running
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Web.RateLimits
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.Streams

  @moduletag :database
  @moduletag :tmp_dir

  @password "a long and quiet harbour at dawn"

  # The accounts' memory, by its field in the context
  @memory [
    login_attempts: LoginAttempts,
    mail_limits: MailLimits,
    pending_logins: PendingLogins,
    password_resets: PasswordResets,
    bridge_keys: BridgeKeys,
    single_sign_on: SingleSignOn
  ]

  @limits %{login: {1_000, 60_000}, watch: {60, 60_000}, sso: {30, 60_000}}

  @room ~s({"seed_name":"1234","slots":[{"slot":1,"name":"Piet-HK","game":"APQuest","type":1},) <>
          ~s({"slot":2,"name":"Couch","game":"APQuest","type":1}]})

  setup_all do
    if TestDatabase.url() == "" do
      :ok
    else
      name = TestDatabase.create_empty("tracker_live")
      on_exit(fn -> TestDatabase.drop_database(name) end)
      :ok = TestDatabase.apply_migrations(name)
      {:ok, connect} = DatabaseConfig.connect(TestDatabase.owner_config(name))
      Repo.put_connect_options(Database.repo_options(connect, 4))
      start_supervised!(Repo)
      :ok
    end
  end

  setup %{tmp_dir: root} do
    n = System.unique_integer([:positive])
    id = "otter-#{n}"
    data = Path.join(root, "data")
    File.mkdir_p!(Path.join([data, "sessions", id]))
    File.write!(Path.join([data, "sessions", id, "room.json"]), @room)

    env = %{
      "PORT" => "0",
      "COOKIE_SECURE" => "false",
      "PUBLIC_URL" => "https://tracker.example",
      "STATE_DIR" => Path.join(root, "state"),
      "DATA_DIR" => data
    }

    {:ok, config} = Config.from_env(env)
    s = session(id, n)

    start_supervised!(Trackers)
    start_supervised!({Phoenix.PubSub, name: Streams.pubsub()})
    start_supervised!(Streams)
    start_supervised!({Archives, state_dir: config.state_dir})
    live = [config: config, game_server: gateway(id), refresh_ms: 0, logic_ms: 0, pack_ms: 0, keep_ms: 0]
    start_supervised!({LiveSessions, live})
    :ok = LiveSessions.refresh()

    sessions = LiveSessions.directory()
    memory = for {field, module} <- @memory, do: {field, start_supervised!({module, name: nil}, id: field)}
    context = Context.new(config, [box: SecretBox.new(:crypto.strong_rand_bytes(32))] ++ memory)
    limits = start_supervised!({RateLimits, name: nil, limits: @limits}, id: :rate_limits)
    # One share link stream per address at once
    site = %{Site.new(config, context, sessions) | rate_limits: limits, watch_streams: fn -> 1 end}

    before = Application.get_env(:tracker, Endpoint, [])
    on_exit(fn -> Application.put_env(:tracker, Endpoint, before) end)
    :ok = Running.configure_endpoint(Keyword.merge(Running.endpoint_options(config, context, sessions), site: site))
    start_supervised!(Endpoint)
    {:ok, {_address, port}} = Bandit.PhoenixAdapter.server_info(Endpoint, :http)
    Map.put(s, :port, port)
  end

  # The session: Mara manages it and plays the shared slot, Piet plays, Wim watches; Nia has no part in it
  defp session(id, n) do
    [mara, piet, wim, nia] = for name <- ~w(Mara Piet Wim Nia), do: account("#{name}#{n}")
    worlds = %{"Piet-HK" => [piet.id], "Couch" => [piet.id, mara.id]}
    assert SessionSetup.create(id, "1234-#{n}", "0.6.8", "{}", worlds, created_by: mara.id)
    assert SessionRoles.add(id, mara.id, "manager", mara.name, mara.name)
    assert SessionRoles.add(id, wim.id, "watcher", wim.name, mara.name)
    %{id: id, mara: mara, piet: piet, wim: wim, nia: nia}
  end

  defp account(name), do: Users.create(name, PasswordHasher.hash(@password))

  # A gateway whose game server of session `id` sleeps (nobody played for a while)
  defp gateway(id) do
    listing = JSON.encode!(%{"sessions" => [%{"id" => id, "state" => %{"status" => "idle", "restarts" => 0}}]})

    plug = fn conn ->
      if conn.request_path == "/internal/sessions",
        do: Conn.send_resp(conn, 200, listing),
        else: Conn.send_resp(conn, 404, "")
    end

    GameServerClient.new("http://gateway.test/", "internal-token", plug: plug)
  end

  # A request through the endpoint: `json:` its body, `as:` who is logged in (their login cookie's token)
  defp request(method, path, options \\ []) do
    headers = if options[:as], do: [{"cookie", "randogeddon_session=#{options[:as]}"}], else: []
    headers = if Keyword.has_key?(options, :json), do: [{"content-type", "application/json"} | headers], else: headers
    conn = Enum.reduce(headers, build_conn(), fn {name, value}, conn -> put_req_header(conn, name, value) end)
    body = if Keyword.has_key?(options, :json), do: JSON.encode!(options[:json])
    dispatch(conn, Endpoint, method, path, body)
  end

  defp json(conn), do: JSON.decode!(conn.resp_body)

  defp code(conn), do: json(conn)["code"]

  defp log_in(user) do
    answer = request(:post, "/api/login", json: %{"username" => user.name, "password" => @password})
    assert answer.status == 204, answer.resp_body

    Enum.find_value(get_resp_header(answer, "set-cookie"), fn header ->
      case String.split(header, ";") do
        ["randogeddon_session=" <> value | _attributes] -> value
        _other -> nil
      end
    end)
  end

  # A stream opened on a connection of its own: its socket and its head (status line and headers, in lower case)
  defp open_stream(port, path, token \\ nil) do
    {:ok, socket} = :gen_tcp.connect(~c"127.0.0.1", port, [:binary, active: false])
    cookie = if token, do: ["cookie: randogeddon_session=#{token}"], else: []
    lines = ["GET #{path} HTTP/1.1", "host: localhost", "connection: close" | cookie]
    :ok = :gen_tcp.send(socket, Enum.join(lines, "\r\n") <> "\r\n\r\n")
    {socket, received_until(socket, "", "\r\n\r\n")}
  end

  # What the socket sends, until `wanted` is in it (5 s at most each read) or it is closed
  defp received_until(socket, received, wanted) do
    if String.contains?(received, wanted) do
      received
    else
      case :gen_tcp.recv(socket, 0, 5_000) do
        {:ok, data} -> received_until(socket, received <> data, wanted)
        {:error, _closed} -> received
      end
    end
  end

  # The first state event's summary of a stream
  defp first_state(socket, head) do
    text = received_until(socket, head, "\nevent: state\n\n")
    [_all, data] = Regex.run(~r/data: (.*)\nevent: state\n\n/, text)
    JSON.decode!(data)
  end

  test "a member reads the summary, a slot's details and the stream; nobody else does", s do
    piet = log_in(s.piet)
    state = request(:get, "/api/sessions/#{s.id}/state", as: piet)
    assert state.status == 200
    summary = json(state)
    assert {summary["sessionId"], summary["serverAsleep"], summary["releaseMode"]} == {s.id, true, "auto"}
    assert is_integer(summary["createdAt"])

    # A watcher too; someone without a part, or without a login, not
    assert request(:get, "/api/sessions/#{s.id}/state", as: log_in(s.wim)).status == 200
    assert request(:get, "/api/sessions/#{s.id}/state", as: log_in(s.nia)).status == 403
    assert request(:get, "/api/sessions/#{s.id}/state").status == 401

    # A slot that isn't a number, one there is none of
    assert request(:get, "/api/sessions/#{s.id}/player/first", as: piet).status == 400
    assert request(:get, "/api/sessions/#{s.id}/player/99", as: piet).status == 404
    # It isn't finished: no archive
    archive = request(:get, "/api/sessions/#{s.id}/archive", as: piet)
    assert {archive.status, code(archive)} == {404, "NOT_FINISHED"}

    {socket, head} = open_stream(s.port, "/api/sessions/#{s.id}/stream", piet)
    assert head =~ "HTTP/1.1 200"
    assert String.downcase(head) =~ "content-type: text/event-stream"
    assert first_state(socket, head)["sessionId"] == s.id
    :ok = :gen_tcp.close(socket)
  end

  test "a share link shows the session without the accounts until it is off", s do
    piet = log_in(s.piet)
    made = request(:post, "/api/sessions/#{s.id}/share", as: piet)
    assert made.status == 201
    token = json(made)["token"]

    shown = request(:get, "/api/watch/#{token}/state")
    assert shown.status == 200
    public = json(shown)
    assert public["sessionId"] == s.id
    assert public["managerUnavailable"] == false
    refute Enum.any?(public["people"] || [], &Map.has_key?(&1, "userId"))
    assert request(:get, "/api/watch/#{token}/player/99").status == 404

    {socket, head} = open_stream(s.port, "/api/watch/#{token}/stream")
    assert first_state(socket, head)["sessionId"] == s.id

    # One stream per address at once here: a second one is empty, it ends at once
    {second, second_head} = open_stream(s.port, "/api/watch/#{token}/stream")
    rest = received_until(second, second_head, "never in an answer")
    assert rest =~ "HTTP/1.1 200"
    refute rest =~ "event: state"
    :ok = :gen_tcp.close(second)
    :ok = :gen_tcp.close(socket)

    # Off: the link is gone
    assert request(:delete, "/api/sessions/#{s.id}/share", as: piet).status == 204
    gone = request(:get, "/api/watch/#{token}/state")
    assert {gone.status, code(gone)} == {404, "SHARE_LINK_GONE"}
    assert code(request(:get, "/api/watch/no-such-token/state")) == "SHARE_LINK_GONE"
  end
end
