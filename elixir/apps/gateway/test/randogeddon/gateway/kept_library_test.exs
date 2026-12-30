defmodule Randogeddon.Gateway.KeptLibraryTest do
  # The uploaded APWorlds and tracker packs in a real PostgreSQL, as the gateway's own role (without TEST_DATABASE_URL
  # left out): in it after each change, put back where the folder lost or changed them, taken over from one of before
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog, only: [capture_log: 1]

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Models.ApworldRemoval
  alias Randogeddon.Core.Models.ApworldTry
  alias Randogeddon.Core.Models.ApworldUpload
  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Core.Models.TrackerPackSetting
  alias Randogeddon.Core.Models.TrackerPackUpload
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.LibraryFiles
  alias Randogeddon.Core.Stores.PreparedPacks
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Gateway.Apworlds
  alias Randogeddon.Gateway.KeptLibrary
  alias Randogeddon.Gateway.PackFiles
  alias Randogeddon.Gateway.PackFolder
  alias Randogeddon.Gateway.Test.ApworldFiles
  alias Randogeddon.Gateway.TrackerPacks

  @moduletag :database
  @moduletag :linux
  @moduletag :shared_folder
  @moduletag :tmp_dir
  @moduletag :capture_log

  # One game per APWorld in custom_worlds/; `broken*` doesn't load
  @list_games ~S"""
  games='{"game":"Hollow Knight","module":"worlds.hk"}'; failed=''
  for f in custom_worlds/*.apworld; do
    [ -e "$f" ] || continue; n=$(basename "$f")
    case "$n" in broken*) failed='{"name":"broken","reason":"cannot import"}';;
      *) games="$games,{\"game\":\"${n%.apworld}\",\"apworld\":\"$n\"}";; esac
  done
  echo "{\"games\":[$games],\"failed\":[$failed]}" > "$1"
  """

  setup_all do
    if TestDatabase.url() == "" do
      :ok
    else
      database = TestDatabase.create()
      on_exit(fn -> TestDatabase.drop(database) end)
      {:ok, connect} = DatabaseConfig.connect(TestDatabase.gateway_config(database))
      Repo.put_connect_options(Database.repo_options(connect, 2))
      start_supervised!(Repo)
      %{run: database.name}
    end
  end

  setup %{tmp_dir: tmp} do
    for parent <- ["apworlds", "trackerpacks"], {folder, _files} <- LibraryFiles.all(parent) do
      LibraryFiles.delete("#{parent}/#{folder}")
    end

    for {id, _hash} <- PreparedPacks.heads(), do: PreparedPacks.delete(id)

    root = Path.join(tmp, "archipelago")

    for version <- ["0.6.8", "0.6.7"] do
      home = Path.join(root, version)
      File.mkdir_p!(home)
      File.write!(Path.join(home, "MultiServer.py"), "")
      File.write!(Path.join(home, "list_games.py"), @list_games)
    end

    library = Path.join(tmp, "data/apworlds")
    packs = Path.join(tmp, "data/trackerpacks")

    options = [
      ap_root: root,
      library: library,
      python: "sh",
      user: nil,
      temp_parent: Path.join(tmp, "temp"),
      kept: true
    ]

    %{root: root, library: library, packs: packs, apworlds: start_supervised!({Apworlds, options})}
  end

  # Another state of the tables for the time of `fun`: the database refuses the changes
  defp refusing(s, fun) do
    :ok = TestDatabase.run_script(s.run, "ALTER TABLE library_files RENAME TO away")

    try do
      fun.()
    after
      :ok = TestDatabase.run_script(s.run, "ALTER TABLE away RENAME TO library_files")
    end
  end

  # ------------------------------------------------------------------------------------------------- the APWorlds

  # Bigger than one part
  defp world(name),
    do: ApworldFiles.zip([{"#{name}/__init__.py", ""}, {"#{name}/data", :crypto.strong_rand_bytes(1_200_000)}])

  defp upload(s, files, opts \\ []) do
    files = for {name, bytes} <- files, do: %{file_name: "#{name}.apworld", base64: Base.encode64(bytes)}
    upload = %ApworldUpload{release: "0.6.8", files: files, replace: Keyword.get(opts, :replace, false)}
    {:ok, answer} = Apworlds.upload(s.apworlds, upload)
    Enum.map(answer.results, & &1.error)
  end

  defp apworlds_in_database do
    for {release, files} <- LibraryFiles.all("apworlds"), {name, _file} <- files, into: %{} do
      {"#{release}/#{name}", LibraryFiles.read("apworlds/#{release}", name)}
    end
  end

  defp apworlds_in_folder(s) do
    for path <- Path.wildcard(Path.join(s.library, "*/*")), into: %{} do
      {Path.relative_to(path, s.library), File.read!(path)}
    end
  end

  test "an upload, a try and a removal are in the database, a refused file isn't", s do
    celeste = world("celeste")
    assert upload(s, [{"celeste", celeste}, {"broken", world("broken")}]) == [nil, "cannot import"]
    assert apworlds_in_database() == %{"0.6.8/celeste.apworld" => celeste}

    newer = world("celeste")
    assert upload(s, [{"celeste", newer}], replace: true) == [nil]
    request = %ApworldTry{release: "0.6.7", from: "0.6.8", file: "celeste.apworld"}
    assert {:ok, %{error: nil}} = Apworlds.try_with(s.apworlds, request)
    tried = %{"0.6.7/celeste.apworld" => newer, "0.6.7/celeste.apworld.from" => "0.6.8"}
    assert apworlds_in_database() == Map.put(tried, "0.6.8/celeste.apworld", newer)
    assert apworlds_in_folder(s) == apworlds_in_database()

    :ok = Apworlds.remove(s.apworlds, %ApworldRemoval{release: "0.6.7", files: ["celeste.apworld"]})
    assert apworlds_in_database() == %{"0.6.8/celeste.apworld" => newer}
    assert apworlds_in_folder(s) == apworlds_in_database()
  end

  test "without the database nothing changes, and the answer says why", s do
    celeste = world("celeste")
    assert upload(s, [{"celeste", celeste}]) == [nil]

    refusing(s, fn ->
      assert [why, _why] = upload(s, [{"celeste", world("celeste")}, {"yacht", world("yacht")}], replace: true)
      assert why =~ "the database didn't take it"
      removal = %ApworldRemoval{release: "0.6.8", files: ["celeste.apworld"]}
      assert {:error, "celeste.apworld can't be removed: " <> _why} = Apworlds.remove(s.apworlds, removal)
      assert capture_log(fn -> Apworlds.sync_all(s.apworlds) end) =~ "can't be compared with the database"
    end)

    assert apworlds_in_folder(s) == %{"0.6.8/celeste.apworld" => celeste}
    assert apworlds_in_database() == apworlds_in_folder(s)
    {:ok, release} = Apworlds.release(s.apworlds, "0.6.8")
    assert "celeste" in Enum.map(release.games, & &1.game)
    refute "yacht" in Enum.map(release.games, & &1.game)
  end

  test "a library of before is taken over, a lost or changed one put back, custom_worlds too", s do
    files = %{"celeste.apworld" => world("celeste"), "yacht.apworld" => "zip", "yacht.apworld.from" => "0.6.7"}
    folder = Path.join(s.library, "0.6.8")
    File.mkdir_p!(folder)
    Enum.each(files, fn {name, bytes} -> File.write!(Path.join(folder, name), bytes) end)
    File.write!(Path.join(folder, "notes.txt"), "not one")
    :ok = Apworlds.sync_all(s.apworlds)
    whole = Map.new(files, fn {name, bytes} -> {"0.6.8/#{name}", bytes} end)
    assert apworlds_in_database() == whole
    # Again: nothing is written
    File.touch!(Path.join(folder, "celeste.apworld"), 1_700_000_000)
    :ok = Apworlds.sync_all(s.apworlds)
    assert File.stat!(Path.join(folder, "celeste.apworld"), time: :posix).mtime == 1_700_000_000

    File.write!(Path.join(folder, "celeste.apworld"), "changed")
    File.rm!(Path.join(folder, "yacht.apworld"))
    :ok = Apworlds.sync_all(s.apworlds)
    assert apworlds_in_folder(s) == Map.put(whole, "0.6.8/notes.txt", "not one")
    File.rm_rf!(s.library)
    :ok = Apworlds.sync_all(s.apworlds)
    assert apworlds_in_folder(s) == whole
    placed = Path.join(s.root, "0.6.8/custom_worlds")
    assert File.read!(Path.join(placed, "celeste.apworld")) == files["celeste.apworld"]
    assert Enum.sort(File.ls!(placed)) == ["celeste.apworld", "yacht.apworld"]
  end

  # --------------------------------------------------------------------------------------------- the tracker packs

  defp start_packs(s, opts \\ []) do
    games = Keyword.get(opts, :games, ["Meadow Quest"])

    options = [
      dir: s.packs,
      games: fn -> %{release: "0.6.8", games: games, problem: nil} end,
      locations: fn _game -> {:ok, %{"Bucket" => 1, "Fish" => 2}} end,
      clock: fn -> 1_000 end,
      kept: Keyword.get(opts, :kept, true),
      refresh_at_start: Keyword.get(opts, :start, false)
    ]

    id = System.unique_integer()
    start_supervised!(Supervisor.child_spec({TrackerPacks, options}, id: id))
  end

  # The gateway's start: brought together, then prepared, before the list
  defp started(s, opts \\ []) do
    TrackerPacks.list(start_packs(s, [start: true] ++ opts)).packs
  end

  defp meadow(version) do
    PackFiles.zip([
      {"manifest.json",
       ~s({"name": "Meadow", "game_name": "meadow quest", "package_uid": "meadow", "package_version": "#{version}"})},
      {"scripts/init.lua", ~s{Tracker:AddMaps("maps.json") Tracker:AddLocations("locations.json")}},
      {"maps.json", ~s([{"name": "Overworld", "img": "overworld.png"}])},
      {"locations.json",
       ~s([{"name": "Well", "sections": [{"name": "Bucket"}], "map_locations": [{"map": "Overworld", "x": 1, "y": 2}]}])},
      {"overworld.png", PackFiles.png(64, 48)}
    ])
  end

  defp take(packs, version, replace \\ false) do
    upload = %TrackerPackUpload{file_name: "m.zip", base64: Base.encode64(meadow(version)), replace: replace}
    TrackerPacks.upload(packs, upload)
  end

  defp use_pack(packs, id, game, in_use),
    do: TrackerPacks.set(packs, id, %TrackerPackSetting{game: game, variant: nil, in_use: in_use})

  defp uses(packs), do: Map.new(packs, &{&1.id, {&1.game, &1.in_use}})
  defp ids_in_database, do: "trackerpacks" |> LibraryFiles.all() |> Map.keys() |> Enum.sort()

  # Everything of the packs' folders but the stamps: the images' names are their hashes
  defp folder(s) do
    for path <- Path.wildcard(Path.join(s.packs, "**")), File.regular?(path), into: %{} do
      {Path.relative_to(path, s.packs), File.read!(path)}
    end
  end

  # What the tracker has of the packs, as their folders have it
  defp given do
    for {id, _hash} <- PreparedPacks.heads(), json = PreparedPacks.json(id), into: %{} do
      {:ok, %{maps: maps}} = PreparedPack.from_json(json)
      {id, {json, for(map <- maps, do: {map.image, PreparedPacks.image(id, map.image)})}}
    end
  end

  defp in_folder(s) do
    for id <- PackFolder.ids(s.packs), into: %{} do
      maps =
        for path <- Path.wildcard(Path.join(s.packs, "#{id}/maps/*")),
            do: {"maps/#{Path.basename(path)}", File.read!(path)}

      {id, {File.read!(Path.join(s.packs, "#{id}/pack.json")), maps}}
    end
  end

  test "the tracker has every pack as its folder has it, after each change and each start", s do
    packs = start_packs(s)
    take(packs, "1")
    take(packs, "2")
    assert map_size(given()) == 2
    assert given() == in_folder(s)
    {:ok, _list} = use_pack(packs, "meadow-1", "Meadow Quest", true)
    {:ok, _list} = use_pack(packs, "meadow-2", "Meadow Quest", true)
    assert given() == in_folder(s)

    # A database without them (one of before 0.27.6, a restored dump), and with one nobody has
    for id <- ["meadow-1", "meadow-2"], do: :ok = PreparedPacks.delete(id)
    :ok = PreparedPacks.put("gone-1", "{}", %{})
    :ok = KeptLibrary.sync_packs(s.packs)
    assert Map.keys(given()) == ["meadow-1", "meadow-2"]
    assert given() == in_folder(s)

    {:ok, _list} = TrackerPacks.delete(packs, "meadow-1")
    assert Map.keys(given()) == ["meadow-2"]
    # Prepared again from the zip: given again
    :ok = PreparedPacks.delete("meadow-2")
    File.rm_rf!(s.packs)
    started(s)
    assert given() == in_folder(s)
    assert map_size(given()) == 1
  end

  test "packs put back from the database are the same again, their images made from their zips", s do
    packs = start_packs(s)
    assert take(packs, "1").error == nil
    assert take(packs, "2").error == nil
    {:ok, _list} = use_pack(packs, "meadow-1", "Meadow Quest", true)
    # Takes the first one out of use, there too
    {:ok, _list} = use_pack(packs, "meadow-2", "Meadow Quest", true)
    before = folder(s)
    assert LibraryFiles.read("trackerpacks/meadow-2", "pack.zip") == meadow("2")
    assert map_size(before) == 6

    File.rm_rf!(s.packs)
    assert uses(started(s)) == %{"meadow-1" => {"Meadow Quest", false}, "meadow-2" => {"Meadow Quest", true}}
    assert folder(s) == before

    # Its zip changed, another one's use changed behind the gateway's back
    File.write!(Path.join(s.packs, "meadow-1/pack.zip"), "changed")

    File.write!(
      Path.join(s.packs, "meadow-2/pack.json"),
      String.replace(before["meadow-2/pack.json"], ~s("inUse":true), ~s("inUse":false))
    )

    assert started(s) |> uses() |> Map.fetch!("meadow-2") == {"Meadow Quest", true}
    assert folder(s) == before
    # Again: nothing is written
    File.touch!(Path.join(s.packs, "meadow-1/pack.json"), 1_700_000_000)
    started(s)
    assert File.stat!(Path.join(s.packs, "meadow-1/pack.json"), time: :posix).mtime == 1_700_000_000
  end

  test "one put back whose game the release doesn't have is prepared too, without its checks matched", s do
    packs = start_packs(s)
    take(packs, "1")
    {:ok, _list} = use_pack(packs, "meadow-1", "Meadow Quest", true)
    File.rm_rf!(s.packs)
    assert [%{maps: 1, images: 1, game: "Meadow Quest"}] = started(s, games: ["Lantern Run"])
  end

  test "packs of before are taken over, a deleted one stays gone", s do
    packs = start_packs(s, kept: false)
    take(packs, "1")
    take(packs, "2")
    {:ok, _list} = use_pack(packs, "meadow-1", "Meadow Quest", true)
    assert ids_in_database() == []
    before = folder(s)
    packs = start_packs(s)
    :ok = KeptLibrary.sync_packs(s.packs)
    assert ids_in_database() == ["meadow-1", "meadow-2"]
    assert folder(s) == before

    {:ok, _list} = TrackerPacks.delete(packs, "meadow-1")
    assert ids_in_database() == ["meadow-2"]
    :ok = KeptLibrary.sync_packs(s.packs)
    assert PackFolder.ids(s.packs) == ["meadow-2"]
  end

  test "without the database no pack changes, and the answer says why", s do
    packs = start_packs(s)
    take(packs, "1")
    before = folder(s)

    refusing(s, fn ->
      assert take(packs, "2").error =~ "it can't be stored: the database didn't take it"
      assert take(packs, "1", true).error =~ "it can't be stored"
      assert {:error, "meadow-1 can't be set: " <> _why} = use_pack(packs, "meadow-1", "Meadow Quest", true)
      assert {:error, "meadow-1 can't be deleted: " <> _why} = TrackerPacks.delete(packs, "meadow-1")
    end)

    assert folder(s) == before
    assert ids_in_database() == ["meadow-1"]
  end
end
