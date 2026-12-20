defmodule Randogeddon.Gateway.ApworldZipTest do
  # An APWorld as a file: an upload's one pass, its library name, its manifest (ApworldsTest.kt's lookAt and
  # apworldName cases, ApworldManifestTest.kt)
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.ApworldZip
  alias Randogeddon.Gateway.ApworldZip.Manifest
  alias Randogeddon.Gateway.Test.ApworldFiles

  @moduletag :tmp_dir

  defp zip(names), do: ApworldFiles.zip(Enum.map(names, &{&1, "x"}))
  defp problem(bytes), do: ApworldZip.look_at(bytes).problem

  defp apworld(dir, files) do
    path = Path.join(dir, "world#{System.unique_integer([:positive])}.apworld")
    File.write!(path, ApworldFiles.zip(files, :deflate))
    path
  end

  test "an APWorld's world and game come from inside it" do
    assert ApworldZip.look_at(zip(["celeste/__init__.py", "celeste/Items.py"])).world == "celeste"
    assert ApworldZip.look_at(ApworldFiles.world("celeste", "Celeste")).manifest.game == "Celeste"
    assert ApworldZip.look_at(zip(["celeste/__init__.py"])).manifest == nil
    assert problem(zip(["a/__init__.py", "b/__init__.py"])) == "more than one world inside (a, b)"
    assert problem(zip(["my-game/__init__.py"])) == "its world my-game isn't a name Archipelago can load"
  end

  test "an APWorld is a zip with one world folder" do
    assert problem(zip(["celeste/__init__.py", "celeste/Items.py", "celeste/data/a.json"])) == nil
    assert problem(zip(["__init__.py"])) =~ "no world inside"
    assert problem(zip(["celeste/sub/__init__.py"])) =~ "no world inside"
    assert problem("not a zip") =~ "not a valid zip"
    assert problem(ApworldFiles.zip([])) == "not a valid zip"
  end

  test "no entry may lead out of it" do
    for name <- ["../evil.py", "celeste/../../evil.py", "/etc/evil", "C:/evil", "celeste\\..\\..\\evil.py"] do
      assert problem(zip(["celeste/__init__.py", name])) =~ "an entry leads out of the APWorld", name
    end
  end

  test "an APWorld that unpacks to more than a world can is refused" do
    # 1 GB and a little of zeros, a few MB packed
    assert problem(ApworldFiles.big(1025)) == "it unpacks to more than 1 GB"
    assert problem(ApworldFiles.big(2)) == nil
  end

  test "a deflated APWorld is read as a stored one" do
    files = [{"w/__init__.py", ""}, {"w/archipelago.json", ~s({"game": "W"})}]
    look = ApworldZip.look_at(ApworldFiles.zip(files, :deflate))
    assert %{problem: nil, world: "w", manifest: %Manifest{game: "W"}} = look
  end

  test "a manifest too long for one isn't read" do
    long = ~s({"game": "W", "x": "#{String.duplicate("a", 70_000)}"})
    look = ApworldZip.look_at(ApworldFiles.zip([{"w/__init__.py", ""}, {"w/archipelago.json", long}]))
    assert look.problem == nil
    assert look.manifest == nil
  end

  test "file names lose their path and odd characters" do
    assert ApworldZip.name("celeste.apworld") == {:ok, "celeste.apworld"}
    assert ApworldZip.name("../../celeste.apworld") == {:ok, "celeste.apworld"}
    assert ApworldZip.name("C:\\Downloads\\celeste.zip") == {:ok, "celeste.apworld"}
    assert ApworldZip.name("my game") == {:ok, "my_game.apworld"}
    assert ApworldZip.name("..x.apworld") == {:ok, "x.apworld"}
    assert {:error, _} = ApworldZip.name("../")
    assert {:error, _} = ApworldZip.name(".apworld")
  end

  test "an APWorld's game, version and oldest release come from its archipelago.json", %{tmp_dir: dir} do
    manifest = ~s({"game": "Anno 1800", "world_version": "1.5.1", "minimum_ap_version": "0.6.7", "version": 7})
    world = apworld(dir, [{"a1800/__init__.py", ""}, {"a1800/archipelago.json", manifest}])
    assert ApworldZip.manifest(world) == %Manifest{game: "Anno 1800", version: "1.5.1", minimum_ap: "0.6.7"}
    # At its top too; what isn't text is left out
    top = apworld(dir, [{"archipelago.json", ~s({"game": "Minecraft Dig", "world_version": 11})}])
    assert ApworldZip.manifest(top) == %Manifest{game: "Minecraft Dig", version: nil, minimum_ap: nil}
  end

  test "without one, or with one that isn't JSON or lies deeper, there is nothing to tell", %{tmp_dir: dir} do
    assert ApworldZip.manifest(apworld(dir, [{"adofai/__init__.py", ""}])) == nil
    assert ApworldZip.manifest(apworld(dir, [{"adofai/archipelago.json", "not json"}])) == nil
    assert ApworldZip.manifest(apworld(dir, [{"adofai/data/archipelago.json", ~s({"game": "X"})}])) == nil
    # Not a zip at all, or no file
    broken = Path.join(dir, "broken.apworld")
    File.write!(broken, "PK fake")
    assert ApworldZip.manifest(broken) == nil
    assert ApworldZip.manifest(Path.join(dir, "missing.apworld")) == nil
  end

  test "the upload's check reads the same manifest as the library's list", %{tmp_dir: dir} do
    manifest = ~s({"game": "Anno 1800", "world_version": "1.5.1"})
    init = {"a1800/__init__.py", ""}

    worlds = [
      [init, {"a1800/archipelago.json", manifest}],
      [init, {"archipelago.json", manifest}],
      # Both: the shorter path wins
      [init, {"a1800/archipelago.json", ~s({"game": "Other"})}, {"archipelago.json", manifest}],
      [init, {"a1800/data/archipelago.json", manifest}],
      [init, {"a1800/archipelago.json", "not json"}],
      [init]
    ]

    anno = %Manifest{game: "Anno 1800", version: "1.5.1", minimum_ap: nil}
    from_files = Enum.map(worlds, &ApworldZip.manifest(apworld(dir, &1)))
    assert from_files == [anno, anno, anno, nil, nil, nil]
    assert Enum.map(worlds, &ApworldZip.look_at(ApworldFiles.zip(&1)).manifest) == from_files
  end
end
