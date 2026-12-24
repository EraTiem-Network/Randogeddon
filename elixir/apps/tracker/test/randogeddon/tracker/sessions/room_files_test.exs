defmodule Randogeddon.Tracker.Sessions.RoomFilesTest do
  # The sessions' room.json files, read again only once they changed, as RoomFilesTest.kt has it.

  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.RoomFiles
  alias Randogeddon.Tracker.State.Room

  @moduletag :tmp_dir

  defp write(path, seed) do
    slot = %{"slot" => 1, "name" => "Alice-HK", "game" => "Hollow Knight", "type" => 1}
    File.write!(path, JSON.encode!(%{"seed_name" => seed, "slots" => [slot]}))
  end

  test "a room.json is read again only once it changed, and is gone with its file", %{tmp_dir: dir} do
    path = Path.join(dir, "room.json")
    assert {nil, files} = RoomFiles.read(RoomFiles.new(), path)

    write(path, "111")
    assert {%Room{seed_name: "111"} = first, files} = RoomFiles.read(files, path)
    assert Enum.map(Room.players(first), & &1.name) == ["Alice-HK"]
    # Not read again while the file is the same: what is kept of it answers
    kept = Map.new(files, fn {path, {stamp, room}} -> {path, {stamp, %{room | seed_name: "kept"}}} end)
    assert {%Room{seed_name: "kept"}, ^kept} = RoomFiles.read(kept, path)

    # A new seed (its size differs, so even within the same file time)
    write(path, "22222")
    assert {%Room{seed_name: "22222"}, files} = RoomFiles.read(files, path)

    File.rm!(path)
    assert RoomFiles.read(files, path) == {nil, %{}}
  end
end
