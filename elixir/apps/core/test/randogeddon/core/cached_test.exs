defmodule Randogeddon.Core.CachedTest do
  # The settings' 30 s cache (Cached.kt), on a clock of the test's
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Cached

  setup do
    clock = start_supervised!({Agent, fn -> 1_000_000 end})
    loads = :counters.new(1, [])
    %{clock: clock, now: fn -> Agent.get(clock, & &1) end, loads: loads}
  end

  defp advance(clock, ms), do: Agent.update(clock, &(&1 + ms))

  test "a value is kept until it is older than its age", %{clock: clock, now: now, loads: loads} do
    load = fn ->
      :counters.add(loads, 1, 1)
      :counters.get(loads, 1)
    end

    cached = start_supervised!({Cached, max_age: 30_000, load: load, clock: now})
    assert Cached.get(cached) == 1
    advance(clock, 29_999)
    assert Cached.get(cached) == 1
    advance(clock, 1)
    assert Cached.get(cached) == 2
    assert :counters.get(loads, 1) == 2
  end

  test "callers at the same time share one load", %{now: now, loads: loads} do
    load = fn ->
      :counters.add(loads, 1, 1)

      receive do
        :release -> "value"
      end
    end

    cached = start_supervised!({Cached, max_age: 30_000, load: load, clock: now})
    waiting = for _ <- 1..5, do: Task.async(fn -> Cached.get(cached) end)
    # The first call is loading (the others wait behind it) once its count is there
    wait_until(fn -> :counters.get(loads, 1) == 1 end)
    send(cached, :release)
    assert Task.await_many(waiting) == List.duplicate("value", 5)
    assert :counters.get(loads, 1) == 1
  end

  test "a failed load is not kept", %{now: now} do
    answers = start_supervised!(Supervisor.child_spec({Agent, fn -> [:fail, 7] end}, id: :answers))

    load = fn ->
      case Agent.get_and_update(answers, fn [answer | rest] -> {answer, rest} end) do
        :fail -> raise "no database"
        answer -> answer
      end
    end

    cached = start_supervised!({Cached, max_age: 30_000, load: load, clock: now})
    assert_raise RuntimeError, "no database", fn -> Cached.get(cached) end
    assert Cached.get(cached) == 7
  end

  defp wait_until(condition) do
    if condition.() do
      :ok
    else
      Process.sleep(5)
      wait_until(condition)
    end
  end
end
