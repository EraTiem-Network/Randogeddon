defmodule Randogeddon.Tracker.Web.AccountRoutes do
  @moduledoc """
  The accounts' own routes:

    * without a login (rate-limited as the login, as a token could be guessed there too): what an invitation link shows
      (`GET /api/invitations/{token}`), declining it (`DELETE`), signing up with it (`POST /api/signup`, which logs the
      new user in), the link of a confirmation mail to a new address (`POST /api/email/confirm`);
    * the logged-in user's own account (under `/api/account`): the view, the name, the password, the address, the
      language, theme, time zone, font and deletion period; two-factor login (`/2fa/…`, rate-limited, as each takes a
      code); Randogeddon Bridge's keys (`/bridge-keys`).

  Wrong codes and wrong current passwords count towards the account's login attempts (as at the login: `counted_try/4`).
  A plug per action, as `Randogeddon.Tracker.Health`.
  """

  @behaviour Plug

  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.AccountService
  alias Randogeddon.Tracker.Accounts.BridgeKeys
  alias Randogeddon.Tracker.Accounts.LoginAttempts
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.TwoFactor
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.CrossSite
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.LoginRoutes
  alias Randogeddon.Tracker.Web.ProblemTexts
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.ViewJson

  @doc """
  `work`, a step that checks a password or a code: refused (429, `TOO_MANY_ATTEMPTS`) while one of `keys` has had too
  many wrong tries (`LoginAttempts`); its refusal with `wrong` counts as one more under each of them (and is raised
  on).
  """
  @spec counted_try(Agent.agent(), [String.t()], atom(), (-> result)) :: result when result: term()
  def counted_try(attempts, keys, wrong, work) do
    if Enum.any?(keys, &LoginAttempts.blocked?(attempts, &1)), do: AccountProblemError.raise!(429, :too_many_attempts)

    try do
      work.()
    rescue
      problem in AccountProblemError ->
        _ = if problem.refusal.problem == wrong, do: Enum.each(keys, &LoginAttempts.failed(attempts, &1))
        reraise problem, __STACKTRACE__
    end
  end

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action), do: Refusals.api_call(conn, fn -> answer(action, conn, Site.context(conn)) end)

  # Without a login

  defp answer(:invitation, conn, _context) do
    info = AccountService.invitation(conn.path_params["token"] || "")
    problem = info.code && ProblemTexts.text(Refusals.language(conn), Refusal.of(info.code))
    Answers.json(conn, ViewJson.invitation_info(%{info | problem: problem}))
  end

  defp answer(:decline_invitation, conn, context) do
    :ok = AccountService.decline(context, conn.path_params["token"] || "")
    Answers.no_content(conn)
  end

  defp answer(:signup, conn, context) do
    Answers.with_body(conn, &Requests.signup/1, fn conn, request ->
      token = AccountService.sign_up(context, request)
      seconds = div(LoginService.login_duration(LoginService.method(:password)), 1000)
      conn |> LoginRoutes.put_session_cookie(token, seconds) |> Answers.no_content()
    end)
  end

  defp answer(:confirm_email, conn, _context) do
    Answers.with_body(conn, &Requests.token/1, fn conn, request ->
      Answers.json(conn, ViewJson.email(AccountService.confirm_email(request.token)))
    end)
  end

  # The logged-in user's own account

  defp answer(action, conn, context), do: own(action, conn, context, LoginGuards.logged_in(conn).user)

  # Randogeddon Bridge's keys: made here (with the cookie login), listed and ended
  defp own(:bridge_keys, conn, _context, user) do
    Answers.json(conn, Enum.map(BridgeKeys.list(user), &ViewJson.bridge_key_view/1))
  end

  defp own(:make_bridge_key, conn, _context, user), do: Answers.json(conn, ViewJson.bridge_key(BridgeKeys.make(user)))

  defp own(:end_bridge_key, conn, _context, user) do
    if BridgeKeys.end_key(user, conn.path_params["key"] || ""),
      do: Answers.no_content(conn),
      else: Refusals.refuse(conn, 404, :bridge_key_gone, [])
  end

  defp own(:two_factor_setup, conn, context, user) do
    Answers.json(conn, ViewJson.totp_setup(TwoFactor.set_up(context, user)))
  end

  # An Administrator's other logins end; this one, which passed the code, stays
  defp own(:two_factor_enable, conn, context, user) do
    Answers.with_body(conn, &Requests.code/1, fn conn, request ->
      codes = TwoFactor.enable(context, user, request.code, keep: CrossSite.session_token(conn))
      Answers.json(conn, ViewJson.recovery_codes(codes))
    end)
  end

  defp own(:two_factor_disable, conn, context, user) do
    Answers.with_body(conn, &Requests.code/1, fn conn, request ->
      :ok = code_try(context, user, fn -> TwoFactor.disable(context, user, request.code) end)
      Answers.no_content(conn)
    end)
  end

  defp own(:recovery_codes, conn, context, user) do
    Answers.with_body(conn, &Requests.code/1, fn conn, request ->
      codes = code_try(context, user, fn -> TwoFactor.new_codes(context, user, request.code) end)
      Answers.json(conn, ViewJson.recovery_codes(codes))
    end)
  end

  defp own(:view, conn, context, user) do
    Answers.json(conn, ViewJson.account_view(AccountService.view(context, user)))
  end

  defp own(:name, conn, context, user) do
    done(conn, &Requests.name/1, fn request -> AccountService.rename(context, user, request.name) end)
  end

  defp own(:password, conn, context, user) do
    Answers.with_body(conn, &Requests.password_change/1, fn conn, request ->
      keys = [LoginAttempts.account_password(user.id)]

      token =
        counted_try(context.login_attempts, keys, :wrong_password, fn ->
          AccountService.change_password(context, user, request.current, request.password)
        end)

      seconds = div(LoginService.login_duration(LoginService.method(:password)), 1000)
      conn |> LoginRoutes.put_session_cookie(token, seconds) |> Answers.no_content()
    end)
  end

  defp own(:email, conn, context, user) do
    language = Refusals.language(conn)

    done(conn, &Requests.email/1, fn request ->
      AccountService.request_email(context, user, request.email, language)
    end)
  end

  defp own(:language, conn, _context, user) do
    done(conn, &Requests.language/1, fn request -> AccountService.set_language(user, request.language) end)
  end

  defp own(:theme, conn, _context, user) do
    done(conn, &Requests.theme/1, fn request -> AccountService.set_theme(user, request.theme, request.mode) end)
  end

  # The browser's time zone, for the times in the mails
  defp own(:time_zone, conn, _context, user) do
    done(conn, &Requests.time_zone/1, fn request -> AccountService.set_time_zone(user, request.zone) end)
  end

  defp own(:font, conn, _context, user) do
    done(conn, &Requests.font/1, fn request -> AccountService.set_font(user, request.font, request.scope) end)
  end

  defp own(:auto_delete, conn, context, user) do
    done(conn, &Requests.auto_delete/1, fn request ->
      AccountService.set_auto_delete(context, user, request.auto_delete)
    end)
  end

  defp code_try(context, %User{} = user, work) do
    counted_try(context.login_attempts, [LoginAttempts.code(user.id)], :wrong_code, work)
  end

  # The request's body by `decoder`, `work` with it, then 204
  defp done(conn, decoder, work) do
    Answers.with_body(conn, decoder, fn conn, request ->
      _ = work.(request)
      Answers.no_content(conn)
    end)
  end
end
