defmodule Randogeddon.Gateway.GeneratorTest do
  # Seed generation with a shell script as "Generate.py" (and `sh` as the interpreter): it lists the YAMLs it was
  # given and writes a seed, or fails when a YAML says so (and then waits for Enter, like Generate.py: its input is
  # closed); room.json by room_info.py
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Gateway.Generator
  alias Randogeddon.Gateway.RoomInfo
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SpoilerStages
  alias Randogeddon.Gateway.WorldHashes

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder

  defmodule Games do
    # The release's games as list_games.py would give them (the APWorld library is the next step's)
    @behaviour Randogeddon.Gateway.Generator.Apworlds

    @impl true
    def release(version) do
      games = [
        %{game: "Hollow Knight", apworld: nil, module: "worlds.hk"},
        %{game: "Archipelago", apworld: nil, module: "worlds.generic"}
      ]

      %{version: version, games: games, error: nil}
    end

    @impl true
    def file_of(_version, _file), do: nil

    @impl true
    def files, do: []

    @impl true
    def version_of(_version, _hash), do: nil

    @impl true
    def lay_out(_version, _paths, _folder), do: :ok

    @impl true
    def holding(_version, fun), do: fun.()
  end

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "archipelago")
    data = Path.join(tmp, "data")

    for version <- ["0.6.8", "0.6.10", "0.5.1"] do
      home = Path.join(root, version)
      File.mkdir_p!(home)
      File.write!(Path.join(home, "MultiServer.py"), "")

      File.write!(Path.join(home, "Generate.py"), """
      players="$2"; out="$4"
      ls "$players" > "#{root}/files-#{version}.txt"
      cat "$players"/* > "#{root}/seen-#{version}.txt"
      if grep -q "unbeatable" "$players"/*; then
        echo "Traceback (most recent call last):"
        echo '  File "worlds/hk/__init__.py"'
        echo "Game appears as unbeatable"
        read -r _
        exit 1
      fi
      echo "version #{version}"
      echo "args: $*"
      touch "$out/AP_12345.zip"
      """)
    end

    generator =
      start_supervised!(
        {Generator,
         ap_root: root,
         data_dir: data,
         python: "sh",
         apworlds: Games,
         user: nil,
         temp_parent: Path.join(tmp, "temp"),
         at_once: 2,
         look_every: 60_000}
      )

    %{root: root, data: data, generator: generator, dirs: SessionDirs.new(data)}
  end

  defp request(fields), do: struct!(GenerateRequest, [yamls: [], ap_version: "0.6.8"] ++ fields)
  defp yaml(file_name, content), do: %{file_name: file_name, content: content}

  test "a generated seed goes into its session's directory, next to the other sessions", ctx do
    File.mkdir_p!(Path.join(ctx.data, "sessions/quiet-fox"))
    File.write!(Path.join(ctx.data, "sessions/quiet-fox/AP_999.zip"), "")

    request =
      request(yamls: [yaml("Alice HK.yaml", "name: Alice-HK"), yaml("../evil.yml", "name: Bob")], locked: ["Bob"])

    {:ok, result} = Generator.generate(ctx.generator, "brave-otter", %{request | early_keys: true})
    assert result.seed_name == "12345"
    assert result.seed_file == "AP_12345.zip"
    assert File.exists?(Path.join(ctx.data, "sessions/brave-otter/AP_12345.zip"))
    assert File.exists?(Path.join(ctx.data, "sessions/quiet-fox/AP_999.zip"))
    assert Enum.any?(result.log, &(&1 =~ "version 0.6.8"))
    # A session gets one seed
    assert {:error, {:conflict, "Session brave-otter has a seed already"}} =
             Generator.generate(ctx.generator, "brave-otter", request(yamls: [yaml("a.yaml", "name: A")]))
  end

  test "the locked worlds become a Lockageddon slot, the file names are made safe", ctx do
    request = request(yamls: [yaml("../Alice HK.yaml", "name: Al")], locked: ["Al\"ice", "Bob"])
    {:ok, _result} = Generator.generate(ctx.generator, "brave-otter", request)
    seen = File.read!(Path.join(ctx.root, "seen-0.6.8.txt"))
    assert seen =~ "game: Lockageddon"
    assert seen =~ ~S(locked_worlds: ["Al\"ice", "Bob"])
    assert seen =~ "early_keys: false"
    files = ctx.root |> Path.join("files-0.6.8.txt") |> File.read!() |> String.split("\n", trim: true)
    assert files == ["000-Alice_HK.yaml", "zz-lockageddon.yaml"]
  end

  test "with locks, the bundled Lockageddon is kept with the seed, and a change of it is named", ctx do
    home = Path.join(ctx.root, "0.6.8")
    locks = Path.join(home, "worlds/lockageddon")
    File.mkdir_p!(Path.join(locks, "__pycache__"))
    File.write!(Path.join(locks, "__init__.py"), "# 1.0.0")
    File.write!(Path.join(locks, "archipelago.json"), ~s({"world_version": "1.0.0"}))
    # World Locks stays for the seeds made with it: its hash is read as before, but a new seed doesn't keep it
    old = Path.join(home, "worlds/world_locks")
    File.mkdir_p!(old)
    File.write!(Path.join(old, "__init__.py"), "# 1.2.0")
    File.write!(Path.join(locks, "__pycache__/__init__.cpython-312.pyc"), "compiled")

    a = [yaml("a.yaml", "name: A")]
    {:ok, _} = Generator.generate(ctx.generator, "brave-otter", request(yamls: a, locked: ["A"]))
    {:ok, _} = Generator.generate(ctx.generator, "quiet-fox", request(yamls: a))
    kept = SpoilerStages.read(ctx.dirs, "brave-otter").apworlds
    assert Map.keys(kept) == [WorldHashes.bundled_lockageddon()]
    # Without locks it isn't part of the seed
    assert SpoilerStages.read(ctx.dirs, "quiet-fox").apworlds == %{}

    changed = fn hashes ->
      case WorldHashes.chosen(Games, "0.6.8", home, hashes) do
        {:ok, []} -> nil
        {:error, name} -> name
      end
    end

    assert changed.(kept) == nil
    # Compiled anew by an image build, or its docs: the same world
    File.write!(Path.join(locks, "__pycache__/__init__.cpython-312.pyc"), "compiled again")
    File.mkdir_p!(Path.join(locks, "docs"))
    File.write!(Path.join(locks, "docs/setup_en.md"), "docs")
    assert changed.(kept) == nil
    File.write!(Path.join(locks, "__init__.py"), "# 1.1.0")
    assert changed.(kept) == WorldHashes.bundled_lockageddon()
    # A seed made with World Locks: its own hash, until its APWorld changes
    before = %{WorldHashes.bundled_world_locks() => WorldHashes.bundled(home, :world_locks)}
    assert changed.(before) == nil
    File.write!(Path.join(old, "__init__.py"), "# 1.3.0")
    assert changed.(before) == WorldHashes.bundled_world_locks()
    # Sealed by a later image: the same files, the same world
    File.write!(Path.join(old, "__init__.py"), "# 1.2.0")
    File.write!(Path.join(old, "archipelago.json"), "{}")
    sealed = WorldHashes.bundled(home, :world_locks)
    files = [~c"world_locks/__init__.py", ~c"world_locks/archipelago.json"]
    apworld = String.to_charlist(old <> ".apworld")
    {:ok, _file} = :zip.create(apworld, files, cwd: String.to_charlist(Path.dirname(old)))
    File.rm_rf!(old)
    assert WorldHashes.bundled(home, :world_locks) == sealed
    # A seed of before keeps none: allowed
    assert changed.(%{}) == nil
  end

  test "a failed generation leaves no seed and says why", ctx do
    request = request(yamls: [yaml("a.yaml", "unbeatable")], games: ["Hollow Knight", "Celeste"])
    {:ok, result} = Generator.generate(ctx.generator, "brave-otter", request)
    assert result.seed_name == nil
    assert Enum.any?(result.log, &(&1 =~ "unbeatable"))
    assert hd(result.log) == "Traceback (most recent call last):"
    assert SessionDirs.seed(ctx.dirs, "brave-otter") == nil
    # Celeste isn't in the release at all; Hollow Knight's module is in the traceback
    assert Enum.map(result.suspects, & &1.game) == ["Celeste", "Hollow Knight"]
    assert Enum.at(result.suspects, 1).reason == "named in the error"
    text = Generator.log_text(ctx.generator, "brave-otter")
    assert text =~ "Generate.py ended with exit code 1, without a seed"
  end

  test "a version the gateway doesn't have is refused", ctx do
    {:ok, result} = Generator.generate(ctx.generator, "brave-otter", request(ap_version: "1.0.0"))
    assert result.seed_name == nil
    assert [message] = result.log
    assert message =~ "not installed"
  end

  test "a seed is generated with its settings and keeps them for its spoiler's later levels, a race has none", ctx do
    called = fn id ->
      %{lines: lines} = Generator.log(ctx.generator, id, 0, 100)
      lines |> Enum.map(& &1.text) |> Enum.find(&String.starts_with?(&1, "args: "))
    end

    a = [yaml("a.yaml", "name: A")]
    settings = request(yamls: a, plando: ["items"], skip_balancing: true)
    {:ok, result} = Generator.generate(ctx.generator, "brave-otter", settings)
    assert result.seed_name != nil
    assert String.ends_with?(called.("brave-otter"), "--spoiler 1 --plando items --skip_prog_balancing")
    state = SpoilerStages.read(ctx.dirs, "brave-otter")
    assert state.arguments == ["--plando", "items", "--skip_prog_balancing"]
    assert state.release == "0.6.8"
    assert state.seed >= 0
    assert Generator.spoiler(ctx.generator, "brave-otter").level == 1
    # Its YAMLs kept beside it, for the later levels
    assert File.read!(Path.join(ctx.data, "sessions/brave-otter/generation/players/000-a.yaml")) == "name: A"

    # A race: unpredictable and without a spoiler log, so nothing is kept to complete one
    {:ok, race} = Generator.generate(ctx.generator, "quiet-fox", request(yamls: a, race: true))
    assert race.seed_name != nil
    assert String.ends_with?(called.("quiet-fox"), "--race --spoiler 0 --plando bosses, connections, texts, items")
    assert SpoilerStages.read(ctx.dirs, "quiet-fox") == nil
    assert Generator.spoiler(ctx.generator, "quiet-fox") == nil
  end

  test "the log is kept with what ran, and is downloadable as text", ctx do
    {:ok, _} = Generator.generate(ctx.generator, "brave-otter", request(yamls: [yaml("a.yaml", "name: A")]))
    %{lines: lines, last: last} = Generator.log(ctx.generator, "brave-otter", 0, 1000)
    texts = Enum.map(lines, & &1.text)
    assert "$ cd " <> _ = hd(texts)
    assert Enum.at(texts, 1) =~ "sh Generate.py --player_files_path "
    assert "[gateway] YAMLs: 000-a.yaml" in texts
    assert "[gateway] Seed 12345" in texts
    assert Generator.log(ctx.generator, "brave-otter", last, 1000).lines == []
    assert Generator.log_text(ctx.generator, "brave-otter") =~ "generating session brave-otter with Archipelago 0.6.8"
    assert Generator.log(ctx.generator, "quiet-fox", 0, 1000) == nil
    assert Generator.progress(ctx.generator, "brave-otter") == nil
  end

  test "room.json is the gateway's file, written from what room_info.py wrote", ctx do
    File.write!(Path.join([ctx.root, "0.6.10", "room_info.py"]), ~S(echo '{"seed_name":"12345"}' > "$2"))
    dir = Path.join(ctx.data, "sessions/brave-otter")
    File.mkdir_p!(dir)
    room_json = Path.join(dir, "room.json")
    temp = [user: nil, temp_parent: Path.join(ctx.tmp_dir, "temp")]
    :ok = RoomInfo.prepare(ctx.root, "sh", Path.join(ctx.data, "AP_1.zip"), room_json, temp)
    assert JSON.decode!(File.read!(room_json)) == %{"seed_name" => "12345"}
    refute File.exists?(room_json <> ".new")

    File.write!(Path.join([ctx.root, "0.6.10", "room_info.py"]), "echo cannot; exit 1")

    assert_raise RuntimeError, "room_info.py failed: cannot", fn ->
      RoomInfo.prepare(ctx.root, "sh", "x", room_json, temp)
    end
  end
end
