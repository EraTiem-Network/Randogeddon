defmodule Randogeddon.Core.Stores.EmailChanges do
  @moduledoc """
  New e-mail addresses waiting for their confirmation, by the SHA-256 of their link's token; a user has at most one
  (AccountStores.kt's `EmailChangeStore`).
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows

  defmodule EmailChange do
    @moduledoc "A new e-mail address of `user_id`, waiting for the link in a mail to it (AccountStores.kt's)."

    @enforce_keys [:user_id, :email, :expires_at]
    defstruct [:user_id, :email, :expires_at]

    @type t :: %__MODULE__{user_id: String.t(), email: String.t(), expires_at: DateTime.t()}
  end

  @insert "INSERT INTO email_changes (token_hash, user_id, email, created_at, expires_at) VALUES ($1, $2, $3, $4, $5)"

  @doc "The change to `email` of `user_id` by the link `token_hash`, in place of an older one."
  @spec create(String.t(), String.t(), String.t(), DateTime.t(), DateTime.t()) :: :ok
  def create(token_hash, user_id, email, expires_at, now \\ DateTime.utc_now()) do
    raw = AccountRows.raw(user_id)
    values = [token_hash, raw, email, AccountRows.stored(now), AccountRows.stored(expires_at)]

    Database.transaction(fn ->
      # One at a time per user (and at most one row: V29's unique index)
      :ok = AccountRows.lock_user(user_id)
      _ = Database.rows("DELETE FROM email_changes WHERE user_id = $1", [raw])
      _ = Database.rows(@insert, values)
      :ok
    end)
  end

  @doc """
  The change of `token_hash` if it hasn't expired; it's gone afterwards (a link works once: of two takes at once, the
  one whose delete removed the row gets it).
  """
  @spec take(String.t(), DateTime.t()) :: EmailChange.t() | nil
  def take(token_hash, now \\ DateTime.utc_now()) do
    statement = "SELECT user_id, email, expires_at FROM email_changes WHERE token_hash = $1"

    Database.transaction(fn ->
      case Database.rows(statement, [token_hash]) do
        [[user_id, email, expires_at]] -> delete_taken(token_hash, user_id, email, expires_at, now)
        _ -> nil
      end
    end)
  end

  defp delete_taken(token_hash, user_id, email, expires_at, now) do
    taken = AccountRows.count("DELETE FROM email_changes WHERE token_hash = $1", [token_hash]) > 0
    expires_at = AccountRows.time(expires_at)
    change = %EmailChange{user_id: AccountRows.id(user_id), email: email, expires_at: expires_at}
    if taken and DateTime.compare(expires_at, now) == :gt, do: change
  end

  @doc "`user_id`'s address waiting for confirmation."
  @spec pending(String.t(), DateTime.t()) :: String.t() | nil
  def pending(user_id, now \\ DateTime.utc_now()) do
    statement = "SELECT email FROM email_changes WHERE user_id = $1 AND expires_at > $2"

    Database.transaction(fn ->
      case Database.rows(statement, [AccountRows.raw(user_id), AccountRows.stored(now)]) do
        [[email]] -> email
        _ -> nil
      end
    end)
  end
end
