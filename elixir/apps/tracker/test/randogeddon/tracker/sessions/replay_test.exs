defmodule Randogeddon.Tracker.Sessions.ReplayTest do
  # A finished session's events as the columns its replay is played from: whose check, for whom, what kind, when a
  # locked slot opened
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.Replay

  # Ada (1) plays from the start; Bob (2) and Cleo (3) wait for the same key, Dan's (4) is never found. Slot 9 is the
  # lock slot, which the dashboard doesn't show
  defp summary(lock \\ %{"key" => "Gate", "unlocked" => true}) do
    never = %{"key" => "Cellar", "unlocked" => false}

    players = [
      %{"slot" => 1, "name" => "Ada"},
      %{"slot" => 2, "name" => "Bob", "lock" => lock},
      %{"slot" => 3, "name" => "Cleo", "lock" => lock},
      %{"slot" => 4, "name" => "Dan", "lock" => never}
    ]

    %{"players" => players, "finishedAt" => 100_000}
  end

  defp item(seconds, from, to, flags, more \\ %{}) do
    Map.merge(
      %{"type" => "item", "ts" => seconds * 1000, "sender" => from, "receiver" => to, "flags" => flags},
      Map.merge(%{"itemName" => "Item #{flags}"}, more)
    )
  end

  # The rows as tuples, each time in seconds from the start
  defp rows(replay) do
    times = Enum.scan(replay["at"], &+/2)
    Enum.zip([times, replay["kind"], replay["by"], replay["for"], replay["item"]])
  end

  test "each item is its finder's check and its receiver's item, by its kind; only progression has a name" do
    events = [item(10, 1, 2, 0), item(11, 1, 1, 1), item(11, 2, 1, 2), item(13, 2, 1, 4), item(14, 1, 2, 3)]
    replay = Replay.of(events, %{summary() | "players" => [%{"slot" => 1}, %{"slot" => 2}]})
    assert {replay["from"], replay["to"], replay["items"]} == {10_000, 100_000, ["Item 1", "Item 3"]}
    assert rows(replay) == [{0, 0, 1, 2, 0}, {1, 1, 1, 1, 1}, {1, 2, 2, 1, 0}, {3, 3, 2, 1, 0}, {4, 1, 1, 2, 2}]
  end

  test "a cheated item is nobody's check, nor is what the lock slot hands out; a key is nobody's item" do
    events = [
      item(1, 1, 2, 1, %{"cheat" => true}),
      item(2, 9, 1, 0, %{"type" => "handout"}),
      item(3, 1, 9, 1, %{"type" => "unlock", "itemName" => "Gate"})
    ]

    assert [{0, 1, 0, 2, 1}, {1, 0, 0, 1, 0}, {2, 1, 1, 0, 2}, {2, 6, 2, 2, 0}, {2, 6, 3, 3, 0}] =
             events |> Replay.of(summary()) |> rows()
  end

  test "a slot opens once, by its key or an Administrator" do
    key = &item(&1, 1, 9, 1, %{"type" => "unlock", "itemName" => "Gate"})
    cheat = %{"type" => "cheat", "cheatAction" => "unlock", "ts" => 1000, "cheatSlot" => "Bob"}

    opened =
      for {at, 6, slot, _for, _item} <- [cheat, key.(2), key.(3)] |> Replay.of(summary()) |> rows(), do: {at, slot}

    assert opened == [{0, 2}, {1, 3}]
  end

  test "without its key's line a slot opens when the key was found, at its first check, else at the end" do
    opened = fn lock, events ->
      for {at, 6, slot, _for, _item} <- events |> Replay.of(summary(lock)) |> rows(), do: {at, slot}
    end

    lock = %{"key" => "Gate", "unlocked" => true}
    events = [item(10, 1, 1, 0), item(20, 2, 1, 0), item(30, 2, 1, 0)]
    assert opened.(lock, events) == [{10, 2}, {90, 3}]
    assert opened.(Map.put(lock, "foundAt", 15_000), events) == [{5, 2}, {5, 3}]
  end

  test "goals and releases are the slot's own; joins, chat and slots nobody knows aren't in it" do
    events = [
      %{"type" => "join", "ts" => 1000, "slot" => 1},
      %{"type" => "goal", "ts" => 2000, "slot" => 1},
      %{"type" => "release", "ts" => 2900, "slot" => 1},
      %{"type" => "goal", "ts" => 3000, "slot" => 9},
      %{"type" => "chat", "ts" => 4000, "slot" => 1, "message" => "gg"}
    ]

    replay = Replay.of(events, %{"players" => [%{"slot" => 1}], "finishedAt" => 5000})
    assert rows(replay) == [{0, 4, 1, 1, 0}, {0, 5, 1, 1, 0}]
  end

  test "parts of a second don't add up; a session without an event is empty" do
    events = Enum.map(0..9, &%{item(0, 1, 1, 0) | "ts" => &1 * 900})
    assert Enum.sum(Replay.of(events, summary(nil))["at"]) == 8

    none = Replay.of([], %{"players" => [], "finishedAt" => 5000})
    assert {none["from"], none["to"], none["at"], none["items"]} == {5000, 5000, [], []}
  end
end
