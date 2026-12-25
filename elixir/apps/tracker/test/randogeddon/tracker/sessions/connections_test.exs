defmodule Randogeddon.Tracker.Sessions.ConnectionsTest do
  # The rule of who gets which slot's password (Accounts.kt's `SlotPasswords.of`), alone; the routes' part is in
  # ConnectionRoutesTest
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Stores.Sessions.SessionRecord
  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Core.TunnelKeys
  alias Randogeddon.Tracker.Sessions.Connections
  alias Randogeddon.Tracker.Sessions.LiveSession

  @created_at ~N[1970-01-01 00:00:00]
  @games %{"Dig" => "Minecraft Dig", "Hollow" => "Minecraft Dig", "Open-Hollow" => "Hollow Knight"}
  @slots ["Pair", "Ben-HK", "Team", "Hollow", "Dig", "Open-Hollow"]

  # Ann and Ben play together, Ben alone; Team is open to all, Hollow hosted elsewhere (Ben's), Dig hosted here (Ben's),
  # Open-Hollow hosted elsewhere for all
  defp live do
    setup = %Setup{
      seed_name: "seed",
      ap_version: "0.6.8",
      options: "{}",
      created_at: @created_at,
      worlds: %{"Pair" => ["Ann", "Ben"], "Ben-HK" => ["Ben"], "Hollow" => ["Ben"], "Dig" => ["Ben"]},
      members: %{"ann" => "Ann", "ben" => "Ben"},
      hosted: MapSet.new(["Hollow", "Dig", "Open-Hollow"]),
      direct: MapSet.new(["Dig"]),
      open: MapSet.new(["Team", "Open-Hollow"])
    }

    record = %SessionRecord{id: "otter", seed_name: "seed", created_at: @created_at, ap_version: nil, finished_at: nil}
    %LiveSession{id: "otter", record: record, setup: setup}
  end

  defp slots(person, changes \\ %{}) do
    known = %{passwords: Map.new(@slots, &{&1, "pw-#{&1}"}), games: @games, locked: [], person: person, manages: false}
    Connections.slots(live(), Map.merge(known, changes))
  end

  defp passwords(slots), do: Enum.map(slots, &{&1.name, &1.password})

  test "a player gets their own slots and the open ones, the hosted ones without their passwords" do
    assert passwords(slots("Ann")) == [{"Pair", "pw-Pair"}, {"Team", "pw-Team"}, {"Open-Hollow", ""}]

    ben = slots("Ben")
    own = [{"Ben-HK", "pw-Ben-HK"}, {"Pair", "pw-Pair"}, {"Team", "pw-Team"}]
    assert passwords(ben) == own ++ [{"Dig", ""}, {"Hollow", ""}, {"Open-Hollow", ""}]
    assert Enum.map(ben, & &1.hosted) == [false, false, false, true, true, true]
    # Only the Minecraft server run here has a tunnel, for its players too
    assert for(%{tunnel: tunnel} = slot <- ben, tunnel != "", do: {slot.name, tunnel}) ==
             [{"Dig", TunnelKeys.minecraft_tunnel_key("pw-Dig", "Dig")}]
  end

  test "who runs the session gets every hosted slot with its password, nobody else's own" do
    hosted = [{"Dig", "pw-Dig"}, {"Hollow", "pw-Hollow"}, {"Open-Hollow", "pw-Open-Hollow"}]
    assert passwords(slots(nil, %{manages: true})) == hosted
    assert passwords(slots("Ann", %{manages: true})) == [{"Pair", "pw-Pair"}, {"Team", "pw-Team"}] ++ hosted
    # Support and watchers play nothing
    assert slots(nil) == []
  end

  test "a locked slot has neither password nor tunnel, not for who runs the session either" do
    for changes <- [%{locked: @slots}, %{locked: @slots, manages: true}] do
      found = slots("Ben", changes)
      assert length(found) == 6
      assert Enum.all?(found, &(&1.locked and &1.password == "" and &1.tunnel == ""))
    end
  end

  test "a slot without a password (the lock slot, one the seed doesn't have) isn't one to connect as" do
    assert passwords(slots("Ann", %{passwords: %{"Team" => "pw-Team"}})) == [{"Team", "pw-Team"}]
    assert slots("Ben", %{passwords: %{}, manages: true}) == []
  end
end
