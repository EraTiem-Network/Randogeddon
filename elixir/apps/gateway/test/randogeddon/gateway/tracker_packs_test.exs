defmodule Randogeddon.Gateway.TrackerPacksTest do
  # The tracker packs' files under the data directory (TrackerPacksTest.kt): made-up packs and a made-up game's
  # locations. Written through the shared folders' helper (Linux, built)
  use ExUnit.Case, async: false

  import Randogeddon.Gateway.PackFiles

  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Core.Models.TrackerPackSetting
  alias Randogeddon.Core.Models.TrackerPackUpload
  alias Randogeddon.Gateway.PackReader
  alias Randogeddon.Gateway.PackRunCopy
  alias Randogeddon.Gateway.TrackerPacks

  @moduletag :shared_folder
  @moduletag :tmp_dir

  @maps """
  [
    {"name": "Overworld", "img": "images/overworld.png", "location_size": 20},
    {"name": "Cave", "img": "images/cave.webp"},
    {"name": "Sky", "img": "images/sky.png"},
    {"name": "Huge", "img": "images/huge.png"},
    {"name": "Lost", "img": "images/lost.png"}
  ]
  """

  @locations """
  [
    {"name": "Old Well", "sections": [{"name": "Bucket"}], "map_locations": [{"map": "Overworld", "x": 10, "y": 20}]},
    {"name": "Oak", "sections": [{"name": "Chest"}],
      "map_locations": [{"map": "Overworld", "x": 30, "y": 40}, {"map": "Cave", "x": 1, "y": 2}]}
  ]
  """

  setup %{tmp_dir: tmp} do
    dir = Path.join(tmp, "trackerpacks")
    test = self()

    locations = fn game ->
      send(test, {:asked, game})

      case game do
        "Meadow Quest" -> {:ok, %{"Bucket" => 1, "Chest" => 2, "Fish" => 3}}
        "Lantern Run" -> {:ok, %{"Lamp Room" => 10}}
        _other -> {:error, "Archipelago has no world for #{game}"}
      end
    end

    games = fn -> %{release: "0.6.8", games: ["Lantern Run", "Meadow Quest"], problem: nil} end
    packs = start_packs(:packs, dir: dir, games: games, locations: locations, clock: fn -> 1_000 end)
    %{dir: dir, packs: packs}
  end

  defp start_packs(id, opts), do: start_supervised!(Supervisor.child_spec({TrackerPacks, opts}, id: id))

  defp meadow(opts \\ []) do
    version = Keyword.get(opts, :version, "1.2.0")
    game_name = Keyword.get(opts, :game_name, "meadow quest")

    manifest =
      ~s({"name": "Meadow Map Pack", "game_name": "#{game_name}", "package_uid": "meadow pack", ) <>
        ~s("package_version": "#{version}"})

    # A WebP's VP8X header (32 x 16); one over the image cap (zeros pack small); one over 25 megapixels
    webp = "RIFF" <> <<30, 0, 0, 0>> <> "WEBPVP8X" <> <<10, 0, 0, 0, 0, 0, 0, 0, 31, 0, 0, 15, 0, 0>>

    zip(
      [
        {"manifest.json", manifest},
        {"scripts/init.lua", ~s{Tracker:AddMaps("maps/maps.json") Tracker:AddLocations("locations/world.json")}},
        {"maps/maps.json", @maps},
        {"locations/world.json", @locations},
        {"images/overworld.png", png(64, 48)},
        {"images/cave.webp", webp},
        {"images/sky.png", png(10, 10) <> :binary.copy(<<0>>, PackReader.max_pack_image())},
        {"images/huge.png", png(6000, 5000)}
      ] ++ Keyword.get(opts, :extra, [])
    )
  end

  defp upload(packs, bytes, opts \\ []) do
    upload = %TrackerPackUpload{
      file_name: Keyword.get(opts, :file, "meadow.zip"),
      base64: Base.encode64(bytes),
      replace: Keyword.get(opts, :replace, false)
    }

    TrackerPacks.upload(packs, upload)
  end

  defp prepared(dir, id) do
    {:ok, pack} = [dir, id, "pack.json"] |> Path.join() |> File.read!() |> PreparedPack.from_json()
    pack
  end

  defp setting(game, variant, in_use), do: %TrackerPackSetting{game: game, variant: variant, in_use: in_use}

  test "an upload is kept and prepared, with its game suggested and not in use", %{dir: dir, packs: packs} do
    zip = meadow()
    result = upload(packs, zip)
    info = result.pack
    assert info, inspect(result)

    assert %{id: "meadow_pack-1.2.0", suggestion: "Meadow Quest", game: nil, in_use: false} = info
    # Counted with the suggested game until one is set
    assert %{matched_with: "Meadow Quest", locations: 3, placed: 2, maps: 5, images: 2} = info
    home = Path.join(dir, info.id)
    assert File.read!(Path.join(home, "pack.zip")) == zip
    pack = prepared(dir, info.id)
    [overworld, cave | rest] = pack.maps
    assert %{width: 64, height: 48, type: "image/png"} = overworld
    assert overworld.image =~ ~r/\Amaps\/0-[0-9a-f]{16}\.png\z/
    assert File.read!(Path.join(home, overworld.image)) == png(64, 48)
    assert Enum.flat_map(overworld.places, & &1.checks) == ["Bucket", "Chest"]
    assert %{type: "image/webp", width: 32, height: 16} = cave
    # Too large, too many pixels, not there: listed without an image, and why
    assert Enum.map(rest, & &1.image) == [nil, nil, nil]
    notes = Enum.join(pack.notes, "\n")
    assert notes =~ ~r/images\/sky.png.*32 MB/
    assert notes =~ "6000 × 5000"
    assert notes =~ "images/lost.png"
    # Only the images taken, under names of our own
    assert length(File.ls!(Path.join(home, "maps"))) == 2
    assert_received {:asked, "Meadow Quest"}
    refute_received {:asked, _}
  end

  test "the same pack and version again is a question, and replaced only when asked to", %{dir: dir, packs: packs} do
    upload(packs, meadow())
    {:ok, _list} = TrackerPacks.set(packs, "meadow_pack-1.2.0", setting("Meadow Quest", nil, true))
    again = upload(packs, meadow(game_name: "Meadow Quest", extra: [{"notes.json", "[]"}]))
    assert %{pack: nil, conflict: %{id: "meadow_pack-1.2.0"}} = again
    assert prepared(dir, "meadow_pack-1.2.0").in_use
    replaced = upload(packs, meadow(game_name: "Meadow Quest", extra: [{"notes.json", "[]"}]), replace: true).pack
    # Its game stays, its use doesn't
    assert %{game: "Meadow Quest", in_use: false} = replaced
    # Another version is another pack
    assert upload(packs, meadow(version: "1.3.0")).pack.id == "meadow_pack-1.3.0"
    assert length(TrackerPacks.list(packs).packs) == 2
  end

  test "one pack in use per game, and only with a game", %{dir: dir, packs: packs} do
    upload(packs, meadow(version: "1.2.0"))
    upload(packs, meadow(version: "1.3.0"))
    assert {:error, why} = TrackerPacks.set(packs, "meadow_pack-1.2.0", setting(nil, nil, true))
    assert why =~ "game"
    assert {:error, _} = TrackerPacks.set(packs, "meadow_pack-1.2.0", setting("Nowhere", nil, true))
    assert {:error, _} = TrackerPacks.set(packs, "meadow_pack-1.2.0", setting("Meadow Quest", "full", true))

    assert {:error, "Not a tracker pack's ID: ../meadow"} =
             TrackerPacks.set(packs, "../meadow", setting(nil, nil, false))

    {:ok, _list} = TrackerPacks.set(packs, "meadow_pack-1.2.0", setting("Meadow Quest", nil, true))
    {:ok, list} = TrackerPacks.set(packs, "meadow_pack-1.3.0", setting("Meadow Quest", nil, true))
    assert Enum.map(list.packs, & &1.in_use) == [false, true]
    refute prepared(dir, "meadow_pack-1.2.0").in_use
    assert %{id: "meadow_pack-1.3.0", variant: "", stamp: stamp} = TrackerPacks.in_use(packs, "Meadow Quest")
    assert stamp =~ ~r/\A\d+-\d+\z/
    assert TrackerPacks.in_use(packs, "Lantern Run") == nil
    # Another game: matched with its locations (it places none of them)
    {:ok, other} = TrackerPacks.set(packs, "meadow_pack-1.2.0", setting("Lantern Run", nil, true))
    assert Enum.map(other.packs, & &1.in_use) == [true, true]
    assert %{matched_with: "Lantern Run", placed: 0, locations: 1} = prepared(dir, "meadow_pack-1.2.0")
    assert TrackerPacks.in_use(packs, "Lantern Run").id == "meadow_pack-1.2.0"
    assert list.games == ["Lantern Run", "Meadow Quest"]
  end

  test "a pack's variant is prepared on its own, the first with maps by default", %{dir: dir, packs: packs} do
    zip =
      zip([
        {"manifest.json",
         ~s({"name": "Meadow", "variants": {"items": {"display_name": "Items only"}, ) <>
           ~s("map": {"display_name": "Map"}}})},
        {"map/maps/maps.json", ~s([{"name": "Overworld", "img": "images/overworld.png"}])},
        {"map/locations/world.json", @locations},
        {"images/overworld.png", png(8, 8)},
        {"items/items.json", ~s([{"name": "Lantern", "type": "toggle", "img": "images/lantern.png"}])}
      ])

    info = upload(packs, zip).pack
    assert info.variant == "map"
    assert Enum.map(info.variants, & &1.maps) == [0, 1]
    {:ok, %{packs: [items]}} = TrackerPacks.set(packs, info.id, setting(nil, "items", false))
    assert %{variant: "items", maps: 0} = items
    assert File.ls!(Path.join([dir, info.id, "maps"])) == []
  end

  test "a refused upload leaves nothing, a deleted pack goes with its directory", %{dir: dir, packs: packs} do
    refused = upload(packs, zip([{"maps.json", @maps}]), file: "../odd name.zip")
    assert refused.file == "odd name.zip"
    assert refused.error =~ "manifest.json"
    assert TrackerPacks.upload(packs, %TrackerPackUpload{file_name: "x.zip", base64: "%%%"}).error == "not base64"
    assert File.ls!(dir) == []
    upload(packs, meadow())
    assert File.dir?(Path.join(dir, "meadow_pack-1.2.0"))
    assert {:ok, %{packs: []}} = TrackerPacks.delete(packs, "meadow_pack-1.2.0")
    refute File.exists?(Path.join(dir, "meadow_pack-1.2.0"))
    assert {:error, "There is no tracker pack meadow_pack-1.2.0"} = TrackerPacks.delete(packs, "meadow_pack-1.2.0")
    assert File.ls!(dir) == []
  end

  test "a game's locations that can't be read leave the pack without counts, and say why", %{dir: dir, packs: packs} do
    info = upload(packs, meadow(game_name: "Meadow Quest")).pack
    {:ok, _list} = TrackerPacks.set(packs, info.id, setting("Lantern Run", nil, false))
    games = fn -> %{release: "0.6.8", games: ["Meadow Quest"], problem: nil} end
    failing = start_packs(:failing, dir: dir, games: games, locations: fn _game -> {:error, "Python failed"} end)
    {:ok, %{packs: [pack]}} = TrackerPacks.set(failing, info.id, setting("Meadow Quest", nil, false))
    assert pack.locations == nil
    assert Enum.any?(pack.notes, &(&1 =~ "Python failed")), inspect(pack.notes)
  end

  test "a pack an older reader prepared is prepared again by itself, its assignment kept", %{dir: dir, packs: packs} do
    zip =
      zip([
        {"Meadow/manifest.json",
         ~s({"name": "Meadow", "game_name": "Meadow Quest", "variants": {"full": {}, "small": {}}})},
        {"Meadow/scripts/init.lua",
         ~s{Tracker:AddMaps("maps/maps.jsonc") Tracker:AddLocations("locations/world.jsonc")}},
        {"Meadow/maps/maps.jsonc", @maps},
        {"Meadow/small/maps/maps.jsonc",
         ~s([{"name": "Overworld", "img": "images/overworld.png", "location_size": 20},])},
        {"Meadow/locations/world.jsonc", @locations},
        {"Meadow/images/overworld.png", png(64, 48)}
      ])

    id = upload(packs, zip).pack.id
    {:ok, _list} = TrackerPacks.set(packs, id, setting("Meadow Quest", "small", true))
    assert prepared(dir, id).reader == PackReader.reader()
    # As a reader before the version was written down left it: no maps, and no "reader"
    old = %{prepared(dir, id) | maps: [], placed: 0} |> PreparedPack.to_json() |> JSON.decode!() |> Map.delete("reader")
    File.write!(Path.join([dir, id, "pack.json"]), JSON.encode!(old))
    assert prepared(dir, id).reader == 0
    # The games not listed, or the game's locations not read: it stays as it is, to be tried again
    unlisted = start_packs(:unlisted, dir: dir, games: fn -> raise "no release yet" end)
    assert TrackerPacks.refresh(unlisted) == 0
    games = fn -> %{release: "0.6.8", games: ["Meadow Quest"], problem: nil} end
    failing = start_packs(:failing, dir: dir, games: games, locations: fn _game -> {:error, "Python failed"} end)
    assert [%{maps: 0}] = TrackerPacks.list(failing).packs
    assert %{reader: 0, maps: []} = prepared(dir, id)
    # Then: prepared again, with its game, variant and use
    assert [info] = TrackerPacks.list(packs).packs
    assert %{maps: 1, placed: 2, game: "Meadow Quest", variant: "small", in_use: true} = info
    assert prepared(dir, id).reader == PackReader.reader()
    assert prepared(dir, id).maps |> hd() |> Map.fetch!(:places) |> Enum.flat_map(& &1.checks) == ["Bucket", "Chest"]
    # Once only
    assert TrackerPacks.refresh(packs) == 0
  end

  test "a pack's tabs and each matched check's section are in its pack json", %{dir: dir, packs: packs} do
    layouts =
      ~s({"tracker_default": {"type": "tabbed", "tabs": [{"title": "Below", ) <>
        ~s("content": {"type": "map", "maps": ["Cave"]}}]}})

    id = upload(packs, meadow(extra: [{"layouts/tracker.jsonc", layouts}])).pack.id
    assert prepared(dir, id).tabs == [%{title: "Below", maps: ["Cave"]}]
    assert prepared(dir, id).check_sections == %{"Bucket" => "@Old Well/Bucket", "Chest" => "@Oak/Chest"}
  end

  @item_files [
    {"items/items.json", ~s([{"name": "Lantern", "type": "toggle", "img": "/images/Lantern.png", "codes": "lantern"},
         {"name": "Rope", "type": "consumable", "img": "images/rope.png", "codes": "rope"}])},
    {"layouts/tracker.json", ~s({"tracker_default": {"type": "itemgrid", "rows": [["lantern", "rope", "", "lua_item"]]},
         "tracker_broadcast": {"type": "itemgrid", "item_size": 4, "rows": [["lantern"]]}})}
  ]

  defp item_files, do: @item_files ++ [{"images/lantern.png", png(32, 32)}, {"images/rope.png", png(16, 16)}]

  # A stand-in for pack_sprites.py: tells the test what it was asked, makes one sheet (every image at its corner)
  defp baking(dir, id, sheet) do
    test = self()

    baker = fn _zip, images ->
      send(test, {:baked, images})
      corner = %{sheet: 0, x: 0, y: 0, width: 8, height: 8, full_width: 32, full_height: 32}
      sprites = Map.new(images, &{&1.key, corner})
      {:ok, %{sheets: [%{bytes: sheet, width: 20, height: 10}], sprites: sprites, notes: ["A note of the sheets"]}}
    end

    games = fn -> %{release: "0.6.8", games: ["Meadow Quest"], problem: nil} end
    locations = fn _game -> {:ok, %{"Bucket" => 1, "Chest" => 2}} end
    start_packs(id, dir: dir, games: games, locations: locations, sprites: baker)
  end

  test "a pack's item grid is prepared with its images on sheets, and a sheet no longer named goes", %{dir: dir} do
    packs = baking(dir, :baking, png(20, 10))
    info = upload(packs, meadow(extra: item_files())).pack
    assert %{items_all: 3, items_compact: 1} = info
    items = prepared(dir, info.id).items
    assert Enum.map(items.items, & &1.code) == ~w(lantern rope lua_item)
    assert items.compact.width == 48
    # Each image once, its largest cell, its entry in the zip
    assert_received {:baked, images}

    assert images == [
             %{key: "images/lantern.png", member: "images/lantern.png", width: 48, height: 48},
             %{key: "images/rope.png", member: "images/rope.png", width: 32, height: 32}
           ]

    [sheet] = items.sheets
    assert sheet.file =~ ~r/\Aitems\/0-[0-9a-f]{16}\.png\z/
    assert %{type: "image/png", width: 20, height: 10} = sheet
    assert sheet.hash == sheet.file |> String.split("-") |> List.last() |> String.trim_trailing(".png")
    home = Path.join(dir, info.id)
    assert File.read!(Path.join(home, sheet.file)) == png(20, 10)
    assert items.sprites |> Map.keys() |> Enum.sort() == ["images/lantern.png", "images/rope.png"]
    assert "A note of the sheets" in prepared(dir, info.id).notes
    # Prepared again with another sheet: the one before goes
    again_packs = baking(dir, :again, png(20, 12))
    assert upload(again_packs, meadow(extra: item_files()), replace: true).pack
    [again] = prepared(dir, info.id).items.sheets
    assert again.file != sheet.file
    assert File.ls!(Path.join(home, "items")) == [String.replace_prefix(again.file, "items/", "")]
    # No item layout any more: no item grid, no sheets
    assert upload(again_packs, meadow(), replace: true).pack
    assert prepared(dir, info.id).items == nil
    assert File.ls!(Path.join(home, "items")) == []
    assert [%{items_all: 0}] = TrackerPacks.list(again_packs).packs
  end

  test "a pack whose sheets can't be made keeps its item grid without pictures, and an older one gets its grid",
       %{dir: dir} do
    games = fn -> %{release: "0.6.8", games: ["Meadow Quest"], problem: nil} end
    locations = fn _game -> {:ok, %{"Bucket" => 1, "Chest" => 2}} end
    sprites = fn _zip, _images -> raise "Python failed" end
    failing = start_packs(:failing, dir: dir, games: games, locations: locations, sprites: sprites)
    id = upload(failing, meadow(extra: item_files())).pack.id
    items = prepared(dir, id).items
    assert %{sheets: [], sprites: sprites} = items
    assert sprites == %{}
    assert length(items.items) == 3
    assert Enum.any?(prepared(dir, id).notes, &(&1 =~ "Python failed")), inspect(prepared(dir, id).notes)
    # As reader 4 left it: no item grid; prepared again by itself, with one
    assert PackReader.reader() == 5
    old = %{prepared(dir, id) | reader: 4, items: nil} |> PreparedPack.to_json()
    File.write!(Path.join([dir, id, "pack.json"]), old)
    assert prepared(dir, id).items == nil
    assert [%{items_all: 3}] = TrackerPacks.list(baking(dir, :baking, png(20, 10))).packs
    assert prepared(dir, id).reader == PackReader.reader()
    assert length(prepared(dir, id).items.sheets) == 1
  end

  test "a pack's ID is its uid (or name) and version, safe as a directory's name" do
    id = fn uid, name, version -> TrackerPacks.pack_id(%{name: name, game_name: nil, uid: uid, version: version}) end
    assert id.("meadow pack", "Meadow", "1.2.0") == "meadow_pack-1.2.0"
    assert id.(nil, "Meadow Map", "v2") == "Meadow_Map-v2"
    assert id.("../etc/passwd", "x", nil) == "etc_passwd"
    assert id.(nil, "...", "") == "pack"
    assert TrackerPacks.suggestion("meadow QUEST", ["Lantern Run", "Meadow Quest"]) == "Meadow Quest"
    assert TrackerPacks.suggestion("meadow quest", ["Meadow Quest", "meadow quest"]) == "meadow quest"
    assert TrackerPacks.suggestion("Nowhere", ["Meadow Quest"]) == nil
    assert TrackerPacks.suggestion(nil, ["Meadow Quest"]) == nil
  end

  # ------------------------------------------------------------------------------------- PopTracker's copy (0.26.9)

  test "PopTracker's copy of the pack in use is written once, used again, and written anew once prepared again",
       %{dir: dir, packs: packs} do
    id = upload(packs, meadow()).pack.id
    copies = Path.join(Path.dirname(dir), "copies")
    assert TrackerPacks.in_use(packs, "Meadow Quest") == nil
    {:ok, _list} = TrackerPacks.set(packs, id, setting("Meadow Quest", nil, true))
    assert TrackerPacks.in_use(packs, "Lantern Run") == nil
    pack = TrackerPacks.in_use(packs, "Meadow Quest")
    assert pack.id == id
    {:ok, copy} = TrackerPacks.run_copy(packs, pack, copies, nil)
    assert Path.basename(copy) == "#{id}~~r#{PackReader.reader()}~c#{PackRunCopy.revision()}"
    assert File.read!(Path.join(copy, "scripts/init.lua")) =~ "rg_pack_init.lua"
    assert File.read!(Path.join(copy, "scripts/rg_sections.lua")) =~ "@Old Well/Bucket"
    # Used again while the pack is as it was
    File.write!(Path.join(copy, "marker"), "kept")
    assert TrackerPacks.run_copy(packs, pack, copies, nil) == {:ok, copy}
    assert File.exists?(Path.join(copy, "marker"))
    # Prepared again (its pack json written anew): another stamp, a new copy in the same place
    json = Path.join([dir, id, "pack.json"])
    File.write!(json, File.read!(json))
    File.touch!(json, System.os_time(:second) + 5)
    again = TrackerPacks.in_use(packs, "Meadow Quest")
    assert again.stamp != pack.stamp
    assert TrackerPacks.run_copy(packs, again, copies, nil) == {:ok, copy}
    refute File.exists?(Path.join(copy, "marker"))
    # Out of use: none
    {:ok, _list} = TrackerPacks.set(packs, id, setting("Meadow Quest", nil, false))
    assert TrackerPacks.in_use(packs, "Meadow Quest") == nil
    assert File.ls!(copies) == [Path.basename(copy)]
  end

  test "a copy an earlier revision wrote is written anew once, without the pack being prepared again",
       %{dir: dir, packs: packs} do
    manifest =
      "\uFEFF" <>
        ~s({"name": "Meadow Map Pack", "game_name": "meadow quest", "package_uid": "meadow pack", ) <>
        ~s("package_version": "1", "versions_url": "https://example.invalid/versions.json"})

    world =
      ~s([{"name": "Old Well", "sections": [{"name": "Bucket"}], ) <>
        ~s("map_locations": [{"map": "Overworld", "x": 1, "y": 2}]}])

    bytes =
      zip([
        {"manifest.json", manifest},
        {"scripts/init.lua", ~s{Tracker:AddMaps("maps/maps.json") Tracker:AddLocations("locations/world.json")}},
        {"maps/maps.json", ~s([{"name": "Overworld", "img": "images/overworld.png"}])},
        {"locations/world.json", world},
        {"images/overworld.png", png(64, 48)}
      ])

    id = upload(packs, bytes).pack.id
    {:ok, _list} = TrackerPacks.set(packs, id, setting("Meadow Quest", nil, true))
    pack = TrackerPacks.in_use(packs, "Meadow Quest")
    # The copy as the revision before wrote it, of this very preparation: its manifest as uploaded
    copies = Path.join(Path.dirname(dir), "earlier-copies")
    earlier = Path.join(copies, "#{id}~~r#{PackReader.reader()}")
    File.mkdir_p!(earlier)
    File.write!(Path.join(earlier, "manifest.json"), manifest)
    File.write!(Path.join(earlier, ".randogeddon-stamp"), pack.stamp)
    {:ok, copy} = TrackerPacks.run_copy(packs, pack, copies, nil)
    assert Path.basename(copy) == "#{id}~~r#{PackReader.reader()}~c#{PackRunCopy.revision()}"
    assert File.ls!(copies) == [Path.basename(copy)]
    written = File.read!(Path.join(copy, "manifest.json"))
    refute written =~ "versions_url"
    assert String.starts_with?(written, ~s({"name":"Meadow Map Pack")), written
    # Once: used again after that; the pack wasn't prepared again
    File.write!(Path.join(copy, "marker"), "kept")
    assert TrackerPacks.run_copy(packs, pack, copies, nil) == {:ok, copy}
    assert File.exists?(Path.join(copy, "marker"))
    assert prepared(dir, id).reader == PackReader.reader()
    assert TrackerPacks.refresh(packs) == 0
  end
end
