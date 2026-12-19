defmodule Randogeddon.Gateway.SessionDirsTest do
  # The sessions' files: each in its directory, its seed, the slots' files and the spoiler log from its zip, its
  # removal and the move from the layout of before (SessionDirsTest.kt)
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SessionFile

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder

  setup %{tmp_dir: data}, do: %{data: data, dirs: SessionDirs.new(data)}

  # A seed zip with its multidata, a spoiler log (unless nil) and the extra entries, its save and its room.json
  defp seed(dir, name, spoiler \\ "Playthrough:\n", extra \\ []) do
    File.mkdir_p!(dir)
    spoilers = if spoiler, do: [{~c"AP_#{name}_Spoiler.txt", spoiler}], else: []
    entries = [{~c"AP_#{name}.archipelago", ""} | spoilers] ++ Enum.map(extra, fn {n, c} -> {to_charlist(n), c} end)
    {:ok, _} = :zip.create(to_charlist(Path.join(dir, "AP_#{name}.zip")), entries)
    File.touch!(Path.join(dir, "AP_#{name}.apsave"))
    File.write!(Path.join(dir, "room.json"), ~s({"seed_name": "#{name}"}))
  end

  defp text(file) do
    {:ok, text} = SessionFile.text(file)
    text
  end

  test "each session has its directory and seed, named by its ID", %{data: data, dirs: dirs} do
    seed(Path.join(data, "sessions/brave-otter"), "111")
    File.mkdir_p!(Path.join(data, "sessions/friday-chaos"))
    # Not a session: no valid ID
    File.mkdir_p!(Path.join(data, "sessions/Not_An_Id"))
    assert SessionDirs.ids(dirs) == ["brave-otter", "friday-chaos"]
    assert Path.basename(SessionDirs.seed(dirs, "brave-otter")) == "AP_111.zip"
    assert SessionDirs.seed(dirs, "friday-chaos") == nil
    assert SessionDirs.seed(dirs, "../brave-otter") == nil
    assert_raise ArgumentError, fn -> SessionDirs.dir(dirs, "..") end
  end

  test "the slots' files are their patches and mods, never the multidata, a spoiler or text", ctx do
    %{data: data, dirs: dirs} = ctx

    extra = [
      {"AP_111_P3_Alice-SM.apsm", "patch"},
      {"AP_111_P1_Bob_LttP.aplttp", "lttp"},
      {"AP-111-P2-Carol_0.6.8.zip", "factorio mod"},
      # Spoilers and readable text of a slot show the way
      {"AP_111_P3_Alice-SM_Spoiler.txt", "where everything is"},
      {"AP_111_P1_Bob_hints.txt", "hints"},
      {"AP_111_P1_Bob.html", "<html>"},
      {"AP_111_P2_Carol_spoiler.json", "{}"},
      # No slot, or a path
      {"AP_111_options.yaml", "x"},
      {"sub/AP_111_P1_Bob.apbp", "nested"},
      {"AP_111_P0_Server.apbp", "nobody"}
    ]

    seed(Path.join(data, "sessions/brave-otter"), "111", "Playthrough:\n", extra)
    assert {:ok, files} = SessionDirs.slot_files(dirs, "brave-otter")

    assert Enum.map(files, &{&1.slot, &1.name}) == [
             {1, "AP_111_P1_Bob_LttP.aplttp"},
             {2, "AP-111-P2-Carol_0.6.8.zip"},
             {3, "AP_111_P3_Alice-SM.apsm"}
           ]

    assert Enum.find(files, &(&1.slot == 3)).size == 5
    assert {:ok, patch} = SessionDirs.slot_file(dirs, "brave-otter", "AP_111_P3_Alice-SM.apsm")
    assert text(patch) == "patch"
    # Handed out as it is read
    assert {:ok, mod} = SessionDirs.slot_file(dirs, "brave-otter", "AP-111-P2-Carol_0.6.8.zip")
    parent = self()
    assert SessionFile.copy_to(mod, &send(parent, {:piece, &1})) == :ok
    assert_received {:piece, "factorio mod"}
    # Only what the list offers
    for name <- [
          "AP_111_P3_Alice-SM_Spoiler.txt",
          "AP_111.archipelago",
          "sub/AP_111_P1_Bob.apbp",
          "../AP_111_P3_Alice-SM.apsm",
          "AP_111_P9_Nobody.apsm"
        ] do
      assert SessionDirs.slot_file(dirs, "brave-otter", name) == :none, name
    end

    assert SessionDirs.slot_files(dirs, "nobody-here") == {:ok, []}
  end

  test "the spoiler log comes from the session's seed zip", %{data: data, dirs: dirs} do
    seed(Path.join(data, "sessions/brave-otter"), "111", "Playthrough:\n\n0: {\n}\n")
    seed(Path.join(data, "sessions/quiet-fox"), "222", nil)
    assert SessionDirs.spoiler(dirs, "brave-otter") == {:ok, "Playthrough:\n\n0: {\n}\n"}
    assert SessionDirs.spoiler(dirs, "quiet-fox") == :none
    assert SessionDirs.spoiler(dirs, "nobody-here") == :none
    assert SessionDirs.spoiler_log(dirs, "quiet-fox") == :none
    # One completed later is handed out instead
    File.write!(SessionDirs.spoiler_file(dirs, "brave-otter"), "Playthrough:\n\n1: {\n}\n")
    assert {:ok, log} = SessionDirs.spoiler_log(dirs, "brave-otter")
    parent = self()
    assert SessionFile.copy_to(log, &send(parent, {:piece, &1})) == :ok
    assert_received {:piece, "Playthrough:\n\n1: {\n}\n"}
    assert Path.basename(SessionDirs.generation_dir(dirs, "brave-otter")) == "generation"
  end

  test "large entries are inflated in pieces, stored ones read in pieces", %{data: data, dirs: dirs} do
    # Text that compresses well (more than a piece from one piece) and bytes that don't
    text = Enum.map_join(1..200_000, "\n", &"line #{&1}: a check found, an item sent")
    noise = :crypto.strong_rand_bytes(700_000)
    seed(Path.join(data, "sessions/brave-otter"), "111", text, [{"AP_111_P1_Bob.zip", noise}])

    parent = self()
    assert {:ok, log} = SessionDirs.spoiler_log(dirs, "brave-otter")
    assert SessionFile.copy_to(log, &send(parent, {:piece, &1})) == :ok
    pieces = collect([])
    assert IO.iodata_to_binary(pieces) == text
    assert length(pieces) > 1

    assert {:ok, mod} = SessionDirs.slot_file(dirs, "brave-otter", "AP_111_P1_Bob.zip")
    assert SessionFile.copy_to(mod, &send(parent, {:piece, &1})) == :ok
    pieces = collect([])
    assert IO.iodata_to_binary(pieces) == noise
    assert length(pieces) > 1
  end

  defp collect(acc) do
    receive do
      {:piece, piece} -> collect([piece | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  test "a seed zip that is a link or no zip is none", %{data: data, dirs: dirs} do
    session = Path.join(data, "sessions/brave-otter")
    seed(Path.join(data, "elsewhere"), "111")
    File.mkdir_p!(session)
    File.ln_s!(Path.join(data, "elsewhere/AP_111.zip"), Path.join(session, "AP_111.zip"))
    assert SessionDirs.seed(dirs, "brave-otter") == nil
    assert SessionDirs.slot_files(dirs, "brave-otter") == {:ok, []}
    File.rm!(Path.join(session, "AP_111.zip"))
    File.write!(Path.join(session, "AP_222.zip"), "not a zip")
    assert SessionDirs.slot_files(dirs, "brave-otter") == {:error, :bad_zip}
  end

  test "a removed session goes to old, or for good", %{data: data, dirs: dirs} do
    seed(Path.join(data, "sessions/brave-otter"), "111")
    seed(Path.join(data, "sessions/quiet-fox"), "222")
    assert SessionDirs.remove(dirs, "brave-otter", false)
    refute File.exists?(Path.join(data, "sessions/brave-otter"))
    [old] = File.ls!(Path.join(data, "old"))
    assert String.starts_with?(old, "brave-otter-") and File.exists?(Path.join([data, "old", old, "AP_111.apsave"]))
    assert SessionDirs.remove(dirs, "quiet-fox", true)
    refute File.exists?(Path.join(data, "sessions/quiet-fox"))
    refute SessionDirs.remove(dirs, "quiet-fox", true)
    refute SessionDirs.remove(dirs, "..", true)
  end

  test "the files of one session at a time move into the session directories, once", %{data: data, dirs: dirs} do
    # The current seed in the data directory itself, with session.yaml; a finished one archived by its seed
    seed(data, "111")
    File.write!(Path.join(data, "session.yaml"), "people: {}")
    seed(Path.join(data, "sessions/222"), "222")
    File.mkdir_p!(Path.join(data, "apworlds/0.6.8"))
    ids = %{"111" => "s-111", "222" => "friday-chaos"}
    assert SessionDirs.migrate(dirs, &Map.fetch!(ids, &1)) == :ok

    assert SessionDirs.ids(dirs) == ["friday-chaos", "s-111"]
    assert File.exists?(Path.join(data, "sessions/s-111/AP_111.apsave"))
    assert File.read!(Path.join(data, "sessions/s-111/room.json")) == ~s({"seed_name": "111"})
    assert File.exists?(Path.join(data, "sessions/friday-chaos/AP_222.zip"))
    refute File.exists?(Path.join(data, "AP_111.zip")) or File.exists?(Path.join(data, "sessions/222"))
    assert File.exists?(Path.join(data, "old/session.yaml"))
    # The apworld library stays where it is
    assert File.exists?(Path.join(data, "apworlds/0.6.8"))
    # Nothing left to do the next time
    assert SessionDirs.migrate(dirs, fn seed -> flunk("not asked: #{seed}") end) == :ok
  end
end
