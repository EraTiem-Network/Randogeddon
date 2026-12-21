defmodule Randogeddon.Tracker.Accounts.TwoFactor do
  @moduledoc """
  Two-factor login (TOTP; TwoFactor.kt's `TwoFactor`): set up with a QR code, confirmed with a first code (then it
  counts, with 10 recovery codes), checked at every login after the password. Administrators can't turn it off without
  single sign-on (with it, they log in through the provider and its own two-factor check); everyone else can, with a
  code. The secrets are sealed with the context's `SecretBox`, the recovery codes kept as its keyed hash.
  """

  require Logger

  alias Randogeddon.Core.Stores.LoginSessions
  alias Randogeddon.Core.Stores.TwoFactor, as: TwoFactorStore
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.AccountRules
  alias Randogeddon.Tracker.Accounts.Base32
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.Qr
  alias Randogeddon.Tracker.Accounts.RecoveryCodes
  alias Randogeddon.Tracker.Accounts.SecretBox
  alias Randogeddon.Tracker.Accounts.Tokens
  alias Randogeddon.Tracker.Accounts.Totp
  alias Randogeddon.Tracker.Accounts.Views.TotpSetup

  @doc """
  A keyed hash of `text` under the server's key (`TOTP_KEY`, or the key file in the state directory), with a key of
  its own for `purpose` (`SecretBox.mac/3`): the same each time, and nobody without the key can work it out.
  """
  @spec mac(Context.t(), String.t(), String.t()) :: String.t()
  def mac(%Context{box: box}, purpose, text), do: SecretBox.mac(box, purpose, text)

  # What is stored of a recovery code: keyed with the server's key (41 bits are guessed at once from a plain hash)
  defp code_hash(context, code), do: mac(context, "recovery codes", RecoveryCodes.normalize(code))

  @doc "A new secret for `user`; it counts once `enable/4` confirms it. Refused (409) while two-factor login is on."
  @spec set_up(Context.t(), User.t()) :: TotpSetup.t()
  def set_up(%Context{} = context, %User{} = user) do
    # With single sign-on, an Administrator's second factor is the provider's
    :ok = AccountRules.require_own!(context.config, user)
    if user.two_factor, do: AccountProblemError.raise!(409, :two_factor_on)
    secret = Totp.new_secret()
    :ok = TwoFactorStore.set_up(user.id, SecretBox.seal(context.box, secret))
    uri = Totp.uri(secret, user.name)
    code = Qr.of(uri)
    %TotpSetup{secret: Base32.encode(secret), uri: uri, svg: code.svg, rows: code.rows}
  end

  @doc """
  The first code from the new secret turns it on; the recovery codes, shown once. An Administrator's other logins end
  (all but `keep`, the token of the login that turned it on): a login that never passed a code doesn't become one that
  may act as an Administrator by it.
  """
  @spec enable(Context.t(), User.t(), String.t(), keyword()) :: [String.t()]
  def enable(%Context{} = context, %User{} = user, code, options \\ []) do
    now = Keyword.get(options, :now, DateTime.utc_now())
    :ok = AccountRules.require_own!(context.config, user)

    state =
      case TwoFactorStore.of(user.id) do
        nil -> AccountProblemError.raise!(409, :set_up_first)
        %{enabled_at: nil} = state -> state
        _enabled -> AccountProblemError.raise!(409, :two_factor_on)
      end

    secret = SecretBox.open(context.box, state.secret)
    millis = DateTime.to_unix(now, :millisecond)
    step = Totp.match(secret, code, millis) || AccountProblemError.raise!(400, :code_mismatch)
    codes = RecoveryCodes.generate()
    :ok = TwoFactorStore.enable(user.id, Enum.map(codes, &code_hash(context, &1)), now)
    _ = TwoFactorStore.use_step(user.id, step)
    Logger.info("#{user.name} turned two-factor login on")
    if user.administrator, do: end_others(user, options[:keep])
    codes
  end

  defp end_others(user, keep) do
    ended = LoginSessions.delete_others(user.id, LoginService.browser_methods(), keep && Tokens.token_hash(keep))
    if ended > 0, do: Logger.info("#{user.name}'s other logins ended (#{ended})")
  end

  @doc """
  Whether `code` is `user`'s: a TOTP code (each one once), or one of their recovery codes (used up by this). A user
  without two-factor login has no codes.
  """
  @spec check(Context.t(), User.t(), String.t(), DateTime.t()) :: boolean()
  def check(%Context{} = context, %User{} = user, code, now \\ DateTime.utc_now()) do
    case TwoFactorStore.of(user.id) do
      %{enabled_at: %DateTime{}} = state -> check_code(context, user, state, code, now)
      _ -> false
    end
  end

  defp check_code(context, user, state, code, now) do
    if RecoveryCodes.looks_like?(code) do
      # Only the keyed hash: the codes of before (a plain hash, guessed from a dump) are gone (V29) and never taken
      used = TwoFactorStore.use_code(user.id, code_hash(context, code), now)
      if used, do: Logger.info("#{user.name} used a recovery code (#{TwoFactorStore.codes_left(user.id)} left)")
      used
    else
      secret = SecretBox.open(context.box, state.secret)

      case Totp.match(secret, code, DateTime.to_unix(now, :millisecond)) do
        nil -> false
        step -> TwoFactorStore.use_step(user.id, step)
      end
    end
  end

  @doc "Off, after a code (not for Administrators: without single sign-on they need it, with it it's the provider's)."
  @spec disable(Context.t(), User.t(), String.t()) :: :ok
  def disable(%Context{} = context, %User{} = user, code) do
    :ok = AccountRules.require_own!(context.config, user)
    if user.administrator, do: AccountProblemError.raise!(403, :administrators_need_two_factor)
    if not check(context, user, code), do: AccountProblemError.raise!(403, :wrong_code)
    :ok = TwoFactorStore.disable(user.id)
    Logger.info("#{user.name} turned two-factor login off")
  end

  @doc "New recovery codes after a code; the old ones stop working."
  @spec new_codes(Context.t(), User.t(), String.t()) :: [String.t()]
  def new_codes(%Context{} = context, %User{} = user, code) do
    :ok = AccountRules.require_own!(context.config, user)
    if not check(context, user, code), do: AccountProblemError.raise!(403, :wrong_code)
    codes = RecoveryCodes.generate()
    :ok = TwoFactorStore.replace_codes(user.id, Enum.map(codes, &code_hash(context, &1)))
    codes
  end

  @doc "How many recovery codes `user` has left."
  @spec codes_left(User.t() | map()) :: non_neg_integer()
  def codes_left(user), do: if(user.two_factor, do: TwoFactorStore.codes_left(user.id), else: 0)

  @doc "The host's way back for an Administrator who lost both the authenticator and the recovery codes."
  @spec reset(String.t()) :: :ok
  def reset(id), do: TwoFactorStore.disable(id)
end
