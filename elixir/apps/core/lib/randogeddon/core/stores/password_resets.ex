defmodule Randogeddon.Core.Stores.PasswordResets do
  @moduledoc """
  The links of a forgotten password, by the SHA-256 of their token (AccountStores.kt's `PasswordResetStore`): one per
  account (a new one replaces it), working until it runs out, and once: using it sets the password and takes it away.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows

  @insert "INSERT INTO password_resets (token_hash, user_id, created_at, expires_at) VALUES ($1, $2, $3, $4)"
  @working "SELECT user_id FROM password_resets WHERE token_hash = $1 AND expires_at > $2"
  @set "UPDATE users SET password_hash = $2 WHERE id = $1 AND deleted_at IS NULL AND signed_up_at IS NOT NULL"

  @doc "The link `token_hash` for `user_id` until `expires_at`; the older link stops working."
  @spec create(String.t(), String.t(), DateTime.t(), DateTime.t()) :: :ok
  def create(token_hash, user_id, expires_at, now \\ DateTime.utc_now()) do
    raw = AccountRows.raw(user_id)
    values = [token_hash, raw, AccountRows.stored(now), AccountRows.stored(expires_at)]

    Database.transaction(fn ->
      # One at a time per user (and at most one row: V30's unique index)
      :ok = AccountRows.lock_user(user_id)
      _ = Database.rows("DELETE FROM password_resets WHERE user_id = $1", [raw])
      _ = Database.rows(@insert, values)
      :ok
    end)
  end

  @doc "The account of the link `token_hash` while it works; `nil`: no such link (used, replaced) or it ran out."
  @spec find(String.t(), DateTime.t()) :: String.t() | nil
  def find(token_hash, now \\ DateTime.utc_now()) do
    Database.transaction(fn -> working(token_hash, now) end)
  end

  @doc """
  Uses the link `token_hash` (PasswordResetStore's `use`): its account (signed up, not deleted) gets `password_hash` as
  its password and every login of it ends, in one transaction, and the link is gone. The account; `nil` if the link
  didn't work (none, ran out, used a moment before: of two uses at once, the one whose delete removed it gets it) or
  the account is gone.
  """
  @spec use_link(String.t(), String.t(), DateTime.t()) :: String.t() | nil
  def use_link(token_hash, password_hash, now \\ DateTime.utc_now()) do
    Database.transaction(fn ->
      with user_id when is_binary(user_id) <- working(token_hash, now),
           1 <- AccountRows.count("DELETE FROM password_resets WHERE token_hash = $1", [token_hash]),
           true <- AccountRows.count(@set, [AccountRows.raw(user_id), password_hash]) > 0 do
        _ = Database.rows("DELETE FROM login_sessions WHERE user_id = $1", [AccountRows.raw(user_id)])
        user_id
      else
        _ -> nil
      end
    end)
  end

  @doc "Removes the links that ran out. How many."
  @spec delete_expired(DateTime.t()) :: non_neg_integer()
  def delete_expired(now \\ DateTime.utc_now()) do
    statement = "DELETE FROM password_resets WHERE expires_at < $1"
    Database.transaction(fn -> AccountRows.count(statement, [AccountRows.stored(now)]) end)
  end

  defp working(token_hash, now) do
    case Database.rows(@working, [token_hash, AccountRows.stored(now)]) do
      [[user_id]] -> AccountRows.id(user_id)
      _ -> nil
    end
  end
end
