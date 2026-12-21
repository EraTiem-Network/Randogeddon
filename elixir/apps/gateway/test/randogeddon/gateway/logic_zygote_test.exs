defmodule Randogeddon.Gateway.LogicZygoteTest do
  # A session's logic forked from its release's logic zygote (archipelago/zygote.py with `--hash-seed 0`, run by
  # python3) with a stand-in for logic_run.py's module: its console a socket of its own, its hash seed the zygote's,
  # its questions and answers as the script's; and a zygote started without that hash seed ends at once
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Models.AvailableRequest
  alias Randogeddon.Core.Models.AvailableSlot
  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Gateway.Logic
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SpoilerStages
  alias Randogeddon.Gateway.SpoilerStages.State
  alias Randogeddon.Gateway.Zygote

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :python
  @moduletag :shared_folder

  @zygote Path.expand("../../../../../../archipelago/zygote.py", __DIR__)

  # logic_run.py's stand-in: its hash seed and how many arguments it was given, its ready line, then one answer for
  # each question, with its number
  @stand_in ~S'''
  import json
  import os
  import sys


  def main():
      print("hash seed " + os.environ.get("PYTHONHASHSEED", "-"), flush=True)
      print("arguments %d" % len(sys.argv), flush=True)
      print("[randogeddon-logic] " + json.dumps({"ready": True, "slots": [1]}), flush=True)
      while True:
          line = sys.stdin.readline()
          if not line:
              return
          question = json.loads(line)
          answer = {"available": {"1": [len(question["slots"])]}, "id": question["id"]}
          print("", flush=True)
          print("[randogeddon-logic] " + json.dumps(answer), flush=True)
  '''

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "archipelago")
    home = Path.join(root, "0.6.8")
    File.mkdir_p!(home)
    File.write!(Path.join(home, "MultiServer.py"), "")
    File.write!(Path.join(home, "logic_run.py"), "")
    File.write!(Path.join(home, "stand_in_logic.py"), @stand_in)
    data = Path.join(tmp, "data")
    dirs = SessionDirs.new(data)
    dir = SessionDirs.dir(dirs, "quick-fox")
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "AP_1.zip"), "")
    :ok = SpoilerStages.save(dirs, "quick-fox", %State{seed: 1, release: "0.6.8"})
    %{root: root, home: home, data: data, temp: Path.join(tmp, "temp")}
  end

  defp zygote_opts(home) do
    [python: "python3", home: home, script: @zygote, kind: :logic, serve: "stand_in_logic", preload: [], user: nil]
  end

  defp await(what, tries \\ 500) do
    cond do
      what.() ->
        :ok

      tries == 0 ->
        flunk("not within the time")

      true ->
        Process.sleep(20)
        await(what, tries - 1)
    end
  end

  test "a logic forked from the logic zygote answers on its socket with the hash seed 0", ctx do
    zygote = start_supervised!({Zygote, [{:version, "0.6.8"} | zygote_opts(ctx.home)]})

    logic =
      start_supervised!(
        {Logic,
         ap_root: ctx.root,
         data_dir: ctx.data,
         spawner: {:zygote, fn "0.6.8" -> zygote end},
         user: nil,
         temp_parent: ctx.temp,
         answer_time: 5_000}
      )

    :ok = Logic.server_running(logic, "quick-fox")
    await(fn -> match?(%LogicProgress{status: :running}, Logic.progress(logic, "quick-fox")) end)
    texts = Enum.map(Logic.log(logic, "quick-fox", 0).lines, & &1.text)
    assert "hash seed 0" in texts, inspect(texts)
    # The seed, its players, its output folder, its number and the spoiler level, after its own name
    assert "arguments 10" in texts, inspect(texts)
    assert Enum.any?(texts, &String.ends_with?(&1, "(forked by the logic zygote)")), inspect(texts)

    two = [%AvailableSlot{slot: 1, items: [], checked: []}, %AvailableSlot{slot: 2, items: [], checked: []}]
    assert Logic.available(logic, "quick-fox", %AvailableRequest{slots: two}).locations == %{1 => [2]}
    assert Logic.available(logic, "quick-fox", %AvailableRequest{slots: tl(two)}).locations == %{1 => [1]}
    # Ended: its fork too
    :ok = Logic.stop(logic, "quick-fox")
    assert %LogicProgress{status: :stopped} = Logic.progress(logic, "quick-fox")
  end

  test "a logic zygote without the hash seed 0 ends at once and says why", ctx do
    # Started by hand with the logic's arguments, but no hash seed in its environment
    args = ["--hash-seed", "0", "--what", "logic"]
    script = Path.join(ctx.home, "no_seed.sh")
    File.write!(script, "unset PYTHONHASHSEED\nexec python3 \"$@\"\n")

    port =
      Port.open({:spawn_executable, System.find_executable("sh")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: [script, @zygote, "--serve", "stand_in_logic" | args],
        cd: ctx.home
      ])

    {output, status} = collect(port, "")
    assert status == 2, output
    assert String.contains?(output, "PYTHONHASHSEED"), output
  end

  defp collect(port, acc) do
    receive do
      {^port, {:data, data}} -> collect(port, acc <> data)
      {^port, {:exit_status, status}} -> {acc, status}
    after
      30_000 -> flunk("the zygote didn't end: " <> acc)
    end
  end
end
