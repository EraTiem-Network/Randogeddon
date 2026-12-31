defmodule Randogeddon.Core.Stores.Avatars do
  @moduledoc """
  The accounts' avatars with their pictures (WebP), one per account, and the accounts an Administrator keeps from
  uploading one. Both go with the account (`Users.delete/2`). The tracker's alone.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows

  @type_of_all "image/webp"

  # Only for an account that is there and may have one
  @put "INSERT INTO avatars (user_id, hash, uploaded_at, image) SELECT id, $2, $3, $4 FROM users " <>
         "WHERE id = $1 AND deleted_at IS NULL AND NOT EXISTS (SELECT 1 FROM avatar_blocks WHERE user_id = $1) " <>
         "ON CONFLICT (user_id) DO UPDATE SET hash = EXCLUDED.hash, uploaded_at = EXCLUDED.uploaded_at, " <>
         "image = EXCLUDED.image"
  @block "INSERT INTO avatar_blocks (user_id, blocked_at, blocked_by) SELECT id, $2, $3 FROM users " <>
           "WHERE id = $1 AND deleted_at IS NULL ON CONFLICT (user_id) DO NOTHING"

  @typedoc "Kept from uploading: since `at`, `by` whom."
  @type block :: %{at: DateTime.t(), by: String.t()}

  @doc "The avatars' hashes by their accounts' IDs."
  @spec hashes() :: %{optional(String.t()) => String.t()}
  def hashes do
    fn -> Database.rows("SELECT user_id, hash FROM avatars") end
    |> Database.transaction()
    |> Map.new(fn [id, hash] -> {AccountRows.id(id), hash} end)
  end

  @doc "The hash of `user_id`'s avatar; `nil`: they have none."
  @spec hash_of(String.t()) :: String.t() | nil
  def hash_of(user_id) do
    case Database.transaction(fn -> of_user("SELECT hash FROM avatars", user_id) end) do
      [[hash]] -> hash
      [] -> nil
    end
  end

  @doc "The picture whose hash is `hash`; `nil`: nobody's."
  @spec image(String.t()) :: %{bytes: binary(), type: String.t(), hash: String.t()} | nil
  def image(hash) do
    case Database.transaction(fn -> Database.rows("SELECT image FROM avatars WHERE hash = $1 LIMIT 1", [hash]) end) do
      [[bytes]] -> %{bytes: bytes, type: @type_of_all, hash: hash}
      [] -> nil
    end
  end

  @doc """
  The WebP picture `bytes` (its hash `hash`) as `user_id`'s avatar, in place of the one they had; `false`: the account
  is gone or was kept from it meanwhile.
  """
  @spec put(String.t(), String.t(), binary(), DateTime.t()) :: boolean()
  def put(user_id, hash, bytes, now \\ DateTime.utc_now()) do
    locked(user_id, fn raw -> AccountRows.count(@put, [raw, hash, AccountRows.stored(now), bytes]) > 0 end)
  end

  @doc "Removes `user_id`'s avatar; `false`: they had none."
  @spec remove(String.t()) :: boolean()
  def remove(user_id), do: locked(user_id, &remove_in/1)

  defp remove_in(raw), do: AccountRows.count("DELETE FROM avatars WHERE user_id = $1", [raw]) > 0

  @doc "Every account kept from uploading, by its ID."
  @spec blocks() :: %{optional(String.t()) => block()}
  def blocks do
    fn -> Database.rows("SELECT user_id, blocked_at, blocked_by FROM avatar_blocks") end
    |> Database.transaction()
    |> Map.new(fn [id, at, by] -> {AccountRows.id(id), %{at: AccountRows.time(at), by: by}} end)
  end

  @doc "Whether `user_id` is kept from uploading, since when and by whom; `nil`: they may."
  @spec block_of(String.t()) :: block() | nil
  def block_of(user_id) do
    case Database.transaction(fn -> of_user("SELECT blocked_at, blocked_by FROM avatar_blocks", user_id) end) do
      [[at, by]] -> %{at: AccountRows.time(at), by: by}
      [] -> nil
    end
  end

  defp of_user(select, user_id), do: Database.rows("#{select} WHERE user_id = $1", [AccountRows.raw(user_id)])

  @doc "Keeps `user_id` from uploading (noted as done `by`) and removes their avatar; `false`: they were already."
  @spec block(String.t(), String.t(), DateTime.t()) :: boolean()
  def block(user_id, by, now \\ DateTime.utc_now()) do
    locked(user_id, fn raw ->
      blocked = AccountRows.count(@block, [raw, AccountRows.stored(now), by]) > 0
      _ = remove_in(raw)
      blocked
    end)
  end

  @doc "Lets `user_id` upload again; `false`: they could."
  @spec unblock(String.t()) :: boolean()
  def unblock(user_id) do
    locked(user_id, &(AccountRows.count("DELETE FROM avatar_blocks WHERE user_id = $1", [&1]) > 0))
  end

  # One after the other for the same account: a block and an upload at once can't leave a picture
  defp locked(user_id, work) do
    Database.transaction(fn ->
      :ok = AccountRows.lock_user(user_id)
      work.(AccountRows.raw(user_id))
    end)
  end
end
