defmodule Randogeddon.Gateway.SeedFilesTest do
  # A session's files by their names, its newest seed, the copies of a save serve.py couldn't read and the seed's name
  # in room.json (SeedFiles.kt; the broken saves as GameServerTest.kt prunes them)
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.SeedFiles

  test "a seed and its name by its file name" do
    assert SeedFiles.seed_name_of("/data/sessions/brave-otter/AP_7213.zip") == "7213"
    assert SeedFiles.seed_name_of("AP_7213.archipelago") == "7213"
    assert SeedFiles.seed_name_of("custom.zip") == "custom"
    assert SeedFiles.seed?("AP_7213.zip") and SeedFiles.seed?("x.archipelago")
    refute SeedFiles.seed?("other.zip") or SeedFiles.seed?("AP_7213.apsave")
  end

  test "a save's files, and the slot a file of the seed belongs to" do
    for name <- ["AP_1.apsave", "AP_1.apsave.bak", "AP_1.apsave.tmp", "AP_1.apsave.broken-20260101-000000"] do
      assert SeedFiles.save_file?(name), name
    end

    refute SeedFiles.save_file?("AP_1.zip") or SeedFiles.save_file?("AP_1.apsave.broken-")

    assert SeedFiles.slot_of("AP_111_P3_Alice-SM.apsm") == 3
    assert SeedFiles.slot_of("AP-111-P2-Carol_0.6.8.zip") == 2
    assert SeedFiles.slot_of("AP_111_P012_Dan.apz5") == 12

    for name <- [
          "AP_111_P0_Server.apbp",
          "AP_111_P3_Alice_Spoiler.apsm",
          "AP_111_P3_Alice.txt",
          "AP_111.archipelago",
          "sub/AP_111_P1_Bob.apbp",
          "AP_111_P1_..apbp",
          "AP_111_P99999999999_Big.apbp",
          "AP_111_P1_Bob"
        ] do
      assert SeedFiles.slot_of(name) == nil, name
    end
  end

  describe "in a session's directory" do
    @describetag :tmp_dir
    @describetag :linux
    @describetag :shared_folder

    test "the newest seed, only a regular file", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "AP_1.zip"), "older")
      File.touch!(Path.join(dir, "AP_1.zip"), 1_000_000)
      File.write!(Path.join(dir, "AP_2.zip"), "newer")
      File.touch!(Path.join(dir, "AP_2.zip"), 2_000_000)
      File.write!(Path.join(dir, "room.json"), "{}")
      assert SeedFiles.newest_seed(dir) == Path.join(dir, "AP_2.zip")
      assert SeedFiles.newest_seed(Path.join(dir, "missing")) == nil
    end

    test "only a few copies of saves serve.py couldn't read stay: the newest", %{tmp_dir: dir} do
      for i <- 1..5 do
        copy = Path.join(dir, "AP_1.apsave.broken-2026010#{i}-000000")
        File.write!(copy, "")
        File.touch!(copy, 1_000_000 * i)
      end

      File.write!(Path.join(dir, "AP_1.apsave"), "save")
      assert MapSet.size(SeedFiles.broken_saves(dir)) == 5
      assert SeedFiles.prune_broken_saves(dir) == :ok
      copies = SeedFiles.broken_saves(dir)
      assert MapSet.size(copies) == SeedFiles.broken_saves_kept()
      refute "AP_1.apsave.broken-20260101-000000" in copies
      assert "AP_1.apsave.broken-20260105-000000" in copies
      assert File.exists?(Path.join(dir, "AP_1.apsave"))
    end

    test "the seed's name in room.json", %{tmp_dir: dir} do
      room = Path.join(dir, "room.json")
      File.write!(room, ~s({"seed_name": "7213", "slots": []}))
      assert SeedFiles.read_seed_name(room) == "7213"
      File.write!(room, ~s({"seed_name": 7213}))
      assert SeedFiles.read_seed_name(room) == "7213"
      File.write!(room, ~s({"slots": []}))
      assert SeedFiles.read_seed_name(room) == nil
      File.write!(room, "not json")
      assert SeedFiles.read_seed_name(room) == nil
      assert SeedFiles.read_seed_name(Path.join(dir, "missing.json")) == nil
    end
  end
end
