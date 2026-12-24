defmodule Randogeddon.Tracker.Sessions.SlotPasswordsWatchTest do
  # The slots the gateway keeps locked and how it is told, as SlotPasswordsTest.kt and WriteLocksTest.kt have it.

  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Randogeddon.Tracker.Sessions.SlotPasswordsWatch
  alias Randogeddon.Tracker.State.Room

  @lock_slots [{"Lockageddon", "Lockageddon"}, {"Locks", "World Locks"}]

  # A room of two worlds and the lock slot `name` of the lock game `game`
  defp room({name, game}) do
    %Room{
      seed_name: "1234",
      slots: [
        %Room.Slot{slot: 1, name: "Alice-HK", game: "Hollow Knight"},
        %Room.Slot{slot: 2, name: "Bob-Yacht", game: "Yacht Dice"},
        %Room.Slot{slot: 3, name: name, game: game}
      ]
    }
  end

  # A world of the summary; `unlocked`: `nil` for one without a lock
  defp world(name, nil), do: %{"name" => name}
  defp world(name, unlocked), do: %{"name" => name, "lock" => %{"key" => "Key", "unlocked" => unlocked}}

  defp not_read, do: flunk("the locks of the creation are read")

  test "the lock slot is a lock game's, of either game" do
    for {name, _game} = lock_slot <- @lock_slots do
      assert SlotPasswordsWatch.lock_slots_of(room(lock_slot)) == [name]
    end

    without = %Room{seed_name: "1234", slots: [%Room.Slot{slot: 1, name: "Alice-HK", game: "Hollow Knight"}]}
    assert SlotPasswordsWatch.lock_slots_of(without) == []
    assert SlotPasswordsWatch.lock_slots_of(nil) == []
  end

  test "the lock slot stays locked at the gateway, before and after keys are found, for both games" do
    for {name, _game} = lock_slot <- @lock_slots do
      lock_slots = SlotPasswordsWatch.lock_slots_of(room(lock_slot))

      locks = fn unlocked, created ->
        SlotPasswordsWatch.gateway_locks([world("Alice-HK", nil), world("Bob-Yacht", unlocked)], lock_slots, created)
      end

      # Before the summary knows the locks: the session's creation's, and the lock slot
      assert locks.(nil, fn -> ["Bob-Yacht"] end) == ["Bob-Yacht", name]
      # Bob's key not found yet
      assert locks.(false, &not_read/0) == ["Bob-Yacht", name]
      # Found: Bob opens, the lock slot doesn't
      assert locks.(true, &not_read/0) == [name]
    end
  end

  test "a session that ran before gets its World Locks slot locked at its next look" do
    # Its locks known, every key found: only Locks left, which no key opens
    players = [world("Alice-HK", true), world("Bob-Yacht", true)]
    assert SlotPasswordsWatch.gateway_locks(players, ["Locks"], &not_read/0) == ["Locks"]
  end

  test "a session without locks has nothing to keep in step" do
    assert SlotPasswordsWatch.gateway_locks([world("Alice-HK", nil)], [], &not_read/0) == nil
  end

  test "no one is handed the lock slot's password" do
    # A slot of the name that isn't the room's lock slot (a stray row of before) is no lock slot
    passwords = %{"Alice-HK" => "a", "Bob-Yacht" => "b", "Lockageddon" => "l", "Locks" => "w"}

    for {name, _game} = lock_slot <- @lock_slots,
        do: assert(SlotPasswordsWatch.without_lock_slots(passwords, room(lock_slot)) == Map.delete(passwords, name))
  end

  test "the gateway is told of new locks only once they are written" do
    assert SlotPasswordsWatch.write_locks("brave-otter", fn -> send(self(), :written) end, fn ->
             assert_received :written
             send(self(), :told)
           end) == :ok

    assert_received :told
  end

  test "a gateway that can't be told leaves the locks written" do
    log =
      capture_log(fn ->
        write = fn -> send(self(), :written) end
        tell = fn -> raise "the gateway can't be reached" end
        assert SlotPasswordsWatch.write_locks("brave-otter", write, tell) == :ok
      end)

    assert_received :written
    assert log =~ "the gateway can't be reached"
  end

  test "locks that can't be written aren't told to the gateway" do
    tell = fn -> send(self(), :told) end
    assert SlotPasswordsWatch.write_locks("brave-otter", fn -> raise "no database" end, tell) == {:error, "no database"}
    refute_received :told
  end
end
