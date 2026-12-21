defmodule Randogeddon.Core.Stores.LoginLinks do
  @moduledoc """
  One-time login links (`randogeddon admins --login`), by the SHA-256 of their token (AccountStores.kt's
  `LoginLinkStore`). A used one is gone at once, the expired ones go when the next is made.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows

  @insert "INSERT INTO login_links (token_hash, user_id, created_at, expires_at) VALUES ($1, $2, $3, $4)"
  @gone "DELETE FROM login_links WHERE expires_at < $1 OR used_at IS NOT NULL"
  @usable "SELECT user_id FROM login_links WHERE token_hash = $1 AND used_at IS NULL AND expires_at > $2"

  @doc "The link `token_hash` for `user_id` until `expires_at`; the expired and used ones go first."
  @spec create(String.t(), String.t(), DateTime.t(), DateTime.t()) :: :ok
  def create(token_hash, user_id, expires_at, now \\ DateTime.utc_now()) do
    values = [token_hash, AccountRows.raw(user_id), AccountRows.stored(now), AccountRows.stored(expires_at)]

    Database.transaction(fn ->
      _ = Database.rows(@gone, [AccountRows.stored(now)])
      _ = Database.rows(@insert, values)
      :ok
    end)
  end

  @doc """
  Uses the link (LoginLinkStore's `use`): its user if it exists, hasn't expired and wasn't used; it works only once.
  """
  @spec use_link(String.t(), DateTime.t()) :: String.t() | nil
  def use_link(token_hash, now \\ DateTime.utc_now()) do
    Database.transaction(fn ->
      case Database.rows(@usable, [token_hash, AccountRows.stored(now)]) do
        [[user_id]] -> delete_unused(token_hash, user_id)
        _ -> nil
      end
    end)
  end

  # The delete decides: of two uses at once, only one removes it
  defp delete_unused(token_hash, user_id) do
    used = AccountRows.count("DELETE FROM login_links WHERE token_hash = $1 AND used_at IS NULL", [token_hash])
    if used == 1, do: AccountRows.id(user_id)
  end
end
