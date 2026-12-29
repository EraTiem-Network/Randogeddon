defmodule Randogeddon.Tracker.Accounts.LoginService do
  @moduledoc """
  Logging in and out (Accounts.kt's `LoginService` and the rules beside it). With single sign-on configured (the
  settings' `oidc`), Administrators act as such only after logging in through the provider, or by a link of the host's
  CLI for when it is away, and can't log in with their password. Without it, only with `admin_password_login` (local testing, the demo) does a login act as an
  Administrator: with their password and two-factor login.

  Which sessions a user sees and their part in each (`maySee`, `roleIn`) come with the live sessions.
  """

  require Logger

  alias Randogeddon.Core.Stores.LoginSessions
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.Block
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.PasswordHasher
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.TimeZones
  alias Randogeddon.Tracker.Accounts.Tokens
  alias Randogeddon.Tracker.Config

  @day_ms 24 * 60 * 60 * 1000

  # How long a login lasts; logging in again starts a new one
  @login_duration_ms 30 * @day_ms

  # How long a login through the provider (or a CLI link) lasts: an Administrator's. Their place in the provider's
  # group is only asked at a login, so it is asked again each day
  @sso_login_duration_ms @day_ms

  # The most logins of one kind (password, the provider, …) an account has at once; a new one ends the oldest
  @max_logins 20

  @password "password"
  @oidc "oidc"
  @link "link"
  @bridge "bridge"

  @doc "The login methods: `password`, `oidc` (the provider), `link` (a CLI link), `bridge` (a bridge key)."
  @spec method(:password | :oidc | :link | :bridge) :: String.t()
  def method(:password), do: @password
  def method(:oidc), do: @oidc
  def method(:link), do: @link
  def method(:bridge), do: @bridge

  @doc "A browser's logins (the cookie), not the bridge's keys, which never act as an Administrator."
  @spec browser_methods() :: [String.t()]
  def browser_methods, do: [@password, @oidc, @link]

  @doc "The most logins of one kind an account has at once."
  @spec max_logins() :: pos_integer()
  def max_logins, do: @max_logins

  @doc "How long a login made by `method` lasts, in milliseconds (a CLI link's as short as the provider's)."
  @spec login_duration(String.t()) :: pos_integer()
  def login_duration(method) when method in [@oidc, @link], do: @sso_login_duration_ms
  def login_duration(_method), do: @login_duration_ms

  @doc """
  An account's time zone (an IANA name) if it is one known here; `nil` (UTC) when it has none, or one that isn't
  known (Accounts.kt's `zoneOf`).
  """
  @spec zone_of(String.t() | nil) :: String.t() | nil
  def zone_of(name), do: if(name != nil and TimeZones.known?(name), do: name)

  @doc """
  `at` as the person reads it, a time to the minute in their time zone `zone` (an account's), said by its name
  (`2026-11-25 15:00 Europe/Berlin`); without one in UTC, said so (`2026-11-25 14:00 UTC`).
  """
  @spec time_for(DateTime.t(), String.t() | nil) :: String.t()
  def time_for(%DateTime{} = at, zone) do
    case zone_of(zone) do
      nil -> local(at, 0) <> " UTC"
      name -> local(at, TimeZones.offset(name, at)) <> " " <> name
    end
  end

  defp local(at, offset) do
    at |> DateTime.add(offset, :second) |> Calendar.strftime("%Y-%m-%d %H:%M")
  end

  @doc """
  Why `user` is kept out at `now` (timed out until when, or suspended; with the reason if one was given); `nil`: they
  aren't.
  """
  @spec kept_out_refusal(User.t(), DateTime.t()) :: Refusal.t() | nil
  def kept_out_refusal(%User{block: block} = user, now) do
    if block != nil and Block.holds?(block, now) do
      reason = if block.reason, do: [reason: block.reason], else: []

      if block.until,
        do: Refusal.of(:account_timed_out, [until: time_for(block.until, user.time_zone)] ++ reason),
        else: Refusal.of(:account_suspended, reason)
    end
  end

  @doc """
  Why `user`'s login can't act as an Administrator; `nil`: it can. With single sign-on through `provider` (its name):
  only a login through it or by a CLI link (`sso_administrator_problem/2`). Without: with `password_login` (`admin_password_login`) an
  Administrator with two-factor login, without it no login at all.
  """
  @spec admin_login_problem(User.t(), String.t() | nil, boolean()) :: Refusal.t() | nil
  def admin_login_problem(user, provider, password_login) do
    cond do
      provider != nil -> sso_administrator_problem(user, provider)
      not user.administrator or not password_login -> Refusal.of(:only_administrators)
      not user.two_factor -> Refusal.of(:needs_two_factor)
      true -> nil
    end
  end

  @doc """
  With single sign-on through `provider`: a login through it acts as an Administrator, and one by a CLI link (for when
  the provider is away; only the host's shell makes one). No password, whatever the second factor.
  """
  @spec sso_administrator_problem(User.t(), String.t()) :: Refusal.t() | nil
  def sso_administrator_problem(user, provider) do
    cond do
      not user.administrator -> Refusal.of(:only_administrators)
      user.login_method in [@oidc, @link] -> nil
      true -> Refusal.of(:administrator_use_sso, provider: provider)
    end
  end

  @doc "What the settings say about Administrators' logins, in the log once at the start (Kotlin's `init`)."
  @spec log_settings(Config.t()) :: :ok
  def log_settings(%Config{oidc: oidc, admin_password_login: password_login}) do
    cond do
      oidc != nil and password_login ->
        Logger.warning("ADMIN_PASSWORD_LOGIN is ignored: Administrators log in through #{oidc.name} alone")

      password_login ->
        Logger.warning(
          "ADMIN_PASSWORD_LOGIN: Administrators log in with their password and two-factor login " <>
            "(never on a public server)"
        )

      oidc == nil ->
        Logger.info("No single sign-on and no ADMIN_PASSWORD_LOGIN: no login acts as an Administrator")

      true ->
        :ok
    end
  end

  @doc "Whether Administrators log in with their password (and two-factor login): no single sign-on, the setting on."
  @spec password_administrators?(Context.t()) :: boolean()
  def password_administrators?(%Context{config: config}), do: config.oidc == nil and config.admin_password_login

  @doc "Why `user`'s login can't act as an Administrator; `nil`: it can (`admin_login_problem/3` by the settings)."
  @spec administrator_problem(Context.t(), User.t()) :: Refusal.t() | nil
  def administrator_problem(%Context{config: config}, user) do
    admin_login_problem(user, config.oidc && config.oidc.name, config.admin_password_login)
  end

  @doc "Why `user` can't log in with their password; `nil`: they can. With single sign-on, Administrators can't."
  @spec password_login_problem(Context.t(), User.t()) :: Refusal.t() | nil
  def password_login_problem(%Context{config: config}, user) do
    cond do
      refusal = kept_out_problem(user) -> refusal
      config.oidc != nil and user.administrator -> Refusal.of(:administrator_password, provider: config.oidc.name)
      true -> nil
    end
  end

  @doc """
  Why `user` can't log in for now: an Administrator timed them out (until when) or suspended them, with the reason if
  one was given. Told only after the right password, so nobody else learns it. `nil`: they aren't kept out.
  """
  @spec kept_out_problem(User.t(), DateTime.t()) :: Refusal.t() | nil
  def kept_out_problem(user, now \\ DateTime.utc_now()), do: kept_out_refusal(user, now)

  @doc """
  The account a login's name (or e-mail address) is; `nil`: none. Invited users who haven't signed up have no
  password and can't log in.
  """
  @spec account(String.t()) :: User.t() | nil
  def account(name_or_email), do: Users.find_login(String.trim(name_or_email))

  @doc """
  Whether `password` is `user`'s (`account/1`'s answer, so it is looked up once for the attempts too). An unknown name
  (`nil`) is checked against a dummy hash, so it takes as long as a wrong password.
  """
  @spec verify(User.t() | nil, String.t()) :: boolean()
  def verify(user, password) do
    valid = PasswordHasher.verify(password, if(user, do: user.password_hash, else: PasswordHasher.dummy_hash()))
    valid and user != nil
  end

  @doc "The active account `id`."
  @spec user(String.t()) :: User.t() | nil
  def user(id), do: Users.find_active(id)

  @doc """
  A new login of `user` (after the password, or right after signing up; `method`: how); its token for the cookie.
  `provider_session`: its session at the provider, for a login through it. Only so many logins of a kind at once:
  the oldest give way.
  """
  @spec start(User.t(), String.t(), String.t() | nil) :: String.t()
  def start(%User{} = user, method \\ @password, provider_session \\ nil) do
    Logger.info("#{user.name} logged in (#{method})")
    token = Tokens.new_token()
    expires = DateTime.add(DateTime.utc_now(), login_duration(method), :millisecond)
    options = [method: method, provider_session: provider_session]
    :ok = LoginSessions.create(Tokens.token_hash(token), user.id, expires, options)
    _ = LoginSessions.keep_newest(user.id, method, @max_logins)
    token
  end

  @doc """
  The user of a cookie's login `token`, with how it was made (`login_method`); `nil` for none. Someone kept out has no
  logins left; a login that is there all the same (made in the same moment) counts for nothing.
  """
  @spec user_of(String.t()) :: User.t() | nil
  def user_of(token) do
    with {id, method} <- LoginSessions.login_of(Tokens.token_hash(token)),
         %User{} = user <- Users.find_active(id),
         false <- User.kept_out?(user, DateTime.utc_now()) do
      %{user | login_method: method}
    else
      _ -> nil
    end
  end

  @doc "Ends the login `token`."
  @spec logout(String.t()) :: :ok
  def logout(token), do: LoginSessions.delete(Tokens.token_hash(token))

  @doc """
  Ends the login of a browser's cookie `token` as `logout/1` does (a kept-out account's too); a bridge key, never a
  browser's cookie, is left as it is.
  """
  @spec logout_cookie(String.t()) :: :ok
  def logout_cookie(token) do
    case LoginSessions.login_of(Tokens.token_hash(token)) do
      {_id, @bridge} -> :ok
      {_id, _method} -> logout(token)
      nil -> :ok
    end
  end

  @doc "Removes the expired logins (`ExpiredLogins` runs it every 6 hours)."
  @spec clean_up() :: :ok
  def clean_up do
    removed = LoginSessions.delete_expired()
    if removed > 0, do: Logger.info("Removed #{removed} expired logins")
    :ok
  end
end
