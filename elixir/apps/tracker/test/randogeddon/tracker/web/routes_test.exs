defmodule Randogeddon.Tracker.Web.RoutesTest do
  # The login's, the accounts' and the bridge keys' routes through the real endpoint (every plug of it, the router's
  # pipelines), against a real PostgreSQL (without TEST_DATABASE_URL left out): logging in with a password and with
  # two-factor login, logging out, the account's view and a setting, signing up with an invitation, a password reset,
  # a bridge key's login, a change from another site refused, the login's rate limit. The mails are kept by the test.
  # The endpoint's configuration is the application's: not async
  use ExUnit.Case, async: false

  import Phoenix.ConnTest, only: [build_conn: 0, dispatch: 5]
  import Plug.Conn, only: [get_resp_header: 2, put_req_header: 3]

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Tracker.Accounts.AccountService
  alias Randogeddon.Tracker.Accounts.Base32
  alias Randogeddon.Tracker.Accounts.BridgeKeys
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.LoginAttempts
  alias Randogeddon.Tracker.Accounts.MailLimits
  alias Randogeddon.Tracker.Accounts.PasswordHasher
  alias Randogeddon.Tracker.Accounts.PasswordResets
  alias Randogeddon.Tracker.Accounts.PendingLogins
  alias Randogeddon.Tracker.Accounts.SecretBox
  alias Randogeddon.Tracker.Accounts.SingleSignOn
  alias Randogeddon.Tracker.Accounts.Totp
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Endpoint
  alias Randogeddon.Tracker.Running
  alias Randogeddon.Tracker.Web.RateLimits
  alias Randogeddon.Tracker.Web.Site

  @moduletag :database

  @public "https://tracker.example"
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

  setup_all do
    if TestDatabase.url() == "" do
      :ok
    else
      name = TestDatabase.create_empty("tracker_routes")
      on_exit(fn -> TestDatabase.drop_database(name) end)
      :ok = TestDatabase.apply_migrations(name)
      {:ok, connect} = DatabaseConfig.connect(TestDatabase.owner_config(name))
      Repo.put_connect_options(Database.repo_options(connect, 4))
      start_supervised!(Repo)
      :ok
    end
  end

  setup do
    env = %{
      "PUBLIC_URL" => @public,
      "COOKIE_SECURE" => "false",
      "ADMIN_PASSWORD_LOGIN" => "true",
      "MAIL_HOST" => "mail.example"
    }

    {:ok, config} = Config.from_env(env)
    me = self()

    # The accounts' memory of this test alone, its mails to the test
    memory = for {field, module} <- @memory, do: {field, start_supervised!({module, name: nil}, id: field)}

    mailer = fn mail ->
      send(me, {:mail, mail})
      :ok
    end

    context = Context.new(config, [box: SecretBox.new(:crypto.strong_rand_bytes(32)), mailer: mailer] ++ memory)
    limits = start_supervised!({RateLimits, name: nil}, id: :rate_limits)
    site = %{Site.new(config, context) | rate_limits: limits}

    before = Application.get_env(:tracker, Endpoint, [])
    on_exit(fn -> Application.put_env(:tracker, Endpoint, before) end)
    options = Keyword.merge(Running.endpoint_options(config, context), server: false, site: site)
    :ok = Running.configure_endpoint(options)
    start_supervised!(Endpoint)
    %{context: context}
  end

  defp account(name, email \\ nil) do
    Users.create(name, PasswordHasher.hash(@password), DateTime.utc_now(), email)
  end

  # A request through the endpoint: `json:` its body, `cookie:` the login cookie's token, `headers:` more
  defp request(method, path, options \\ []) do
    headers = Keyword.get(options, :headers, [])
    headers = if options[:cookie], do: [{"cookie", "randogeddon_session=#{options[:cookie]}"} | headers], else: headers
    # A JSON body goes as the web app sends it (and as Phoenix's test connection wants a body's type)
    headers =
      if Keyword.has_key?(options, :json) and not List.keymember?(headers, "content-type", 0),
        do: [{"content-type", "application/json"} | headers],
        else: headers

    conn = Enum.reduce(headers, build_conn(), fn {name, value}, conn -> put_req_header(conn, name, value) end)
    body = if Keyword.has_key?(options, :json), do: JSON.encode!(options[:json])
    dispatch(conn, Endpoint, method, path, body)
  end

  defp json(conn), do: JSON.decode!(conn.resp_body)

  # The login cookie the answer sets (its value as sent: encoded), and the whole header
  defp session_cookie(conn) do
    Enum.find_value(get_resp_header(conn, "set-cookie"), fn header ->
      case String.split(header, ";") do
        ["randogeddon_session=" <> value | _attributes] -> {value, header}
        _other -> nil
      end
    end)
  end

  defp log_in(name, password \\ @password) do
    answer = request(:post, "/api/login", json: %{"username" => name, "password" => password})
    assert answer.status == 204, answer.resp_body
    {token, _header} = session_cookie(answer)
    token
  end

  defp mail_link(kind) do
    assert_receive {:mail, mail}, 5_000
    [_whole, token] = Regex.run(~r{/#/#{kind}/([A-Za-z0-9_-]+)}, mail.text)
    {mail, token}
  end

  test "logging in with a password, being told who is logged in, logging out" do
    bob = account("Bob")
    answer = request(:post, "/api/login", json: %{"username" => "Bob", "password" => @password})
    assert answer.status == 204
    {token, header} = session_cookie(answer)
    assert header =~ "Max-Age=2592000" and header =~ "HttpOnly" and header =~ "SameSite=Strict" and header =~ "Path=/"

    me = request(:get, "/api/me", cookie: token)
    assert me.status == 200
    assert get_resp_header(me, "content-type") == ["application/json"]

    assert json(me) == %{
             "id" => bob.id,
             "name" => "Bob",
             "administrator" => false,
             "manages" => [],
             "fontScope" => "auto",
             "createsSessions" => true
           }

    # Not an Administrator's panel
    refused = request(:get, "/api/admin/users", cookie: token)
    assert {refused.status, json(refused)["code"]} == {403, "ONLY_ADMINISTRATORS"}

    # A wrong password: the same answer as an unknown name
    wrong = request(:post, "/api/login", json: %{"username" => "Bob", "password" => "not the password"})
    assert {wrong.status, json(wrong)["code"], json(wrong)["message"]} == {401, "WRONG_LOGIN", "Wrong name or password"}

    out = request(:post, "/api/logout", cookie: token)
    assert out.status == 204
    assert {"", cleared} = session_cookie(out)
    assert cleared =~ "Max-Age=0"
    assert request(:get, "/api/me", cookie: token).status == 401
    # A body that isn't the model's: 400 without a body
    assert %{status: 400, resp_body: ""} = request(:post, "/api/login", json: %{"username" => "Bob"})
  end

  test "logging in with two-factor login after setting it up" do
    _cleo = account("Cleo")
    token = log_in("Cleo")
    setup = request(:post, "/api/account/2fa/setup", cookie: token)
    assert setup.status == 200
    %{"secret" => secret, "uri" => uri, "svg" => svg, "rows" => [_row | _rows]} = json(setup)
    assert String.starts_with?(uri, "otpauth://totp/Randogeddon:Cleo?secret=#{secret}")
    assert String.starts_with?(svg, "<svg")
    key = Base32.decode(secret)
    step = Totp.step(System.system_time(:millisecond))

    enabled = request(:post, "/api/account/2fa/enable", cookie: token, json: %{"code" => Totp.code(key, step)})
    assert %{"codes" => [_code | _codes]} = json(enabled)
    assert request(:post, "/api/logout", cookie: token).status == 204

    # From another address: the login's rate limit counts the setup's steps too
    elsewhere = [{"x-forwarded-for", "198.51.100.2"}]
    login = %{"username" => "Cleo", "password" => @password}
    password = request(:post, "/api/login", json: login, headers: elsewhere)
    assert %{"next" => "code", "pending" => pending} = json(password)
    assert session_cookie(password) == nil

    wrong = request(:post, "/api/login/code", json: %{"code" => "12345", "pending" => pending}, headers: elsewhere)
    assert {wrong.status, json(wrong)["code"]} == {401, "WRONG_CODE"}
    # Each code once: the next step's
    next_code = %{"code" => Totp.code(key, step + 1), "pending" => pending}
    right = request(:post, "/api/login/code", json: next_code, headers: elsewhere)
    assert right.status == 204
    {cookie, _header} = session_cookie(right)
    assert json(request(:get, "/api/me", cookie: cookie))["name"] == "Cleo"
    # The pending login is used up
    again = request(:post, "/api/login/code", json: next_code, headers: elsewhere)
    assert {again.status, json(again)["code"]} == {401, "LOGIN_EXPIRED"}
  end

  test "the account's view and a setting changed" do
    _dora = account("Dora", "dora@example.org")
    token = log_in("Dora")
    view = json(request(:get, "/api/account", cookie: token))
    assert %{"name" => "Dora", "email" => "dora@example.org", "autoDelete" => "never", "twoFactor" => false} = view
    assert view["fontScope"] == "auto" and view["recoveryCodesLeft"] == 0
    refute Map.has_key?(view, "language")

    assert request(:put, "/api/account/language", cookie: token, json: %{"language" => "de"}).status == 204
    assert json(request(:get, "/api/account", cookie: token))["language"] == "de"
    assert json(request(:get, "/api/me", cookie: token))["language"] == "de"
    # Only a language spoken here
    assert request(:put, "/api/account/language", cookie: token, json: %{"language" => "fr"}).status == 400
    renamed = request(:put, "/api/account/name", cookie: token, json: %{"name" => "Dora_B"})
    assert renamed.status == 204
    assert json(request(:get, "/api/me", cookie: token))["name"] == "Dora_B"
    # A refused step: worded in the request's language, with its code
    taken = request(:put, "/api/account/name", cookie: token, json: %{"name" => "x"})
    assert {taken.status, json(taken)["code"]} == {400, "NAME_TOO_SHORT"}
  end

  test "signing up with an invitation logs the new user in", %{context: context} do
    ada = account("Ada")
    _account = AccountService.invite(context, "newbie@example.org", "Newbie", ada, "en")
    {_mail, invitation} = mail_link("invite")

    info = json(request(:get, "/api/invitations/#{invitation}"))
    assert info == %{"valid" => true, "email" => "newbie@example.org", "suggestedName" => "Newbie", "sessions" => []}

    unknown = json(request(:get, "/api/invitations/nonsense", headers: [{"accept-language", "de"}]))
    assert %{"valid" => false, "code" => "INVITATION_UNKNOWN", "problem" => problem} = unknown
    assert String.starts_with?(problem, "Dieser Link funktioniert nicht")

    signup = %{"token" => invitation, "name" => "Newbie", "password" => @password, "autoDelete" => "1y"}
    signed_up = request(:post, "/api/signup", json: signup)
    assert signed_up.status == 204
    {token, header} = session_cookie(signed_up)
    assert header =~ "Max-Age=2592000"
    assert json(request(:get, "/api/account", cookie: token))["autoDelete"] == "1y"
    assert json(request(:get, "/api/invitations/#{invitation}"))["code"] == "INVITATION_USED"
    again = request(:post, "/api/signup", json: signup)
    assert {again.status, json(again)["code"]} == {410, "INVITATION_USED"}
  end

  test "declining an invitation makes no account of it", %{context: context} do
    hedda = account("Hedda")
    invited = AccountService.invite(context, "nobody@example.org", nil, hedda, "en")
    {_mail, invitation} = mail_link("invite")
    assert request(:delete, "/api/invitations/#{invitation}").status == 204
    assert Users.account(invited.id) == nil
    again = request(:delete, "/api/invitations/#{invitation}")
    assert {again.status, json(again)["code"]} == {410, "INVITATION_UNKNOWN"}
    # The address is free again
    _account = AccountService.invite(context, "nobody@example.org", nil, hedda, "en")
  end

  test "a forgotten password is reset by the link mailed to the account's address" do
    _finn = account("Finn", "finn@example.org")
    hint = request(:post, "/api/login/forgot", json: %{"account" => "Finn"})
    assert %{"address" => "f" <> _hidden} = json(hint)

    sent = request(:post, "/api/login/forgot/send", json: %{"account" => "Finn", "email" => "finn@example.org"})
    assert sent.status == 204
    {mail, reset} = mail_link("reset")
    assert mail.to == "finn@example.org"

    assert json(request(:get, "/api/login/reset/#{reset}")) == %{"name" => "Finn"}
    new_password = "another quiet harbour, at dusk"
    assert request(:post, "/api/login/reset", json: %{"token" => reset, "password" => new_password}).status == 204
    _token = log_in("Finn", new_password)
  end

  test "a bridge key logs the bridge in, there only, until it is ended" do
    _gus = account("Gus")
    token = log_in("Gus")
    made = request(:post, "/api/account/bridge-keys", cookie: token)
    assert %{"key" => key, "expiresAt" => expires} = json(made)
    assert is_integer(expires)
    assert [%{"id" => _id, "createdAt" => _at}] = json(request(:get, "/api/account/bridge-keys", cookie: token))

    bearer = [{"authorization", "Bearer #{key}"}]
    me = request(:get, "/bridge/me", headers: bearer)
    assert %{"name" => "Gus", "createsSessions" => false} = json(me)
    # Nothing else takes the key, and the bridge's routes take no cookie
    assert request(:get, "/api/me", headers: bearer).status == 401
    assert request(:get, "/api/me", cookie: key).status == 401
    assert json(request(:get, "/bridge/me", cookie: token))["code"] == "BRIDGE_KEY_GONE"

    assert request(:delete, "/bridge/key", headers: bearer).status == 204
    assert request(:get, "/bridge/me", headers: bearer).status == 401
  end

  test "a change from another site's page is refused before anything is changed" do
    _hal = account("Hal")
    token = log_in("Hal")
    from_elsewhere = [{"origin", "https://evil.example"}]
    login = %{"username" => "Hal", "password" => @password}
    refused = request(:post, "/api/login", json: login, headers: from_elsewhere)
    assert {refused.status, json(refused)["code"]} == {403, "OTHER_SITE"}
    assert session_cookie(refused) == nil

    cross_site = [{"sec-fetch-site", "cross-site"}]
    changed = request(:put, "/api/account/language", cookie: token, json: %{"language" => "de"}, headers: cross_site)
    assert changed.status == 403
    refute Map.has_key?(json(request(:get, "/api/me", cookie: token)), "language")
  end

  test "five logins a minute from one address, then 429 until the minute is over" do
    for left <- 4..0//-1 do
      answer = request(:post, "/api/login", json: %{})
      assert answer.status == 400
      assert get_resp_header(answer, "x-ratelimit-remaining") == [Integer.to_string(left)]
    end

    limited = request(:post, "/api/login", json: %{"username" => "Ivy", "password" => @password})
    assert {limited.status, limited.resp_body} == {429, ""}
    assert [_seconds] = get_resp_header(limited, "retry-after")
    # The logout isn't limited
    assert request(:post, "/api/logout").status == 204
  end
end
