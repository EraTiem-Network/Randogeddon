defmodule Randogeddon.Tracker.Accounts.Avatars do
  @moduledoc """
  The accounts' avatars: uploaded by their owner only, looked at by the moderator before anyone sees them
  (`Randogeddon.Tracker.Accounts.Moderator`), kept in the database (`Randogeddon.Core.Stores.Avatars`) as the picture it
  made of them. One is taken as a square PNG, JPEG or WebP told by its bytes, whole, of at most 2 MB and 64 to 1024
  pixels. Of a refused one nothing is kept: only that it was, and why, is logged.

  An Administrator removes an avatar and keeps an account from uploading, by the rules of their other actions
  (`AccountService.theirs!/2`). A refused step raises `AccountProblemError`.
  """

  require Logger

  alias Randogeddon.Core.ImageHeaders
  alias Randogeddon.Core.Stores.Avatars, as: Store
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.AccountService
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.Moderator
  alias Randogeddon.Tracker.Sessions.GameIcons

  @max_mb 2
  @max_bytes @max_mb * 1024 * 1024
  @max_base64 div(@max_bytes, 3) * 4 + 4
  @min_edge 64
  @max_edge 1024
  # A GIF would be an animation
  @types ["image/png", "image/jpeg", "image/webp"]

  @doc """
  The picture `base64` as `user`'s avatar, once the moderator took it; its hash. `take` counts the upload and says
  whether it is still within the account's limit.
  """
  @spec upload(Context.t(), User.t(), String.t(), (-> boolean())) :: String.t()
  def upload(%Context{moderator: moderator} = context, %User{} = user, base64, take) do
    case AccountService.avatar_upload(context, user.id) do
      "on" -> :ok
      "off" -> AccountProblemError.raise!(409, :avatars_off)
      "blocked" -> AccountProblemError.raise!(403, :avatars_blocked)
    end

    bytes = picture!(base64)
    if not take.(), do: AccountProblemError.raise!(429, :too_many_avatars)
    clean = checked!(moderator, user, bytes)
    hash = :sha256 |> :crypto.hash(clean) |> Base.encode16(case: :lower) |> binary_part(0, 32)
    if not Store.put(user.id, hash, clean), do: AccountProblemError.raise!(403, :avatars_blocked)
    _ = context.refresh_sessions.()
    Logger.info("#{user.name} has a new avatar")
    hash
  end

  defp picture!(base64) when byte_size(base64) > @max_base64, do: too_large!()

  defp picture!(base64) do
    case Base.decode64(base64) do
      {:ok, bytes} when byte_size(bytes) > @max_bytes -> too_large!()
      {:ok, bytes} -> bytes |> ImageHeaders.info() |> fits!(bytes)
      :error -> AccountProblemError.raise!(400, :avatar_unreadable)
    end
  end

  @spec too_large!() :: no_return()
  defp too_large!, do: AccountProblemError.raise!(413, :avatar_too_large, max: @max_mb)

  defp fits!(%{type: type} = info, bytes) when type in @types do
    if not GameIcons.complete?(bytes, type), do: AccountProblemError.raise!(400, :avatar_unreadable)

    if info.width != info.height or info.width not in @min_edge..@max_edge,
      do: AccountProblemError.raise!(400, :avatar_size, min: @min_edge, max: @max_edge)

    bytes
  end

  defp fits!(_other, _bytes), do: AccountProblemError.raise!(400, :avatar_unreadable)

  defp checked!(moderator, user, bytes) do
    case Moderator.check(moderator, bytes) do
      {:ok, clean} ->
        clean

      {:refused, reasons} ->
        Logger.info("#{user.name}'s avatar was refused: #{Enum.join(reasons, ", ")}")
        AccountProblemError.raise!(422, :avatar_refused, reasons: Enum.join(reasons, ","))

      :unreadable ->
        AccountProblemError.raise!(400, :avatar_unreadable)

      {:unavailable, why} ->
        Logger.warning("Could not check #{user.name}'s avatar: #{why}")
        AccountProblemError.raise!(503, :avatar_check_failed)
    end
  end

  @doc "`user` removes their avatar (also one kept from uploading, or without a moderator)."
  @spec remove(Context.t(), User.t()) :: :ok
  def remove(%Context{} = context, %User{} = user) do
    _ = if Store.remove(user.id), do: context.refresh_sessions.()
    :ok
  end

  @doc "The Administrator `by` removes the avatar of the account `id`."
  @spec take_away(Context.t(), String.t(), User.t()) :: :ok
  def take_away(%Context{} = context, id, %User{} = by) do
    account = AccountService.theirs!(id, by)
    if not Store.remove(id), do: AccountProblemError.raise!(404, :no_avatar)
    _ = context.refresh_sessions.()
    Logger.info("#{by.name} removed the avatar of #{account.name || id}")
  end

  @doc "The Administrator `by` keeps the account `id` from uploading an avatar; the one it has goes."
  @spec block(Context.t(), String.t(), User.t()) :: :ok
  def block(%Context{} = context, id, %User{} = by) do
    account = AccountService.theirs!(id, by)
    if account.signed_up_at == nil, do: AccountProblemError.raise!(409, :not_signed_up_yet, name: account.email || id)
    _ = Store.block(id, by.name)
    _ = context.refresh_sessions.()
    Logger.info("#{by.name} keeps #{account.name} from uploading an avatar")
  end

  @doc "The Administrator `by` lets the account `id` upload an avatar again."
  @spec unblock(String.t(), User.t()) :: :ok
  def unblock(id, %User{} = by) do
    account = AccountService.theirs!(id, by)
    _ = Store.unblock(id)
    Logger.info("#{by.name} lets #{account.name || id} upload an avatar again")
  end
end
