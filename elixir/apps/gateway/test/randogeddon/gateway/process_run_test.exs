defmodule Randogeddon.Gateway.ProcessRunTest do
  # A process run to its end: its lines, its status, its time limit, an end asked for from elsewhere
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.ProcessRun
  alias Randogeddon.Gateway.ProcessTemp

  @moduletag :linux

  defp collect(line, lines), do: lines ++ [line]

  test "its lines come in order, then its exit status" do
    assert {:ok, %{status: 3, ended: nil, acc: ["one", "two"]}} =
             ProcessRun.run(["sh", "-c", "echo one; echo two; exit 3"], nil, [], &collect/2, start: [user: nil])
  end

  test "it is stopped after its time" do
    assert {:ok, %{ended: :stopped, acc: ["started"]}} =
             ProcessRun.run(["sh", "-c", "echo started; sleep 30"], nil, [], &collect/2,
               start: [user: nil],
               limit: 1_000
             )
  end

  test "an end asked for from elsewhere is its reason, the first one wins" do
    test = self()
    on_start = fn _proc -> send(test, {:started, self()}) end

    run =
      Task.async(fn ->
        ProcessRun.run(["sh", "-c", "sleep 30"], nil, [], &collect/2, start: [user: nil], on_start: on_start)
      end)

    assert_receive {:started, pid}, 5_000
    ProcessRun.end_run(pid, :cancelled)
    ProcessRun.end_run(pid, :yields)
    assert {:ok, %{ended: :cancelled}} = Task.await(run, 5_000)
  end

  test "a program that isn't there ends as the shell ends it" do
    assert {:ok, %{status: 127}} = ProcessRun.run(["no-such-program-here"], nil, [], &collect/2, start: [user: nil])
  end

  @tag :tmp_dir
  @tag :shared_folder
  test "a process's temporary directory is its own and goes after", %{tmp_dir: tmp} do
    assert {:ok, dir} = ProcessTemp.make("generate", parent: tmp, user: nil)
    assert File.dir?(dir)
    assert Path.dirname(dir) == tmp
    assert {:ok, other} = ProcessTemp.make("generate", parent: tmp, user: nil)
    refute other == dir
    assert ProcessTemp.remove(dir) == :ok
    refute File.exists?(dir)
  end

  @tag :shared_folder
  test "a parent given as nil is the default one (the gateway's start passes none to Apworlds)" do
    assert {:ok, dir} = ProcessTemp.make("generate", parent: nil, user: nil)
    assert Path.dirname(dir) == Path.expand(ProcessTemp.default_parent())
    assert ProcessTemp.remove(dir) == :ok
  end
end
