defmodule Randogeddon.Tracker.Cheats.OffersTest do
  # CheatsTest.kt's cases of the locations available now, or why the logic can't say, and how the names are written
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Tracker.Cheats.Offers
  alias Randogeddon.Tracker.State.Views.AvailableNow
  alias Randogeddon.Tracker.State.Views.CheatNames
  alias Randogeddon.Tracker.Web.CheatJson

  @running %LogicProgress{status: :running, since: 1}

  defp now(ours, more \\ []), do: struct!(%AvailableNow{pack: nil, ours: ours, asked: true}, more)

  test "the locations available now are the pack's where that is the count, else the session logic's while it runs" do
    ours = now(["Grass 1", "Old Well"])
    assert Offers.available_locations(true, @running, ours) == {["Grass 1", "Old Well"], nil}
    # The pack's where it is the slot's count, also while the session's logic can't say (as the dashboard counts it)
    assert Offers.available_locations(true, @running, %{ours | pack: ["Grass 2"]}) == {["Grass 2"], nil}

    for logic <- [nil, %LogicProgress{status: :stopped}, %LogicProgress{status: :failed}] do
      pack = now(nil, pack: ["Grass 2"], asked: false)
      assert Offers.available_locations(true, logic, pack) == {["Grass 2"], nil}
    end

    # Nothing reachable: an empty list, not "can't say"
    assert Offers.available_locations(true, @running, now([])) == {[], nil}
  end

  test "the logic can't say without a running game server, without a running logic, or before it counted the slot" do
    ours = now(["Grass 1"])
    # Not running (or the tracker not connected): never, not even the pack's
    assert Offers.available_locations(false, @running, ours) == {nil, :not_running}
    assert Offers.available_locations(false, @running, %{ours | pack: ["Grass 1"]}) == {nil, :not_running}
    # No logic for the session; the logic being built, stopped or failed: its last count isn't listed
    assert Offers.available_locations(true, nil, ours) == {nil, :no_logic}
    assert Offers.available_locations(true, %LogicProgress{status: :starting}, ours) == {nil, :logic_starting}
    assert Offers.available_locations(true, %LogicProgress{status: :stopped}, ours) == {nil, :logic_stopped}
    failed = %LogicProgress{status: :failed, problem: "x"}
    assert Offers.available_locations(true, failed, ours) == {nil, :logic_failed}
    # Asked without a count: no answer for its game; not asked yet: not yet
    assert Offers.available_locations(true, @running, now(nil)) == {nil, :no_logic}
    assert Offers.available_locations(true, @running, now(nil, asked: false)) == {nil, :not_yet}
    # An unknown slot
    assert Offers.available_locations(true, @running, nil) == {nil, :no_logic}
  end

  test "the names say neither list nor reason, one or the other" do
    names = %CheatNames{items: ["Bow"], locations: ["Old Well"]}
    before = CheatJson.names(names)
    refute Map.has_key?(before, "availableLocations")
    refute Map.has_key?(before, "availableUnknown")
    assert CheatJson.names(%{names | available_locations: []})["availableLocations"] == []
    assert CheatJson.names(%{names | available_unknown: :logic_starting})["availableUnknown"] == "logic_starting"
  end
end
