defmodule Randogeddon.Tracker.Sessions.LockPlansTest do
  # The locks of a new session, as SessionAdminTest.kt has them; what is picked by chance from a seeded source.

  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.LockPlans
  alias Randogeddon.Tracker.Sessions.SessionOptions
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.WorldPlan
  alias Randogeddon.Tracker.State.Room

  defmodule Seeded do
    # The test process's own random numbers (`:rand.seed/2`), as `SecureRandom` gives them

    @spec int(pos_integer()) :: non_neg_integer()
    def int(below), do: :rand.uniform(below) - 1

    @spec shuffle(list()) :: list()
    def shuffle(list), do: Enum.shuffle(list)
  end

  @slots ["Alice-HK", "Alice-Celeste", "Bob-Timespinner", "Bob-Yacht", "Team-RoR2"]

  defp seed(number), do: :rand.seed(:exsss, {1, 2, number})

  defp plan(name, fields \\ []), do: struct!(WorldPlan, [name: name] ++ fields)

  # `count` runs of `pick`, each from its own seed
  defp runs(count, pick) do
    for number <- 1..count do
      _ = seed(number)
      pick.()
    end
  end

  defp refused(pick) do
    problem = assert_raise(SessionProblemError, pick)
    {problem.status, problem.refusal.problem}
  end

  test "random locks leave exactly the asked number open" do
    for locked <- runs(50, fn -> LockPlans.pick_locked(@slots, 2, Seeded) end) do
      assert length(locked) == 3
      # In the order of the slots
      assert locked == Enum.filter(@slots, &(&1 in locked))
    end

    # Every slot gets locked now and then
    ever = 200 |> runs(fn -> LockPlans.pick_locked(@slots, 1, Seeded) end) |> List.flatten() |> Enum.uniq()
    assert Enum.sort(ever) == Enum.sort(@slots)
  end

  test "at least one slot starts open, and at least one is locked" do
    assert refused(fn -> LockPlans.pick_locked(@slots, 0, Seeded) end) == {400, :one_open}
    assert refused(fn -> LockPlans.pick_locked(@slots, 5, Seeded) end) == {400, :random_max_open}
    assert length(LockPlans.pick_locked(@slots, 1, Seeded)) == 4
    # A single slot can't be locked at all
    assert refused(fn -> LockPlans.pick_locked(["Solo"], 1, Seeded) end) == {400, :random_two_slots}
  end

  test "mixed locks keep the fixed slots, and pick among the random ones" do
    plans = [plan("Open"), plan("Locked", locked: true) | for(name <- ~w[R1 R2 R3], do: plan(name, random: true))]
    # At least 2 open in all: 2 to 4 (the bar's most is "Open" and all three random ones), picked at random
    picked = runs(100, fn -> LockPlans.pick_mixed(plans, 2, false, 0, Seeded) end)
    assert Enum.all?(picked, &("Open" not in &1 and "Locked" in &1))
    assert picked |> Enum.map(&(5 - length(&1))) |> Enum.uniq() |> Enum.sort() == [2, 3, 4]
    # At the bar's end it is exact
    assert LockPlans.pick_mixed(plans, 4, false, 0, Seeded) == ["Locked"]
    # Fewer than the sure ones, or more than can be open
    assert refused(fn -> LockPlans.pick_mixed(plans, 0, false, 0, Seeded) end) == {400, :mixed_range}
    assert refused(fn -> LockPlans.pick_mixed(plans, 5, false, 0, Seeded) end) == {400, :mixed_range}

    # Nothing open for sure: still one at least
    chance = [plan("L", locked: true), plan("R", random: true)]
    assert refused(fn -> LockPlans.pick_mixed(chance, 0, false, 0, Seeded) end) == {400, :mixed_range}
    assert LockPlans.pick_mixed(chance, 1, false, 0, Seeded) == ["L"]
  end

  test "the number of open slots picked by chance stays in the bar's range" do
    random = for name <- ~w[R1 R2 R3], do: plan(name, random: true)

    open = fn plans, elsewhere ->
      300
      |> runs(fn -> length(plans) - length(LockPlans.pick_mixed(plans, 1, true, elsewhere, Seeded)) end)
      |> Enum.uniq()
      |> Enum.sort()
    end

    # Nothing locked for sure, one open for sure, three left to chance: the bar is 0..2 of them, 1..3 open in all
    assert open.([plan("Open") | random], 0) == [1, 2, 3]
    # Nothing open for sure: at least one of the random ones, and not all of them
    assert open.(random, 0) == [1, 2]
    # With a slot locked for sure (a SyncLock's too) all of them may start open
    assert open.(random, 2) == [1, 2, 3]
    # A lone random slot with nothing to lock: no way
    lone = [plan("R", random: true)]
    assert refused(fn -> LockPlans.pick_mixed(lone, 1, true, 0, Seeded) end) == {400, :mixed_range}
  end

  test "SyncLocks are locked slots left out of the picking, the keys are the form's" do
    plans = [
      plan("Open"),
      plan("Locked", locked: true),
      plan("A", sync_lock: 1),
      plan("B", sync_lock: 1, keys: %{min: 2, max: 3}),
      plan("C", sync_lock: 2),
      plan("D", sync_lock: 2, keys: %{min: 1, max: 2}),
      plan("E", sync_lock: 2, keys: %{min: 4, max: 4})
    ]

    locks = LockPlans.plan(plans, %SessionOptions{keys_min: 1, keys_max: 2}, Seeded)
    assert locks.locked == ["Locked"]
    assert locks.sync_groups == [["A", "B"], ["C", "D", "E"]]
    assert locks.keys == %{min: 1, max: 2}
    # A SyncLock's first slot with keys of its own names it; a plain locked slot without any has none
    assert locks.keys_per_slot == %{"B" => %{min: 2, max: 3}, "D" => %{min: 1, max: 2}}
  end

  test "the locks of a session without any are empty, and the form's mistakes are refused" do
    assert LockPlans.plan([plan("A"), plan("B")], %SessionOptions{}, Seeded) == %LockPlans{}
    refusal = fn options, plans -> refused(fn -> LockPlans.plan(plans, options, Seeded) end) end
    # A SyncLock with a single slot
    assert refusal.(%SessionOptions{}, [plan("A"), plan("B", sync_lock: 3)]) == {400, :sync_lock_alone}
    # Everything locked
    assert refusal.(%SessionOptions{}, [plan("A", sync_lock: 1), plan("B", sync_lock: 1)]) == {400, :one_open}
    # Keys out of range
    one_locked = [plan("A"), plan("B", locked: true)]
    assert refusal.(%SessionOptions{keys_min: 3, keys_max: 2}, one_locked) == {400, :keys_range}
    too_many = [plan("A"), plan("B", locked: true, keys: %{min: 1, max: 17})]
    assert refusal.(%SessionOptions{}, too_many) == {400, :keys_range}
    # Balancing and accessibility the form doesn't offer
    assert refusal.(%SessionOptions{locks_progression_balancing: 100}, one_locked) == {400, :not_possible}
    assert refusal.(%SessionOptions{locks_accessibility: "items"}, one_locked) == {400, :not_possible}
  end

  test "the lock slot of either game can't be given to anyone, opened to all or hosted" do
    room = %Room{
      seed_name: "1234",
      slots: [
        %Room.Slot{slot: 1, name: "Alice-HK", game: "Hollow Knight"},
        %Room.Slot{slot: 2, name: "Lockageddon", game: "Lockageddon"},
        %Room.Slot{slot: 3, name: "Locks", game: "World Locks"}
      ]
    }

    assert LockPlans.require_givable!(room, "Alice-HK") == :ok

    for slot <- ["Lockageddon", "Locks"],
        do: assert(refused(fn -> LockPlans.require_givable!(room, slot) end) == {400, :not_possible})

    # No such slot, or no room.json yet: as before
    for none <- [room, nil],
        do: assert(refused(fn -> LockPlans.require_givable!(none, "Carol-Celeste") end) == {404, :not_possible})
  end
end
