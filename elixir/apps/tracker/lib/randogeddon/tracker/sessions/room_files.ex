defmodule Randogeddon.Tracker.Sessions.RoomFiles do
  @moduledoc """
  The sessions' room.json files (`Randogeddon.Tracker.State.Room`), each read again only once it changed (the gateway
  writes it when the session's game server starts), not at every look (Accounts.kt's `RoomFiles`): by its path, with
  the file's time (whole seconds here, so its inode too: the gateway puts a new file in its place) and size when it was
  read. A value, kept by the process that looks.
  """

  alias Randogeddon.Tracker.State.Room

  @typedoc "What was read: by its path, the file's stamp and its room."
  @type t :: %{optional(Path.t()) => {{integer(), integer(), integer()}, Room.t()}}

  @doc "Nothing read yet."
  @spec new() :: t()
  def new, do: %{}

  @doc "The room.json at `path`, and what is read now; `nil` while there is none or it can't be read."
  @spec read(t(), Path.t()) :: {Room.t() | nil, t()}
  def read(files, path) do
    case File.stat(path, time: :posix) do
      {:ok, stat} -> known(files, path, {stat.mtime, stat.size, stat.inode}, Map.get(files, path))
      {:error, _none} -> {nil, Map.delete(files, path)}
    end
  end

  defp known(files, _path, stamp, {stamp, room}), do: {room, files}

  defp known(files, path, stamp, _older) do
    case Room.read(path) do
      nil -> {nil, files}
      room -> {room, Map.put(files, path, {stamp, room})}
    end
  end
end
