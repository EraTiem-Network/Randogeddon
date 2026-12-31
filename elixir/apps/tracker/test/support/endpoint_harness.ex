defmodule Randogeddon.Tracker.Test.EndpointHarness do
  @moduledoc """
  The tracker's real endpoint (Bandit on a free port) over a `Randogeddon.Tracker.Test.SessionHarness`'s sessions, for
  the tests of routes: `start/1` in each test's setup, then `log_in/1` and `request/3`. A login with the password alone
  acts as an Administrator here. The endpoint's configuration is the application's: such a test isn't async.
  """

  import ExUnit.Callbacks, only: [on_exit: 1, start_supervised!: 1, start_supervised!: 2]
  import Phoenix.ConnTest, only: [build_conn: 0, dispatch: 5]

  alias Plug.Conn
  alias Randogeddon.Core.Stores.Users.User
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
  alias Randogeddon.Tracker.Test.SessionHarness
  alias Randogeddon.Tracker.Web.Pace
  alias Randogeddon.Tracker.Web.RateLimits
  alias Randogeddon.Tracker.Web.Site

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

  @doc "Starts it for one test, for the sessions of `parts` (with `moderator:`, the avatars' `Moderator`)."
  @spec start(SessionHarness.parts()) :: :ok
  def start(%{config: config} = parts) do
    _pace = start_supervised!(Pace)
    sessions = LiveSessions.directory()
    memory = for {field, module} <- @memory, do: {field, start_supervised!({module, name: nil}, id: field)}
    box = SecretBox.new(:crypto.strong_rand_bytes(32))
    given = [box: box, moderator: parts[:moderator], refresh_sessions: &LiveSessions.refresh/0]
    context = Context.new(config, given ++ memory)
    limits = start_supervised!({RateLimits, name: nil, limits: @limits}, id: :rate_limits)
    site = Site.new(config, context, sessions)
    logins = %{site.logins | administrator_problem: &administrator_problem/1}
    site = %{site | logins: logins, rate_limits: limits, game_server: parts.client}

    before = Application.get_env(:tracker, Endpoint, [])
    on_exit(fn -> Application.put_env(:tracker, Endpoint, before) end)
    :ok = Running.configure_endpoint(Keyword.merge(Running.endpoint_options(config, context, sessions), site: site))
    _endpoint = start_supervised!(Endpoint)
    :ok
  end

  defp administrator_problem(user), do: if(user.administrator, do: nil, else: Refusal.of(:only_administrators))

  @doc """
  The answer to a request; `json:` its body, `as:` who is logged in (their login cookie's token), `key:` a bridge key,
  `headers:` more of its headers.
  """
  @spec request(atom(), String.t(), keyword()) :: Conn.t()
  def request(method, path, options \\ []) do
    own = Keyword.get(options, :headers, [])
    headers = if options[:as], do: [{"cookie", "randogeddon_session=#{options[:as]}"} | own], else: own
    headers = if options[:key], do: [{"authorization", "Bearer #{options[:key]}"} | headers], else: headers
    headers = if Keyword.has_key?(options, :json), do: [{"content-type", "application/json"} | headers], else: headers
    conn = Enum.reduce(headers, build_conn(), fn {name, value}, conn -> Conn.put_req_header(conn, name, value) end)
    body = if Keyword.has_key?(options, :json), do: JSON.encode!(options[:json])
    dispatch(conn, Endpoint, method, path, body)
  end

  @doc "An answer's body, read as JSON."
  @spec json(Conn.t()) :: term()
  def json(conn), do: JSON.decode!(conn.resp_body)

  @doc "An answer's status, and the refusal's code (`nil` without one)."
  @spec told(Conn.t()) :: {pos_integer(), String.t() | nil}
  def told(conn) do
    case JSON.decode(conn.resp_body) do
      {:ok, %{"code" => code}} -> {conn.status, code}
      _other -> {conn.status, nil}
    end
  end

  @doc "The token of a login of `user` (an account of the harness)."
  @spec log_in(User.t()) :: String.t()
  def log_in(user) do
    login = %{"username" => user.name, "password" => SessionHarness.password()}
    %{status: 204} = answer = request(:post, "/api/login", json: login)

    answer
    |> Conn.get_resp_header("set-cookie")
    |> Enum.find_value(fn header ->
      case String.split(header, ";") do
        ["randogeddon_session=" <> value | _attributes] -> value
        _other -> nil
      end
    end)
  end
end
