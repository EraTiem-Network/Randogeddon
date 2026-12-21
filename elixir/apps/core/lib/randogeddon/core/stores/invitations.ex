defmodule Randogeddon.Core.Stores.Invitations do
  @moduledoc """
  The invitation links, by the SHA-256 of their token (AccountStores.kt's `InvitationStore`). A user has at most one:
  a new one replaces it.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows

  defmodule Invitation do
    @moduledoc "An invitation link: whose, to which address, and how long it works (AccountStores.kt's `Invitation`)."

    @enforce_keys [:user_id, :email, :suggested_name, :expires_at, :used_at]
    defstruct [:user_id, :email, :suggested_name, :expires_at, :used_at]

    @type t :: %__MODULE__{
            user_id: String.t(),
            email: String.t(),
            suggested_name: String.t() | nil,
            expires_at: DateTime.t(),
            used_at: DateTime.t() | nil
          }
  end

  @select "SELECT user_id, email, suggested_name, expires_at, used_at FROM invitations"
  @insert "INSERT INTO invitations (token_hash, user_id, email, suggested_name, created_at, expires_at) " <>
            "VALUES ($1, $2, $3, $4, $5, $6)"

  @doc "The link `token_hash` for `user_id` at `email`, in place of their older one."
  @spec create(String.t(), String.t(), String.t(), String.t() | nil, DateTime.t(), DateTime.t()) :: :ok
  def create(token_hash, user_id, email, suggested_name, expires_at, now \\ DateTime.utc_now()) do
    raw = AccountRows.raw(user_id)
    values = [token_hash, raw, email, suggested_name, AccountRows.stored(now), AccountRows.stored(expires_at)]

    Database.transaction(fn ->
      # One at a time per user (and at most one row: V29's unique index)
      :ok = AccountRows.lock_user(user_id)
      _ = Database.rows("DELETE FROM invitations WHERE user_id = $1", [raw])
      _ = Database.rows(@insert, values)
      :ok
    end)
  end

  @doc "The invitation of `token_hash`, used or expired ones too; `nil`: no such link (or replaced)."
  @spec find(String.t()) :: Invitation.t() | nil
  def find(token_hash), do: one("#{@select} WHERE token_hash = $1", [token_hash])

  @doc "`user_id`'s current invitation."
  @spec of(String.t()) :: Invitation.t() | nil
  def of(user_id), do: one("#{@select} WHERE user_id = $1", [AccountRows.raw(user_id)])

  @doc "Every user's current invitation, by the user."
  @spec all() :: %{optional(String.t()) => Invitation.t()}
  def all do
    Database.transaction(fn ->
      @select |> Database.rows() |> Enum.map(&invitation/1) |> Map.new(&{&1.user_id, &1})
    end)
  end

  @doc """
  Marks the link used (InvitationStore's `use`); `false` if it was used already (a second sign-up with it at the same
  time).
  """
  @spec mark_used(String.t(), DateTime.t()) :: boolean()
  def mark_used(token_hash, now \\ DateTime.utc_now()) do
    statement = "UPDATE invitations SET used_at = $2 WHERE token_hash = $1 AND used_at IS NULL"
    Database.transaction(fn -> AccountRows.count(statement, [token_hash, AccountRows.stored(now)]) > 0 end)
  end

  defp one(statement, params) do
    Database.transaction(fn ->
      case Database.rows(statement, params) do
        [row] -> invitation(row)
        _ -> nil
      end
    end)
  end

  defp invitation([user_id, email, suggested_name, expires_at, used_at]) do
    %Invitation{
      user_id: AccountRows.id(user_id),
      email: email,
      suggested_name: suggested_name,
      expires_at: AccountRows.time(expires_at),
      used_at: AccountRows.time(used_at)
    }
  end
end
