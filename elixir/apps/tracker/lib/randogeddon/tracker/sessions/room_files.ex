defmodule Randogeddon.Tracker.Sessions.RoomFiles do
  @moduledoc """
  The sessions' room.json (`Randogeddon.Tracker.State.Room`), from the database, where the gateway keeps each when the
  session's game server starts (`Randogeddon.Core.Stores.SessionFiles`). `read/1` reads one; for who looks again and
  again a value with all of them, each read anew only once it changed (`refresh/1`, `room/2`).
  """

  alias Randogeddon.Core.DatabaseError
  alias Randogeddon.Core.Stores.SessionFiles
  alias Randogeddon.Tracker.State.Room

  @file_name "room.json"

  @typedoc "What was read: by session, the file's hash and its room."
  @type t :: %{optional(String.t()) => {String.t(), Room.t() | nil}}

  @doc "Session `id`'s room; `nil`: none yet (its game server never started), or one that doesn't read."
  @spec read(String.t()) :: Room.t() | nil
  def read(id) do
    with text when is_binary(text) <- SessionFiles.read(id, @file_name),
         {:ok, %{} = json} <- JSON.decode(text) do
      Room.parse(json)
    else
      _none -> nil
    end
  end

  @doc "Nothing read yet."
  @spec new() :: t()
  def new, do: %{}

  @doc "Every session's room as it is now; `files` as they are while the database doesn't answer."
  @spec refresh(t()) :: t()
  def refresh(files) do
    Map.new(SessionFiles.hashes(@file_name), fn {id, hash} ->
      case files do
        %{^id => {^hash, _room} = known} -> {id, known}
        _changed -> {id, {hash, read(id)}}
      end
    end)
  rescue
    DatabaseError -> files
  end

  @doc "Session `id`'s room as `files` have it; `nil`: none."
  @spec room(t(), String.t()) :: Room.t() | nil
  def room(files, id) do
    case files do
      %{^id => {_hash, room}} -> room
      _none -> nil
    end
  end
end
