defmodule Randogeddon.Tracker.Sessions.FullBlockedTest do
  # A session's full lookup of what blocks a check, with a clock of the test's: where it stands, who hears of it the
  # first time, how long its answer is kept and for which state, and what ends it. The routes over it:
  # Randogeddon.Tracker.Web.BlockedRoutesTest
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.FullBlocked

  @moduletag :capture_log

  @full :full_blocked_test
  @clock :full_blocked_test_clock
  @id "brave-otter"
  @boss %{item: false, slot: 1, name: "Boss"}

  setup do
    clock = [fn -> 1_766_217_600_000 end, [name: @clock]]
    start_supervised!(%{id: @clock, start: {Agent, :start_link, clock}})
    start_supervised!({FullBlocked, name: @full, look_ms: 5, clock: fn -> Agent.get(@clock, & &1) end})
    :ok
  end

  defp later(ms), do: Agent.update(@clock, &(&1 + ms))

  # `asking`: another question, state or person; `jobs`: others than a logic that answers when the test says so
  defp ask(asking \\ [], jobs \\ []) do
    test = self()

    start = fn ->
      send(test, {:asked, self()})

      receive do
        {:answer, answer} -> answer
      end
    end

    ours = %{start: start, alive: fn -> true end, stop: fn -> send(test, :told_to_stop) end, afterwards: fn -> :ok end}
    asking = Map.merge(%{question: @boss, asked: :state, who: "ada"}, Map.new(asking))
    FullBlocked.ask(@full, @id, asking, Map.merge(ours, Map.new(jobs)))
  end

  # The logic's answer to the lookup being worked out
  defp answer(answer) do
    assert_receive {:asked, logic}, 5_000
    send(logic, {:answer, answer})
    FullBlocked.settled(@full, @id)
  end

  test "it says how long it has been worked out, and each person hears of it once" do
    assert ask() == {:working, 0, true}
    assert FullBlocked.running?(@full, @id)
    refute FullBlocked.running?(@full, "calm-fox")
    :ok = later(75_999)
    assert ask() == {:working, 75, false}
    # A second person joins it
    assert ask(who: "mara") == {:working, 75, true}
    assert ask(who: "mara") == {:working, 75, false}
    :ok = answer(:chain)
    refute FullBlocked.running?(@full, @id)
    assert ask() == {:done, :chain, false}
    # A third one finds it done
    assert ask(who: "stu") == {:done, :chain, true}
    assert ask(who: "stu") == {:done, :chain, false}
    # The logic was asked once
    refute_received {:asked, _logic}
  end

  test "its answer is kept for two minutes" do
    assert ask() == {:working, 0, true}
    :ok = later(200_000)
    :ok = answer(:chain)
    :ok = later(119_999)
    assert ask() == {:done, :chain, false}
    :ok = later(1)
    assert ask() == {:working, 0, true}
    :ok = answer(:newer)
    assert ask() == {:done, :newer, false}
  end

  test "it is kept for the state it was first given for, whatever changed while it was worked out" do
    assert ask(asked: :before) == {:working, 0, true}
    assert ask(asked: :meanwhile) == {:working, 0, false}
    :ok = answer(:chain)
    assert ask(asked: :now) == {:done, :chain, false}
    assert ask(asked: :now, who: "stu") == {:done, :chain, true}
    # Something was checked since it was given
    assert ask(asked: :next) == {:working, 0, true}
  end

  test "another question waits for the one being worked out, and replaces a done one at once" do
    assert ask() == {:working, 0, true}
    assert ask(question: %{@boss | name: "Chest B"}) == :busy
    assert ask(question: %{@boss | slot: 2}) == :busy
    assert ask(question: %{@boss | item: true}) == :busy
    :ok = answer(:chain)
    assert ask(question: %{@boss | item: true}) == {:working, 0, true}
    assert ask() == :busy
    :ok = answer(:found)
    assert ask(question: %{@boss | item: true}) == {:done, :found, false}
  end

  test "an end without an answer is told once, then it is asked anew" do
    assert ask() == {:working, 0, true}
    :ok = answer(nil)
    assert ask() == :no_answer
    # A logic that fails to answer is one without an answer too
    assert ask([], start: fn -> raise "broken" end) == {:working, 0, true}
    :ok = FullBlocked.settled(@full, @id)
    assert ask() == :no_answer
    assert ask() == {:working, 0, true}
  end

  test "it ends without an answer when its session's logic is gone, and what waited is asked" do
    alive = start_supervised!({Agent, fn -> true end}, id: :alive)
    test = self()
    jobs = [alive: fn -> Agent.get(alive, & &1) end, afterwards: fn -> send(test, :afterwards) end]
    assert ask([], jobs) == {:working, 0, true}
    assert_receive {:asked, logic}, 5_000
    asked = Process.monitor(logic)
    :ok = Agent.update(alive, fn _alive -> false end)
    :ok = FullBlocked.settled(@full, @id)
    assert_receive {:DOWN, ^asked, :process, _pid, _reason}, 5_000
    assert_received :afterwards
    refute FullBlocked.running?(@full, @id)
    assert ask() == :no_answer
  end

  test "it ends with its session, and then nothing is asked any more" do
    test = self()
    assert ask([], afterwards: fn -> send(test, :afterwards) end) == {:working, 0, true}
    assert_receive {:asked, logic}, 5_000
    asked = Process.monitor(logic)
    :ok = FullBlocked.cancel(@full, @id)
    :ok = FullBlocked.settled(@full, @id)
    assert_receive {:DOWN, ^asked, :process, _pid, _reason}, 5_000
    refute FullBlocked.running?(@full, @id)
    refute_received :afterwards
    assert ask() == :no_answer
    # None is running: nothing to end
    assert FullBlocked.cancel(@full, "calm-fox") == :ok
  end

  test "whoever asked can stop it: the logic is told, the others hear of it once, who stopped it asks anew", _context do
    test = self()
    refute FullBlocked.stop(@full, @id, "ada")
    assert ask([], afterwards: fn -> send(test, :afterwards) end) == {:working, 0, true}
    assert ask(who: "mara") == {:working, 0, true}
    assert_receive {:asked, logic}, 5_000
    asked = Process.monitor(logic)
    assert FullBlocked.stop(@full, @id, "ada")
    refute FullBlocked.running?(@full, @id)
    assert_received :told_to_stop
    assert_receive {:DOWN, ^asked, :process, _pid, _reason}, 5_000
    :ok = FullBlocked.settled(@full, @id)
    assert_received :afterwards
    assert ask(who: "mara") == :stopped
    # Done: nothing to stop
    refute FullBlocked.stop(@full, @id, "ada")
    assert ask() == {:working, 0, true}
    :ok = answer(:chain)
    assert ask(who: "mara") == {:done, :chain, true}
  end

  test "a stop that the logic can't be told ends it all the same", _context do
    assert ask([], stop: fn -> raise "the gateway is away" end) == {:working, 0, true}
    assert FullBlocked.stop(@full, @id, "stu")
    assert ask() == :stopped
    assert ask() == {:working, 0, true}
  end

  test "what waited for it is asked once, after it is done, and a failure of that costs nothing" do
    test = self()
    waited = fn -> send(test, {:afterwards, FullBlocked.running?(@full, @id)}) end
    assert ask([], afterwards: waited) == {:working, 0, true}
    refute_received {:afterwards, _running}
    :ok = answer(:chain)
    assert_received {:afterwards, false}
    assert ask([], afterwards: waited) == {:done, :chain, false}
    refute_received {:afterwards, _running}

    other = %{@boss | name: "Chest B"}
    assert ask([question: other], afterwards: fn -> raise "the state is gone" end) == {:working, 0, true}
    :ok = answer(:other)
    assert ask(question: other) == {:done, :other, false}
  end

  test "without its process nothing is being worked out" do
    refute FullBlocked.running?(:nobody_keeps_lookups_here, @id)
    assert FullBlocked.cancel(:nobody_keeps_lookups_here, @id) == :ok
  end
end
