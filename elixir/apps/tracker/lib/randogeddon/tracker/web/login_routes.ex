defmodule Randogeddon.Tracker.Web.LoginRoutes do
  @moduledoc """
  The login (LoginRoutes.kt): `POST /api/login`, then for users with two-factor login `POST /api/login/code`, for an
  Administrator without it (where a password login may act as one) `POST /api/login/setup` and `.../setup/confirm`;
  `POST /api/logout`; a CLI login link, `POST /api/login/link`. With single sign-on: `GET /api/login/options`
  (whether the login form shows its button, and the password reset), `GET /api/login/oidc` (to the provider) and
  `.../callback` (back from it), its back-channel logout (`POST /api/login/oidc/backchannel`) and its webhooks
  (`POST /api/login/oidc/deleted` and `.../updated`).

  The router puts them behind their rate limits (the provider's `:sso`, the rest `:login`, the logout none). A plug
  per action, as `Randogeddon.Tracker.Health`.
  """

  @behaviour Plug

  import Plug.Conn

  require Logger

  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.LoginAttempts
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.PasswordResets
  alias Randogeddon.Tracker.Accounts.PendingLogins
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.SingleSignOn
  alias Randogeddon.Tracker.Accounts.SsoRefusedError
  alias Randogeddon.Tracker.Accounts.TwoFactor
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.Cookies
  alias Randogeddon.Tracker.Web.CrossSite
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.ViewJson

  # The provider's `state` lasts as long as its login may take
  @oidc_seconds 600

  @form "application/x-www-form-urlencoded"

  # A wrong try waits this long before its answer: slows down guessing on top of the rate limit
  @wrong_try_ms 1000

  @doc """
  Where the browser goes from the provider's paths: the web app at `public_url`, its sessions or the problem. Always
  there, never to an address a request names.
  """
  @spec login_return_url(String.t(), boolean()) :: String.t()
  def login_return_url(public_url, problem), do: public_url <> "/#/" <> if(problem, do: "login-problem", else: "")

  @doc """
  Logs `user` in (`method`: how; `provider_session`: their session at the provider) and gives the browser the login
  cookie for as long as the login lasts.
  """
  @spec log_in(Plug.Conn.t(), User.t(), String.t(), String.t() | nil) :: Plug.Conn.t()
  def log_in(conn, %User{} = user, method \\ LoginService.method(:password), provider_session \\ nil) do
    token = LoginService.start(user, method, provider_session)
    put_session_cookie(conn, token, div(LoginService.login_duration(method), 1000))
  end

  @doc "Gives the browser the login cookie `token` for `seconds` (`\"\"` and 0: forgotten)."
  @spec put_session_cookie(Plug.Conn.t(), String.t(), non_neg_integer()) :: Plug.Conn.t()
  def put_session_cookie(conn, token, seconds) do
    Cookies.put(conn, Cookies.session_header(token, seconds, Site.of(conn).config.cookie_secure))
  end

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action), do: Refusals.api_call(conn, fn -> answer(action, conn, Site.context(conn)) end)

  defp answer(:options, conn, context) do
    single_sign_on = if SingleSignOn.enabled?(context), do: SingleSignOn.name(context)
    Answers.json(conn, ViewJson.login_options(single_sign_on, PasswordResets.offered?(context)))
  end

  defp answer(:oidc, conn, context) do
    if SingleSignOn.enabled?(context),
      do: to_provider(conn, context),
      else: Refusals.refuse(conn, 404, :no_sso, [])
  end

  defp answer(:oidc_callback, conn, context) do
    conn = fetch_query_params(conn)
    secure = context.config.cookie_secure
    state = conn.query_params["state"] || ""
    started = Cookies.get(conn, Cookies.name(Cookies.oidc(), secure))
    conn = Cookies.put(conn, Cookies.oidc_header("", 0, secure))

    case callback(conn, context, state, conn.query_params["code"], started) do
      {:ok, conn} -> Answers.redirect(conn, login_return_url(context.config.public_url, false))
      {:refused, refusal} -> back_with_problem(conn, context, refusal)
    end
  end

  defp answer(:backchannel, conn, context) do
    case logout_token(conn) do
      {token, conn} when is_binary(token) and token != "" -> backchannel(conn, context, token)
      {_none, conn} -> invalid_request(conn)
    end
  end

  defp answer(:oidc_deleted, conn, context) do
    from_provider(conn, context, fn conn, fields ->
      _ = SingleSignOn.deleted(context, fields["subject"])
      Answers.no_content(conn)
    end)
  end

  defp answer(:oidc_updated, conn, context) do
    from_provider(conn, context, fn conn, fields ->
      _ = SingleSignOn.updated(context, fields["subject"], fields["username"], fields["name"], fields["email"])
      Answers.no_content(conn)
    end)
  end

  defp answer(:link, conn, _context) do
    Answers.with_body(conn, &Requests.token/1, fn conn, request ->
      case SingleSignOn.use_link(request.token) do
        nil ->
          wrong_try(conn, 401, :link_gone)

        user ->
          Logger.warning("#{user.name} logged in by a link of the host's CLI")
          conn |> log_in(user, LoginService.method(:link)) |> Answers.no_content()
      end
    end)
  end

  defp answer(:login, conn, context), do: Answers.with_body(conn, &Requests.login/1, &password_login(&1, context, &2))

  defp answer(:code, conn, context), do: Answers.with_body(conn, &Requests.code/1, &code_login(&1, context, &2))

  defp answer(:setup, conn, context) do
    Answers.with_body(conn, &Requests.pending/1, fn conn, request ->
      with_pending(conn, context, request.pending, fn user ->
        Answers.json(conn, ViewJson.totp_setup(TwoFactor.set_up(context, user)))
      end)
    end)
  end

  defp answer(:setup_confirm, conn, context) do
    Answers.with_body(conn, &Requests.code/1, fn conn, request ->
      token = request.pending || ""

      with_pending(conn, context, token, fn user ->
        # The Administrator's logins of before end: the new one is the one that passed the code
        codes = TwoFactor.enable(context, user, request.code)
        :ok = PendingLogins.finish(context.pending_logins, token)
        conn |> log_in(user) |> Answers.json(ViewJson.recovery_codes(codes))
      end)
    end)
  end

  defp answer(:logout, conn, _context) do
    :ok = logout(CrossSite.session_token(conn))
    conn |> put_session_cookie("", 0) |> Answers.no_content()
  end

  defp logout(nil), do: :ok
  defp logout(token), do: LoginService.logout(token)

  defp to_provider(conn, context) do
    secure = context.config.cookie_secure

    case start_sso(context) do
      {:ok, {state, url}} ->
        conn |> Cookies.put(Cookies.oidc_header(state, @oidc_seconds, secure)) |> Answers.redirect(url)

      :error ->
        unreachable = Refusal.of(:sso_unreachable, provider: SingleSignOn.name(context))
        text = Refusals.api_error(conn, unreachable).message

        conn
        |> Cookies.put(Cookies.problem_header(text, secure))
        |> Answers.redirect(login_return_url(context.config.public_url, true))
    end
  end

  defp start_sso(context) do
    {:ok, SingleSignOn.start(context)}
  rescue
    _error -> :error
  catch
    :exit, _reason -> :error
  end

  # The state must be this browser's (no logins slipped in from elsewhere); not the provider's own words
  # (`error_description`): anyone can put a text into a link to here
  defp callback(_conn, _context, _state, nil, _started), do: {:refused, Refusal.of(:sso_cancelled)}

  defp callback(conn, context, state, code, started) when is_binary(started) and started == state do
    {user, provider_session} = SingleSignOn.finish(context, state, code)
    {:ok, log_in(conn, user, LoginService.method(:oidc), provider_session)}
  rescue
    error in SsoRefusedError -> {:refused, error.refusal}
    _error -> {:refused, unreachable(context)}
  catch
    :exit, _reason -> {:refused, unreachable(context)}
  end

  defp callback(_conn, _context, _state, _code, _started), do: {:refused, Refusal.of(:sso_not_here)}

  defp unreachable(context), do: Refusal.of(:sso_unreachable, provider: SingleSignOn.name(context))

  # Back to the app; the problem shows on its login form
  defp back_with_problem(conn, context, refusal) do
    error = Refusals.api_error(conn, refusal)
    text = error.message <> if(error.detail, do: " (#{error.detail})", else: "")

    conn
    |> Cookies.put(Cookies.problem_header(text, context.config.cookie_secure))
    |> Answers.redirect(login_return_url(context.config.public_url, true))
  end

  # The provider's back-channel logout (OpenID Connect Back-Channel Logout 1.0): 200 when done, 400 for a token that
  # doesn't pass
  defp backchannel(conn, context, token) do
    if SingleSignOn.backchannel_logout(context, token), do: Answers.ok(conn), else: invalid_request(conn)
  end

  defp invalid_request(conn), do: Answers.raw_json(conn, 400, ~s({"error":"invalid_request"}))

  # The form's `logout_token` (`application/x-www-form-urlencoded`); `nil` for none or another body
  defp logout_token(conn) do
    form = Enum.any?(get_req_header(conn, "content-type"), &String.starts_with?(&1, @form))

    with true <- form,
         {:ok, body, conn} <- Answers.read_all(conn, "") do
      {form_field(body, "logout_token"), conn}
    else
      _none -> {nil, conn}
    end
  end

  defp form_field(body, name) do
    body |> URI.decode_query() |> Map.get(name)
  rescue
    _error -> nil
  end

  # The provider's webhooks: its token (401 otherwise), then a JSON object with a `subject` (400 without one); `then`
  # gets the object's non-blank strings
  defp from_provider(conn, context, then) do
    authorization = conn |> get_req_header("authorization") |> List.first()

    if SingleSignOn.deletion_allowed?(context, authorization),
      do: with_subject(conn, then),
      else: Refusals.refuse(conn, 401, :wrong_token, [])
  end

  defp with_subject(conn, then) do
    {fields, conn} = webhook_fields(conn)

    if fields["subject"],
      do: then.(conn, fields),
      else: Refusals.refuse(conn, 400, :no_subject, [])
  end

  defp webhook_fields(conn) do
    with {:ok, body, conn} <- Answers.read_all(conn, ""),
         {:ok, object} when is_map(object) <- JSON.decode(body) do
      {for({key, value} <- object, is_binary(value) and String.trim(value) != "", into: %{}, do: {key, value}), conn}
    else
      _none -> {%{}, conn}
    end
  end

  # Wrong passwords are counted per name as typed and per account (the rate limit only counts per address), so a name
  # and an address of one account share a count
  defp password_login(conn, context, request) do
    account = LoginService.account(request.username)
    by_account = if account, do: [LoginAttempts.account_password(account.id)], else: []
    keys = [LoginAttempts.password(request.username) | by_account]

    cond do
      Enum.any?(keys, &LoginAttempts.blocked?(context.login_attempts, &1)) ->
        Refusals.refuse(conn, 429, :too_many_attempts, [])

      not LoginService.verify(account, request.password) ->
        Enum.each(keys, &LoginAttempts.failed(context.login_attempts, &1))
        wrong_try(conn, 401, :wrong_login)

      true ->
        verified(conn, context, account)
    end
  end

  defp verified(conn, context, user) do
    cond do
      refusal = LoginService.password_login_problem(context, user) ->
        Refusals.refuse(conn, 403, refusal)

      user.two_factor ->
        Answers.json(conn, ViewJson.login_step(:code, PendingLogins.create(context.pending_logins, user.id)))

      # Administrators can cheat and delete sessions: they set up two-factor login before anything else (where a
      # password login can act as one at all)
      user.administrator and LoginService.password_administrators?(context) ->
        Answers.json(conn, ViewJson.login_step(:setup, PendingLogins.create(context.pending_logins, user.id)))

      true ->
        conn |> log_in(user) |> Answers.no_content()
    end
  end

  # Wrong codes are counted per account: a new pending login (the password again) doesn't start them afresh
  defp code_login(conn, context, request) do
    token = request.pending || ""

    with_pending(conn, context, token, fn user ->
      key = LoginAttempts.code(user.id)

      cond do
        LoginAttempts.blocked?(context.login_attempts, key) ->
          Refusals.refuse(conn, 429, :too_many_attempts, [])

        not TwoFactor.check(context, user, request.code) ->
          :ok = LoginAttempts.failed(context.login_attempts, key)
          :ok = PendingLogins.wrong_code(context.pending_logins, token)
          wrong_try(conn, 401, :wrong_code)

        true ->
          :ok = PendingLogins.finish(context.pending_logins, token)
          conn |> log_in(user) |> Answers.no_content()
      end
    end)
  end

  # The pending login's user for `then`, or an answer that it's gone
  defp with_pending(conn, context, token, then) do
    with id when is_binary(id) <- PendingLogins.user_of(context.pending_logins, token),
         %User{} = user <- LoginService.user(id) do
      then.(user)
    else
      _gone -> Refusals.refuse(conn, 401, :login_expired, [])
    end
  end

  defp wrong_try(conn, status, problem) do
    Process.sleep(@wrong_try_ms)
    Refusals.refuse(conn, status, problem, [])
  end
end
