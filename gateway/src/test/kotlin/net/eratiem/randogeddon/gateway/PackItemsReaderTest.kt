package net.eratiem.randogeddon.gateway

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.PackItem
import net.eratiem.randogeddon.shared.PackItemNode
import net.eratiem.randogeddon.shared.PackNodeKind.COLUMN
import net.eratiem.randogeddon.shared.PackNodeKind.GRID
import net.eratiem.randogeddon.shared.PackNodeKind.GROUP
import net.eratiem.randogeddon.shared.PackNodeKind.ITEM
import net.eratiem.randogeddon.shared.PackNodeKind.ROW
import net.eratiem.randogeddon.shared.PackNodeKind.TABS
import net.eratiem.randogeddon.shared.PackNodeKind.TEXT

/** A pack's items and item layouts read as data: made-up packs, built here (no real pack's content). */
class PackItemsReaderTest {
  private val manifest = "manifest.json" to """{"name": "Meadow"}"""
  private val five = listOf(5, 5, 5, 5)

  private fun itemsOf(vararg files: Pair<String, Any>, variant: String = ""): PackItemsRead = readPack(zip(manifest, *files)).readItems(variant)

  /** A grid of one cell, item [item], as the defaults make it. */
  private fun cell(item: Int) = PackItemNode(GRID, rows = listOf(listOf(item)), margin = five)

  private val items = """
    // Made-up items
    [
      {"name": "Lantern", "type": "toggle", "img": "/images/Lantern.png", "codes": "lantern, light", "overlay_background": "#000"},
      {"name": "Sword", "type": "progressive", "allow_disabled": "false", "codes": "sword", "stages": [
        {"name": "Wooden Sword", "img": "images/sword1.png", "codes": "sword1"},
        {"img": "./images/sword2.png", "codes": "sword2", "img_mods": "overlay|images/star.png,grey"},
      ]},
      {"name": "Arrows", "type": "consumable", "img": "images/arrows.png", "codes": "arrows", "max_quantity": 30, "overlay_align": "left", "badge_font_size": -2},
      {"name": "Boots", "type": "composite_toggle", "item_left": "lantern", "item_right": "arrows", "codes": "boots", "images": [
        {"left": false, "right": false, "img": "images/boots0.png"},
        {"left": true, "right": true, "img": "images/boots1.png", "disabled_img": "images/boots1d.png"},
      ]},
      {"name": "Key", "type": "toggle_badged", "base_item": "keybase", "img": "images/badge.png", "codes": "key"},
      {"name": "Key Ring", "type": "static", "img": "images/ring.png", "codes": "keybase", "overlay_font_size": 14},
    ]
  """.trimIndent()

  @Test
  fun `items are read in load order, a code is the first item's that has it, and each cell code is one item`() {
    val read = itemsOf(
      "scripts/init.lua" to """
        Tracker:AddItems("items/items.jsonc")
        Tracker:AddItems("items/more.json")
        Tracker:AddItems("items/broken.json")
        Tracker:AddItems("items/missing.json")
        Tracker:AddLayouts("layouts/tracker.json")
      """.trimIndent(),
      "items/items.jsonc" to items,
      "items/more.json" to """[{"name": "Second Light", "type": "toggle", "img": "images/lamp.png", "codes": "light"}]""",
      "items/broken.json" to """[{"name": "Nothing", """,
      "layouts/tracker.json" to """
        {"tracker_default": {"type": "itemgrid", "item_size": 1, "rows": [
          ["lantern", "light", "sword2", "sword"],
          ["arrows", "boots", "key", "nowhere", ""]
        ]}}
      """.trimIndent(),
      // In another letter case than the item writes it
      "images/lantern.png" to png(30, 20),
      "images/sword1.png" to png(32, 48),
      "images/sword2.png" to png(64, 32),
      "images/star.png" to png(8, 8),
      "images/arrows.png" to png(16, 16),
      "images/lamp.png" to png(4, 4),
      "images/boots0.png" to png(20, 20),
      "images/boots1.png" to png(24, 20),
      "images/badge.png" to png(10, 10),
      "images/ring.png" to png(32, 32),
    )
    val grid = assertNotNull(read.items)
    assertEquals(listOf("lantern", "light", "sword2", "sword", "arrows", "boots", "key", "nowhere", "keybase"), grid.items.map { it.code })
    assertEquals(PackItemNode(GRID, rows = listOf(listOf(0, 1, 2, 3), listOf(4, 5, 6, 7, -1)), width = 16, height = 16, margin = five), grid.all)
    assertNull(grid.compact)
    // "light" is the first item's (not the later file's)
    assertEquals(PackItem("lantern", "Lantern", "toggle", overlayBackground = "#000", imageWidth = 30, imageHeight = 20), grid.items[0])
    assertEquals(grid.items[0].copy(code = "light"), grid.items[1])
    // A stage's code: its item, with all its stages
    val sword = PackItem("sword2", "Sword", "progressive", stages = listOf("Wooden Sword", ""), allowDisabled = false, imageWidth = 64, imageHeight = 48)
    assertEquals(sword, grid.items[2])
    assertEquals(sword.copy(code = "sword"), grid.items[3])
    assertEquals(PackItem("arrows", "Arrows", "consumable", max = 30, overlayAlign = -1, overlaySize = 9, imageWidth = 16, imageHeight = 16), grid.items[4])
    // Its composite images' sizes (the missing one not known)
    assertEquals(24 to 20, grid.items[5].imageWidth to grid.items[5].imageHeight)
    // A badged item's base: an item of its own, named by no cell
    assertEquals(PackItem("key", "Key", "toggle_badged", base = 8, imageWidth = 10, imageHeight = 10), grid.items[6])
    assertEquals(PackItem("nowhere"), grid.items[7])
    assertEquals(PackItem("keybase", "Key Ring", "static", overlaySize = 14, imageWidth = 32, imageHeight = 32), grid.items[8])
    assertEquals(listOf("grey"), grid.disabled)
    // Every image a cell shows (the overlay too, the base item's too), in the cells' box; the path as the pack has it
    assertEquals(
      listOf(
        "images/lantern.png", "images/sword1.png", "images/sword2.png", "images/star.png", "images/arrows.png", "images/boots0.png",
        "images/boots1.png", "images/badge.png", "images/ring.png",
      ),
      read.images.map { it.key },
    )
    assertEquals(SpriteImage("images/lantern.png", "images/lantern.png", 16, 16), read.images[0])
    assertTrue(read.images.all { it.width == 16 && it.height == 16 })
    assertEquals(1, read.codesUnresolved)
    assertEquals(7, read.codesResolved)
    assertEquals(10, read.imagesWanted)
    assertEquals(9, read.imagesFound)
    assertEquals(7, read.itemsRead)
    val notes = read.notes.joinToString(" | ")
    assertTrue("images/boots1d.png (not in the pack)" in notes, notes)
    assertTrue("1 codes of its item layouts" in notes && "nowhere" in notes, notes)
    assertTrue("items/missing.json" in notes, notes)
    assertTrue("items/broken.json doesn't parse" in notes, notes)
  }

  @Test
  fun `the items files are the ones that look like one where the Lua names none, also with a variant's root in a folder`() {
    val read = readPack(
      zip(
        "Meadow/manifest.json" to """{"name": "Meadow"}""",
        "Meadow/items.jsonc" to items,
        "Meadow/locations.json" to """[{"name": "Well", "sections": [{"name": "Bucket"}], "type": "x", "codes": "y"}]""",
        "Meadow/layouts.json" to """{"tracker_default": {"type": "itemgrid", "rows": [["keybase"]]}}""",
        "Meadow/images/ring.png" to png(32, 32),
      ),
    ).readItems("")
    val grid = assertNotNull(read.items)
    assertEquals("Key Ring", grid.items.single().name)
    assertEquals(listOf(SpriteImage("images/ring.png", "Meadow/images/ring.png", 32, 32)), read.images)
  }

  @Test
  fun `a grid's cells, their sizes from the table and in pixels, its gaps and margins`() {
    val read = itemsOf(
      "layouts.json" to """
        {"tracker_default": {"type": "array", "content": [
          {"type": "itemgrid", "rows": [["a"]]},
          {"type": "itemgrid", "item_size": 5, "item_margin": "-2,3", "margin": "1,2,3,4", "h_alignment": "right",
            "item_h_alignment": "center", "item_v_alignment": "bottom", "rows": [["b"]]},
          {"type": "itemgrid", "item_size": "3,40", "item_width": 50, "item_margin": 1, "margin": 0, "h_alignment": "left", "rows": [["c"]]},
          {"type": "itemgrid", "item_size": "12", "item_height": "20", "margin": "2,6", "rows": [["d", ""], [""]]}
        ]}}
      """.trimIndent(),
    )
    val all = assertNotNull(read.items?.all)
    assertEquals(COLUMN, all.kind)
    assertEquals(five, all.margin)
    assertEquals(
      listOf(
        cell(0),
        PackItemNode(GRID, rows = listOf(listOf(1)), width = 64, height = 64, gapX = -2, gapY = 3, margin = listOf(1, 2, 3, 4), align = 1, imageH = 0, imageV = 1),
        PackItemNode(GRID, rows = listOf(listOf(2)), width = 50, height = 40, gapX = 1, gapY = 1, align = -1),
        PackItemNode(GRID, rows = listOf(listOf(3, -1), listOf(-1)), width = 12, height = 20, margin = listOf(2, 6, 2, 6)),
      ),
      all.children,
    )
    // 0 to 7 from the table
    val sizes = itemsOf(
      "layouts.json" to """{"tracker_default": {"type": "array", "content": [""" +
        (0..7).joinToString(",") { """{"type": "itemgrid", "item_size": $it, "rows": [["i$it"]]}""" } + "]}}",
    ).items!!.all!!.children.map { it.width to it.height }
    assertEquals(listOf(8, 16, 24, 32, 48, 64, 96, 128).map { it to it }, sizes)
  }

  @Test
  fun `a dock is nested rows and columns in its docking order`() {
    val read = itemsOf(
      "layouts.json" to """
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
      """.trimIndent(),
    )
    val grid = assertNotNull(read.items)
    assertEquals(PackItemNode(COLUMN, listOf(cell(0), PackItemNode(ROW, listOf(cell(1), cell(2), cell(3))))), grid.all)
    // Every docked one left or right: the others side by side
    assertEquals(PackItemNode(ROW, listOf(cell(0), cell(1), cell(2))), grid.compact)
    assertEquals(listOf("a", "b", "c", "d"), grid.items.map { it.code })
  }

  @Test
  fun `arrays have their margin outside another array only, and nodes without an item go`() {
    val read = itemsOf(
      "layouts.json" to """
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
          {"type": "array", "orientation": "horizontal", "margin": "0,4", "content": [{"type": "itemgrid", "rows": [["e"]]}]}
        ]}}
      """.trimIndent(),
    )
    assertEquals(
      PackItemNode(
        COLUMN,
        listOf(
          PackItemNode(ROW, listOf(cell(0), cell(1))),
          cell(2),
          PackItemNode(COLUMN, listOf(PackItemNode(TEXT, title = "Keys"), cell(3))),
          PackItemNode(ROW, listOf(cell(4)), margin = listOf(0, 4, 0, 4)),
        ),
        margin = five,
      ),
      read.items?.all,
    )
  }

  @Test
  fun `groups and tabs, a tab with a map left out, and its items taken where nothing else has one`() {
    val read = itemsOf(
      "layouts.json" to """
        {"tracker_default": {"type": "tabbed", "tabs": [
          {"title": "Items", "content": {"type": "group", "header": "Gear", "content": {"type": "itemgrid", "rows": [["a"]]}}},
          {"title": "Map", "content": {"type": "dock", "content": [{"type": "map", "dock": "left"}, {"type": "itemgrid", "rows": [["b"]]}]}},
          {"title": "Dungeons", "content": {"type": "layout", "key": "dungeons"}},
          {"title": "Empty", "content": {"type": "text", "text": "Nothing"}}
        ]},
        "dungeons": {"type": "itemgrid", "rows": [["c"]]},
        "tracker_broadcast": {"type": "tabbed", "tabs": [
          {"title": "Only", "content": {"type": "itemgrid", "rows": [["a"]]}},
          {"title": "With map", "content": [{"type": "layout", "key": "overworld"}, {"type": "itemgrid", "rows": [["d"]]}]}
        ]},
        "overworld": {"type": "map", "maps": ["Overworld"]}}
      """.trimIndent(),
    )
    val grid = assertNotNull(read.items)
    assertEquals(
      PackItemNode(
        TABS,
        listOf(
          PackItemNode(COLUMN, listOf(PackItemNode(GROUP, listOf(cell(0)), title = "Gear")), title = "Items"),
          PackItemNode(COLUMN, listOf(cell(1)), title = "Dungeons"),
        ),
      ),
      grid.all,
    )
    // One tab left: its content alone
    assertEquals(cell(0), grid.compact)
    assertEquals(listOf("a", "c"), grid.items.map { it.code })

    // Every item in a tab with a map: those tabs then, without the maps
    val mapped = itemsOf(
      "layouts.json" to """
        {"tracker_default": {"type": "tabbed", "tabs": [
          {"title": "Map", "content": {"type": "array", "content": [{"type": "map"}, {"type": "itemgrid", "rows": [["a"]]}]}},
          {"title": "Other map", "content": {"type": "map"}}
        ]}}
      """.trimIndent(),
    )
    assertEquals(PackItemNode(COLUMN, listOf(cell(0)), margin = five), mapped.items?.all)
  }

  @Test
  fun `the root's definition with the most item cells, the last on a tie, layouts named by key, and a key no file has`() {
    val read = itemsOf(
      "scripts/init.lua" to """
        Tracker:AddLayouts("layouts/a.json")
        Tracker:AddLayouts("layouts/b.json")
        Tracker:AddLayouts("layouts/c.json")
      """.trimIndent(),
      "layouts/a.json" to """{"tracker_default": {"type": "itemgrid", "rows": [["a"]]}, "shared": {"type": "itemgrid", "rows": [["s1"]]}}""",
      "layouts/b.json" to """
        {"tracker_default": {"type": "array", "content": [
          {"type": "layout", "key": "shared"},
          {"type": "layout", "key": "nowhere"},
          {"type": "layout", "key": "tracker_default"}
        ]},
        "shared": {"type": "itemgrid", "rows": [["s2"]]}}
      """.trimIndent(),
      "layouts/c.json" to """
        {"tracker_default": {"type": "text", "text": "Added at run time"},
        "tracker_horizontal": {"type": "itemgrid", "rows": [["h"]]}}
      """.trimIndent(),
    )
    val grid = assertNotNull(read.items)
    // b's (one cell as a's, the later on a tie): c's has no item; the later file's `shared`; no loop into itself
    assertEquals(PackItemNode(COLUMN, listOf(cell(0)), margin = five), grid.all)
    assertEquals(listOf("s2"), grid.items.map { it.code })
    assertTrue(read.notes.any { "nowhere" in it && "no layouts file has" in it }, read.notes.toString())

    // Three definitions, the last with fewer cells than the first: the first; the broadcast root likewise
    val most = itemsOf(
      "scripts/init.lua" to """
        Tracker:AddLayouts("layouts/a.json")
        Tracker:AddLayouts("layouts/b.json")
        Tracker:AddLayouts("layouts/c.json")
      """.trimIndent(),
      "layouts/a.json" to """
        {"tracker_default": {"type": "itemgrid", "rows": [["a", "b", "c"]]},
        "tracker_broadcast": {"type": "itemgrid", "rows": [["a", "b"]]}}
      """.trimIndent(),
      "layouts/b.json" to """{"tracker_default": {"type": "text", "text": "No items"}, "tracker_broadcast": {"type": "itemgrid", "rows": [["c"]]}}""",
      "layouts/c.json" to """{"tracker_default": {"type": "tabbed", "tabs": [{"title": "Map", "content": [{"type": "map"}, {"type": "item", "item": "d"}]}]}}""",
    )
    assertEquals(PackItemNode(GRID, rows = listOf(listOf(0, 1, 2)), margin = five), most.items?.all)
    assertEquals(PackItemNode(GRID, rows = listOf(listOf(0, 1)), margin = five), most.items?.compact)
    assertEquals(listOf("a", "b", "c"), most.items?.items?.map { it.code })

    // The first root name defined with an item cell: tracker_horizontal where tracker_default has none
    val horizontal = itemsOf(
      "layouts.json" to """{"tracker_default": {"type": "map"}, "tracker_horizontal": {"type": "itemgrid", "rows": [["h"]]}}""",
    )
    assertEquals(cell(0), horizontal.items?.all)
  }

  @Test
  fun `the broadcast layout only where it differs from the main one, and no item grid without an item layout`() {
    val same = """{"type": "itemgrid", "rows": [["a", "b"]]}"""
    val both = itemsOf("layouts.json" to """{"tracker_default": $same, "tracker_broadcast": $same}""")
    assertNotNull(both.items?.all)
    assertNull(both.items?.compact)
    val broadcast = itemsOf("layouts.json" to """{"tracker_broadcast": $same, "tracker_default": {"type": "map"}}""")
    assertNull(broadcast.items?.all)
    assertEquals(PackItemNode(GRID, rows = listOf(listOf(0, 1)), margin = five), broadcast.items?.compact)
    // An older pack's broadcast file: one node with content
    val older = itemsOf("broadcast.json" to """{"type": "container", "content": $same}""")
    assertEquals(PackItemNode(GRID, rows = listOf(listOf(0, 1)), margin = five), older.items?.compact)
    val none = itemsOf("items.json" to items, "layouts.json" to """{"tracker_default": {"type": "map"}}""")
    assertNull(none.items)
    assertTrue(none.images.isEmpty())
    assertEquals(6, none.itemsRead)
  }

  @Test
  fun `an item node is its items' natural size unless it gives one`() {
    val read = itemsOf(
      "items.json" to items,
      "layouts.json" to """
        {"tracker_default": {"type": "array", "orientation": "horizontal", "content": [
          {"type": "item", "item": "lantern"},
          {"type": "item", "item": "lantern", "item_size": 2, "margin": "3"},
          {"type": "item", "item": "sword", "width": 40, "height": "30", "item_h_alignment": "right"},
          {"type": "item", "item": "nothing"},
          {"type": "item", "item": "key"},
          {"type": "item", "item": ""}
        ]}}
      """.trimIndent(),
      "images/Lantern.png" to png(30, 20),
      "images/sword1.png" to png(32, 48),
      "images/ring.png" to png(40, 36),
    )
    val all = assertNotNull(read.items?.all)
    assertEquals(
      listOf(
        PackItemNode(ITEM, item = 0, width = 30, height = 20),
        PackItemNode(ITEM, item = 0, width = 24, height = 24, margin = listOf(3, 3, 3, 3)),
        PackItemNode(ITEM, item = 1, width = 40, height = 30, imageH = 1),
        PackItemNode(ITEM, item = 2, width = 32, height = 32),
        // A badged item without an image of its own: its base item's
        PackItemNode(ITEM, item = 3, width = 40, height = 36),
      ),
      all.children,
    )
    val images = read.images.associateBy { it.key }
    // Shown at its own size too: no smaller than 128 (twice 64)
    assertEquals(SpriteImage("images/lantern.png", "images/Lantern.png", 64, 64), images["images/lantern.png"])
    assertEquals(SpriteImage("images/sword1.png", "images/sword1.png", 40, 30), images["images/sword1.png"])
    // Only at its own size: no box
    assertEquals(SpriteImage("images/ring.png", "images/ring.png", 0, 0), images["images/ring.png"])
  }

  @Test
  fun `what disabled stands for comes from the variant's settings over the root's`() {
    val pack = readPack(
      zip(
        "manifest.json" to """{"name": "Meadow", "variants": {"full": {}, "small": {}}}""",
        "layouts.json" to """{"tracker_default": {"type": "itemgrid", "rows": [["a"]]}}""",
        "settings.json" to """{"disabled_image_filter": "grey, dim"}""",
        "full/settings.json" to """{"disabled_image_filter": "saturation|0.2"}""",
      ),
    )
    assertEquals(listOf("saturation|0.2"), pack.readItems("full").items?.disabled)
    assertEquals(listOf("grey", "dim"), pack.readItems("small").items?.disabled)
    assertEquals(listOf("grey"), itemsOf("layouts.json" to """{"tracker_default": {"type": "itemgrid", "rows": [["a"]]}}""").items?.disabled)
  }

  @Test
  fun `the image files the Lua names get a sprite, without a box and without a note where they are no file`() {
    val read = itemsOf(
      "scripts/items.lua" to """
        local icon = "images/custom.png"
        local other = 'images/none.png'
        -- local old = "images/commented.png"
      """.trimIndent(),
      "layouts.json" to """{"tracker_default": {"type": "itemgrid", "rows": [["made_by_lua"]]}}""",
      "images/custom.png" to png(12, 12),
      "images/commented.png" to png(12, 12),
    )
    assertEquals(listOf(SpriteImage("images/custom.png", "images/custom.png")), read.images)
    assertTrue(read.notes.none { "none.png" in it }, read.notes.toString())
    assertEquals(listOf(PackItem("made_by_lua")), read.items?.items)
  }

  @Test
  fun `overlays are found in mods, and a tree over the cells' limit is left out with a note`() {
    assertEquals(listOf("images/a.png", "b.png"), overlaysIn("grey, overlay|images/a.png|grey,dim,Overlay| b.png ,overlay|"))
    val rows = (1..51).joinToString(",") { r -> "[" + (1..100).joinToString(",") { "\"c$r-$it\"" } + "]" }
    val read = itemsOf("layouts.json" to """{"tracker_default": {"type": "itemgrid", "rows": [$rows]}}""")
    assertNull(read.items)
    assertTrue(read.notes.any { "tracker_default is left out" in it && "5000 cells" in it }, read.notes.toString())
  }
}
