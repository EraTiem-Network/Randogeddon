defmodule Randogeddon.Tracker.Web.SessionRoutesTest do
  # A session's people, watchers and share link, and someone invited for a new session, through the real endpoint
  # (every plug of it, the router's pipelines and session guards), against a real PostgreSQL (without
  # TEST_DATABASE_URL left out): its Session-Manager sees and changes its people, its players add watchers and make
  # its share link, support and watchers are refused where they have no say. Each test has a session and people of
  # its own; the mails are kept by the test. The endpoint's configuration is the application's: not async
  use ExUnit.Case, async: false

  import Phoenix.ConnTest, only: [build_conn: 0, dispatch: 5]
  import Plug.Conn, only: [get_resp_header: 2, put_req_header: 3]

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.SessionRoles
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.ShareLinks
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
  alias Randogeddon.Tracker.Accounts.Tokens
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Endpoint
  alias Randogeddon.Tracker.Running
  alias Randogeddon.Tracker.Web.RateLimits
  alias Randogeddon.Tracker.Web.Site

  @moduletag :database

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

  # Every test logs several people in: more logins a minute than the real limit lets one address have
  @limits %{login: {1_000, 60_000}, watch: {60, 60_000}, sso: {30, 60_000}}

  setup_all do
    if TestDatabase.url() == "" do
      :ok
    else
      name = TestDatabase.create_empty("tracker_sessions")
      on_exit(fn -> TestDatabase.drop_database(name) end)
      :ok = TestDatabase.apply_migrations(name)
      {:ok, connect} = DatabaseConfig.connect(TestDatabase.owner_config(name))
      Repo.put_connect_options(Database.repo_options(connect, 4))
      start_supervised!(Repo)
      :ok
    end
  end

  setup do
    env = %{"PUBLIC_URL" => "https://tracker.example", "COOKIE_SECURE" => "false", "MAIL_HOST" => "mail.example"}
    {:ok, config} = Config.from_env(env)
    me = self()
    memory = for {field, module} <- @memory, do: {field, start_supervised!({module, name: nil}, id: field)}

    mailer = fn mail ->
      send(me, {:mail, mail})
      :ok
    end

    context = Context.new(config, [box: SecretBox.new(:crypto.strong_rand_bytes(32)), mailer: mailer] ++ memory)
    limits = start_supervised!({RateLimits, name: nil, limits: @limits}, id: :rate_limits)
    site = %{Site.new(config, context) | rate_limits: limits}

    before = Application.get_env(:tracker, Endpoint, [])
    on_exit(fn -> Application.put_env(:tracker, Endpoint, before) end)
    options = Keyword.merge(Running.endpoint_options(config, context), server: false, site: site)
    :ok = Running.configure_endpoint(options)
    start_supervised!(Endpoint)
    session()
  end

  # A session of its own: Mara manages it and plays the shared slot, Piet plays, Sue supports, Wim watches; Nia has
  # an account and no part in it
  defp session do
    n = System.unique_integer([:positive])
    [mara, piet, sue, wim, nia] = for name <- ~w(Mara Piet Sue Wim Nia), do: account("#{name}#{n}")
    id = "otter-#{n}"
    worlds = %{"Piet-HK" => [piet.id], "Couch" => [piet.id, mara.id]}
    assert SessionSetup.create(id, "seed-#{n}", "0.6.8", "{}", worlds, created_by: mara.id)
    assert SessionRoles.add(id, mara.id, "manager", mara.name, mara.name)
    assert SessionRoles.add(id, sue.id, "support", sue.name, mara.name)
    assert SessionRoles.add(id, wim.id, "watcher", wim.name, mara.name)
    %{id: id, n: n, mara: mara, piet: piet, sue: sue, wim: wim, nia: nia}
  end

  defp account(name), do: Users.create(name, PasswordHasher.hash(@password))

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

  test "a Session-Manager sees the session's people in their order, and who can still be given a part", s do
    mara = log_in(s.mara)
    answer = request(:get, "/api/sessions/#{s.id}/people", as: mara)
    assert answer.status == 200
    people = json(answer)
    assert {people["you"], people["mayLeave"]} == {s.mara.id, false}

    # Players first, then Session-Managers, support, watchers; Mara who also plays once, as Session-Manager
    assert Enum.map(people["people"], &{&1["name"], &1["role"], &1["slots"]}) == [
             {s.piet.name, "player", ["Couch", "Piet-HK"]},
             {s.mara.name, "manager", ["Couch"]},
             {s.sue.name, "support", []},
             {s.wim.name, "watcher", []}
           ]

    choices = request(:get, "/api/sessions/#{s.id}/people/choices", as: mara)
    assert choices.status == 200
    ids = Enum.map(json(choices), & &1["id"])
    assert s.nia.id in ids
    for taken <- [s.mara, s.piet, s.sue, s.wim], do: refute(taken.id in ids)
    assert Enum.find(json(choices), &(&1["id"] == s.nia.id)) == %{"id" => s.nia.id, "name" => s.nia.name}
  end

  test "a Session-Manager gives, changes and takes parts, never a second one and never their own", s do
    mara = log_in(s.mara)
    people = "/api/sessions/#{s.id}/people"

    added = request(:post, people, as: mara, json: %{"role" => "support", "userId" => s.nia.id})
    assert added.status == 201
    person = %{"id" => s.nia.id, "name" => s.nia.name, "role" => "support", "slots" => [], "deleted" => false}
    assert json(added) == person
    again = request(:post, people, as: mara, json: %{"role" => "watcher", "userId" => s.nia.id})
    assert {again.status, code(again)} == {409, "HAS_PART"}
    player = request(:post, people, as: mara, json: %{"role" => "player", "userId" => s.nia.id})
    assert code(player) == "PLAYERS_WITH_SLOTS"
    assert code(request(:post, people, as: mara, json: %{"role" => "watcher"})) == "WHOM"
    assert code(request(:post, people, as: mara, json: %{"role" => "watcher", "userId" => "nobody"})) == "NO_ACCOUNT"
    assert request(:post, people, as: mara, json: %{"role" => "MANAGER", "userId" => s.nia.id}).status == 400

    # A player gets a part besides their slots; someone with one has it changed
    assert json(request(:put, "#{people}/#{s.piet.id}", as: mara, json: %{"role" => "watcher"}))["role"] == "watcher"
    assert json(request(:put, "#{people}/#{s.sue.id}", as: mara, json: %{"role" => "manager"}))["role"] == "manager"
    # A path ID that isn't an account's: NO_ACCOUNT (Kotlin's `userId()`); an account without a part here: NO_PART
    assert code(request(:put, "#{people}/not-an-id", as: mara, json: %{"role" => "support"})) == "NO_ACCOUNT"
    nobody = "00000000-0000-4000-8000-000000000000"
    assert code(request(:put, "#{people}/#{nobody}", as: mara, json: %{"role" => "support"})) == "NO_PART"

    # Not their own Session-Manager part: another Session-Manager takes it
    own = request(:delete, "#{people}/#{s.mara.id}", as: mara)
    assert {own.status, code(own)} == {409, "OWN_MANAGER"}
    sue = log_in(s.sue)
    assert request(:delete, "#{people}/#{s.mara.id}", as: sue).status == 204
    gone = request(:get, people, as: mara)
    assert {gone.status, code(gone)} == {403, "ONLY_ROLES"}
    assert request(:delete, "#{people}/#{s.nia.id}", as: sue).status == 204
    assert code(request(:delete, "#{people}/#{s.nia.id}", as: sue)) == "NO_PART"

    roles = SessionSetup.of("seed-#{s.n}").roles

    assert Map.new(roles, fn {id, entry} -> {id, entry.role} end) ==
             %{s.sue.id => "manager", s.wim.id => "watcher", s.piet.id => "watcher"}
  end

  test "players and support reach the watchers and the share link, only Session-Managers the people", s do
    path = fn part -> "/api/sessions/#{s.id}/#{part}" end
    [piet, sue, wim, nia] = Enum.map([s.piet, s.sue, s.wim, s.nia], &log_in/1)

    # Someone with no part in it is told so, everyone else who may
    for {who, why} <- [{piet, "ONLY_ROLES"}, {sue, "ONLY_ROLES"}, {wim, "ONLY_ROLES"}, {nia, "NOT_PART"}] do
      refused = request(:get, path.("people"), as: who)
      assert {refused.status, code(refused)} == {403, why}
    end

    for who <- [piet, sue] do
      assert request(:get, path.("watchers"), as: who).status == 200
      assert request(:get, path.("share"), as: who).status == 200
    end

    for who <- [wim, nia], part <- ["watchers", "watchers/choices", "share"] do
      assert request(:get, path.(part), as: who).status == 403, part
    end

    assert request(:get, path.("people")).status == 401
    watching = json(request(:get, path.("watchers"), as: piet))["people"]
    assert Enum.map(watching, & &1["name"]) == [s.wim.name]
    # A session that isn't there: nobody has a part in it
    assert request(:get, "/api/sessions/no-such-one/watchers", as: piet).status == 403
  end

  test "players add watchers, by account or by an address, and take only watchers", s do
    piet = log_in(s.piet)
    watchers = "/api/sessions/#{s.id}/watchers"

    added = request(:post, watchers, as: piet, json: %{"userId" => s.nia.id})
    assert {added.status, json(added)["role"]} == {201, "watcher"}
    refused = request(:delete, "#{watchers}/#{s.sue.id}", as: piet)
    assert {refused.status, code(refused)} == {403, "NOT_A_WATCHER"}
    assert request(:delete, "#{watchers}/#{s.nia.id}", as: piet).status == 204
    assert code(request(:delete, "#{watchers}/#{s.nia.id}", as: piet)) == "NOT_WATCHING"

    # Someone without an account: invited, named in the session by the name suggested for them
    address = "guest-#{s.n}@example.org"
    invited = request(:post, watchers, as: piet, json: %{"email" => address, "suggestedName" => "Gina"})
    assert {invited.status, json(invited)["name"], json(invited)["role"]} == {201, "Gina", "watcher"}
    assert_receive {:mail, _mail}, 5_000
    # An address with an account isn't told whose it is
    taken = request(:post, watchers, as: piet, json: %{"email" => address})
    assert {taken.status, code(taken)} == {409, "ADDRESS_HAS_ACCOUNT"}
  end

  test "a share link is made with its token shown once, replaced by a new one and turned off", s do
    piet = log_in(s.piet)
    share = "/api/sessions/#{s.id}/share"
    assert json(request(:get, share, as: piet)) == %{"on" => false}

    made = request(:post, share, as: piet)
    assert made.status == 201
    %{"on" => true, "createdBy" => by, "createdAt" => at, "token" => token} = json(made)
    assert {by, is_integer(at)} == {s.piet.name, true}
    assert ShareLinks.session_with(Tokens.token_hash(token)) == s.id
    assert json(request(:get, share, as: piet)) == %{"on" => true, "createdBy" => by, "createdAt" => at}

    # A new one: the old one stops working
    sue = log_in(s.sue)
    replaced = json(request(:post, share, as: sue))
    assert replaced["token"] != token
    assert replaced["createdBy"] == s.sue.name
    assert ShareLinks.session_with(Tokens.token_hash(token)) == nil
    assert ShareLinks.session_with(Tokens.token_hash(replaced["token"])) == s.id

    assert request(:delete, share, as: piet).status == 204
    assert json(request(:get, share, as: piet)) == %{"on" => false}
  end

  test "someone without an account is invited for a new session by their address, only once", s do
    nia = log_in(s.nia)
    address = "newbie-#{s.n}@example.org"
    invite = "/api/sessions/new/invite"
    invited = request(:post, invite, as: nia, json: %{"email" => address, "suggestedName" => "Newbie"})
    assert invited.status == 200
    assert %{"id" => _id, "email" => ^address} = json(invited)
    refute Map.has_key?(json(invited), "name")
    assert_receive {:mail, _mail}, 5_000
    again = request(:post, invite, as: nia, json: %{"email" => address})
    assert {again.status, code(again)} == {409, "ADDRESS_HAS_ACCOUNT"}
  end
end
