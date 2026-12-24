defmodule Randogeddon.Tracker.Cheats.HintsTest do
  # CheatsTest.kt's cases of the copy a hint names, out of the seed's placements: the chance is the test's
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Cheats.Hints
  alias Randogeddon.Tracker.Spoiler.Placements.Placement
  alias Randogeddon.Tracker.State.IdSet

  @sword {"Bob-LttP", "Progressive Sword"}

  defp placement(location, finder, item, receiver),
    do: %Placement{location: location, finder: finder, item: item, receiver: receiver}

  defp sword(location, finder, receiver \\ "Bob-LttP"), do: placement(location, finder, "Progressive Sword", receiver)
  defp worlds(names), do: Map.new(names, fn {world, locations} -> {world, IdSet.new(locations)} end)

  # The `n`th chance: over some numbers every copy comes up
  defp chance(n), do: [chance: &rem(n, &1)]
  defp location(nil), do: nil
  defp location(placement), do: placement.location

  test "a hint names one copy that is neither checked nor hinted" do
    placed = [
      sword("Crossroads", "Alice-HK"),
      sword("Tower", "Bob-LttP"),
      sword("Lake", "Carol-SM"),
      sword("Cave", "Carol-SM", "Dave-OoT"),
      placement("Shop", "Alice-HK", "Bombs", "Bob-LttP")
    ]

    checked = worlds(%{"Alice-HK" => ["Crossroads"]})
    hinted = worlds(%{"Bob-LttP" => ["Tower"]})
    # Only Lake is left: Crossroads is checked, Tower hinted, Cave is another slot's sword
    for n <- 0..19, do: assert(location(Hints.pick(placed, @sword, checked, hinted, chance(n))) == "Lake")
    lake_too = worlds(%{"Bob-LttP" => ["Tower"], "Carol-SM" => ["Lake"]})
    assert Hints.pick(placed, @sword, checked, lake_too, chance(1)) == nil
    assert Hints.pick(placed, {"Bob-LttP", "Mantis Claw"}, checked, hinted, chance(1)) == nil
    # Both copies are picked now and then, never another one
    free = for n <- 0..49, uniq: true, do: location(Hints.pick(placed, @sword, %{}, %{}, chance(n)))
    assert Enum.sort(free) == ["Crossroads", "Lake", "Tower"]
    # The items a hint can still name
    left = Hints.unhinted(placed, "Bob-LttP", checked, hinted)
    assert Enum.map(left, & &1.item) == ["Progressive Sword", "Bombs"]
  end

  test "a hint never names an event of the spoiler log, only a real item at a real location" do
    placed = [
      # Hollow Knight's rooms and transitions: events, placed at themselves
      placement("Abyss_01", "Alice-HK", "Abyss_01", "Alice-HK"),
      placement("Abyss_01[left1]", "Alice-HK", "Abyss_01[left1]", "Alice-HK"),
      placement("Crossroads", "Alice-HK", "Mantis Claw", "Alice-HK"),
      placement("Tower", "Bob-LttP", "Mantis Claw", "Alice-HK"),
      placement("Lake", "Bob-LttP", "Abyss_Shriek", "Alice-HK"),
      # A real item at an event's location, and one at a location its world doesn't have
      placement("Abyss_01[right1]", "Alice-HK", "Abyss_Shriek", "Alice-HK"),
      placement("Nowhere", "Carol-WL", "Mantis Claw", "Alice-HK"),
      placement("Cave", "Bob-LttP", "Bombs", "Bob-LttP")
    ]

    [_room, _transition, claw, far_claw, shriek | _rest] = placed

    items = ["Abyss_Shriek", "Mantis Claw"]
    locations = worlds(%{"Alice-HK" => ["Crossroads", "Abyss_Shriek"], "Bob-LttP" => ["Tower", "Lake", "Cave"]})
    mine = Hints.hintable(placed, "Alice-HK", items, locations)
    assert mine == [claw, far_claw, shriek]

    # The items offered: each one a hint takes, by chance or as the next, with its location or by its slot alone
    offered = mine |> Hints.unhinted("Alice-HK", %{}, %{}) |> Enum.map(& &1.item) |> Enum.uniq()
    assert offered == ["Mantis Claw", "Abyss_Shriek"]

    for item <- offered do
      for n <- 0..19, do: assert(Hints.pick(mine, {"Alice-HK", item}, %{}, %{}, chance(n)) in mine)
      assert Hints.pick(mine, {"Alice-HK", item}, %{}, %{}, pick: :next) in mine
    end

    assert Hints.pick(mine, {"Alice-HK", "Abyss_01"}, %{}, %{}, chance(1)) == nil
    # The event copies never come up, though their names equal a real one's
    assert Hints.pick(mine, {"Alice-HK", "Abyss_Shriek"}, %{}, %{}, pick: :next) == shriek
  end

  test "the next copy is the one the playthrough needs first" do
    placed = [sword("Crossroads", "Alice-HK"), sword("Tower", "Bob-LttP"), sword("Lake", "Carol-SM")]
    # Lake in sphere 1, Tower in sphere 3, Crossroads not in the playthrough
    playthrough = [{"Alice-HK", "Shop"}, {"Carol-SM", "Lake"}, {"Dave-OoT", "Cave"}, {"Bob-LttP", "Tower"}]
    options = [pick: :next, playthrough: playthrough]
    next = fn hinted -> location(Hints.pick(placed, @sword, %{}, worlds(hinted), options)) end

    assert next.(%{}) == "Lake"
    assert next.(%{"Carol-SM" => ["Lake"]}) == "Tower"
    # Then one the playthrough doesn't need
    assert next.(%{"Carol-SM" => ["Lake"], "Bob-LttP" => ["Tower"]}) == "Crossroads"
    # Without a playthrough: the spoiler log's order
    assert location(Hints.pick(placed, @sword, %{}, %{}, pick: :next)) == "Crossroads"
  end

  test "a hint of only the slot names a copy not hinted by its slot either, one with its location such a copy first" do
    placed = [sword("Crossroads", "Alice-HK"), sword("Tower", "Bob-LttP"), sword("Lake", "Carol-SM")]
    slot_hinted = worlds(%{"Carol-SM" => ["Lake"]})
    # Only the slot: never Lake again, and nothing once every copy is hinted one way or the other
    either = Hints.both(%{}, slot_hinted)
    for n <- 0..19, do: refute(location(Hints.pick(placed, @sword, %{}, either, chance(n))) == "Lake")

    hinted = worlds(%{"Alice-HK" => ["Crossroads"], "Bob-LttP" => ["Tower"]})
    all = worlds(%{"Alice-HK" => ["Crossroads"], "Bob-LttP" => ["Tower"], "Carol-SM" => ["Lake"]})
    assert Hints.both(hinted, slot_hinted) == all
    assert Hints.pick(placed, @sword, %{}, all, chance(1)) == nil

    # With its location: the copy hinted by its slot first, by chance and as the next
    first = [first: slot_hinted]
    for n <- 0..19, do: assert(location(Hints.pick(placed, @sword, %{}, %{}, first ++ chance(n))) == "Lake")

    playthrough = [{"Bob-LttP", "Tower"}, {"Alice-HK", "Crossroads"}, {"Carol-SM", "Lake"}]
    two = worlds(%{"Carol-SM" => ["Lake"], "Alice-HK" => ["Crossroads"]})
    options = [pick: :next, playthrough: playthrough, first: two]
    # Of those two the playthrough's first, not Tower before them
    assert location(Hints.pick(placed, @sword, %{}, %{}, options)) == "Crossroads"
    # None of them left: the others
    assert location(Hints.pick(placed, @sword, two, %{}, options)) == "Tower"
  end

  # Alice-Locked has two keys (Lockageddon); a SyncLock's key opens Carol and Dave; the same name for another slot isn't
  # a key
  defp keys_placed do
    [
      placement("Chest A", "Bob", "Lockageddon Key 1", "Lockageddon"),
      placement("Chest B", "Carol", "Lockageddon Key 2", "Lockageddon"),
      placement("Chest C", "Bob", "Lockageddon Key 4", "Lockageddon"),
      placement("Chest D", "Bob", "Lockageddon Key 1", "Bob")
    ]
  end

  # The key a hint of Alice-Locked names; `more`: what differs from nothing being checked or hinted
  defp key(detail, more \\ []) do
    keys = Keyword.get(more, :keys, ["Lockageddon Key 1", "Lockageddon Key 2"])
    open = Keyword.get(more, :open, %{"Bob" => ["Chest A", "Chest C", "Chest D"], "Carol" => ["Chest B"]})

    state = %{
      open: worlds(open),
      hinted: worlds(Keyword.get(more, :hinted, %{})),
      slot_hinted: worlds(Keyword.get(more, :slot_hinted, %{}))
    }

    placed = Keyword.get(more, :placed, keys_placed())

    case Hints.key_placement(detail, placed, {"Lockageddon", keys}, state, more[:fallback]) do
      nil -> nil
      at -> "#{at.location} (in #{at.finder})"
    end
  end

  test "a key hint names one of the world's keys not found or hinted, only the slot never without the placements" do
    a = %{"Bob" => ["Chest A"]}
    b = %{"Carol" => ["Chest B"]}
    # Only the slot: each hint another key, until every one is hinted either way
    assert key(:slot) == "Chest A (in Bob)"
    assert key(:slot, slot_hinted: a) == "Chest B (in Carol)"
    assert key(:slot, hinted: a) == "Chest B (in Carol)"
    assert key(:slot, hinted: a, slot_hinted: b) == nil
    # A key already found (its location checked) isn't hinted
    assert key(:slot, open: %{"Bob" => ["Chest C"], "Carol" => ["Chest B"]}) == "Chest B (in Carol)"
    # A SyncLock's key hinted for Carol is hinted for Dave too: nothing left to hint for either
    sync = ["Lockageddon Key 4"]
    assert key(:slot, keys: sync) == "Chest C (in Bob)"
    assert key(:slot, keys: sync, slot_hinted: %{"Bob" => ["Chest C"]}) == nil
    # Without the placements only the slot names nothing (refused), whatever the lock's own key is
    lock_key = placement("Chest A", "Bob", "Lockageddon Key 1", "Lockageddon")
    assert key(:slot, placed: [], fallback: lock_key) == nil
    # With its location: a key hinted by its slot alone first, else one not hinted, else the lock's own key as before
    assert key(:location, slot_hinted: b) == "Chest B (in Carol)"
    assert key(:location) == "Chest A (in Bob)"
    assert key(:location, placed: [], fallback: lock_key) == "Chest A (in Bob)"
    assert key(:location, hinted: Map.merge(a, b), fallback: lock_key) == "Chest A (in Bob)"
  end

  test "the copies of each item the seed places for the slot are counted, checked or not, real items only" do
    placed = [
      placement("Crossroads", "Alice-HK", "Small Key", "Alice-HK"),
      placement("Tower", "Bob", "Small Key", "Alice-HK"),
      placement("Lake", "Bob", "Small Key", "Alice-HK"),
      placement("Shop", "Alice-HK", "Bow", "Alice-HK"),
      placement("Cave", "Bob", "Small Key", "Bob"),
      # An event of the spoiler log, placed at itself
      placement("Room_01", "Alice-HK", "Room_01", "Alice-HK")
    ]

    locations = worlds(%{"Alice-HK" => ["Crossroads", "Shop"], "Bob" => ["Tower", "Lake", "Cave"]})
    mine = Hints.hintable(placed, "Alice-HK", ["Small Key", "Bow", "Lamp"], locations)
    assert Hints.item_copies(mine, "Alice-HK") == %{"Small Key" => 3, "Bow" => 1}
    assert Hints.item_copies([], "Alice-HK") == %{}
  end
end
