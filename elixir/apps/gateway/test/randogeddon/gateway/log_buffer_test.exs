defmodule Randogeddon.Gateway.LogBufferTest do
  # A game server's log for the panel (LogBufferTest.kt, and GameServerTest.kt's last test)
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.LogBuffer

  defp texts(%{lines: lines}), do: Enum.map(lines, & &1.text)
  defp numbers(%{lines: lines}), do: Enum.map(lines, & &1.n)

  test "the log hands out only new lines" do
    log = Enum.reduce(["a", "b", "c", "d"], LogBuffer.new(3), &LogBuffer.add(&2, &1))
    assert texts(LogBuffer.since(log, 0)) == ["b", "c", "d"]
    after_d = LogBuffer.since(log, 0).last
    log = LogBuffer.add(log, "e")
    assert texts(LogBuffer.since(log, after_d)) == ["e"]
    assert LogBuffer.since(log, after_d).last == 5
  end

  test "a big log goes out a part at a time, and only its last lines are kept" do
    log = Enum.reduce(1..7, LogBuffer.new(5), &LogBuffer.add(&2, "line #{&1}"))
    # The first two are gone; numbers go on
    assert Enum.map(LogBuffer.all(log), & &1.n) == Enum.to_list(3..7)

    first = LogBuffer.since(log, 0, 2)
    assert texts(first) == ["line 3", "line 4"]
    assert first.last == 4
    rest = LogBuffer.since(log, first.last, 2)
    assert texts(rest) == ["line 5", "line 6"]
    finish = LogBuffer.since(log, rest.last, 2)
    assert texts(finish) == ["line 7"]
    assert finish.last == 7
    assert LogBuffer.since(log, finish.last, 2).lines == []

    # Asked from before the first kept one, or from beyond the last
    assert numbers(LogBuffer.since(log, 1)) == Enum.to_list(3..7)
    assert LogBuffer.since(log, 99).lines == []
  end

  test "each line has its time" do
    before = System.system_time(:millisecond)
    [line] = LogBuffer.all(LogBuffer.add(LogBuffer.new(1), "x"))
    assert line.ts >= before and line.n == 1
  end
end
