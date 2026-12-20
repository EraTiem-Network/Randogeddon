defmodule Randogeddon.Gateway.PackItemsReaderTest do
  # A pack's items and item layouts read as data (PackItemsReaderTest.kt): made-up packs, built here
  use ExUnit.Case, async: true

  import Randogeddon.Gateway.PackFiles

  alias Randogeddon.Core.Models.PackItems
  alias Randogeddon.Gateway.PackItemsReader
  alias Randogeddon.Gateway.PackReader

  @manifest {"manifest.json", ~s({"name": "Meadow"})}
  @five [5, 5, 5, 5]

  defp items_of(files, variant \\ ""), do: [@manifest | files] |> zip() |> PackReader.read_pack!() |> read(variant)

  defp read(contents, variant), do: PackItemsReader.read_items(contents, variant)

  defp node(kind, fields), do: PackItems.new_node(kind, fields)

  defp item(code, fields \\ []), do: PackItems.new_item(code, fields)

  # A grid of one cell, item `item`, as the defaults make it
  defp cell(item), do: node(:grid, rows: [[item]], margin: @five)

  defp sprite(key, member, width \\ 0, height \\ 0), do: %{key: key, member: member, width: width, height: height}

  @items """
  // Made-up items
  [
    {"name": "Lantern", "type": "toggle", "img": "/images/Lantern.png", "codes": "lantern, light",
      "overlay_background": "#000"},
    {"name": "Sword", "type": "progressive", "allow_disabled": "false", "codes": "sword", "stages": [
      {"name": "Wooden Sword", "img": "images/sword1.png", "codes": "sword1"},
      {"img": "./images/sword2.png", "codes": "sword2", "img_mods": "overlay|images/star.png,grey"},
    ]},
    {"name": "Arrows", "type": "consumable", "img": "images/arrows.png", "codes": "arrows", "max_quantity": 30,
      "overlay_align": "left", "badge_font_size": -2},
    {"name": "Boots", "type": "composite_toggle", "item_left": "lantern", "item_right": "arrows", "codes": "boots",
      "images": [
        {"left": false, "right": false, "img": "images/boots0.png"},
        {"left": true, "right": true, "img": "images/boots1.png", "disabled_img": "images/boots1d.png"},
      ]},
    {"name": "Key", "type": "toggle_badged", "base_item": "keybase", "img": "images/badge.png", "codes": "key"},
    {"name": "Key Ring", "type": "static", "img": "images/ring.png", "codes": "keybase", "overlay_font_size": 14},
  ]
  """

  test "items are read in load order, a code is the first item's that has it, and each cell code is one item" do
    lua = """
    Tracker:AddItems("items/items.jsonc")
    Tracker:AddItems("items/more.json")
    Tracker:AddItems("items/broken.json")
    Tracker:AddItems("items/missing.json")
    Tracker:AddLayouts("layouts/tracker.json")
    """

    layouts = """
    {"tracker_default": {"type": "itemgrid", "item_size": 1, "rows": [
      ["lantern", "light", "sword2", "sword"],
      ["arrows", "boots", "key", "nowhere", ""]
    ]}}
    """

    read =
      items_of([
        {"scripts/init.lua", lua},
        {"items/items.jsonc", @items},
        {"items/more.json",
         ~s([{"name": "Second Light", "type": "toggle", "img": "images/lamp.png", "codes": "light"}])},
        {"items/broken.json", ~s([{"name": "Nothing", )},
        {"layouts/tracker.json", layouts},
        # In another letter case than the item writes it
        {"images/lantern.png", png(30, 20)},
        {"images/sword1.png", png(32, 48)},
        {"images/sword2.png", png(64, 32)},
        {"images/star.png", png(8, 8)},
        {"images/arrows.png", png(16, 16)},
        {"images/lamp.png", png(4, 4)},
        {"images/boots0.png", png(20, 20)},
        {"images/boots1.png", png(24, 20)},
        {"images/badge.png", png(10, 10)},
        {"images/ring.png", png(32, 32)}
      ])

    grid = read.items
    codes = ~w(lantern light sword2 sword arrows boots key nowhere keybase)
    assert Enum.map(grid.items, & &1.code) == codes
    rows = [[0, 1, 2, 3], [4, 5, 6, 7, -1]]
    assert grid.all == node(:grid, rows: rows, width: 16, height: 16, margin: @five)
    assert grid.compact == nil
    # "light" is the first item's (not the later file's)
    lantern =
      item("lantern", name: "Lantern", type: "toggle", overlay_background: "#000", image_width: 30, image_height: 20)

    assert Enum.at(grid.items, 0) == lantern
    assert Enum.at(grid.items, 1) == %{lantern | code: "light"}
    # A stage's code: its item, with all its stages
    sword =
      item("sword2",
        name: "Sword",
        type: "progressive",
        stages: ["Wooden Sword", ""],
        allow_disabled: false,
        image_width: 64,
        image_height: 48
      )

    assert Enum.at(grid.items, 2) == sword
    assert Enum.at(grid.items, 3) == %{sword | code: "sword"}

    assert Enum.at(grid.items, 4) ==
             item("arrows",
               name: "Arrows",
               type: "consumable",
               max: 30,
               overlay_align: -1,
               overlay_size: 9,
               image_width: 16,
               image_height: 16
             )

    # Its composite images' sizes (the missing one not known)
    assert %{image_width: 24, image_height: 20} = Enum.at(grid.items, 5)
    # A badged item's base: an item of its own, named by no cell
    key = item("key", name: "Key", type: "toggle_badged", base: 8, image_width: 10, image_height: 10)
    assert Enum.at(grid.items, 6) == key
    assert Enum.at(grid.items, 7) == item("nowhere")

    assert Enum.at(grid.items, 8) ==
             item("keybase", name: "Key Ring", type: "static", overlay_size: 14, image_width: 32, image_height: 32)

    assert grid.disabled == ["grey"]
    # Every image a cell shows (the overlay too, the base item's too), in the cells' box; the path as the pack has it
    keys = ~w(lantern sword1 sword2 star arrows boots0 boots1 badge ring)
    assert Enum.map(read.images, & &1.key) == Enum.map(keys, &"images/#{&1}.png")
    assert hd(read.images) == sprite("images/lantern.png", "images/lantern.png", 16, 16)
    assert Enum.all?(read.images, &(&1.width == 16 and &1.height == 16))

    assert %{codes_unresolved: 1, codes_resolved: 7, images_wanted: 10, images_found: 9, items_read: 7} =
             Map.take(read, [:codes_unresolved, :codes_resolved, :images_wanted, :images_found, :items_read])

    notes = Enum.join(read.notes, " | ")
    assert notes =~ "images/boots1d.png (not in the pack)"
    assert notes =~ "1 codes of its item layouts" and notes =~ "nowhere"
    assert notes =~ "items/missing.json"
    assert notes =~ "items/broken.json doesn't parse"
  end

  test "the items files are the ones that look like one where the Lua names none, also with a root in a folder" do
    read =
      [
        {"Meadow/manifest.json", ~s({"name": "Meadow"})},
        {"Meadow/items.jsonc", @items},
        {"Meadow/locations.json", ~s([{"name": "Well", "sections": [{"name": "Bucket"}], "type": "x", "codes": "y"}])},
        {"Meadow/layouts.json", ~s({"tracker_default": {"type": "itemgrid", "rows": [["keybase"]]}})},
        {"Meadow/images/ring.png", png(32, 32)}
      ]
      |> zip()
      |> PackReader.read_pack!()
      |> read("")

    assert [%{name: "Key Ring"}] = read.items.items
    assert read.images == [sprite("images/ring.png", "Meadow/images/ring.png", 32, 32)]
  end

  test "a grid's cells, their sizes from the table and in pixels, its gaps and margins" do
    layouts = """
    {"tracker_default": {"type": "array", "content": [
      {"type": "itemgrid", "rows": [["a"]]},
      {"type": "itemgrid", "item_size": 5, "item_margin": "-2,3", "margin": "1,2,3,4", "h_alignment": "right",
        "item_h_alignment": "center", "item_v_alignment": "bottom", "rows": [["b"]]},
      {"type": "itemgrid", "item_size": "3,40", "item_width": 50, "item_margin": 1, "margin": 0, "h_alignment": "left",
        "rows": [["c"]]},
      {"type": "itemgrid", "item_size": "12", "item_height": "20", "margin": "2,6", "rows": [["d", ""], [""]]}
    ]}}
    """

    all = items_of([{"layouts.json", layouts}]).items.all
    assert %{kind: :column, margin: @five} = all

    assert all.children == [
             cell(0),
             node(:grid,
               rows: [[1]],
               width: 64,
               height: 64,
               gap_x: -2,
               gap_y: 3,
               margin: [1, 2, 3, 4],
               align: 1,
               image_h: 0,
               image_v: 1
             ),
             node(:grid, rows: [[2]], width: 50, height: 40, gap_x: 1, gap_y: 1, align: -1),
             node(:grid, rows: [[3, -1], [-1]], width: 12, height: 20, margin: [2, 6, 2, 6])
           ]

    # 0 to 7 from the table
    grids = Enum.map_join(0..7, ",", &~s({"type": "itemgrid", "item_size": #{&1}, "rows": [["i#{&1}"]]}))
    sizes = items_of([{"layouts.json", ~s({"tracker_default": {"type": "array", "content": [#{grids}]}})}])
    expected = Enum.map([8, 16, 24, 32, 48, 64, 96, 128], &{&1, &1})
    assert Enum.map(sizes.items.all.children, &{&1.width, &1.height}) == expected
  end

  test "a dock is nested rows and columns in its docking order" do
    layouts = """
    {"tracker_default": {"type": "dock", "content": [
      {"type": "itemgrid", "dock": "top", "rows": [["a"]]},
      {"type": "itemgrid", "dock": "left", "rows": [["b"]]},
      {"type": "itemgrid", "rows": [["c"]]},
      {"type": "itemgrid", "dock": "right", "rows": [["d"]]}
    ]},
    "tracker_broadcast": {"type": "dock", "content": [
      {"type": "itemgrid", "dock": "left", "rows": [["a"]]},
      {"type": "itemgrid", "rows": [["b"]]},
      {"type": "map", "dock": "right"},
      {"type": "itemgrid", "rows": [["c"]]}
    ]},
    "tracker_vertical": {"type": "itemgrid", "rows": [["e"]]}}
    """

    grid = items_of([{"layouts.json", layouts}]).items
    assert grid.all == node(:column, children: [cell(0), node(:row, children: [cell(1), cell(2), cell(3)])])
    # Every docked one left or right: the others side by side
    assert grid.compact == node(:row, children: [cell(0), cell(1), cell(2)])
    assert Enum.map(grid.items, & &1.code) == ~w(a b c d)
  end

  test "arrays have their margin outside another array only, and nodes without an item go" do
    layouts = """
    {"tracker_default": {"type": "array", "content": [
      {"type": "array", "orientation": "horizontal", "content": [
        {"type": "itemgrid", "rows": [["a"]]},
        {"type": "itemgrid", "rows": [["b"]]}
      ]},
      {"type": "array", "content": [{"type": "itemgrid", "rows": [["c"]]}]},
      {"type": "array", "margin": "2", "content": [{"type": "text", "text": "Only words"}]},
      {"type": "container", "content": [{"type": "text", "text": "Keys"}, {"type": "itemgrid", "rows": [["d"]]}]},
      {"type": "recentpins"},
      {"type": "canvas", "content": [{"type": "itemgrid", "rows": [["", ""]]}]},
      {"type": "array", "orientation": "horizontal", "margin": "0,4",
        "content": [{"type": "itemgrid", "rows": [["e"]]}]}
    ]}}
    """

    assert items_of([{"layouts.json", layouts}]).items.all ==
             node(:column,
               children: [
                 node(:row, children: [cell(0), cell(1)]),
                 cell(2),
                 node(:column, children: [node(:text, title: "Keys"), cell(3)]),
                 node(:row, children: [cell(4)], margin: [0, 4, 0, 4])
               ],
               margin: @five
             )
  end

  test "groups and tabs, a tab with a map left out, and its items taken where nothing else has one" do
    layouts = """
    {"tracker_default": {"type": "tabbed", "tabs": [
      {"title": "Items",
        "content": {"type": "group", "header": "Gear", "content": {"type": "itemgrid", "rows": [["a"]]}}},
      {"title": "Map", "content": {"type": "dock", "content": [{"type": "map", "dock": "left"},
        {"type": "itemgrid", "rows": [["b"]]}]}},
      {"title": "Dungeons", "content": {"type": "layout", "key": "dungeons"}},
      {"title": "Empty", "content": {"type": "text", "text": "Nothing"}}
    ]},
    "dungeons": {"type": "itemgrid", "rows": [["c"]]},
    "tracker_broadcast": {"type": "tabbed", "tabs": [
      {"title": "Only", "content": {"type": "itemgrid", "rows": [["a"]]}},
      {"title": "With map", "content": [{"type": "layout", "key": "overworld"}, {"type": "itemgrid", "rows": [["d"]]}]}
    ]},
    "overworld": {"type": "map", "maps": ["Overworld"]}}
    """

    grid = items_of([{"layouts.json", layouts}]).items

    assert grid.all ==
             node(:tabs,
               children: [
                 node(:column, children: [node(:group, children: [cell(0)], title: "Gear")], title: "Items"),
                 node(:column, children: [cell(1)], title: "Dungeons")
               ]
             )

    # One tab left: its content alone
    assert grid.compact == cell(0)
    assert Enum.map(grid.items, & &1.code) == ~w(a c)

    # Every item in a tab with a map: those tabs then, without the maps
    mapped = """
    {"tracker_default": {"type": "tabbed", "tabs": [
      {"title": "Map",
        "content": {"type": "array", "content": [{"type": "map"}, {"type": "itemgrid", "rows": [["a"]]}]}},
      {"title": "Other map", "content": {"type": "map"}}
    ]}}
    """

    assert items_of([{"layouts.json", mapped}]).items.all == node(:column, children: [cell(0)], margin: @five)
  end

  test "the root's definition with the most item cells, the last on a tie, layouts by key, a key no file has" do
    lua = """
    Tracker:AddLayouts("layouts/a.json")
    Tracker:AddLayouts("layouts/b.json")
    Tracker:AddLayouts("layouts/c.json")
    """

    b = """
    {"tracker_default": {"type": "array", "content": [
      {"type": "layout", "key": "shared"},
      {"type": "layout", "key": "nowhere"},
      {"type": "layout", "key": "tracker_default"}
    ]},
    "shared": {"type": "itemgrid", "rows": [["s2"]]}}
    """

    c = """
    {"tracker_default": {"type": "text", "text": "Added at run time"},
    "tracker_horizontal": {"type": "itemgrid", "rows": [["h"]]}}
    """

    a =
      ~s({"tracker_default": {"type": "itemgrid", "rows": [["a"]]}, ) <>
        ~s("shared": {"type": "itemgrid", "rows": [["s1"]]}})

    read = items_of([{"scripts/init.lua", lua}, {"layouts/a.json", a}, {"layouts/b.json", b}, {"layouts/c.json", c}])
    # b's (one cell as a's, the later on a tie): c's has no item; the later file's `shared`; no loop into itself
    assert read.items.all == node(:column, children: [cell(0)], margin: @five)
    assert Enum.map(read.items.items, & &1.code) == ["s2"]
    assert Enum.any?(read.notes, &(&1 =~ "nowhere" and &1 =~ "no layouts file has")), inspect(read.notes)

    # Three definitions, the last with fewer cells than the first: the first; the broadcast root likewise
    most_a = """
    {"tracker_default": {"type": "itemgrid", "rows": [["a", "b", "c"]]},
    "tracker_broadcast": {"type": "itemgrid", "rows": [["a", "b"]]}}
    """

    most_b =
      ~s({"tracker_default": {"type": "text", "text": "No items"}, ) <>
        ~s("tracker_broadcast": {"type": "itemgrid", "rows": [["c"]]}})

    most_c =
      ~s({"tracker_default": {"type": "tabbed", "tabs": [{"title": "Map", ) <>
        ~s("content": [{"type": "map"}, {"type": "item", "item": "d"}]}]}})

    most =
      items_of([
        {"scripts/init.lua", lua},
        {"layouts/a.json", most_a},
        {"layouts/b.json", most_b},
        {"layouts/c.json", most_c}
      ])

    assert most.items.all == node(:grid, rows: [[0, 1, 2]], margin: @five)
    assert most.items.compact == node(:grid, rows: [[0, 1]], margin: @five)
    assert Enum.map(most.items.items, & &1.code) == ~w(a b c)

    # The first root name defined with an item cell: tracker_horizontal where tracker_default has none
    horizontal =
      items_of([
        {"layouts.json",
         ~s({"tracker_default": {"type": "map"}, ) <> ~s("tracker_horizontal": {"type": "itemgrid", "rows": [["h"]]}})}
      ])

    assert horizontal.items.all == cell(0)
  end

  test "the broadcast layout only where it differs from the main one, and no item grid without an item layout" do
    same = ~s({"type": "itemgrid", "rows": [["a", "b"]]})
    both = items_of([{"layouts.json", ~s({"tracker_default": #{same}, "tracker_broadcast": #{same}})}])
    assert both.items.all != nil
    assert both.items.compact == nil
    broadcast = items_of([{"layouts.json", ~s({"tracker_broadcast": #{same}, "tracker_default": {"type": "map"}})}])
    assert broadcast.items.all == nil
    assert broadcast.items.compact == node(:grid, rows: [[0, 1]], margin: @five)
    # An older pack's broadcast file: one node with content
    older = items_of([{"broadcast.json", ~s({"type": "container", "content": #{same}})}])
    assert older.items.compact == node(:grid, rows: [[0, 1]], margin: @five)
    none = items_of([{"items.json", @items}, {"layouts.json", ~s({"tracker_default": {"type": "map"}})}])
    assert %{items: nil, images: [], items_read: 6} = none
  end

  test "an item node is its items' natural size unless it gives one" do
    layouts = """
    {"tracker_default": {"type": "array", "orientation": "horizontal", "content": [
      {"type": "item", "item": "lantern"},
      {"type": "item", "item": "lantern", "item_size": 2, "margin": "3"},
      {"type": "item", "item": "sword", "width": 40, "height": "30", "item_h_alignment": "right"},
      {"type": "item", "item": "nothing"},
      {"type": "item", "item": "key"},
      {"type": "item", "item": ""}
    ]}}
    """

    read =
      items_of([
        {"items.json", @items},
        {"layouts.json", layouts},
        {"images/Lantern.png", png(30, 20)},
        {"images/sword1.png", png(32, 48)},
        {"images/ring.png", png(40, 36)}
      ])

    assert read.items.all.children == [
             node(:item, item: 0, width: 30, height: 20),
             node(:item, item: 0, width: 24, height: 24, margin: [3, 3, 3, 3]),
             node(:item, item: 1, width: 40, height: 30, image_h: 1),
             node(:item, item: 2, width: 32, height: 32),
             # A badged item without an image of its own: its base item's
             node(:item, item: 3, width: 40, height: 36)
           ]

    images = Map.new(read.images, &{&1.key, &1})
    # Shown at its own size too: no smaller than 128 (twice 64)
    assert images["images/lantern.png"] == sprite("images/lantern.png", "images/Lantern.png", 64, 64)
    assert images["images/sword1.png"] == sprite("images/sword1.png", "images/sword1.png", 40, 30)
    # Only at its own size: no box
    assert images["images/ring.png"] == sprite("images/ring.png", "images/ring.png")
  end

  test "what disabled stands for comes from the variant's settings over the root's" do
    pack =
      [
        {"manifest.json", ~s({"name": "Meadow", "variants": {"full": {}, "small": {}}})},
        {"layouts.json", ~s({"tracker_default": {"type": "itemgrid", "rows": [["a"]]}})},
        {"settings.json", ~s({"disabled_image_filter": "grey, dim"})},
        {"full/settings.json", ~s({"disabled_image_filter": "saturation|0.2"})}
      ]
      |> zip()
      |> PackReader.read_pack!()

    assert read(pack, "full").items.disabled == ["saturation|0.2"]
    assert read(pack, "small").items.disabled == ["grey", "dim"]
    plain = items_of([{"layouts.json", ~s({"tracker_default": {"type": "itemgrid", "rows": [["a"]]}})}])
    assert plain.items.disabled == ["grey"]
  end

  test "the image files the Lua names get a sprite, without a box and without a note where they are no file" do
    lua = """
    local icon = "images/custom.png"
    local other = 'images/none.png'
    -- local old = "images/commented.png"
    """

    read =
      items_of([
        {"scripts/items.lua", lua},
        {"layouts.json", ~s({"tracker_default": {"type": "itemgrid", "rows": [["made_by_lua"]]}})},
        {"images/custom.png", png(12, 12)},
        {"images/commented.png", png(12, 12)}
      ])

    assert read.images == [sprite("images/custom.png", "images/custom.png")]
    refute Enum.any?(read.notes, &(&1 =~ "none.png")), inspect(read.notes)
    assert read.items.items == [item("made_by_lua")]
  end

  test "overlays are found in mods, and a tree over the cells' limit is left out with a note" do
    assert PackItemsReader.overlays_in("grey, overlay|images/a.png|grey,dim,Overlay| b.png ,overlay|") ==
             ["images/a.png", "b.png"]

    rows = Enum.map_join(1..51, ",", fn r -> "[" <> Enum.map_join(1..100, ",", &~s("c#{r}-#{&1}")) <> "]" end)
    read = items_of([{"layouts.json", ~s({"tracker_default": {"type": "itemgrid", "rows": [#{rows}]}})}])
    assert read.items == nil
    assert Enum.any?(read.notes, &(&1 =~ "tracker_default is left out" and &1 =~ "5000 cells")), inspect(read.notes)
  end

  test "an image's key: trimmed, slashes, no leading ./ or /, lower case" do
    assert PackItemsReader.image_key(" ././/Images\\Lantern.PNG ") == "images/lantern.png"
  end
end
