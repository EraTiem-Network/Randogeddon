defmodule Randogeddon.Gateway.SpoilerStagesTest do
  # The spoiler logs completed after their seeds (SpoilerStagesTest.kt, SpoilerRetryTest.kt)
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.Generator
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SpoilerStages
  alias Randogeddon.Gateway.SpoilerStages.State

  defp spoiler(locations, more \\ "") do
    "Archipelago Version 0.6.8  -  Seed: 1\n\nLocations:\n\n" <> Enum.join(locations, "\n") <> "\n\n" <> more
  end

  test "a later level belongs to the seed when it places everything the same" do
    placed = ["Crossroads (Bob-HK): Mantis Claw (Bob-HK)", "1 score (Bob-Yacht): Rancid_Egg (Alice-HK)"]
    seed = spoiler(placed)
    # Another order, and the playthrough and paths after it: the same placements
    level3 = spoiler(Enum.reverse(placed), "Playthrough:\n\n0: {\n  Start\n}\n\nPaths:\n\n  Mantis Claw: ...\n")
    assert SpoilerStages.placements_of(seed) == SpoilerStages.placements_of(level3)
    assert length(SpoilerStages.placements_of(level3)) == 2
    # One item elsewhere: another world
    other = spoiler([hd(placed), "1 score (Bob-Yacht): Dash (Alice-HK)"])
    refute SpoilerStages.placements_of(seed) == SpoilerStages.placements_of(other)
    assert SpoilerStages.placements_of("no spoiler at all") == []
    # Line ends of another system: the same
    assert SpoilerStages.placements_of(String.replace(seed, "\n", "\r\n")) == SpoilerStages.placements_of(seed)
  end

  test "a state is written as the Kotlin gateway reads it" do
    state = %State{seed: 9_007_199_254_740_993, release: "0.6.8", level: 2, apworlds: %{"a.apworld" => "ab"}}
    json = State.to_json(state)
    assert JSON.decode!(json)["seed"] == 9_007_199_254_740_993
    assert State.from_json(json) == {:ok, state}

    assert {:ok, %State{level: 1, apworlds: %{}, stopped: nil, arguments: []}} =
             State.from_json(~s({"seed":1,"release":"0.6.8"}))

    assert {:error, _} = State.from_json(~s({"release":"0.6.8"}))
  end

  describe "with the sessions' folders" do
    @describetag :tmp_dir
    @describetag :linux
    @describetag :shared_folder

    setup %{tmp_dir: tmp} do
      data = Path.join(tmp, "data")
      %{data: data, dirs: SessionDirs.new(data), root: Path.join(tmp, "archipelago")}
    end

    test "the next spoiler to complete is one without its playthrough, then one without its paths", ctx do
      sessions(ctx.data, ["brave-otter", "calm-heron", "quiet-fox", "sunny-owl", "wild-hare"])
      :ok = SpoilerStages.save(ctx.dirs, "brave-otter", state(1, level: 2))
      :ok = SpoilerStages.save(ctx.dirs, "calm-heron", state(2, level: 3))
      :ok = SpoilerStages.save(ctx.dirs, "quiet-fox", state(3, level: 1))
      :ok = SpoilerStages.save(ctx.dirs, "sunny-owl", state(4, level: 1, stopped: "the placements differ"))
      # wild-hare: from before 0.19.3, no state: complete
      assert {"quiet-fox", _} = SpoilerStages.next(ctx.dirs)
      # One that runs already isn't the next
      assert {"brave-otter", _} = SpoilerStages.next(ctx.dirs, ["quiet-fox"])
      level_up(ctx.dirs, "quiet-fox", 2)
      assert {"brave-otter", _} = SpoilerStages.next(ctx.dirs)
      level_up(ctx.dirs, "brave-otter", 3)
      assert {"quiet-fox", _} = SpoilerStages.next(ctx.dirs)
      level_up(ctx.dirs, "quiet-fox", 3)
      assert SpoilerStages.next(ctx.dirs) == nil
      assert SpoilerStages.read(ctx.dirs, "wild-hare") == nil
      assert SpoilerStages.read(ctx.dirs, "sunny-owl").seed == 4
    end

    test "a state is read again when its file changed, and is gone with it", ctx do
      sessions(ctx.data, ["brave-otter"])
      :ok = SpoilerStages.save(ctx.dirs, "brave-otter", state(1, level: 1))
      assert SpoilerStages.read(ctx.dirs, "brave-otter").level == 1
      # Written by another (a gateway before this one, or another user of the same files)
      other = SessionDirs.new(ctx.data)
      :ok = SpoilerStages.save(other, "brave-otter", state(1, level: 2, stopped: "it took too long"))
      assert SpoilerStages.read(ctx.dirs, "brave-otter").stopped == "it took too long"
      :ok = SpoilerStages.save(ctx.dirs, "brave-otter", state(1, level: 3))
      assert SpoilerStages.read(ctx.dirs, "brave-otter").level == 3
      File.rm!(Path.join(SessionDirs.generation_dir(ctx.dirs, "brave-otter"), SpoilerStages.file_name()))
      assert SpoilerStages.read(ctx.dirs, "brave-otter") == nil
    end

    test "a stopped spoiler log is tried again from its level, one that goes on or is complete isn't", ctx do
      File.mkdir_p!(Path.join(ctx.root, "0.6.8"))
      File.write!(Path.join(ctx.root, "0.6.8/MultiServer.py"), "")

      generator =
        start_supervised!(
          {Generator,
           ap_root: ctx.root,
           data_dir: ctx.data,
           python: "sh",
           user: nil,
           temp_parent: Path.join(ctx.tmp_dir, "temp"),
           at_once: 1,
           look_every: 600_000}
        )

      sessions(ctx.data, ["brave-otter", "calm-heron", "quiet-fox"])
      stopped = "Generate.py ended with exit code 1 (see its log)"
      :ok = SpoilerStages.save(ctx.dirs, "brave-otter", state(1, level: 1, stopped: stopped))
      :ok = SpoilerStages.save(ctx.dirs, "calm-heron", state(2, level: 3))
      :ok = SpoilerStages.save(ctx.dirs, "quiet-fox", state(3, level: 2))
      # Stopped: not among the ones to complete
      assert {"quiet-fox", _} = SpoilerStages.next(ctx.dirs)
      assert Generator.spoiler(generator, "brave-otter").stopped == stopped

      assert Generator.retry_spoiler(generator, "brave-otter")
      assert Generator.spoiler(generator, "brave-otter").stopped == nil
      assert SpoilerStages.read(ctx.dirs, "brave-otter").level == 1
      assert {"brave-otter", _} = SpoilerStages.next(ctx.dirs)
      # Nothing to try again: it goes on, it is complete, there is none
      refute Generator.retry_spoiler(generator, "brave-otter")
      refute Generator.retry_spoiler(generator, "quiet-fox")
      refute Generator.retry_spoiler(generator, "calm-heron")
      refute Generator.retry_spoiler(generator, "no-such-one")
      # A complete one, or none, has no progress to tell
      assert Generator.spoiler(generator, "calm-heron") == nil
      assert Generator.spoiler(generator, "Not An ID") == nil
    end
  end

  defp sessions(data, ids) do
    for id <- ids do
      File.mkdir_p!(Path.join(data, "sessions/#{id}"))
      File.write!(Path.join(data, "sessions/#{id}/AP_#{id}.zip"), "")
    end
  end

  defp state(seed, fields), do: struct!(State, [seed: seed, release: "0.6.8"] ++ fields)

  defp level_up(dirs, id, level) do
    :ok = SpoilerStages.save(dirs, id, %{SpoilerStages.read(dirs, id) | level: level})
  end
end
