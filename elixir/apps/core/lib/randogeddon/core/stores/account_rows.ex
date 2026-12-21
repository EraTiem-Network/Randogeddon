defmodule Randogeddon.Core.Stores.AccountRows do
  @moduledoc """
  What the accounts' stores share (AccountStores.kt): the IDs as text (`uuid` columns as Postgrex gives them, 16
  bytes), the times as `DateTime` in UTC (the tables keep them without a zone, as UTC: Tables.kt), how many rows a
  statement touched, a user's row locked for a transaction, and a unique index's refusal.
  """

  alias Ecto.UUID
  alias Randogeddon.Core.DatabaseError
  alias Randogeddon.Core.Repo

  # PostgreSQL's SQLSTATE for a unique index that refused a row (AccountStores.kt's UNIQUE_VIOLATION)
  @unique_violation "23505"

  @doc "An ID as the stores give it (`xxxxxxxx-xxxx-…`, lower case) from a `uuid` column."
  @spec id(<<_::128>>) :: String.t()
  def id(<<_::128>> = raw) do
    {:ok, id} = UUID.load(raw)
    id
  end

  @doc "An ID (text) as a `uuid` parameter; `ArgumentError` for one that is none."
  @spec raw(String.t()) :: <<_::128>>
  def raw(id) when is_binary(id) do
    case UUID.dump(id) do
      {:ok, raw} -> raw
      :error -> raise ArgumentError, "not an ID: #{inspect(id)}"
    end
  end

  @doc "A new random ID."
  @spec new_id() :: String.t()
  def new_id, do: UUID.generate()

  @doc "A time from a `timestamp` column (UTC without a zone); `nil` stays."
  @spec time(NaiveDateTime.t() | nil) :: DateTime.t() | nil
  def time(nil), do: nil
  def time(%NaiveDateTime{} = at), do: DateTime.from_naive!(at, "Etc/UTC")

  @doc "A time as a `timestamp` parameter (UTC without a zone); `nil` stays."
  @spec stored(DateTime.t() | nil) :: NaiveDateTime.t() | nil
  def stored(nil), do: nil
  def stored(%DateTime{} = at), do: at |> DateTime.shift_zone!("Etc/UTC") |> DateTime.to_naive()

  @doc "How many rows `statement` touched, in the transaction it runs in."
  @spec count(String.t(), list()) :: non_neg_integer()
  def count(statement, params) do
    %{num_rows: rows} = Repo.query!(statement, params)
    rows
  end

  @doc """
  Locks the user `id`'s row until the transaction ends (inside one): what is done for one user is done one at a time
  (AccountStores.kt's `lockUser`).
  """
  @spec lock_user(String.t()) :: :ok
  def lock_user(id) do
    _ = Repo.query!("SELECT id FROM users WHERE id = $1 FOR UPDATE", [raw(id)])
    :ok
  end

  @doc "Whether a failed transaction was a unique index refusing a row (AccountStores.kt's `uniqueViolation`)."
  @spec unique_violation?(DatabaseError.t()) :: boolean()
  def unique_violation?(%DatabaseError{sqlstate: sqlstate}), do: sqlstate == @unique_violation
end
