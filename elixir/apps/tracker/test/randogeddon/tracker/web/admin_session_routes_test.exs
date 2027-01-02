defmodule Randogeddon.Tracker.Web.AdminSessionRoutesTest do
  # The session admin's routes through the real endpoint (Bandit on a free port: the game server's stream is read over
  # a plain TCP connection), against a real PostgreSQL (without TEST_DATABASE_URL left out) and a fake gateway
  # (`FakeGateway`): who may reach each group (an Administrator, this session's Session-Manager, another one's, a
  # player, nobody), what a refused body answers, a console line, a new session up to its end, the stream. The
  # endpoint's configuration and the processes are the application's: not async
  use ExUnit.Case, async: false

  import Phoenix.ConnTest, only: [build_conn: 0, dispatch: 5]
  import Plug.Conn, only: [get_resp_header: 2, put_req_header: 3]

  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Tracker.Accounts.BridgeKeys
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.LoginAttempts
  alias Randogeddon.Tracker.Accounts.MailLimits
  alias Randogeddon.Tracker.Accounts.PasswordResets
  alias Randogeddon.Tracker.Accounts.PendingLogins
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.SecretBox
  alias Randogeddon.Tracker.Accounts.SingleSignOn
  alias Randogeddon.Tracker.Endpoint
  alias Randogeddon.Tracker.Running
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.SessionHarness
  alias Randogeddon.Tracker.Web.Pace
  alias Randogeddon.Tracker.Web.RateLimits
  alias Randogeddon.Tracker.Web.Site

  @moduletag :database

  # The accounts' memory, by its field in the context
  @memory [
    login_attempts: LoginAttempts,
    mail_limits: MailLimits,
    pending_logins: PendingLogins,
    password_resets: PasswordResets,
    bridge_keys: BridgeKeys,
    single_sign_on: SingleSignOn
  ]

  @limits %{RateLimits.limits() | login: {1_000, 60_000}}

  @zip %{"fileName" => "seed.zip", "base64" => "UEs="}

  setup_all do: SessionHarness.start_database("tracker_admin_routes")

  # Mara manages the session, Olga another one, Piet plays both, Ada is an Administrator; each logged in
  setup do
    parts = SessionHarness.start_sessions()
    port = start_endpoint(parts)
    [ada, mara, olga, piet] = for name <- ~w(Ada Mara Olga Piet), do: SessionHarness.account("#{name}#{parts.n}")
    :ok = Users.set_admin(ada.id, true)
    id = SessionHarness.session(parts, "otter-#{parts.n}", mara, piet)
    other = SessionHarness.session(parts, "badger-#{parts.n}", olga, piet)
    logins = for {who, user} <- [ada: ada, mara: mara, olga: olga, piet: piet], do: {who, log_in(user)}
    Map.merge(parts, Map.new([id: id, other: other, port: port, user: %{mara: mara, piet: piet}] ++ logins))
  end

  defp start_endpoint(%{config: config} = parts) do
    start_supervised!(Pace)
    sessions = LiveSessions.directory()
    memory = for {field, module} <- @memory, do: {field, start_supervised!({module, name: nil}, id: field)}
    context = Context.new(config, [box: SecretBox.new(:crypto.strong_rand_bytes(32))] ++ memory)
    limits = start_supervised!({RateLimits, name: nil, limits: @limits}, id: :rate_limits)
    site = Site.new(config, context, sessions)
    # A login with the password alone acts as an Administrator here
    logins = %{site.logins | administrator_problem: &administrator_problem/1}
    site = %{site | logins: logins, rate_limits: limits, game_server: parts.client}

    before = Application.get_env(:tracker, Endpoint, [])
    on_exit(fn -> Application.put_env(:tracker, Endpoint, before) end)
    :ok = Running.configure_endpoint(Keyword.merge(Running.endpoint_options(config, context, sessions), site: site))
    start_supervised!(Endpoint)
    {:ok, {_address, port}} = Bandit.PhoenixAdapter.server_info(Endpoint, :http)
    port
  end

  defp administrator_problem(user), do: if(user.administrator, do: nil, else: Refusal.of(:only_administrators))

  # A request through the endpoint: `json:` its body, `as:` who is logged in (their login cookie's token)
  defp request(method, path, options \\ []) do
    headers = if options[:as], do: [{"cookie", "randogeddon_session=#{options[:as]}"}], else: []
    headers = if Keyword.has_key?(options, :json), do: [{"content-type", "application/json"} | headers], else: headers
    conn = Enum.reduce(headers, build_conn(), fn {name, value}, conn -> put_req_header(conn, name, value) end)
    body = if Keyword.has_key?(options, :json), do: JSON.encode!(options[:json])
    dispatch(conn, Endpoint, method, path, body)
  end

  defp json(conn), do: JSON.decode!(conn.resp_body)

  # Its status, and the refusal's code (`nil` without one)
  defp told(conn) do
    case JSON.decode(conn.resp_body) do
      {:ok, %{"code" => code}} -> {conn.status, code}
      _other -> {conn.status, nil}
    end
  end

  defp log_in(user) do
    login = %{"username" => user.name, "password" => SessionHarness.password()}
    answer = request(:post, "/api/login", json: login)
    assert answer.status == 204, answer.resp_body

    Enum.find_value(get_resp_header(answer, "set-cookie"), fn header ->
      case String.split(header, ";") do
        ["randogeddon_session=" <> value | _attributes] -> value
        _other -> nil
      end
    end)
  end

  # What each of them is told at `path`: Ada, Mara, Olga, Piet, nobody
  defp each(s, method, path, options \\ []) do
    for as <- [s.ada, s.mara, s.olga, s.piet, nil], do: told(request(method, path, [as: as] ++ options))
  end

  test "the admin panel is for Administrators", s do
    no = {403, "ONLY_ADMINISTRATORS"}
    only_ada = [{200, nil}, no, no, no, {401, "NOT_LOGGED_IN"}]

    for path <- ~w(sessions versions backup settings apworlds),
        do: assert(each(s, :get, "/api/admin/#{path}") == only_ada)

    keep = [json: %{"keepRunning" => true}]
    [ada | others] = each(s, :put, "/api/admin/sessions/#{s.id}/keep-running", keep)
    assert ada == {204, nil}
    assert others == tl(only_ada)
    assert LiveSessions.get(s.id).setup.keep_running

    versions = json(request(:get, "/api/admin/versions", as: s.ada))
    assert {versions["gateway"], versions["releases"]} == {"0.26.20", ["0.6.8"]}
    overview = json(request(:get, "/api/admin/sessions", as: s.ada))
    assert overview["sessions"] |> Enum.map(& &1["id"]) |> Enum.sort() == Enum.sort([s.id, s.other])
    refute Map.has_key?(overview, "left")
  end

  test "a session's management is for its Session-Managers and Administrators", s do
    managers = [{200, nil}, {200, nil}, {403, "NOT_PART"}, {403, "ONLY_ROLES"}, {401, "NOT_LOGGED_IN"}]

    for rest <- ["", "/server", "/spoiler-run", "/logic"],
        do: assert(each(s, :get, "/api/sessions/#{s.id}/manage#{rest}") == managers)

    view = json(request(:get, "/api/sessions/#{s.id}/manage", as: s.mara))
    assert view["session"]["id"] == s.id
    assert Enum.map(view["session"]["worlds"], & &1["name"]) == ["Couch", "Piet-HK"]

    # Nobody else ends it, and no one deletes one that isn't there
    for as <- [s.olga, s.piet, nil], {method, rest} <- [delete: "", post: "/finish", post: "/server/stop"] do
      assert request(method, "/api/sessions/#{s.id}/manage#{rest}", as: as).status in [401, 403]
    end

    assert told(request(:delete, "/api/sessions/no-such-one/manage", as: s.ada)) == {404, "NO_SESSION"}

    # The logic's log is for Administrators
    assert told(request(:get, "/api/sessions/#{s.id}/manage/logic/log", as: s.mara)) == {403, "ONLY_ADMINISTRATORS"}
    assert request(:get, "/api/sessions/#{s.id}/manage/logic/log", as: s.ada).status == 200
  end

  test "a Session-Manager finishes, reopens and deletes their session", s do
    manage = "/api/sessions/#{s.id}/manage"
    assert request(:post, "#{manage}/finish", as: s.mara).status == 204
    assert told(request(:post, "#{manage}/finish", as: s.mara)) == {409, "ALREADY_FINISHED"}
    assert told(request(:post, "#{manage}/server/start", as: s.mara)) == {409, "REOPEN_TO_START"}
    assert request(:post, "#{manage}/keep", as: s.mara, json: %{"keep" => true}).status == 204
    assert json(request(:get, manage, as: s.mara))["session"]["keep"]

    assert request(:post, "#{manage}/reopen", as: s.mara).status == 204
    assert request(:delete, manage, as: s.mara).status == 204
    assert LiveSessions.get(s.id) == nil
    refute FakeGateway.has?(s.gateway, s.id)
  end

  test "each sees the sessions they have a part in, and manages their own", s do
    ids = fn path, as -> Enum.sort(sessions(path, as)) end
    assert ids.("/api/sessions", s.piet) == Enum.sort([s.id, s.other])
    assert ids.("/api/sessions", s.mara) == [s.id]
    assert ids.("/api/manage", s.mara) == [s.id]
    assert ids.("/api/manage", s.piet) == []
    assert ids.("/api/manage", s.ada) == Enum.sort([s.id, s.other])
    assert told(request(:get, "/api/manage")) == {401, "NOT_LOGGED_IN"}
    assert told(request(:get, "/api/sessions")) == {401, "NOT_LOGGED_IN"}
  end

  defp sessions(path, as) do
    case json(request(:get, path, as: as)) do
      %{"sessions" => sessions} -> Enum.map(sessions, & &1["id"])
      sessions when is_list(sessions) -> Enum.map(sessions, & &1["id"])
    end
  end

  test "a new session is for everyone logged in; a seed made elsewhere only for Administrators", s do
    yes = {200, nil}
    assert each(s, :get, "/api/sessions/new") == [yes, yes, yes, yes, {401, "NOT_LOGGED_IN"}]
    view = json(request(:get, "/api/sessions/new", as: s.piet))
    assert view["apVersions"] == ["0.6.8"]
    # Piet has none of his own, Mara runs one
    assert view["left"] == 1
    assert json(request(:get, "/api/sessions/new", as: s.mara))["left"] == 0

    [_ada | others] = each(s, :post, "/api/sessions/new/seed", json: @zip)
    no = {403, "ONLY_ADMINISTRATORS_SEED"}
    assert others == [no, no, no, {401, "NOT_LOGGED_IN"}]

    assert request(:get, "/api/sessions/new/id?id=calm-fox-#{s.n}", as: s.piet).status == 204
    assert told(request(:get, "/api/sessions/new/id?id=#{s.id}", as: s.piet)) == {409, "ID_TAKEN"}
    assert told(request(:get, "/api/sessions/new/id?id=..%2Fdata", as: s.piet)) == {400, "ID_LETTER_FIRST"}
  end

  test "a new session through the form, up to its end", s do
    id = "calm-fox-#{s.n}"
    yaml = %{"fileName" => "piet.yaml", "content" => "name: Piet-Celeste\ngame: Celeste\n"}
    unknown = %{"fileName" => "other.yaml", "content" => "name: Piet-X\ngame: No Such Game\n"}

    found = json(request(:post, "/api/sessions/new/inspect", as: s.piet, json: %{"yamls" => [yaml, unknown]}))
    assert Enum.map(found["worlds"], & &1["name"]) == ["Piet-Celeste", "Piet-X"]
    assert [%{"code" => "NO_APWORLD", "args" => %{"game" => "No Such Game"}}] = found["problems"]

    # Archipelago has the game, and the server not its ROM
    romless = %{"fileName" => "meadow.yaml", "content" => "name: Piet-M\ngame: Meadow Quest\n"}
    found = json(request(:post, "/api/sessions/new/inspect", as: s.piet, json: %{"yamls" => [yaml, romless]}))
    needs = %{"game" => "Meadow Quest", "file" => "meadow.sfc"}
    assert [%{"code" => "GAME_NEEDS_FILE", "args" => ^needs}] = found["problems"]

    world = %{"name" => "Piet-Celeste", "userIds" => [s.user.piet.id]}
    form = %{"id" => id, "yamls" => [yaml], "worlds" => [world]}
    :ok = FakeGateway.hold(s.gateway, id)
    made = request(:post, "/api/sessions", as: s.piet, json: form)
    assert {made.status, json(made)["state"]} == {202, "running"}
    assert_receive {:generating, ^id}, 5_000

    # Its creator and Administrators see it; the page finds it again after a reload
    creation = "/api/sessions/new/creation"
    assert json(request(:get, creation, as: s.piet))["id"] == id
    assert json(request(:get, "#{creation}/#{id}", as: s.ada))["progress"]["stage"] == "CHECKING"
    assert request(:get, "#{creation}/#{id}", as: s.mara).status == 204
    assert request(:get, "#{creation}/#{id}/log", as: s.mara).status == 404
    assert told(request(:delete, "#{creation}/#{id}", as: s.mara)) == {404, "NO_SESSION"}
    assert [%{"text" => "Creating MultiWorld."}] = json(request(:get, "#{creation}/#{id}/log", as: s.piet))["lines"]
    text = request(:get, "#{creation}/#{id}/log.txt", as: s.piet)
    assert text.resp_body == "Creating MultiWorld.\n"
    assert get_resp_header(text, "content-disposition") == ["attachment; filename=generation-#{id}.log"]

    :ok = FakeGateway.release(s.gateway, id)
    done = ended("#{creation}/#{id}", s.piet, 200)
    assert {done["state"], done["created"]["seedName"]} == {"done", "seed-#{id}"}
    assert id in sessions("/api/manage", s.piet)
    assert request(:get, "/api/sessions/#{id}/manage", as: s.piet).status == 200
  end

  defp ended(path, as, tries) do
    creation = json(request(:get, path, as: as))

    if creation["state"] == "running" and tries > 0 do
      :ok = Process.sleep(50)
      ended(path, as, tries - 1)
    else
      creation
    end
  end

  test "a body that isn't what the route takes is refused", s do
    manage = "/api/sessions/#{s.id}/manage"
    assert request(:post, "#{manage}/keep", as: s.mara, json: %{}).status == 400
    assert request(:post, "#{manage}/keep", as: s.mara, json: %{"keep" => "yes"}).status == 400
    assert request(:post, "#{manage}/slots/Couch", as: s.mara, json: %{"userIds" => [1]}).status == 400
    assert request(:post, "/api/sessions", as: s.piet, json: %{"id" => 5}).status == 400

    nobody = request(:post, "#{manage}/slots/Couch", as: s.mara, json: %{"userIds" => []})
    assert told(nobody) == {400, "SLOT_WITHOUT_PLAYER"}

    settings = "/api/admin/settings"
    before = json(request(:get, settings, as: s.ada))
    assert told(request(:put, settings, as: s.ada, json: %{before | "gameServers" => 101})) == {400, "GAME_SERVERS"}
    assert json(request(:get, settings, as: s.ada)) == before
    changed = %{before | "watchStreams" => 7}
    assert request(:put, settings, as: s.ada, json: changed).status == 204
    assert json(request(:get, settings, as: s.ada)) == changed
    assert request(:put, settings, as: s.ada, json: before).status == 204
  end

  test "a console line is one line, and only for a running game server", s do
    command = "/api/sessions/#{s.id}/manage/command"
    assert told(request(:post, command, as: s.mara, json: %{"line" => "/players\n/exit"})) == {400, "COMMAND_CONTROL"}
    assert told(request(:post, command, as: s.mara, json: %{"line" => "  "})) == {400, "EMPTY_COMMAND"}
    assert told(request(:post, command, as: s.mara, json: %{"line" => "/players"})) == {409, "SERVER_NOT_RUNNING"}
    assert told(request(:post, command, as: s.olga, json: %{"line" => "/players"})) == {403, "NOT_PART"}

    :ok = FakeGateway.add(s.gateway, s.id, "running")
    assert request(:post, command, as: s.mara, json: %{"line" => " /players "}).status == 204

    path = "/internal/sessions/#{s.id}/server/command"
    lines = for {"POST", ^path, body} <- FakeGateway.calls(s.gateway), do: JSON.decode!(body)["line"]
    assert lines == ["/players", "/players"]
    assert request(:post, "/api/sessions/#{s.id}/manage/server/explode", as: s.mara).status == 404
  end

  test "the game server's stream says its state and its log's new lines", s do
    path = "/api/sessions/#{s.id}/manage/stream"
    {socket, head} = open_stream(s.port, path, s.mara)
    assert head =~ "HTTP/1.1 200"
    assert String.downcase(head) =~ "content-type: text/event-stream"
    text = received_until(socket, head, "event: log\n\n")
    assert text =~ ~s("status":"idle")
    assert text =~ "event: state\n\n"
    assert text =~ "Hosting game"

    # Its state again once it changes
    :ok = FakeGateway.add(s.gateway, s.id, "running")
    assert received_until(socket, "", "event: state\n\n") =~ ~s("status":"running")
    :ok = :gen_tcp.close(socket)

    {refused, head} = open_stream(s.port, path, s.olga)
    assert head =~ "HTTP/1.1 403"
    :ok = :gen_tcp.close(refused)
  end

  # A stream opened on a connection of its own: its socket and its head (status line and headers)
  defp open_stream(port, path, token) do
    {:ok, socket} = :gen_tcp.connect(~c"127.0.0.1", port, [:binary, active: false])
    lines = ["GET #{path} HTTP/1.1", "host: localhost", "connection: close", "cookie: randogeddon_session=#{token}"]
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
end
