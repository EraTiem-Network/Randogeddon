defmodule Randogeddon.Tracker.Accounts.SingleSignOn do
  @moduledoc """
  Administrators' logins without a password (SingleSignOn.kt): through the OpenID Connect provider (Authentik) when it
  is configured, and one-time links from the host's CLI (`randogeddon admins --login`) for when it can't be reached. A
  login through the provider is started (`start/2`: its page, with state, nonce and PKCE kept here for 10 minutes) and
  finished (`finish/4`: the checked ID token, the account, the Administrator flag following the provider's group).

  The logins started and the logout tokens seen (10 minutes each) are an Agent's, by its name (the context's
  `single_sign_on`); the provider's documents are `OidcClient`'s (the context's `oidc_client`).
  """

  use Agent

  require Logger

  alias Randogeddon.Core.Stores.LoginLinks
  alias Randogeddon.Core.Stores.LoginSessions
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.AccountRules
  alias Randogeddon.Tracker.Accounts.AccountService
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.EmailAddresses
  alias Randogeddon.Tracker.Accounts.ExpiringMap
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.Oidc
  alias Randogeddon.Tracker.Accounts.Oidc.Identity
  alias Randogeddon.Tracker.Accounts.OidcClient
  alias Randogeddon.Tracker.Accounts.OidcError
  alias Randogeddon.Tracker.Accounts.PasswordGenerator
  alias Randogeddon.Tracker.Accounts.PasswordHasher
  alias Randogeddon.Tracker.Accounts.SsoRefusedError
  alias Randogeddon.Tracker.Accounts.Tokens
  alias Randogeddon.Tracker.Accounts.UserNames
  alias Randogeddon.Tracker.Config

  # How long a started login through the provider may take (and a logout token is remembered); a CLI link works
  @pending_ms 10 * 60 * 1000
  @login_link_minutes 15

  @type decision ::
          {:linked, User.t()}
          | {:by_email, User.t()}
          | {:new, String.t()}
          | {:refused, atom(), User.t() | nil}

  @doc "Starts the logins' memory; `name:` its name (default: this module's)."
  @spec start_link(keyword()) :: Agent.on_start()
  def start_link(options \\ []) do
    state = %{pending: ExpiringMap.new(@pending_ms), seen: ExpiringMap.new(@pending_ms)}
    Agent.start_link(fn -> state end, name: Keyword.get(options, :name, __MODULE__))
  end

  @doc "How long a CLI login link works, in minutes."
  @spec login_link_minutes() :: pos_integer()
  def login_link_minutes, do: @login_link_minutes

  @doc "Where the provider sends the browser back to: `<public_url>/api/login/oidc/callback`."
  @spec callback_url(Config.t()) :: String.t()
  def callback_url(%Config{public_url: public_url}), do: "#{public_url}/api/login/oidc/callback"

  @doc "The provider's name for the login button; `nil` without one."
  @spec name(Context.t()) :: String.t() | nil
  def name(%Context{config: config}), do: config.oidc && config.oidc.name

  @doc "Whether logins through a provider are set up."
  @spec enabled?(Context.t()) :: boolean()
  def enabled?(%Context{config: config}), do: config.oidc != nil

  @doc """
  Who `identity` is here (`ssoAccount`): only members of `admin_group` get in this way; their account by the
  provider's subject (`linked`), the first time by their verified e-mail address (`by_email`), or a new one by that
  name (made unique later). A linked account whose person left the group isn't an Administrator any more: refused,
  with the account to demote (if it was one).
  """
  @spec account(Identity.t(), String.t(), User.t() | nil, User.t() | nil) :: decision()
  def account(%Identity{} = identity, admin_group, linked, by_email) do
    member = admin_group in identity.groups

    cond do
      linked != nil and member -> {:linked, linked}
      linked != nil -> {:refused, :sso_not_administrator, if(linked.administrator, do: linked)}
      not member -> {:refused, :sso_not_administrator, nil}
      by_email != nil and identity.email_verified -> {:by_email, by_email}
      true -> {:new, wanted_name(identity)}
    end
  end

  @doc """
  A name for a new account: the provider's username (or name, or the address's part before the `@`), fit for here.
  What a name here can't have becomes one `_` (`Ada Lovelace`: `Ada_Lovelace`); accents go, the letters stay.
  `Administrator` if nothing fit is left.
  """
  @spec wanted_name(Identity.t()) :: String.t()
  def wanted_name(%Identity{} = identity) do
    email_local = identity.email && identity.email |> String.split("@", parts: 2) |> hd()

    raw =
      Enum.find([identity.preferred_username, identity.name, email_local], "Administrator", fn candidate ->
        candidate != nil and String.trim(candidate) != ""
      end)

    plain =
      raw
      |> String.split("@", parts: 2)
      |> hd()
      |> String.trim()
      |> :unicode.characters_to_nfkd_binary()
      |> String.replace(~r/\p{Mn}/u, "")

    clean =
      plain
      |> String.replace(~r/[^A-Za-z0-9_]/u, "_")
      |> String.replace(~r/_+/, "_")
      |> String.trim("_")
      |> String.slice(0, UserNames.max_length())

    if AccountRules.name_problem(clean) == nil, do: clean, else: "Administrator"
  end

  @doc "`wanted`, or with a number behind it if `taken?` says it is taken: `Ada`, `Ada_2`, …"
  @spec unique_name(String.t(), (String.t() -> boolean())) :: String.t()
  def unique_name(wanted, taken?) do
    if taken?.(wanted), do: numbered(wanted, taken?), else: wanted
  end

  defp numbered(wanted, taken?) do
    base = String.slice(wanted, 0, UserNames.max_length() - 4)
    candidates = Enum.map(2..999, &"#{base}_#{&1}")
    Enum.find(candidates, &(not taken?.(&1))) || no_name!(wanted)
  end

  @spec no_name!(String.t()) :: no_return()
  defp no_name!(wanted), do: raise("No free name for #{wanted}")

  @doc """
  Starts a login: its `state` (for the cookie) and the provider's page to go to. `SsoRefusedError` (`no_sso`) without a
  provider; `OidcClient.UnreachableError` or `OidcError` if its documents can't be had.
  """
  @spec start(Context.t(), integer()) :: {String.t(), String.t()}
  def start(%Context{} = context, now \\ System.system_time(:millisecond)) do
    if not enabled?(context), do: SsoRefusedError.raise!(:no_sso)
    state = Tokens.new_token()
    login = %{nonce: Tokens.new_token(), verifier: Tokens.new_token()}
    Agent.update(context.single_sign_on, &%{&1 | pending: ExpiringMap.put(&1.pending, state, login, now)})
    {state, OidcClient.authorization_url(context.oidc_client, state, login.nonce, login.verifier)}
  end

  @doc """
  Finishes the login of `state` with the callback's `code`: the account to log in, an Administrator, and the login's
  session at the provider (for its back-channel logout). `SsoRefusedError` with why it didn't work; a provider that
  can't be reached raises `OidcClient.UnreachableError` (the route says so).
  """
  @spec finish(Context.t(), String.t(), String.t(), integer()) :: {User.t(), String.t() | nil}
  def finish(%Context{} = context, state, code, now \\ System.system_time(:millisecond)) do
    if not enabled?(context), do: SsoRefusedError.raise!(:no_sso)
    oidc = context.config.oidc
    login = Agent.get_and_update(context.single_sign_on, &take_pending(&1, state, now))
    if login == nil, do: SsoRefusedError.raise!(:sso_expired)

    identity = identity!(context, code, login)
    linked = Users.find_by_subject(identity.subject)
    by_email = if identity.email_verified and identity.email != nil, do: Users.find_login(identity.email)
    user = decide(context, identity, account(identity, oidc.admin_group, linked, by_email))
    if not user.administrator, do: Users.set_admin(user.id, true)
    # The provider's address as it is: the account is the provider's person. Only finding an account that isn't linked
    # yet by its address (above) needs a verified one; Authentik says "not verified" for every address
    admin = %{user | administrator: true}
    wanted = wanted_name(identity)
    :ok = AccountService.sync_from_provider(context, admin, wanted, identity.email, identity.email_verified)

    {fresh(admin), identity.session_id}
  end

  defp identity!(context, code, login) do
    OidcClient.identity(context.oidc_client, code, login.nonce, login.verifier)
  rescue
    problem in OidcError ->
      Logger.warning("A login through #{context.config.oidc.name} was refused: #{problem.message}")
      SsoRefusedError.raise!(:sso_failed)
  end

  defp fresh(admin) do
    case Users.find_active(admin.id) do
      %User{} = found -> %{found | administrator: true}
      nil -> admin
    end
  end

  defp take_pending(state, key, now) do
    {login, pending} = ExpiringMap.remove(state.pending, key, now)
    {login, %{state | pending: pending}}
  end

  defp decide(_context, _identity, {:linked, user}), do: user

  defp decide(context, identity, {:by_email, user}) do
    if not Users.link_subject(user.id, identity.subject),
      do: SsoRefusedError.raise!(:sso_linked_elsewhere, name: user.name)

    Logger.info("#{user.name} is linked to #{context.config.oidc.name} now")
    user
  end

  defp decide(context, identity, {:new, wanted}) do
    name = unique_name(wanted, &(Users.find_active_by_name(&1) != nil))
    # No password of their own: they log in through the provider (or a CLI link). Their address there if it is one
    # (checked as every address here) and free
    email = identity.email && EmailAddresses.normalize(identity.email)
    email = if email && EmailAddresses.valid?(email) && Users.account_by_email(email) == nil, do: email
    hash = PasswordHasher.hash(PasswordGenerator.generate())
    created = Users.create(name, hash, DateTime.utc_now(), email)
    _ = Users.link_subject(created.id, identity.subject)
    Logger.info("#{name} came through #{context.config.oidc.name}: a new account")
    created
  end

  defp decide(context, _identity, {:refused, problem, demote}) do
    if demote != nil do
      :ok = Users.set_admin(demote.id, false)
      Logger.info("#{demote.name} is no Administrator any more (not in #{context.config.oidc.admin_group})")
    end

    SsoRefusedError.raise!(problem)
  end

  @doc """
  The provider's back-channel logout (`logout_token`, checked): its session ended (logged out there, ended by an
  admin, the person deactivated, expired), so the logins here from that session end too; without a session in it, all
  of the person's logins through the provider. Their bridge keys stay (a login of their own). `false`: refused.
  """
  @spec backchannel_logout(Context.t(), String.t(), integer()) :: boolean()
  def backchannel_logout(%Context{} = context, logout_token, now \\ System.system_time(:millisecond)) do
    if enabled?(context), do: checked_logout(context, logout_token, now), else: false
  end

  defp checked_logout(context, logout_token, now) do
    provider = context.config.oidc.name

    case checked(context, logout_token) do
      nil ->
        false

      logout ->
        if first_time?(context, logout_token, now) do
          end_logins(logout, provider)
          true
        else
          Logger.warning("A back-channel logout from #{provider} came twice: refused")
          false
        end
    end
  end

  defp checked(context, logout_token) do
    OidcClient.logout(context.oidc_client, logout_token)
  rescue
    problem in OidcError ->
      Logger.warning("A back-channel logout from #{context.config.oidc.name} was refused: #{problem.message}")
      nil
  end

  # Recently seen logout tokens (their `jti`), for 10 minutes: one isn't taken twice. A token without one passes
  defp first_time?(context, logout_token, now) do
    case logout_token |> Oidc.unchecked_claims() |> jti() do
      nil ->
        true

      id ->
        Agent.get_and_update(context.single_sign_on, fn state ->
          {first, seen} = ExpiringMap.put_new(state.seen, id, true, now)
          {first, %{state | seen: seen}}
        end)
    end
  end

  defp jti(%{"jti" => id}) when is_binary(id), do: id
  defp jti(%{"jti" => id}) when is_integer(id) or is_float(id) or is_boolean(id), do: to_string(id)
  defp jti(_claims), do: nil

  defp end_logins(%Oidc.Logout{} = logout, provider) do
    oidc = LoginService.method(:oidc)
    user = logout.subject && Users.find_by_subject(logout.subject)

    ended =
      cond do
        logout.session_id != nil -> LoginSessions.delete_of_provider_session(oidc, logout.session_id, user && user.id)
        user != nil -> LoginSessions.delete_of(user.id, oidc)
        true -> 0
      end

    whose = if user, do: " of #{user.name}", else: ""
    Logger.info("#{provider} ended a session#{whose}: #{ended} login(s) here ended")
  end

  @doc "Whether `authorization` (the request's header) carries the provider's deletion token; never without one."
  @spec deletion_allowed?(Context.t(), String.t() | nil) :: boolean()
  def deletion_allowed?(%Context{config: config}, authorization) do
    expected = if config.oidc, do: config.oidc.deletion_token, else: ""
    bearer_matches?(expected, authorization)
  end

  @doc "Whether `authorization` is `Bearer <expected>` (compared in constant time); never for an empty `expected`."
  @spec bearer_matches?(String.t(), String.t() | nil) :: boolean()
  def bearer_matches?("", _authorization), do: false
  def bearer_matches?(_expected, nil), do: false

  def bearer_matches?(expected, authorization) do
    case authorization do
      "Bearer " <> given ->
        byte_size(given) == byte_size(expected) and :crypto.hash_equals(given, expected)

      _ ->
        false
    end
  end

  @doc "The provider deleted the person with `subject`: the account linked to them goes too. `nil`: none was."
  @spec deleted(Context.t(), String.t(), DateTime.t()) :: User.t() | nil
  def deleted(%Context{} = context, subject, now \\ DateTime.utc_now()) do
    case Users.find_by_subject(subject) do
      nil ->
        nil

      user ->
        :ok = Users.delete(user.id, now)
        _ = context.renew_only_theirs.(user.id)
        Logger.info("Deleted the account of #{user.name} (#{name(context)} deleted the person)")
        user
    end
  end

  @doc """
  The provider changed the person with `subject` (its webhook): their account here follows (name from `username`,
  else `name`; `email`) while it is an Administrator's. `nil`: no account is linked to them, or it isn't one any more
  (left the provider's group: its name, address and second factor are its own again).
  """
  @spec updated(Context.t(), String.t(), String.t() | nil, String.t() | nil, String.t() | nil) :: User.t() | nil
  def updated(%Context{} = context, subject, username, name, email) do
    case Users.find_by_subject(subject) do
      %User{administrator: true} = user ->
        identity = %Identity{subject: subject, email: email, email_verified: true, preferred_username: username}
        :ok = AccountService.sync_from_provider(context, user, wanted_name(%{identity | name: name}), email)
        user

      _ ->
        nil
    end
  end

  @doc "The user of a login link, which works once; `nil` if it doesn't (any more)."
  @spec use_link(String.t(), DateTime.t()) :: User.t() | nil
  def use_link(token, now \\ DateTime.utc_now()) do
    case LoginLinks.use_link(Tokens.token_hash(token), now) do
      nil -> nil
      id -> Users.find_active(id)
    end
  end

  @doc "A one-time login link for `user`: `<public_url>/#/login/<token>`; only the token's SHA-256 is stored."
  @spec create_login_link(String.t(), User.t(), DateTime.t()) :: String.t()
  def create_login_link(public_url, %User{} = user, now \\ DateTime.utc_now()) do
    token = Tokens.new_token()
    expires = DateTime.add(now, @login_link_minutes * 60, :second)
    :ok = LoginLinks.create(Tokens.token_hash(token), user.id, expires, now)
    "#{public_url}/#/login/#{token}"
  end
end
