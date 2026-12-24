defmodule Randogeddon.Tracker.Cheats.PicksTest do
  # CheatsTest.kt's cases of a slot by its number and of a cheat for several items or locations: planned, sent through
  # a game server of the test's own, recorded
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Cheats.CheatPick
  alias Randogeddon.Tracker.Cheats.CheatRequest
  alias Randogeddon.Tracker.Cheats.Commands
  alias Randogeddon.Tracker.Cheats.Picks
  alias Randogeddon.Tracker.Cheats.PicksSent
  alias Randogeddon.Tracker.Cheats.PlannedPick
  alias Randogeddon.Tracker.Cheats.Texts
  alias Randogeddon.Tracker.Cheats.Texts.PicksRecord
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.Views.CheatNames

  # Elden Ring's location names may end in a space (so may any game's)
  @seedtree "LL/RVV: Golden Seed - seedtree to SW "

  # The slots that aren't done
  @open ["Alice-HK", "Bob"]

  # The game server's names by slot number: Bob plays as Bobby (his alias)
  defp name_of(number), do: Map.get(%{1 => "Alice-HK", 2 => "Bob"}, number)
  defp not_asked(_number), do: flunk("asked for a slot's number")

  # Alice-HK's and Bob's items and open locations; Bob's Lake Chest holds an item for Alice-HK
  defp known do
    %{
      "Alice-HK" => %CheatNames{
        items: ["Bow", "Lamp", "Small Key"],
        locations: grass(1..12) ++ ["Old Well"],
        incoming: [%{location: "Lake Chest", world: "Bob", item: "Lamp"}]
      },
      "Bob" => %CheatNames{items: ["Hammer"], locations: ["Cave", "Lake Chest"]}
    }
  end

  # The same for names ending in a space
  defp spaced do
    %{
      "Alice-ER" => %CheatNames{
        items: ["Golden Seed ", "Flask"],
        locations: [@seedtree, "Church of Elleh"],
        incoming: [%{location: "Cellar ", world: "Bob", item: "Flask"}]
      },
      "Bob" => %CheatNames{items: ["Hammer"], locations: ["Cellar "]}
    }
  end

  defp grass(range), do: Enum.map(range, &"Grass #{&1}")
  defp pick(value, more \\ []), do: struct!(%CheatPick{value: value}, more)
  defp request(action, picks, slot \\ "Alice-HK"), do: %CheatRequest{action: action, slot: slot, picks: picks}

  # The picks for `slot`, as the request names it
  defp slotted(picks, slot \\ "Alice-HK"), do: Picks.by_slot(request(:item, picks, slot), &not_asked/1)

  defp planned(value, more \\ []) do
    struct!(%PlannedPick{slot: "Alice-HK", world: "Alice-HK", value: value}, more)
  end

  defp plan(action, picks), do: Picks.plan(action, picks, @open, known())

  # The refusal of a step that has to be refused
  defp refusal(step), do: assert_raise(SessionProblemError, step).refusal

  # What `planned` sends to a game server that takes every command, in order
  defp commands_of(action, planned, ids \\ %{}) do
    sent = Picks.send_picks(action, planned, ids, &told/1)
    assert sent.done == planned
    refute sent.stopped
    assert told_so_far() == sent.commands
    sent.commands
  end

  defp told(command) do
    send(self(), {:command, command})
    true
  end

  defp told_so_far do
    receive do
      {:command, command} -> [command | told_so_far()]
    after
      0 -> []
    end
  end

  # A game server that takes `count` commands, then stops
  defp takes(count) do
    taken = :counters.new(1, [])

    fn _command ->
      :ok = :counters.add(taken, 1, 1)
      :counters.get(taken, 1) <= count
    end
  end

  test "a slot named by its number goes by the game server's name, not the alias shown" do
    asked = %CheatRequest{action: :location, slot: "Bobby", value: "Old Well", number: 2}
    request = Picks.by_slot_number(asked, &name_of/1)
    assert request == %{asked | slot: "Bob"}
    # The command and the log's and feed's line as for Bob asked by his name
    assert Commands.command(request.action, request.slot, request.value) == ~S(/send_location "Bob" "Old Well")
    assert Texts.cheat("Ada", request.action, request.slot, request.value) == "Ada checked Old Well in Bob"
    # The number wins over another slot's name
    assert Picks.by_slot_number(%{asked | slot: "Alice-HK"}, &name_of/1).slot == "Bob"
  end

  test "a slot number that names no slot is refused as an unknown slot" do
    asked = %CheatRequest{action: :location, slot: "Bobby", value: "Old Well", number: 9}
    refused = refusal(fn -> Picks.by_slot_number(asked, &name_of/1) end)
    assert refused == Refusal.of(:no_slot, slot: 9)
    # Without a number the request is as it was, whatever its name
    plain = %{asked | number: nil}
    assert Picks.by_slot_number(plain, &not_asked/1) == plain
  end

  test "several locations of one slot go one after the other and are logged and shown once with their count" do
    picks = 1..12 |> grass() |> Enum.map(&pick/1) |> slotted()
    planned = plan(:location, picks)
    assert planned == Enum.map(grass(1..12), &planned/1)
    assert commands_of(:location, planned) == Enum.map(grass(1..12), &~s(/send_location "Alice-HK" "#{&1}"))

    record = Texts.record(planned)
    first = "Grass 1, Grass 2, Grass 3"
    assert record == %PicksRecord{slot: "Alice-HK", value: first, count: 12, values: grass(1..12)}
    assert Texts.picks("Ada", :location, record) == "Ada checked 12 locations in Alice-HK: #{first}, …"
    # All of them named where there are three at most
    two = planned |> Enum.take(2) |> Texts.record()
    assert Texts.picks("Bob", :location, two, "support") == "Bob (support) checked Grass 1, Grass 2 in Alice-HK"
  end

  test "locations whose IDs are known go many in one command a world, the others by name after them" do
    picks = Enum.map(grass(1..12), &pick/1) ++ [pick("Old Well"), pick("Lake Chest", from: "Bob")]
    planned = plan(:location, slotted(picks))
    # Old Well's ID isn't known (a name the tracker can't place)
    ids = Map.put(Map.new(1..12, &{{"Alice-HK", "Grass #{&1}"}, &1}), {"Bob", "Lake Chest"}, 70)

    # Done in the order asked, whatever order they went in
    assert commands_of(:location, planned, ids) == [
             ~s(/send_locations "Alice-HK" #{Enum.join(1..12, " ")}),
             ~S(/send_locations "Bob" 70),
             ~S(/send_location "Alice-HK" "Old Well")
           ]
  end

  test "many locations go in parts and a part not taken keeps the parts before it" do
    many = Enum.map(1..450, &planned("Blade #{&1}"))
    ids = Map.new(1..450, &{{"Alice-HK", "Blade #{&1}"}, &1})
    part = Commands.locations_a_command()
    sizes = :location |> commands_of(many, ids) |> Enum.map(&(length(String.split(&1, " ")) - 2))
    assert sizes == [part, part, 50]

    # The game server stops after the first part: only that one is done
    stopped = Picks.send_picks(:location, many, ids, takes(1))
    assert stopped.done == Enum.take(many, part)
    assert stopped.stopped
    assert length(stopped.commands) == 1
    # A world's name is quoted as for every console command
    assert Commands.locations(~S(Bob "B"), [1, 2]) == ~S(/send_locations "Bob \"B\"" 1 2)
  end

  test "the same location twice is checked once, the same item twice as often as both say" do
    locations = slotted([pick("Grass 1"), pick("Grass 2"), pick(" Grass 1 ")])
    assert Enum.map(plan(:location, locations), & &1.value) == ["Grass 1", "Grass 2"]
    items = slotted([pick("Small Key", count: 3), pick("Bow"), pick("Small Key", count: 2)])
    assert plan(:item, items) == [planned("Small Key", count: 5), planned("Bow")]
    # At most as many copies as one pick may ask for
    assert [%{count: count}] = plan(:item, slotted([pick("Small Key", count: 90), pick("Small Key", count: 20)]))
    assert count == Picks.max_copies()
  end

  test "items go one command a copy and are logged with their counts" do
    planned = plan(:item, slotted([pick("Small Key", count: 5), pick("Bow")]))
    five = List.duplicate(~S(/send "Alice-HK" "Small Key"), 5)
    assert commands_of(:item, planned) == five ++ [~S(/send "Alice-HK" "Bow")]

    record = Texts.record(planned)
    values = ["5 × Small Key", "Bow"]
    assert record == %PicksRecord{slot: "Alice-HK", value: "5 × Small Key, Bow", count: 6, values: values}
    assert Texts.picks("Ada", :item, record) == "Ada gave 5 × Small Key, Bow to Alice-HK"

    # Copies out of range refuse the cheat
    for count <- [0, Picks.max_copies() + 1] do
      refused = refusal(fn -> plan(:item, slotted([pick("Bow"), pick("Small Key", count: count)])) end)
      assert refused == Refusal.of(:cheat_copies, value: "Small Key", max: Picks.max_copies())
    end
  end

  test "picks of two slots go by their numbers, not the alias shown, and each is logged with its slot" do
    # Bob plays as Bobby; the request's own slot is the first pick's
    picks = [pick("Old Well", slot: "Alice-HK", number: 1), pick("Cave", slot: "Bobby", number: 2)]
    request = %{request(:location, picks) | number: 1}
    by_slot = request |> Picks.by_slot_number(&name_of/1) |> Picks.by_slot(&name_of/1)
    assert Enum.map(by_slot, & &1.slot) == @open

    planned = plan(:location, by_slot)

    assert commands_of(:location, planned) == [
             ~S(/send_location "Alice-HK" "Old Well"),
             ~S(/send_location "Bob" "Cave")
           ]

    record = Texts.record(planned)
    values = ["Alice-HK · Old Well", "Bob · Cave"]
    line = Enum.join(values, ", ")
    assert record == %PicksRecord{slot: "Alice-HK, Bob", value: line, count: 2, values: values}
    assert Texts.picks("Ada", :location, record) == "Ada checked #{line} in Alice-HK, Bob"

    # A number that names no slot refuses everything
    unknown = %{request | picks: picks ++ [pick("Cave", number: 9)]}
    assert refusal(fn -> Picks.by_slot(unknown, &name_of/1) end) == Refusal.of(:no_slot, slot: 9)
  end

  test "a location checked to the slot goes in the world that holds it and is logged under that world" do
    picks = slotted([pick("Lake Chest", from: "Bob"), pick("Grass 1", from: "Alice-HK")])
    planned = plan(:location, picks)
    assert planned == [planned("Lake Chest", world: "Bob"), planned("Grass 1")]

    assert commands_of(:location, planned) == [
             ~S(/send_location "Bob" "Lake Chest"),
             ~S(/send_location "Alice-HK" "Grass 1")
           ]

    # Bob's own Lake Chest asked as well is the same check
    assert length(plan(:location, picks ++ [pick("Lake Chest", slot: "Bob")])) == 2
    # Only one of the incoming ones
    refused = refusal(fn -> plan(:location, slotted([pick("Cave", from: "Bob")])) end)
    assert refused == Refusal.of(:not_a_location, value: "Cave", slot: "Bob")
  end

  test "a pick that isn't an open location refuses the whole cheat and nothing is sent" do
    picks = slotted([pick("Grass 1"), pick("Grass 2"), pick("Nowhere"), pick("Grass 3")])
    refused = refusal(fn -> commands_of(:location, plan(:location, picks)) end)
    assert refused == Refusal.of(:not_a_location, value: "Nowhere", slot: "Alice-HK")
    assert told_so_far() == []

    # The same for an item that isn't the game's, a slot that is done or unknown
    problem = fn action, picks, slots -> refusal(fn -> Picks.plan(action, picks, slots, known()) end).problem end
    assert problem.(:item, slotted([pick("Bow"), pick("Hammer")]), @open) == :not_an_item
    assert problem.(:item, slotted([pick("Bow")]), ["Bob"]) == :slot_all_checked
    assert problem.(:item, [pick("Bow", slot: "Carol")], @open) == :no_slot
    # Only items and locations go several at once
    assert problem.(:release, slotted([pick("Bow")]), @open) == :cheat_picks_action
  end

  test "several names ending in a space are found with and without it and planned as the game has them" do
    open = ["Alice-ER", "Bob"]
    own = &%PlannedPick{slot: "Alice-ER", world: "Alice-ER", value: &1, count: &2}

    asked = [pick(String.trim(@seedtree)), pick("Church of Elleh"), pick(@seedtree), pick("Cellar", from: "Bob")]
    picks = slotted(asked, "Alice-ER")
    cellar = %PlannedPick{slot: "Alice-ER", world: "Bob", value: "Cellar "}
    planned = [own.(@seedtree, 1), own.("Church of Elleh", 1), cellar]
    assert Picks.plan(:location, picks, open, spaced()) == planned
    # Bob's own Cellar, asked without its space, is the same check
    assert Picks.plan(:location, picks ++ [pick("Cellar", slot: "Bob")], open, spaced()) == planned

    # Items likewise, the copies of both ways of asking counted together
    seeds = slotted([pick("Golden Seed", count: 2), pick("Golden Seed "), pick("Flask")], "Alice-ER")
    assert Picks.plan(:item, seeds, open, spaced()) == [own.("Golden Seed ", 3), own.("Flask", 1)]
    # The location's ID found by that name: it goes by its ID
    ids = %{{"Alice-ER", @seedtree} => 7_000_894}
    assert commands_of(:location, Enum.take(planned, 1), ids) == [~S(/send_locations "Alice-ER" 7000894)]
  end

  test "of two names that differ only by their end spaces a value matching neither is refused" do
    twins = ["Chest ", "Chest  "]
    names = %{"Carol" => %CheatNames{items: twins, locations: twins}}
    plan = fn action, values -> Picks.plan(action, slotted(Enum.map(values, &pick/1), "Carol"), ["Carol"], names) end

    refused = fn action, value -> refusal(fn -> plan.(action, [value]) end) end
    assert refused.(:location, "Chest") == Refusal.of(:not_a_location, value: "Chest", slot: "Carol")
    assert refused.(:item, "Chest   ") == Refusal.of(:not_an_item, value: "Chest", slot: "Carol")
    # A blank value
    assert refused.(:location, "  ") == Refusal.of(:not_a_location, value: "–", slot: "Carol")
    # Each of them asked exactly is planned as it is
    assert Enum.map(plan.(:location, twins), & &1.value) == twins
  end

  test "more picks than one cheat takes are refused before any is looked at" do
    many = List.duplicate(pick("Grass 1", number: 9), Picks.max_picks() + 1)
    refused = refusal(fn -> Picks.by_slot(request(:location, many), &not_asked/1) end)
    assert refused == Refusal.of(:too_many_picks, max: Picks.max_picks())
    assert length(slotted(List.duplicate(pick("Grass 1"), Picks.max_picks()))) == Picks.max_picks()
  end

  test "the game server stopping on the way keeps what was done, copies counted" do
    planned = [planned("Small Key", count: 3), planned("Bow")]
    stopped = Picks.send_picks(:item, planned, %{}, takes(2))
    commands = List.duplicate(~S(/send "Alice-HK" "Small Key"), 2)
    assert stopped == %PicksSent{done: [planned("Small Key", count: 2)], commands: commands, stopped: true}

    record = Texts.record(stopped.done)
    value = "2 × Small Key"
    assert record == %PicksRecord{slot: "Alice-HK", value: value, count: 2, values: [value]}
    assert Texts.picks("Ada", :item, record) == "Ada gave 2 × Small Key to Alice-HK"

    # Nothing taken: nothing done
    assert Picks.send_picks(:item, planned, %{}, takes(0)) == %PicksSent{stopped: true}

    # A failure on the way likewise, with the failure kept
    takes_three = takes(3)
    fails = fn command -> takes_three.(command) or raise("gateway gone") end
    failed = Picks.send_picks(:item, planned, %{}, fails)
    assert failed.done == Enum.take(planned, 1)
    assert Exception.message(failed.failure) == "gateway gone"
  end

  test "one pick of one copy is logged and shown as the single cheat" do
    record = Texts.record([planned("Bow")])
    assert record == %PicksRecord{slot: "Alice-HK", value: "Bow", count: 1, values: []}
    assert Texts.picks("Ada", :item, record) == Texts.cheat("Ada", :item, "Alice-HK", "Bow")
    # A location checked to the slot: under the world that holds it, as the single cheat logs it
    incoming = Texts.record([planned("Lake Chest", world: "Bob")])
    assert incoming == %PicksRecord{slot: "Bob", value: "Lake Chest", count: 1, values: []}
    assert Texts.picks("Ada", :location, incoming) == "Ada checked Lake Chest in Bob"
    # One item of two copies is a cheat for several
    two = Texts.record([planned("Bow", count: 2)])
    assert two == %PicksRecord{slot: "Alice-HK", value: "2 × Bow", count: 2, values: ["2 × Bow"]}
  end
end
