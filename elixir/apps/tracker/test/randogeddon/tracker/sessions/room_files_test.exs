defmodule Randogeddon.Tracker.Sessions.RoomFilesTest do
  # The sessions' room.json in a real PostgreSQL (without TEST_DATABASE_URL left out), read again only once it changed
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Stores.SessionFiles
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Tracker.Sessions.RoomFiles
  alias Randogeddon.Tracker.State.Room
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database

  setup_all do: SessionHarness.start_database("tracker_room_files")

  defp keep(id, seed) do
    slot = %{"slot" => 1, "name" => "Ada", "game" => "Celeste", "type" => 1}
    :ok = TestDatabase.keep_room(id, JSON.encode!(%{"seed_name" => seed, "slots" => [slot]}))
  end

  test "a room.json is read again only once it changed, and is gone with its session" do
    assert RoomFiles.read("calm-otter") == nil
    assert RoomFiles.refresh(RoomFiles.new()) == %{}
    :ok = keep("calm-otter", "111")
    :ok = TestDatabase.keep_room("odd-otter", "not JSON")
    assert %Room{seed_name: "111", slots: [%Room.Slot{name: "Ada"}]} = RoomFiles.read("calm-otter")
    assert RoomFiles.read("odd-otter") == nil

    files = RoomFiles.refresh(RoomFiles.new())
    assert %Room{seed_name: "111"} = RoomFiles.room(files, "calm-otter")
    assert RoomFiles.room(files, "odd-otter") == nil
    # The same hash: what is known stays, not read
    {hash, room} = files["calm-otter"]
    known = %{files | "calm-otter" => {hash, %{room | seed_name: "kept"}}}
    assert RoomFiles.refresh(known) == known

    :ok = keep("calm-otter", "222")
    files = RoomFiles.refresh(known)
    assert %Room{seed_name: "222"} = RoomFiles.room(files, "calm-otter")
    assert SessionFiles.delete("calm-otter")
    assert files |> RoomFiles.refresh() |> RoomFiles.room("calm-otter") == nil
  end
end
