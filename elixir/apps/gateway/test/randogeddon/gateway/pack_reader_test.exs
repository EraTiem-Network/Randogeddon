defmodule Randogeddon.Gateway.PackReaderTest do
  # A pack's zip read as data (PackReaderTest.kt): made-up packs, built here (no real pack's content)
  use ExUnit.Case, async: true

  import Randogeddon.Gateway.PackFiles

  alias Randogeddon.Gateway.PackJson
  alias Randogeddon.Gateway.PackReader
  alias Randogeddon.Gateway.PackReader.Lua
  alias Randogeddon.Gateway.PackReader.PackError

  defp place(name, area, x, y, size, checks), do: %{name: name, area: area, x: x, y: y, size: size, checks: checks}

  defp read!(files), do: files |> zip() |> PackReader.read_pack!()

  defp names(maps), do: Enum.map(maps, & &1.name)

  test "comments and trailing commas are read, a file that doesn't parse is left out and named" do
    world =
      ~s([{"name": "Old Well", "sections": [{"name": "Bucket",},], ) <>
        ~s("map_locations": [{"map": "Overworld", "x": 100, "y": 50,},],},])

    pack =
      read!([
        {"manifest.json", manifest()},
        {"maps.json", maps()},
        {"world.json", world},
        {"broken.json", ~s([{"name": "Nowhere", "sections": [)}
      ])

    assert pack.manifest.name == "Meadow Map Pack"
    assert pack.manifest.game_name == "Meadow Quest"
    assert pack.manifest.uid == "meadow_pack"
    assert pack.manifest.version == "1.2.0"

    assert pack.manifest.variants == [
             %{key: "full", name: "Full map", flags: ["map"]},
             %{key: "items", name: "Items only", flags: []}
           ]

    layout = PackReader.layout(pack, "full", %{"Bucket" => 1})
    assert names(layout.maps) == ["Overworld", "Cave"]
    assert [%{size: 20, border: 2}, %{size: 16}] = layout.maps
    assert hd(layout.maps).places == [place("Old Well", "", 100, 50, 20, ["Bucket"])]
    assert Enum.any?(layout.notes, &(&1 =~ "broken.json" and &1 =~ "doesn't parse")), inspect(layout.notes)
  end

  test "a pack inside one folder has that folder as its root" do
    pack =
      read!([
        {"Meadow Pack/manifest.json", ~s({"name": "Meadow"})},
        {"Meadow Pack/maps/maps.json", maps()},
        {"Meadow Pack/images/overworld.png", png(4, 3)},
        {"Meadow Pack/scripts/init.lua", ~s{Tracker:AddMaps("maps/maps.json")}}
      ])

    assert pack.root == "Meadow Pack/"
    assert "images/overworld.png" in pack.files
    # No variants: the root alone
    assert Enum.map(PackReader.variants(pack), & &1.key) == [""]
    layout = PackReader.layout(pack, "", nil)
    assert [%{image: "images/overworld.png"}, %{image: nil}] = layout.maps
    # The second map's image isn't there: named in the notes
    assert Enum.any?(layout.notes, &(&1 =~ "images/cave.png")), inspect(layout.notes)
    # Its bytes, read from the zip once more
    assert PackReader.read(pack, ["images/overworld.png"], PackReader.max_pack_image()) ==
             %{"images/overworld.png" => png(4, 3)}
  end

  test "a variant's file is taken over the root's of the same path, and another variant's never" do
    pack =
      read!([
        {"manifest.json", manifest()},
        {"scripts/init.lua", ~s{Tracker:AddMaps("maps/maps.json")}},
        {"maps/maps.json", maps()},
        {"full/maps/maps.json", ~s([{"name": "Big Overworld", "img": "images/overworld.png", "location_size": 24}])},
        {"full/images/overworld.png", png(8, 8)},
        {"images/overworld.png", png(2, 2)},
        # Only the items variant's: not the full one's
        {"items/scripts/extra.lua", ~s{Tracker:AddMaps("items/extra.json")}}
      ])

    full = PackReader.layout(pack, "full", nil)
    assert [%{name: "Big Overworld", size: 24, image: "full/images/overworld.png"}] = full.maps
    assert names(PackReader.layout(pack, "items", nil).maps) == ["Overworld", "Cave"]

    counts = for variant <- PackReader.variants(pack), do: length(elem(PackReader.maps_of(pack, variant.key), 0))
    assert counts == [1, 2]
  end

  @world ~s([{"name": "Old Well", "sections": [{"name": "Bucket"}], ) <>
           ~s("map_locations": [{"map": "Overworld", "x": 1, "y": 2}]}])

  test "the maps and locations files are the ones the Lua names, else the ones that look like them" do
    lua = """
    -- Tracker:AddMaps("old/maps.json")
    Tracker:AddMaps("maps/maps.json")
    Tracker : AddLocations( 'locations/overworld.json' )
    --[[ Tracker:AddLocations("locations/old.json") ]]
    Tracker:AddLocations("locations/" .. name .. ".json")
    Tracker:AddLocations("locations/missing.json")
    """

    assert Lua.declared_files(%{"init.lua" => lua}, :maps) == ["maps/maps.json"]

    assert Lua.declared_files(%{"init.lua" => lua}, :locations) ==
             ["locations/overworld.json", "locations/missing.json"]

    other =
      ~s([{"name": "Elsewhere", "sections": [{"name": "Bucket"}], ) <>
        ~s("map_locations": [{"map": "Overworld", "x": 9, "y": 9}]}])

    named =
      [
        {"manifest.json", ~s({"name": "Meadow"})},
        {"init.lua", lua},
        {"maps/maps.json", maps()},
        {"locations/overworld.json", @world},
        {"locations/old.json", other}
      ]
      |> read!()
      |> PackReader.layout("", %{"Bucket" => 1})

    # Only the named file's location
    assert names(hd(named.maps).places) == ["Old Well"]
    assert Enum.any?(named.notes, &(&1 =~ "locations/missing.json")), inspect(named.notes)

    # Without any call: by their content (a list of items has images too, but it is no maps file)
    found =
      [
        {"manifest.json", ~s({"name": "Meadow"})},
        {"maps/maps.json", maps()},
        {"locations/overworld.json", @world},
        {"items/items.json",
         ~s([{"name": "Lantern", "type": "toggle", "img": "images/lantern.png", "codes": "lantern"}])}
      ]
      |> read!()
      |> PackReader.layout("", %{"Bucket" => 1})

    assert names(found.maps) == ["Overworld", "Cave"]
    assert names(hd(found.maps).places) == ["Old Well"]
  end

  test "a maps or locations file the Lua names that isn't in the pack is named in the notes" do
    lua =
      ~s{Tracker:AddMaps("maps/maps.jsonc") Tracker:AddLocations("locations/start.jsonc") } <>
        ~s{Tracker:AddMaps("maps/extra.txt")}

    layout =
      [{"manifest.json", ~s({"name": "Meadow"})}, {"scripts/init.lua", lua}, {"maps/extra.txt", maps()}]
      |> read!()
      |> PackReader.layout("", %{"Bucket" => 1})

    assert layout.maps == []
    notes = Enum.join(layout.notes, "\n")
    assert notes =~ "maps file maps/maps.jsonc, which isn't in the pack"
    assert notes =~ "locations file locations/start.jsonc, which isn't in the pack"
    assert notes =~ ~r/maps\/extra.txt.*not read/
    assert notes =~ "No maps found"

    # None of the named ones there: the files that look like one, and a note that says so
    found =
      [
        {"manifest.json", ~s({"name": "Meadow"})},
        {"scripts/init.lua", ~s{Tracker:AddMaps("maps/gone.json")}},
        {"maps/maps.jsonc", maps()}
      ]
      |> read!()
      |> PackReader.layout("", nil)

    assert names(found.maps) == ["Overworld", "Cave"]
    assert Enum.any?(found.notes, &(&1 =~ "taken by their content instead, maps/maps.jsonc")), inspect(found.notes)
  end

  test "numbers written as strings are numbers, and a place's map is found in other case where it is the only one" do
    maps =
      ~s([{"name": "Overworld", "img": "images/overworld.png", "location_size": "24", ) <>
        ~s("location_border_thickness": " 3 "}, {"name": "Cave", "img": "images/cave.png"}])

    locations = """
    [
      {"name": "Old Well", "sections": [{"name": "Bucket", "item_count": "2"}],
        "map_locations": [{"map": "Overworld", "x": "100", "y": "50", "size": "30"}]},
      {"name": "Pool", "sections": [{"name": "Fish"}], "map_locations": [{"map": "cave", "x": 7.6, "y": "8"}]},
      {"name": "Nowhere", "sections": [{"name": "Chest"}], "map_locations": [{"map": "Overworld", "x": "left", "y": 1}]}
    ]
    """

    layout =
      [{"manifest.json", ~s({"name": "Meadow"})}, {"maps.jsonc", maps}, {"locations.jsonc", locations}]
      |> read!()
      |> PackReader.layout("", %{"Bucket" => 1, "Fish" => 2, "Chest" => 3})

    [overworld, cave] = layout.maps
    assert %{size: 24, border: 3} = overworld
    assert overworld.places == [place("Old Well", "", 100, 50, 30, ["Bucket"])]
    assert cave.places == [place("Pool", "", 8, 8, 16, ["Fish"])]
    # A string that is no number: no place
    assert layout.placed == 2
    refute Enum.any?(layout.notes, &(&1 =~ "doesn't have")), inspect(layout.notes)
  end

  @meadow_world """
  [
    {
      "name": "Overworld",
      "children": [
        {"name": "Old Well", "sections": [{"name": "Bucket"}],
          "map_locations": [{"map": "Overworld", "x": 100, "y": 50}]},
        {"name": "Hollow Oak", "sections": [{"name": "Chest"}],
          "map_locations": [{"map": "Overworld", "x": 30, "y": 40, "size": 12}]}
      ]
    },
    {
      "name": "Cave",
      "children": [
        {"name": "Hollow Oak", "sections": [{"name": "Chest"}], "map_locations": [{"map": "Cave", "x": 5, "y": 6}]},
        {"name": "Pool", "sections": [{"name": "Fish"}], "map_locations": [{"map": "Cave", "x": 7, "y": 8}]}
      ]
    },
    {"name": "Bucket Room", "parent": "@Overworld/Old Well", "sections": [{"name": "Rope"}],
      "map_locations": [{"map": "Overworld", "x": 101, "y": 51}]},
    {"name": "Signpost", "sections": [{"ref": "Cave/Pool/Fish"}, {"ref": "Nowhere/Thing"}],
      "map_locations": [{"map": "Overworld", "x": 2, "y": 3}]}
  ]
  """

  defp meadow(lua) do
    read!([
      {"manifest.json", ~s({"name": "Meadow"})},
      {"maps/maps.json", maps()},
      {"locations/world.json", @meadow_world},
      {"scripts/ids.lua", lua}
    ])
  end

  test "an ID table named Locations.MAPPING is read as Ship of Harkinian's pack names it" do
    table =
      Lua.id_table("""
      Locations.MAPPING = {
      \t--[1] = {{"@Links Pocket"}},
      \t[2] = {{"@Deku Tree/Boss Room/Queen Gohma"}},
      \t[3] = {{"@Dodongo's Cavern/Boss Room/King Dodongo"}},
      }
      """)

    assert table.entries == [
             {2, ["@Deku Tree/Boss Room/Queen Gohma"]},
             {3, ["@Dodongo's Cavern/Boss Room/King Dodongo"]}
           ]

    assert table.skipped == 0
    # Items.MAPPING is no location table
    assert Lua.id_table(~s(Items.MAPPING = { [1] = {{"kokiri_sword", "toggle"}} })) == nil
  end

  test "the pack's ID table links sections to the game's locations by ID" do
    lua = """
    -- The made-up IDs
    LOCATION_MAPPING = {
      [7001] = {"@Overworld/Old Well/Bucket"},
      [7002] = {"@Hollow Oak/Chest", "@Cave/Hollow Oak/Chest"},
      [BASE + 3] = {"@Cave/Pool/Fish"},
      [7004] = {"@Oak/Chest"},
      [0x1B5D] = {{"@Old Well/Bucket Room/Rope"}},
      [9999] = {"@Overworld/Old Well/Bucket"},
    }
    """

    table = Lua.id_table(lua)
    assert Enum.map(table.entries, &elem(&1, 0)) == [7001, 7002, 7004, 7005, 9999]
    assert Enum.at(table.entries, 1) == {7002, ["@Hollow Oak/Chest", "@Cave/Hollow Oak/Chest"]}
    assert table.skipped == 1

    game = %{"Well Bucket" => 7001, "Cave Oak Chest" => 7002, "Rope Room" => 7005, "Fish" => 7003, "Lost" => 7004}
    layout = PackReader.layout(meadow(lua), "", game)
    [overworld, cave] = Enum.map(layout.maps, fn map -> Map.new(map.places, &{&1.name, &1}) end)
    assert overworld["Old Well"].checks == ["Well Bucket"]
    # Ambiguous for "Hollow Oak/Chest": only the one named in full got it; the overworld's found nothing by its name
    assert cave["Hollow Oak"].checks == ["Cave Oak Chest"]
    refute Map.has_key?(overworld, "Hollow Oak")
    # Under its parent ("parent"), not where its file has it
    assert %{area: "Overworld/Old Well", checks: ["Rope Room"]} = overworld["Bucket Room"]
    notes = Enum.join(layout.notes, "\n")
    assert notes =~ "5 entries; 1 IDs not of the game, 2 sections not found or not one alone, 1 lines skipped"
    # What names no section alone, and why
    assert layout.id_unresolved == ["@Hollow Oak/Chest: 2 locations of that path", "@Oak/Chest: no such location"]
    assert layout.id_resolved == 3
    assert notes =~ "for example: @Hollow Oak/Chest (2 locations of that path); @Oak/Chest (no such location)"
  end

  test "each matched check names its section as PopTracker does, the ID table's first, a ref's target, else by name" do
    locations = """
    [
      {"name": "Valley", "sections": [{"name": "Gold"}, {"name": "Silver"}],
        "map_locations": [{"map": "Overworld", "x": 1, "y": 1}],
        "children": [{"name": "Shrine", "sections": [{"ref": "Valley/Gold"}],
          "map_locations": [{"map": "Cave", "x": 2, "y": 2}]}]},
      {"name": "Bucket", "sections": [{}], "map_locations": [{"map": "Overworld", "x": 3, "y": 3}]},
      {"name": "Mill", "sections": [{"name": "Flour"}], "map_locations": [{"map": "Overworld", "x": 4, "y": 4}]}
    ]
    """

    files = [{"manifest.json", ~s({"name": "Meadow"})}, {"maps.json", maps()}, {"locations.json", locations}]
    # One location for two sections: the first counts
    ids = ~s(LOCATION_MAPPING = { [1] = {"@Valley/Silver", "@Valley/Gold"} })
    game = %{"Treasure" => 1, "Bucket" => 2, "Flour" => 3, "Elsewhere" => 4}
    layout = PackReader.layout(read!(files ++ [{"ids.lua", ids}]), "", game)
    assert layout.check_sections == %{"Treasure" => "@Valley/Silver", "Bucket" => "@Bucket/", "Flour" => "@Mill/Flour"}
    # The shrine (a ref to the valley's gold) shows what the valley's gold stands for
    assert [%{checks: ["Treasure"]}] = Enum.at(layout.maps, 1).places
    codes = MapSet.new(layout.sections, & &1.code)
    assert Enum.all?(Map.values(layout.check_sections), &MapSet.member?(codes, &1))
    # Without a game nothing is matched
    assert PackReader.layout(read!(files), "", nil).check_sections == %{}
  end

  @layouts """
  {
    // the main view
    "tracker_default": {
      "type": "container",
      "content": {
        "type": "tabbed",
        "tabs": [
          {
            "title": "World",
            "content": {
              "type": "dock",
              "content": [
                {"type": "group", "header": "Above", "content": {"type": "map", "maps": ["overworld"]}},
                {
                  "type": "tabbed",
                  "tabs": [
                    {"title": "Underground", "content": {"type": "layout", "key": "cave_view"}},
                    {"title": "Items", "content": {"type": "itemgrid", "rows": [["lantern"]]}},
                  ],
                },
              ],
            },
          },
          {"title": "Everything",
            "content": {"type": "array", "content": [{"type": "map"}, {"type": "map", "maps": ["Cave"]}]}},
          {"title": "Loop", "content": {"type": "layout", "key": "loop_a"}},
          {"title": "Elsewhere", "content": {"type": "map", "maps": ["Nowhere"]}},
        ],
      },
    },
    "cave_view": {"type": "array", "content": [{"type": "map", "maps": ["Cave", "Cave"]}]},
    "loop_a": {"type": "container",
      "content": [{"type": "layout", "key": "loop_b"}, {"type": "map", "maps": ["Cave"]}]},
    "loop_b": {"type": "layout", "key": "loop_a"},
  }
  """

  test "the tabs of the layouts the Lua names, each with the maps shown below it" do
    lua = """
    Tracker:AddMaps("maps/maps.json")
    Tracker:AddLayouts("layouts/items.jsonc")
    Tracker:AddLayouts("layouts/tracker.jsonc")
    -- Tracker:AddLayouts("layouts/old.json")
    """

    items =
      ~s({"tracker_horizontal": {"type": "tabbed", "tabs": [{"title": "Underground", ) <>
        ~s("content": {"type": "map", "maps": ["Overworld"]}}]}})

    old =
      ~s({"tracker_default": {"type": "tabbed", ) <>
        ~s("tabs": [{"title": "Old", "content": {"type": "map", "maps": ["Cave"]}}]}})

    layout =
      [
        {"manifest.json", ~s({"name": "Meadow"})},
        {"scripts/init.lua", lua},
        {"maps/maps.json", maps()},
        # Named first: its tab comes first, the same title's maps after it are added
        {"layouts/items.jsonc", items},
        {"layouts/tracker.jsonc", @layouts},
        {"layouts/old.json", old}
      ]
      |> read!()
      |> PackReader.layout("", nil)

    # World: its own map (in other case) and its inner tab's; a map view of every map, a tab without a map or with
    # none of the variant's: not listed; the loop followed once
    assert layout.tabs == [
             %{title: "Underground", maps: ["Overworld", "Cave"]},
             %{title: "World", maps: ["Overworld", "Cave"]},
             %{title: "Loop", maps: ["Cave"]}
           ]
  end

  test "a section with ref stands for the section it names" do
    layout = PackReader.layout(meadow(""), "", %{"Fish" => 1})
    signpost = Enum.find(hd(layout.maps).places, &(&1.name == "Signpost"))
    # The square's own place and size, the map's size where it gives none
    assert signpost == place("Signpost", "", 2, 3, 20, ["Fish"])
    assert Enum.at(layout.maps, 1).places == [place("Pool", "Cave", 7, 8, 16, ["Fish"])]
    # A ref isn't a check of its own: of the five (Bucket, the two Chests, Fish, Rope) four found nothing
    assert %{unmatched: 4, placed: 1, locations: 1} = layout
  end

  test "by name the section's own first, the location's where it is alone, then the location with the section" do
    locations = """
    [
      {"name": "Shrine", "sections": [{"name": "Offering"}], "map_locations": [{"map": "Overworld", "x": 1, "y": 1}]},
      {"name": "Lone Tree", "sections": [{"name": "Apple"}], "map_locations": [{"map": "Overworld", "x": 2, "y": 2}]},
      {"name": "Tower", "sections": [{"name": "Top"}, {"name": "Base"}],
        "map_locations": [{"map": "Overworld", "x": 3, "y": 3}]},
      {"name": "Mill", "sections": [{"name": "Sack"}], "map_locations": [{"map": "Overworld", "x": 4, "y": 4}]},
      {"name": "Gate", "sections": [{}, {"name": "Lock"}, {"name": "Banner", "hosted_item": "banner"}],
        "map_locations": [{"map": "Overworld", "x": 5, "y": 5}]},
      {"name": "Pond", "sections": [{"name": "Frog"}], "map_locations": [{"map": "Overworld", "x": 6, "y": 6}]}
    ]
    """

    names = [
      "Offering",
      "Shrine - Offering",
      "Lone Tree",
      "Tower",
      "Tower: Top",
      "Tower Base",
      "Mill - Sack",
      "Gate",
      "Gate - Lock",
      "Elsewhere"
    ]

    game = names |> Enum.with_index() |> Map.new()

    layout =
      [{"manifest.json", ~s({"name": "Meadow"})}, {"maps.json", maps()}, {"locations.json", locations}]
      |> read!()
      |> PackReader.layout("", game)

    places = Map.new(hd(layout.maps).places, &{&1.name, &1.checks})
    assert places["Shrine"] == ["Offering"]
    assert places["Lone Tree"] == ["Lone Tree"]
    assert places["Tower"] == ["Tower: Top", "Tower Base"]
    assert places["Mill"] == ["Mill - Sack"]
    # The only unnamed section: the location's name; a hosted item is no check
    assert places["Gate"] == ["Gate", "Gate - Lock"]
    assert places["Pond"] == nil
    assert %{unmatched: 1, locations: 10, placed: 7} = layout
  end

  test "a zip that leads out, holds too much or isn't a pack is refused" do
    refused = fn bytes ->
      assert {:error, why} = PackReader.read_pack(bytes)
      assert_raise PackError, fn -> PackReader.read_pack!(bytes) end
      why
    end

    ok = {"manifest.json", ~s({"name": "Meadow"})}
    assert refused.(zip([ok, {"../evil.json", "[]"}])) =~ "leads out"
    assert refused.(zip([ok, {"/etc/evil.json", "[]"}])) =~ "leads out"
    assert refused.(zip([ok, {"C:/evil.json", "[]"}])) =~ "leads out"
    assert refused.(zip([ok, {"maps\\..\\..\\evil.json", "[]"}])) =~ "leads out"
    assert refused.(zip([ok | for(n <- 0..4999, do: {"f#{n}.txt", ""})])) =~ "more than 5000 files"
    assert refused.(zip([{"maps.json", maps()}])) =~ "no manifest.json"
    assert refused.(zip([{"a/b/manifest.json", ~s({"name": "Deep"})}])) =~ "no manifest.json"
    assert refused.(zip([{"manifest.json", ~s({"game_name": "Meadow Quest"})}])) =~ "names no pack"
    assert refused.(zip([{"manifest.json", "not json"}])) =~ "names no pack"
    assert refused.("not a zip") =~ "no valid zip"
    assert refused.(:binary.copy(<<0>>, PackReader.max_pack_bytes() + 1)) =~ "larger than 64 MB"
    # 512 MB unpacked: zeros pack small
    assert refused.(zip([ok, {"images/huge.png", {:zeros, 513}}])) =~ "unpacks to more than 512 MB"
  end

  test "a JSON or Lua file over 8 MB isn't read, and says so" do
    huge = "[" <> String.duplicate(" ", 8 * 1024 * 1024) <> "]"
    pack = read!([{"manifest.json", ~s({"name": "Meadow"})}, {"huge.json", huge}])
    refute Map.has_key?(pack.texts, "huge.json")
    assert Enum.any?(pack.notes, &(&1 =~ "huge.json" and &1 =~ "8 MB")), inspect(pack.notes)
  end

  test "a pack's path never leads out of it" do
    assert PackReader.pack_path("./images\\map.png") == "images/map.png"
    assert PackReader.pack_path("/images//map.png") == "images/map.png"
    assert PackReader.pack_path("../images/map.png") == nil
    assert PackReader.pack_path("C:/map.png") == nil
    assert PackReader.pack_path("") == nil
  end

  test "lenient JSON: comments, trailing commas, numbers as written, the first place of a key with its last value" do
    assert {:ok, {:obj, [{"a", {:lit, "1.50"}}, {"b", [nil, {:lit, "true"}]}]}} =
             PackJson.parse(~s(// x\n{"a": 2, /* y */ "b": [null, true,], "a": 1.50,}))

    assert {:error, "Unexpected JSON token at offset " <> _} = PackJson.parse("[1, 2")
    assert PackJson.to_double("1e3") == 1000.0
    assert PackJson.to_double("-.5") == -0.5
    assert PackJson.to_double("left") == nil
    assert PackJson.round_int(7.5) == 8
    assert PackJson.round_int(-7.5) == -7
  end
end
