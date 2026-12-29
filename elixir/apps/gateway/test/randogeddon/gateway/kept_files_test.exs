defmodule Randogeddon.Gateway.KeptFilesTest do
  # The sessions' files in a real PostgreSQL, as the gateway's own role (without TEST_DATABASE_URL left out): kept in
  # parts, put back where the folder lost or changed them, taken over from a folder of before, gone with their session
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
    File.write!(Path.join(dir, "AP_1.apsave"), "a save")
    %{dirs: dirs, dir: dir, files: files}
  end

  defp in_database(id), do: Map.new(SessionFiles.of(id), fn {name, _file} -> {name, SessionFiles.read(id, name)} end)
  defp in_folder(dir, files), do: Map.new(files, fn {name, _bytes} -> {name, File.read!(Path.join(dir, name))} end)

  test "every file but the save is kept, whole and with its hash; one of them anew", s do
    :ok = KeptFiles.keep(s.dirs, @id)
    assert in_database(@id) == s.files

    for {name, bytes} <- s.files do
      hash = :sha256 |> :crypto.hash(bytes) |> Base.encode16(case: :lower)
      assert SessionFiles.of(@id)[name] == %{size: byte_size(bytes), hash: hash}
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

  test "a folder of before is taken over at the start, once and without its save", s do
    :ok = KeptFiles.sync(s.dirs)
    assert in_database(@id) == s.files
    refute capture_log(fn -> KeptFiles.sync(s.dirs) end) =~ @id
  end

  test "the start puts back what is missing or was changed, and leaves the save", s do
    :ok = KeptFiles.keep(s.dirs, @id)
    File.write!(Path.join(s.dir, "AP_1.zip"), "changed")
    File.rm_rf!(Path.join(s.dir, "generation"))
    :ok = KeptFiles.sync(s.dirs)
    assert in_folder(s.dir, s.files) == s.files
    assert File.read!(Path.join(s.dir, "AP_1.apsave")) == "a save"

    # The whole data directory is gone (a new machine with the database restored)
    File.rm_rf!(Path.dirname(s.dir))
    :ok = KeptFiles.sync(s.dirs)
    assert in_folder(s.dir, s.files) == s.files
    assert SessionDirs.ids(s.dirs) == [@id]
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
