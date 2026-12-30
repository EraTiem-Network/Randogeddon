defmodule Randogeddon.Tracker.State.BlockedStepTest do
  # What blocks a check, as the tracker asks the logic and names its answer (Randogeddon.Tracker.StateFixtures' blocked
  # session and answers)
  use ExUnit.Case, async: true

  import Randogeddon.Tracker.StateFixtures

  alias Randogeddon.Core.Models.AvailableSlot
  alias Randogeddon.Core.Models.BlockedCheck
  alias Randogeddon.Core.Models.BlockedItem
  alias Randogeddon.Core.Models.BlockedItemRequest
  alias Randogeddon.Core.Models.BlockedRequest
  alias Randogeddon.Core.Models.LocksFound
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.BlockedQuestions
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Queries
  alias Randogeddon.Tracker.State.Views.BlockedItemStep
  alias Randogeddon.Tracker.State.Views.BlockedNeed
  alias Randogeddon.Tracker.State.Views.BlockedStep

  @progression 1

  # The key to Carol, in Alice-HK's Chest B (reachable now), and Carol's Chest A that needs it: as named without the
  # checks' names
  defp carol_step do
    key = %BlockedStep{slot: 1, slot_name: "Alice-HK", game: "APQuest", state: "REACHABLE"}

    %BlockedStep{
      slot: 3,
      slot_name: "Carol",
      game: "APQuest",
      state: "BLOCKED",
      by: "ANY",
      # The lock slot named as the dashboard names it; flags not at hand: 0
      needs: [%BlockedNeed{item: "Key to Carol", flags: 0, player_name: "Locks", at: [key], copies: 1}]
    }
  end

  defp problem(fun) do
    error = assert_raise SessionProblemError, fun
    {error.status, error.refusal.problem}
  end

  defp refusal_args(fun), do: assert_raise(SessionProblemError, fun).refusal.args

  test "the logic is asked about every slot but the lock slot, without the starting inventory, with the keys found" do
    s = blocked_session()

    slots = [
      %AvailableSlot{slot: 1, items: [100], checked: [10]},
      %AvailableSlot{slot: 2, items: [], checked: []},
      %AvailableSlot{slot: 3, items: [], checked: []}
    ]

    assert Logic.logic_slots(s) == slots
    # Whether they changed or not: the available checks' question asks only the changed ones
    question = %BlockedRequest{slots: slots, slot: 1, location: 12, locks: %LocksFound{slot: 4, items: []}}
    assert BlockedQuestions.blocked_question(s, 1, "Boss") == question
    assert Queries.location_id(s, 1, "Chest B") == 11
    # A checked one is still one of the slot's
    assert Queries.location_id(s, 1, "Chest A") == 10
    assert Queries.location_id(s, 1, "Attic") == nil
    assert Queries.location_id(s, 9, "Boss") == nil
    # Several at once, by the slot's name: checked or not, a name it has none of left out
    assert Queries.location_ids(s, "Alice-HK", ["Chest B", "Chest A", "Attic"]) == %{"Chest B" => 11, "Chest A" => 10}
    assert Queries.location_ids(s, "Nobody", ["Boss"]) == %{}
  end

  test "no such slot, a lock slot or no such check is a 404" do
    s = blocked_session()

    for slot <- [9, 4] do
      assert problem(fn -> BlockedQuestions.blocked_question(s, slot, "Boss") end) == {404, :no_slot}
    end

    attic = fn -> BlockedQuestions.blocked_question(s, 1, "Attic") end
    assert problem(attic) == {404, :not_a_location}
    assert refusal_args(attic) == %{"value" => "Attic", "slot" => "Alice-HK"}
  end

  test "the answer by names, the checks' names only where asked for, a key by the world it opens" do
    s = blocked_session()

    expected = %BlockedStep{
      slot: 1,
      slot_name: "Alice-HK",
      game: "APQuest",
      location: "Boss",
      state: "BLOCKED",
      by: "ANY",
      # The rope's flags from scouting Carol's Chest A
      needs: [%BlockedNeed{item: "Rope", flags: @progression, player_name: "Alice-HK", at: [carol_step()], copies: 1}]
    }

    assert Logic.blocked_step(s, blocked_answer(), false) == expected
    # With the checks' names: every check along the chain
    named = Logic.blocked_step(s, blocked_answer(), true)
    [%{at: [carol_named]}] = named.needs
    assert carol_named.location == "Chest A"
    [%{at: [key_named]}] = carol_named.needs
    assert key_named.location == "Chest B"
    assert named.location == expected.location
  end

  test "a check's number and a check that stands again are passed on, the one again named as any other" do
    s = blocked_session()
    # Carol's Chest A holds the rope and is reached again through the key: worked out once, then standing again
    chest_b = %BlockedCheck{slot: 1, location: 11, state: "REACHABLE", ref: 3}

    carol = %BlockedCheck{
      slot: 3,
      location: 10,
      state: "BLOCKED",
      by: "ANY",
      needs: [%BlockedItem{item: 7_400_000, player: 4, at: [chest_b], copies: 1}],
      ref: 2
    }

    carol_again = %BlockedCheck{slot: 3, location: 10, state: "BLOCKED", ref: 2, again: true}

    answer = %BlockedCheck{
      slot: 1,
      location: 12,
      state: "BLOCKED",
      by: "ALL",
      needs: [
        %BlockedItem{item: 102, player: 1, at: [carol], copies: 1},
        %BlockedItem{item: 100, player: 1, at: [carol_again], copies: 1}
      ],
      ref: 1
    }

    plain = Logic.blocked_step(s, answer, false)
    assert {plain.ref, plain.again} == {1, false}
    [%{at: [first]}, %{at: [again]}] = plain.needs
    assert {first.ref, first.again} == {2, false}
    assert [%{at: [%{ref: 3}]}] = first.needs
    assert again == %BlockedStep{slot: 3, slot_name: "Carol", game: "APQuest", state: "BLOCKED", ref: 2, again: true}
    # With the checks' names: the one standing again named too
    [_rope, %{at: [again_named]}] = Logic.blocked_step(s, answer, true).needs
    assert {again_named.location, again_named.again} == {"Chest A", true}
    # A check not worked out has no number
    depth = Logic.blocked_step(s, %BlockedCheck{slot: 2, location: 11, state: "UNKNOWN", note: "DEPTH"}, false)
    assert {depth.ref, depth.again} == {nil, false}
  end

  test "a question says how far it is followed, for a check and for an item" do
    s = blocked_session()
    check = BlockedQuestions.blocked_question(s, 1, "Boss")
    assert BlockedQuestions.blocked_question(s, 1, "Boss", :full) == %{check | full: true}
    assert BlockedQuestions.blocked_question(s, 1, "Boss", :nearest) == %{check | nearest: true}
    assert {check.full, check.nearest} == {false, false}
    item = BlockedQuestions.blocked_item_question(s, 1, "Rope")
    assert BlockedQuestions.blocked_item_question(s, 1, "Rope", :full) == %{item | full: true}
    assert BlockedQuestions.blocked_item_question(s, 1, "Rope", :nearest) == %{item | nearest: true}
    assert {item.full, item.nearest} == {false, false}
  end

  test "an item's flags come from a copy received where one is" do
    s = blocked_session()
    carol = %BlockedCheck{slot: 3, location: 11, state: "REACHABLE"}

    sword = %BlockedCheck{
      slot: 2,
      location: 11,
      state: "BLOCKED",
      by: "ANY",
      needs: [%BlockedItem{item: 100, player: 1, at: [carol], copies: 1}]
    }

    step = Logic.blocked_step(s, sword, false)
    assert {step.slot_name, step.location} == {"Bob-Lantern", "Chest B"}
    at = [%BlockedStep{slot: 3, slot_name: "Carol", game: "APQuest", state: "REACHABLE"}]
    assert step.needs == [%BlockedNeed{item: "Sword", flags: 2, player_name: "Alice-HK", at: at, copies: 1}]
  end

  test "the question about an item has its ID in the slot's game, with every slot and the keys found" do
    s = blocked_session()
    locks = %LocksFound{slot: 4, items: []}
    question = %BlockedItemRequest{slots: Logic.logic_slots(s), slot: 1, item: 102, locks: locks}
    assert BlockedQuestions.blocked_item_question(s, 1, "Rope") == question
    assert Queries.item_id(s, 2, "arrow") == 103
    assert Queries.item_id(s, 1, "rope") == nil
    assert Queries.item_id(s, 9, "Rope") == nil
  end

  test "no such slot, a lock slot or no such item is a 404 for an item's question" do
    s = blocked_session()

    for slot <- [9, 4] do
      assert problem(fn -> BlockedQuestions.blocked_item_question(s, slot, "World Key 1") end) == {404, :no_slot}
      assert problem(fn -> BlockedQuestions.blocked_item_names(s, slot) end) == {404, :no_slot}
    end

    # Names are matched as they are written; another game's item isn't the slot's
    for item <- ["rope", "World Key 1", ""] do
      question = fn -> BlockedQuestions.blocked_item_question(s, 1, item) end
      assert problem(question) == {404, :not_an_item}
      assert refusal_args(question) == %{"value" => item, "slot" => "Alice-HK"}
    end
  end

  test "a slot's items' names are its game's, each once, sorted without regard to case" do
    s = blocked_session()
    assert BlockedQuestions.blocked_item_names(s, 1).items == ["arrow", "Lamp", "Rope", "Sword"]
    assert BlockedQuestions.blocked_item_names(s, 1) == BlockedQuestions.blocked_item_names(s, 3)
  end

  test "where an item lies by names, the checks' names only where asked for" do
    s = blocked_session()
    # The rope's flags from scouting Carol's Chest A, as in a check's chain; no check named without the tick
    need = %BlockedNeed{item: "Rope", flags: @progression, player_name: "Alice-HK", at: [carol_step()], copies: 1}
    expected = %BlockedItemStep{slot: 1, slot_name: "Alice-HK", game: "APQuest", need: need, placed: 2}
    assert Logic.blocked_item_step(s, 1, blocked_item_found(), false) == expected
    named = Logic.blocked_item_step(s, 1, blocked_item_found(), true)
    [carol_named] = named.need.at
    assert carol_named.location == "Chest A"
    [%{at: [key_named]}] = carol_named.needs
    assert key_named.location == "Chest B"
    without_at = fn step -> %{step | need: %{step.need | at: []}} end
    assert without_at.(named) == without_at.(expected)
  end
end
