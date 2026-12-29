defmodule Randogeddon.Gateway.KeptFilesTest do
  # The sessions' files in a real PostgreSQL, as the gateway's own role (without TEST_DATABASE_URL left out): kept in
  # parts, put back where the folder lost or changed them, taken over from a folder of before, gone with their session.
  # Of the save the newer one counts, and never a damaged one
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog, only: [capture_log: 1]

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.SessionFiles
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Gateway.KeptFiles
  alias Randogeddon.Gateway.SessionDirs

  @moduletag :database
  @moduletag :linux
  @moduletag :shared_folder
  @moduletag :tmp_dir
  @moduletag :capture_log

  @id "brave-otter"

  setup_all do
    if TestDatabase.url() == "" do
      :ok
    else
      database = TestDatabase.create()
      on_exit(fn -> TestDatabase.drop(database) end)
      {:ok, connect} = DatabaseConfig.connect(TestDatabase.gateway_config(database))
      Repo.put_connect_options(Database.repo_options(connect, 2))
      start_supervised!(Repo)
      :ok
    end
  end

  setup %{tmp_dir: data} do
    Enum.each(Map.keys(SessionFiles.all()), &SessionFiles.delete/1)
    dirs = SessionDirs.new(data, true)
    dir = SessionDirs.dir(dirs, @id)
    File.mkdir_p!(Path.join(dir, "generation/players"))
    # Two parts and a piece of a third
    seed = :crypto.strong_rand_bytes(2 * 1024 * 1024 + 77)

    files = %{
      "AP_1.zip" => seed,
      "room.json" => ~s({"seed_name":"1"}),
      "spoiler.txt" => "Paths:\n",
      "generation/stages.json" => "{}",
      "generation/players/Ada.yaml" => "name: Ada\n",
      # Nothing in it, but there
      "generation/players/Bob.yaml" => ""
    }

    Enum.each(files, fn {name, bytes} -> File.write!(Path.join(dir, name), bytes) end)
    save(dir, "first", 0)
    %{dirs: dirs, dir: dir, files: files}
  end

  @save "AP_1.apsave"

  # MultiServer's save: zlib's, written `minutes` after a fixed time (in the past, as what the gateway writes is newer)
  defp save(dir, what, minutes) do
    path = Path.join(dir, @save)
    File.write!(path, :zlib.compress(what))
    File.touch!(path, 1_700_000_000 + minutes * 60)
  end

  defp saved(bytes) when is_binary(bytes), do: :zlib.uncompress(bytes)
  defp saved(nil), do: nil
  defp save_in_folder(dir), do: dir |> Path.join(@save) |> File.read!() |> saved()
  defp save_in_database, do: @id |> SessionFiles.read(@save) |> saved()

  # Without the save
  defp in_database(id) do
    for {name, %{modified: nil}} <- SessionFiles.of(id), into: %{}, do: {name, SessionFiles.read(id, name)}
  end

  defp in_folder(dir, files), do: Map.new(files, fn {name, _bytes} -> {name, File.read!(Path.join(dir, name))} end)

  test "every file but the save is kept, whole and with its hash; one of them anew", s do
    :ok = KeptFiles.keep(s.dirs, @id)
    assert in_database(@id) == s.files

    for {name, bytes} <- s.files do
      hash = :sha256 |> :crypto.hash(bytes) |> Base.encode16(case: :lower)
      assert SessionFiles.of(@id)[name] == %{size: byte_size(bytes), hash: hash, modified: nil}
    end

    before = SessionFiles.hashes("room.json")
    File.write!(Path.join(s.dir, "room.json"), ~s({"seed_name":"2"}))
    :ok = KeptFiles.keep(s.dirs, @id, ["room.json"])
    assert in_database(@id) == %{s.files | "room.json" => ~s({"seed_name":"2"})}
    assert SessionFiles.hashes("room.json") != before
  end

  test "all or none: where one can't be read, what was kept stays", s do
    :ok = KeptFiles.keep(s.dirs, @id)
    File.write!(Path.join(s.dir, "room.json"), "new")
    log = capture_log(fn -> assert KeptFiles.keep(s.dirs, @id, ["room.json", "missing.txt"]) == :ok end)
    assert log =~ "aren't in the database yet"
    assert in_database(@id) == s.files
  end

  test "a folder of before is taken over at the start, once, its save too", s do
    :ok = KeptFiles.sync(s.dirs)
    assert in_database(@id) == s.files
    assert save_in_database() == "first"
    refute capture_log(fn -> KeptFiles.sync(s.dirs) end) =~ @id
  end

  test "the start puts back what is missing or was changed", s do
    :ok = KeptFiles.sync(s.dirs)
    File.write!(Path.join(s.dir, "AP_1.zip"), "changed")
    File.rm_rf!(Path.join(s.dir, "generation"))
    :ok = KeptFiles.sync(s.dirs)
    assert in_folder(s.dir, s.files) == s.files
    assert save_in_folder(s.dir) == "first"

    # The whole data directory is gone (a new machine with the database restored)
    File.rm_rf!(Path.dirname(s.dir))
    :ok = KeptFiles.sync(s.dirs)
    assert in_folder(s.dir, s.files) == s.files
    assert save_in_folder(s.dir) == "first"
    assert SessionDirs.ids(s.dirs) == [@id]
  end

  test "a save is kept once it changed, and not again", s do
    :ok = KeptFiles.keep(s.dirs, @id)
    :ok = KeptFiles.keep_save(s.dirs, @id)
    assert save_in_database() == "first"
    kept = SessionFiles.of(@id)[@save]
    assert kept.modified == 1_700_000_000_000_000_000

    # The same time and size: not read again
    File.write!(Path.join(s.dir, @save), String.duplicate("x", kept.size))
    File.touch!(Path.join(s.dir, @save), 1_700_000_000)
    refute capture_log(fn -> KeptFiles.keep_save(s.dirs, @id) end) =~ @id

    save(s.dir, "second", 1)
    :ok = KeptFiles.keep_save(s.dirs, @id)
    assert save_in_database() == "second"
    assert in_database(@id) == s.files
  end

  test "a save that is cut off, empty or none doesn't replace the one kept", s do
    :ok = KeptFiles.keep(s.dirs, @id)
    save(s.dir, String.duplicate("a long game ", 1000), 0)
    :ok = KeptFiles.keep_save(s.dirs, @id)
    whole = File.read!(Path.join(s.dir, @save))

    for bad <- [binary_part(whole, 0, byte_size(whole) - 3), "", "no save"] do
      File.write!(Path.join(s.dir, @save), bad)
      assert capture_log(fn -> KeptFiles.keep_save(s.dirs, @id) end) =~ "cut off or damaged"
      # Not started over either: serve.py refuses it
      assert KeptFiles.ready(s.dirs, @id) == :ok
      assert File.read!(Path.join(s.dir, @save)) == bad
      assert SessionFiles.read(@id, @save) == whole
    end
  end

  test "before a start the newer save counts; an older one of the folder is set aside", s do
    :ok = KeptFiles.keep(s.dirs, @id)
    :ok = KeptFiles.ready(s.dirs, @id)
    assert save_in_database() == "first"

    save(s.dir, "played on", 5)
    :ok = KeptFiles.ready(s.dirs, @id)
    assert save_in_database() == "played on"

    save(s.dir, "from a backup", 2)
    :ok = KeptFiles.ready(s.dirs, @id)
    assert save_in_folder(s.dir) == "played on"
    assert s.dir |> Path.join(@save <> ".older") |> File.read!() |> saved() == "from a backup"
    assert save_in_database() == "played on"

    File.rm!(Path.join(s.dir, @save))
    :ok = KeptFiles.ready(s.dirs, @id)
    assert save_in_folder(s.dir) == "played on"
  end

  test "no save anywhere is a new game; one that can't be written back stops the start", s do
    :ok = KeptFiles.keep(s.dirs, @id)
    File.rm!(Path.join(s.dir, @save))
    assert KeptFiles.ready(s.dirs, @id) == :ok
    refute File.exists?(Path.join(s.dir, @save))

    save(s.dir, "first", 0)
    :ok = KeptFiles.keep_save(s.dirs, @id)
    File.rm!(Path.join(s.dir, @save))
    # A folder in its place can't be replaced by a file
    File.mkdir_p!(Path.join([s.dir, @save, "in the way"]))
    assert {:error, why} = KeptFiles.ready(s.dirs, @id)
    assert why =~ "can't be compared"
  end

  test "a file that couldn't be kept is taken at the next start, a second seed isn't", s do
    :ok = KeptFiles.keep(s.dirs, @id, ["AP_1.zip"])
    File.write!(Path.join(s.dir, "AP_2.zip"), "another")
    File.touch!(Path.join(s.dir, "AP_2.zip"), System.os_time(:second) + 100)
    :ok = KeptFiles.sync(s.dirs)
    assert in_database(@id) == s.files
  end

  test "a deleted session's files go, or are kept under another name and never come back as a session", s do
    :ok = KeptFiles.keep(s.dirs, @id)
    assert SessionDirs.remove(s.dirs, @id, false)
    assert [old] = Map.keys(SessionFiles.all())
    assert old =~ ~r"\Aold/brave-otter-\d{8}-\d{6}\z"
    assert in_database(old) == s.files
    assert File.dir?(Path.join(s.dirs.data_dir, old))
    :ok = KeptFiles.sync(s.dirs)
    assert SessionDirs.ids(s.dirs) == []

    File.mkdir_p!(s.dir)
    File.write!(Path.join(s.dir, "AP_1.zip"), "seed")
    :ok = KeptFiles.keep(s.dirs, @id)
    assert SessionDirs.remove(s.dirs, @id, true)
    assert Map.keys(SessionFiles.all()) == [old]
    refute File.exists?(s.dir)
    refute SessionDirs.remove(s.dirs, @id, true)
  end
end
