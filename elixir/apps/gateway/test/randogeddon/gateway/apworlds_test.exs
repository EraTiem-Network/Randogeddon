defmodule Randogeddon.Gateway.ApworldsTest do
  # The APWorld library with `sh` as Python and a list_games.py that lists one game per APWorld in custom_worlds/, and
  # the holds a generation and a change take
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.ApworldRemoval
  alias Randogeddon.Core.Models.ApworldResults
  alias Randogeddon.Core.Models.ApworldTry
  alias Randogeddon.Core.Models.ApworldUpload
  alias Randogeddon.Gateway.Apworlds
  alias Randogeddon.Gateway.Apworlds.Versions
  alias Randogeddon.Gateway.Test.ApworldFiles

  @moduletag :tmp_dir

  @list_games ~S"""
  games='{"game":"Hollow Knight","module":"worlds.hk"}'; failed=''
  for f in custom_worlds/*.apworld; do
    [ -e "$f" ] || continue; n=$(basename "$f")
    case "$n" in broken*) failed='{"name":"broken","reason":"cannot import"}';;
      *) games="$games,{\"game\":\"${n%.apworld}\",\"apworld\":\"$n\"}";; esac
  done
  if [ "$2" = "--locations" ]; then
    echo "{\"locations\":{\"$3 Chest\":7}}" > "$1"; exit 0
  fi
  echo "{\"games\":[$games],\"failed\":[$failed]}" > "$1"
  """

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "archipelago")
    data = Path.join(tmp, "data")
    manual = Path.join(tmp, "custom")
    File.mkdir_p!(manual)

    for version <- ["0.6.8", "0.6.7"] do
      home = Path.join(root, version)
      File.mkdir_p!(home)
      File.write!(Path.join(home, "MultiServer.py"), "")
      File.write!(Path.join(home, "list_games.py"), @list_games)
    end

    test = self()
    used = start_supervised!({Agent, fn -> %{} end})

    apworlds =
      start_supervised!(
        {Apworlds,
         ap_root: root,
         library: Path.join(data, "apworlds"),
         manual: manual,
         python: "sh",
         user: nil,
         temp_parent: Path.join(tmp, "temp"),
         used: fn -> Agent.get(used, & &1) end,
         before_change: fn -> send(test, :before_change) end}
      )

    %{apworlds: apworlds, root: root, data: data, manual: manual, used: used}
  end

  defp zip(names), do: ApworldFiles.zip(Enum.map(names, &{&1, "x"}))

  # Several files in one upload: one answer each
  defp upload_all(ctx, release, files, replace \\ false) do
    files = Enum.map(files, fn {name, bytes} -> %{file_name: name, base64: Base.encode64(bytes)} end)

    {:ok, %ApworldResults{results: results}} =
      Apworlds.upload(ctx.apworlds, %ApworldUpload{release: release, files: files, replace: replace})

    results
  end

  defp upload(ctx, release, name, bytes, replace \\ false), do: hd(upload_all(ctx, release, [{name, bytes}], replace))

  defp remove(ctx, release, files), do: Apworlds.remove(ctx.apworlds, %ApworldRemoval{release: release, files: files})

  defp custom_worlds(ctx, release) do
    ctx.root |> Path.join("#{release}/custom_worlds") |> File.ls!() |> Enum.sort()
  end

  defp release!(ctx, version) do
    {:ok, release} = Apworlds.release(ctx.apworlds, version)
    release
  end

  @tag :linux
  @tag :shared_folder
  test "an upload lands in the release's library and custom_worlds, and brings its game", ctx do
    File.write!(Path.join(ctx.manual, "manual.apworld"), zip(["manual/__init__.py"]))
    result = upload(ctx, "0.6.8", "celeste.apworld", zip(["celeste/__init__.py"]))
    assert result.games == ["celeste"]
    assert result.error == nil
    assert custom_worlds(ctx, "0.6.8") == ["celeste.apworld", "manual.apworld"]
    assert_received :before_change

    release = release!(ctx, "0.6.8")
    sources = Map.new(release.games, &{&1.game, &1.source})
    assert sources == %{"celeste" => :uploaded, "manual" => :manual, "Hollow Knight" => :bundled}
    assert Enum.map(release.games, & &1.game) == ["celeste", "Hollow Knight", "manual"]

    files = ctx.apworlds |> Apworlds.files() |> MapSet.new(&{"#{&1.file}@#{&1.release}", &1.source})

    assert files ==
             MapSet.new([
               {"celeste.apworld@0.6.8", :uploaded},
               {"manual.apworld@0.6.8", :manual},
               {"manual.apworld@0.6.7", :manual}
             ])

    assert Enum.map(Apworlds.info(ctx.apworlds).releases, & &1.version) == ["0.6.8", "0.6.7"]
  end

  defp versions(ctx), do: Apworlds.info(ctx.apworlds).versions

  @tag :linux
  @tag :shared_folder
  test "what an upload replaces is kept, until it goes unused or comes back", ctx do
    [one, two] = for text <- ["one", "two"], do: ApworldFiles.zip([{"celeste/__init__.py", text}])
    upload(ctx, "0.6.8", "celeste.apworld", one)
    assert versions(ctx) == []
    assert %{error: nil} = upload(ctx, "0.6.8", "celeste.apworld", two, true)
    hash = Versions.hash(one)
    Agent.update(ctx.used, fn _ -> %{hash => ["quick-fox", "calm-heron"]} end)
    assert [%{file: "celeste.apworld", hash: ^hash, sessions: ["calm-heron", "quick-fox"]}] = versions(ctx)

    drop = %ApworldRemoval{release: "0.6.8", files: [], versions: [hash]}
    assert {:error, why} = Apworlds.remove(ctx.apworlds, drop)
    assert why =~ "is used by calm-heron, quick-fox"
    # Uploaded again it is the newest one, and the one before is kept
    upload(ctx, "0.6.8", "celeste.apworld", one, true)
    assert Enum.map(versions(ctx), & &1.hash) == [Versions.hash(two)]
    # Out of the library while sessions use it: kept for them
    :ok = remove(ctx, "0.6.8", ["celeste.apworld"])
    assert custom_worlds(ctx, "0.6.8") == []
    assert hash in Enum.map(versions(ctx), & &1.hash)

    Agent.update(ctx.used, fn _ -> %{} end)
    :ok = Apworlds.remove(ctx.apworlds, %{drop | versions: [hash, Versions.hash(two)]})
    assert versions(ctx) == []
  end

  @tag :linux
  @tag :shared_folder
  test "a run's own worlds are its kept versions and the rest of custom_worlds", ctx do
    manifest = fn version -> {"celeste/archipelago.json", ~s({"game":"Celeste","world_version":"#{version}"})} end
    old = ApworldFiles.zip([{"celeste/__init__.py", "x"}, manifest.("1.0.0")])
    upload(ctx, "0.6.8", "celeste.apworld", old)
    renamed = ApworldFiles.zip([{"celestial/__init__.py", "x"}, {"celestial/archipelago.json", ~s({"game":"Celeste"})}])
    upload(ctx, "0.6.8", "celestial.apworld", renamed, true)
    upload(ctx, "0.6.8", "yacht.apworld", zip(["yacht/__init__.py"]))

    config = Apworlds.config(ctx.apworlds)
    path = Versions.path_of(config, "0.6.8", Versions.hash(old))
    folder = Path.join(ctx.data, "own")
    :ok = Versions.lay_out(config, "0.6.8", [path], folder)
    # The game's other file isn't there: two of one game clash
    assert folder |> File.ls!() |> Enum.sort() == ["celeste.apworld", "yacht.apworld"]
    assert File.read!(Path.join(folder, "celeste.apworld")) == old
    assert {:ok, _custom_worlds} = File.read_link(Path.join(folder, "yacht.apworld"))
  end

  @tag :linux
  @tag :shared_folder
  test "an APWorld that doesn't load is refused, and says why", ctx do
    upload(ctx, "0.6.8", "celeste.apworld", zip(["celeste/__init__.py"]))
    result = upload(ctx, "0.6.8", "broken.apworld", zip(["broken/__init__.py"]))
    assert result.error == "cannot import"
    assert result.games == []
    # Not kept: neither in the library nor in custom_worlds; the release lists its games without it
    refute File.exists?(Path.join(ctx.data, "apworlds/0.6.8/broken.apworld"))
    assert custom_worlds(ctx, "0.6.8") == ["celeste.apworld"]
    assert release!(ctx, "0.6.8").failed == []
    missing = "broken.apworld is not in the library of Archipelago 0.6.8"
    assert {:error, ^missing} = remove(ctx, "0.6.8", ["broken.apworld"])
  end

  @tag :linux
  @tag :shared_folder
  test "an APWorld of another release can be tried, marked as from there", ctx do
    upload(ctx, "0.6.7", "yacht.apworld", zip(["yacht/__init__.py"]))
    request = %ApworldTry{release: "0.6.8", from: "0.6.7", file: "yacht.apworld"}
    assert {:ok, %{games: ["yacht"], error: nil}} = Apworlds.try_with(ctx.apworlds, request)
    assert [%{from: "0.6.7"}] = ctx.apworlds |> Apworlds.files() |> Enum.filter(&(&1.release == "0.6.8"))

    assert {:error, "nope.apworld is not in the library of Archipelago 0.6.7"} =
             Apworlds.try_with(ctx.apworlds, %{request | file: "nope.apworld"})

    # Not from its own release
    assert {:error, _} = Apworlds.try_with(ctx.apworlds, %{request | release: "0.6.7"})
  end

  @tag :linux
  @tag :shared_folder
  test "an upload is named after its world, whatever the file was called", ctx do
    result = upload(ctx, "0.6.8", "Celeste (1).apworld", zip(["celeste/__init__.py"]))
    assert result.file == "celeste.apworld"
    assert custom_worlds(ctx, "0.6.8") == ["celeste.apworld"]
  end

  @tag :linux
  @tag :shared_folder
  test "an upload that would replace something asks first", ctx do
    upload(ctx, "0.6.8", "celeste.apworld", ApworldFiles.world("celeste", "Celeste"))
    # The same file again
    again = upload(ctx, "0.6.8", "celeste.apworld", ApworldFiles.world("celeste", "Celeste"))
    assert again.conflict == ApworldResults.conflict(same_file: true)
    # Another file of the same game: nothing changes until it is sent with replace
    other = upload(ctx, "0.6.8", "celeste_new.apworld", ApworldFiles.world("celeste_new", "Celeste"))
    assert other.conflict == ApworldResults.conflict(game: "Celeste", other_file: "celeste.apworld")
    assert custom_worlds(ctx, "0.6.8") == ["celeste.apworld"]
    replaced = upload(ctx, "0.6.8", "celeste_new.apworld", ApworldFiles.world("celeste_new", "Celeste"), true)
    assert replaced.conflict == nil
    assert replaced.error == nil
    assert custom_worlds(ctx, "0.6.8") == ["celeste_new.apworld"]
  end

  @tag :linux
  @tag :shared_folder
  test "an upload's game is known by its manifest at its top too", ctx do
    upload(ctx, "0.6.8", "celeste.apworld", ApworldFiles.world("celeste", "Celeste"))
    other = upload(ctx, "0.6.8", "celeste_top.apworld", ApworldFiles.world("celeste_top", "Celeste", top: true))
    assert other.conflict == ApworldResults.conflict(game: "Celeste", other_file: "celeste.apworld")
    assert custom_worlds(ctx, "0.6.8") == ["celeste.apworld"]
  end

  test "custom_worlds gets only what changed, and loses what is gone", ctx do
    source = Path.join(ctx.manual, "manual.apworld")
    File.write!(source, zip(["manual/__init__.py"]))
    placed = Path.join(ctx.root, "0.6.8/custom_worlds/manual.apworld")
    hold = fn -> Apworlds.holding(ctx.apworlds, "0.6.8", fn -> :held end) end
    assert hold.() == :held
    assert File.read!(placed) == File.read!(source)

    # Of the same size and time: left as it is (a process may import from it), so the mark stays
    %File.Stat{mtime: time} = File.stat!(source, time: :posix)
    before = File.read!(placed)
    marked = binary_part(before, 0, byte_size(before) - 1) <> "!"
    File.write!(placed, marked)
    File.touch!(placed, time)
    hold.()
    assert File.read!(placed) == marked

    # Changed: copied, and nothing half-copied left beside it
    File.write!(source, zip(["manual/__init__.py", "manual/Items.py"]))
    File.touch!(source, time + 10)
    hold.()
    assert File.read!(placed) == File.read!(source)
    assert custom_worlds(ctx, "0.6.8") == ["manual.apworld"]

    File.rm!(source)
    hold.()
    assert custom_worlds(ctx, "0.6.8") == []
  end

  @tag :linux
  @tag :shared_folder
  test "a game the release brings itself is refused", ctx do
    assert upload(ctx, "0.6.8", "hk.apworld", ApworldFiles.world("hk", "Hollow Knight")).error =~
             "brings Hollow Knight itself"
  end

  test "only releases the gateway has, and only real APWorlds", ctx do
    upload = %ApworldUpload{release: "../0.6.8", files: [%{file_name: "x.apworld", base64: Base.encode64("x")}]}
    assert {:error, _} = Apworlds.upload(ctx.apworlds, upload)
    assert upload(ctx, "0.6.8", "x.apworld", zip(["../x/__init__.py"])).error =~ "leads out"
    assert {:error, _} = remove(ctx, "0.6.8", ["missing.apworld"])
    # A name that leads to a release's directory, or merely looks like a release, is none
    library = Path.join(ctx.data, "apworlds/0.6.8")
    File.mkdir_p!(library)
    File.write!(Path.join(library, "y.apworld"), zip(["y/__init__.py"]))

    for name <- ["0.6.8/../0.6.8", "./0.6.8", "..", "0.6.9"] do
      assert_raise Apworlds.Error, fn -> Apworlds.holding(ctx.apworlds, name, fn -> :ok end) end
      assert {:error, _} = Apworlds.release(ctx.apworlds, name)
      assert Apworlds.file_of(ctx.apworlds, name, "y.apworld") == nil
    end

    assert Apworlds.file_of(ctx.apworlds, "0.6.8", "y.apworld") == Path.join(library, "y.apworld")
  end

  @tag :linux
  @tag :shared_folder
  test "several files go in together, each with its own answer, and a refused one isn't kept", ctx do
    results =
      upload_all(ctx, "0.6.8", [
        {"celeste.apworld", zip(["celeste/__init__.py"])},
        {"broken.apworld", zip(["broken/__init__.py"])},
        {"not a zip.apworld", "nope"},
        {"yacht.apworld", zip(["yacht/__init__.py"])}
      ])

    assert Enum.map(results, & &1.file) == ["celeste.apworld", "broken.apworld", "not_a_zip.apworld", "yacht.apworld"]
    assert Enum.map(results, & &1.games) == [["celeste"], [], [], ["yacht"]]
    assert Enum.at(results, 1).error == "cannot import"
    assert Enum.at(results, 2).error =~ "not a valid zip"
    assert custom_worlds(ctx, "0.6.8") == ["celeste.apworld", "yacht.apworld"]

    # Two at once go out together too
    assert :ok = remove(ctx, "0.6.8", ["celeste.apworld", "yacht.apworld"])
    assert custom_worlds(ctx, "0.6.8") == []
    assert Enum.map(release!(ctx, "0.6.8").games, & &1.game) == ["Hollow Knight"]
  end

  @tag :linux
  @tag :shared_folder
  test "a release lists its games once, again after a change; a failed listing says why", ctx do
    first = release!(ctx, "0.6.8")
    File.write!(Path.join(ctx.root, "0.6.8/list_games.py"), "echo 'Traceback'; echo 'ImportError: no yaml'; exit 1")
    assert release!(ctx, "0.6.8") == first
    upload(ctx, "0.6.8", "celeste.apworld", zip(["celeste/__init__.py"]))
    assert release!(ctx, "0.6.8").error == "Listing the games failed: Traceback ImportError: no yaml"
  end

  @tag :linux
  @tag :shared_folder
  test "a game's locations are read once, and again after a change of the library", ctx do
    assert Apworlds.locations(ctx.apworlds, "0.6.8", "Celeste") == {:ok, %{"Celeste Chest" => 7}}
    File.write!(Path.join(ctx.root, "0.6.8/list_games.py"), "echo '{\"error\":\"No game Celeste\"}' > \"$1\"")
    assert Apworlds.locations(ctx.apworlds, "0.6.8", "Celeste") == {:ok, %{"Celeste Chest" => 7}}
    assert :ok = remove_after_upload(ctx)
    assert Apworlds.locations(ctx.apworlds, "0.6.8", "Celeste") == {:error, "No game Celeste"}
    assert {:error, _} = Apworlds.locations(ctx.apworlds, "0.6.9", "Celeste")
  end

  # A change of the library (its listing fails with that script: still a change)
  defp remove_after_upload(ctx) do
    library = Path.join(ctx.data, "apworlds/0.6.8")
    File.mkdir_p!(library)
    File.write!(Path.join(library, "y.apworld"), zip(["y/__init__.py"]))
    remove(ctx, "0.6.8", ["y.apworld"])
  end

  test "a change waits for the generations that hold the release, and new ones wait for it", ctx do
    test = self()

    holder =
      spawn_link(fn ->
        Apworlds.holding(ctx.apworlds, "0.6.8", fn ->
          send(test, :holding)

          receive do
            :go -> :ok
          end
        end)

        send(test, :held)
      end)

    assert_receive :holding, 5_000
    # A second generation holds beside the first
    assert Apworlds.holding(ctx.apworlds, "0.6.8", fn -> :beside end) == :beside

    spawn_link(fn -> send(test, {:alone, Apworlds.alone(ctx.apworlds, fn -> :changed end)}) end)
    refute_receive {:alone, _}, 200
    # A new hold waits behind the change
    spawn_link(fn -> send(test, {:after, Apworlds.holding(ctx.apworlds, "0.6.8", fn -> :later end)}) end)
    refute_receive {:after, _}, 200

    send(holder, :go)
    assert_receive :held, 5_000
    assert_receive {:alone, :changed}, 5_000
    assert_receive {:after, :later}, 5_000
  end

  test "a holder that ends without giving its hold back frees it", ctx do
    test = self()

    {pid, ref} =
      spawn_monitor(fn ->
        Apworlds.holding(ctx.apworlds, "0.6.8", fn ->
          send(test, :holding)
          Process.sleep(:infinity)
        end)
      end)

    assert_receive :holding, 5_000
    Process.exit(pid, :kill)
    assert_receive {:DOWN, ^ref, :process, ^pid, :killed}
    assert Apworlds.alone(ctx.apworlds, fn -> :alone end) == :alone
  end
end
