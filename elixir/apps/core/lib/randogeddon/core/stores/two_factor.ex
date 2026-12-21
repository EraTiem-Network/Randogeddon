defmodule Randogeddon.Core.Stores.TwoFactor do
  @moduledoc """
  Two-factor login (AccountStores.kt's `TwoFactorStore`): each user's TOTP secret (encrypted by the caller) and their
  recovery codes (keyed hashes, made by the caller).
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows

  defmodule TotpState do
    @moduledoc """
    A user's TOTP (AccountStores.kt's `TotpState`): the encrypted secret, since when it counts (`nil`: being set up),
    the newest step used.
    """

    @enforce_keys [:secret, :enabled_at, :last_step]
    defstruct [:secret, :enabled_at, :last_step]

    @type t :: %__MODULE__{secret: String.t(), enabled_at: DateTime.t() | nil, last_step: integer() | nil}
  end

  @doc "`id`'s TOTP; `nil` without a secret."
  @spec of(String.t()) :: TotpState.t() | nil
  def of(id) do
    statement = "SELECT totp_secret, totp_enabled_at, totp_last_step FROM users WHERE id = $1"

    Database.transaction(fn ->
      case Database.rows(statement, [AccountRows.raw(id)]) do
        [[secret, enabled_at, last_step]] when is_binary(secret) ->
          %TotpState{secret: secret, enabled_at: AccountRows.time(enabled_at), last_step: last_step}

        _ ->
          nil
      end
    end)
  end

  @doc "A new secret being set up; two-factor login is off until `enable/3` (an older one is replaced)."
  @spec set_up(String.t(), String.t()) :: :ok
  def set_up(id, encrypted_secret) do
    statement = "UPDATE users SET totp_secret = $2, totp_enabled_at = NULL, totp_last_step = NULL WHERE id = $1"

    Database.transaction(fn ->
      _ = Database.rows(statement, [AccountRows.raw(id), encrypted_secret])
      :ok
    end)
  end

  @doc "The secret was confirmed with a code: it counts from `now`, with new recovery codes (`code_hashes`)."
  @spec enable(String.t(), [String.t()], DateTime.t()) :: :ok
  def enable(id, code_hashes, now \\ DateTime.utc_now()) do
    Database.transaction(fn ->
      _ = Database.rows("UPDATE users SET totp_enabled_at = $2 WHERE id = $1", [AccountRows.raw(id), stored(now)])
      replace(id, code_hashes)
    end)
  end

  @doc "Off: the secret and the recovery codes go."
  @spec disable(String.t()) :: :ok
  def disable(id) do
    statement = "UPDATE users SET totp_secret = NULL, totp_enabled_at = NULL, totp_last_step = NULL WHERE id = $1"

    Database.transaction(fn ->
      _ = Database.rows(statement, [AccountRows.raw(id)])
      _ = Database.rows("DELETE FROM recovery_codes WHERE user_id = $1", [AccountRows.raw(id)])
      :ok
    end)
  end

  @doc """
  Takes `step` as used, if it is newer than the last one used; `false` otherwise (the same code a second time). The
  database decides, so two logins with one code at once can't both get through.
  """
  @spec use_step(String.t(), integer()) :: boolean()
  def use_step(id, step) do
    statement =
      "UPDATE users SET totp_last_step = $2 " <>
        "WHERE id = $1 AND (totp_last_step IS NULL OR totp_last_step < $2)"

    Database.transaction(fn -> AccountRows.count(statement, [AccountRows.raw(id), step]) > 0 end)
  end

  @doc "New recovery codes in place of the old ones."
  @spec replace_codes(String.t(), [String.t()]) :: :ok
  def replace_codes(id, code_hashes), do: Database.transaction(fn -> replace(id, code_hashes) end)

  @doc "Uses a recovery code once; `false` if it isn't one of `id`'s, or was used."
  @spec use_code(String.t(), String.t(), DateTime.t()) :: boolean()
  def use_code(id, code_hash, now \\ DateTime.utc_now()) do
    statement = "UPDATE recovery_codes SET used_at = $3 WHERE user_id = $1 AND code_hash = $2 AND used_at IS NULL"
    Database.transaction(fn -> AccountRows.count(statement, [AccountRows.raw(id), code_hash, stored(now)]) > 0 end)
  end

  @doc "How many of `id`'s recovery codes are left."
  @spec codes_left(String.t()) :: non_neg_integer()
  def codes_left(id) do
    statement = "SELECT count(*) FROM recovery_codes WHERE user_id = $1 AND used_at IS NULL"

    Database.transaction(fn ->
      [[count]] = Database.rows(statement, [AccountRows.raw(id)])
      count
    end)
  end

  defp replace(id, code_hashes) do
    raw = AccountRows.raw(id)
    _ = Database.rows("DELETE FROM recovery_codes WHERE user_id = $1", [raw])

    code_hashes
    |> Enum.uniq()
    |> Enum.each(fn hash ->
      _ = Database.rows("INSERT INTO recovery_codes (user_id, code_hash) VALUES ($1, $2)", [raw, hash])
    end)
  end

  defp stored(now), do: AccountRows.stored(now)
end
