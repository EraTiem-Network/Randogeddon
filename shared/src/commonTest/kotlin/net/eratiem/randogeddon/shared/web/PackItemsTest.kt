package net.eratiem.randogeddon.shared.web

import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.PackItem
import net.eratiem.randogeddon.shared.PackItemNode
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackItems
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackNodeKind
import net.eratiem.randogeddon.shared.PackSheet
import net.eratiem.randogeddon.shared.PackSprite
import net.eratiem.randogeddon.shared.PopTrackerReport
import net.eratiem.randogeddon.shared.PreparedPack
import net.eratiem.randogeddon.shared.SlotPackMap
import net.eratiem.randogeddon.shared.TrackerPackInfo

/**
 * A pack's item grid: an image's key, an `Icon` parsed into its file and mods and turned into layers with their colour
 * matrices, what a cell shows (a badged one too) with its text and that text's colour and its tooltip's name, where an
 * image and an overlay lie in a cell, the natural size of every kind of node and where its children and cells lie, the
 * scale that fits a node, the cells counted, and the types read without what they may leave out. All of it made up.
 */
class PackItemsTest {
  /** A sample colour: r 100, g 200, b 40, opaque. */
  private val sample = 0xFF64C828

  /** [sample] through the one layer of an image with [mods] (the pack's `@disabled` [disabled]). */
  private fun through(mods: String, disabled: List<String> = listOf("grey"), argb: Long = sample): Long =
    applyPackMatrix(packLayersOf("images/a.png:$mods", disabled).single().matrix, argb)

  private fun near(expected: Float, actual: Float, message: String? = null) =
    assertTrue(abs(expected - actual) < 0.001f, "${message ?: ""} expected $expected, was $actual")

  @Test
  fun `an image's key is its path trimmed, with forward slashes, without a leading slash, in lower case`() {
    assertEquals("images/items/sword.png", packImageKey("/Images/Items/Sword.PNG"))
    assertEquals("images/bow.png", packImageKey("  .\\images\\Bow.png "))
    assertEquals("images/a.png", packImageKey("./images/a.png"))
    assertEquals("x.png", packImageKey("//x.png"))
    assertEquals("images/a.png", packImageKey("images/a.png"))
  }

  @Test
  fun `an icon is split at its first colon into its file and its mods, empty mods left out`() {
    assertEquals(PackIcon("images/lamp.png"), packIconOf("images/lamp.png"))
    assertEquals(PackIcon("images/lamp.png", listOf("@disabled")), packIconOf("images/lamp.png:,@disabled"))
    assertEquals(
      PackIcon("images/lamp.png", listOf("overlay|images/x.png|grey", "brightness|0.5")),
      packIconOf("images/lamp.png:overlay|images/x.png|grey, brightness|0.5"),
    )
    assertEquals(PackIcon("a.png", listOf("grey:x")), packIconOf("a.png:grey:x"))
    assertEquals(PackIcon(""), packIconOf(""))
    assertEquals(emptyList(), packLayersOf("", listOf("grey")))
  }

  @Test
  fun `each colour mod is its matrix, alpha never changed`() {
    // Luminosity 0.21 r + 0.72 g + 0.07 b = 167.8; grey darkens it to two thirds
    assertEquals(0xFF707070, through("grey"))
    assertEquals(0xFF707070, through("gray"))
    assertEquals(0xFF707070, through("disable"))
    // Greyscale: the average (113.3), or with bt601 the luminosity, not darkened
    assertEquals(0xFF717171, through("greyscale"))
    assertEquals(0xFF717171, through("grayscale"))
    assertEquals(0xFFA8A8A8, through("greyscale|bt601"))
    assertEquals(0xFFA8A8A8, through("greyscale|BT.601"))
    // Saturation: half the colour and half the grey by default; 0 is the grey alone
    assertEquals(0xFF6B9D4D, through("saturation"))
    assertEquals(0xFF6B9D4D, through("saturation|0.5"))
    assertEquals(0xFF86B868, through("saturation|0.5|bt601"))
    assertEquals(0xFF717171, through("saturation|0"))
    // Brightness: half by default, never above 255; dim is half
    assertEquals(0xFF326414, through("brightness"))
    assertEquals(0xFFC8FF50, through("brightness|2"))
    assertEquals(0xFF326414, through("dim"))
    assertEquals(0xFF326414, through("brightness|nothing"))
    // Alpha stays
    assertEquals(0x80707070, through("grey", argb = 0x8064C828))
    assertEquals(0x80326414, through("brightness", argb = 0x8064C828))
  }

  @Test
  fun `the grey matrix has luminosity's weights times two thirds on every colour channel`() {
    val grey = packLayersOf("a.png:grey", emptyList()).single().matrix!!
    for (row in 0..2) {
      near(0.14f, grey[row * 5], "red of row $row")
      near(0.48f, grey[row * 5 + 1], "green of row $row")
      near(0.07f * 2 / 3, grey[row * 5 + 2], "blue of row $row")
      near(0f, grey[row * 5 + 3])
      near(0f, grey[row * 5 + 4])
    }
    assertEquals(listOf(0f, 0f, 0f, 1f, 0f), grey.subList(15, 20))
  }

  @Test
  fun `mods compose left to right, unknown names do nothing`() {
    // Grey (111.9), then half: 56
    assertEquals(0xFF383838, through("grey,brightness|0.5"))
    assertEquals(0xFF383838, through("grey, none, sparkle|3, brightness|0.5"))
    assertEquals(listOf(PackLayer("images/a.png")), packLayersOf("images/a.png:none,sparkle|3", listOf("grey")))
    assertEquals(listOf(PackLayer("images/a.png")), packLayersOf("images/a.png", listOf("grey")))
  }

  @Test
  fun `disabled stands for the pack's list, which can't name itself`() {
    assertEquals(0xFF707070, through("@disabled"))
    assertEquals(0xFF707070, through(",@disabled"))
    assertEquals(0xFF707070, through("@disable"))
    // The pack's own: luminosity, then half (83.9)
    assertEquals(0xFF545454, through("@disabled", listOf("greyscale|bt601", "brightness|0.5")))
    // Naming itself inside: a no-op, the rest applies (half of half: 25, 50, 10)
    assertEquals(0xFF19320A, through("@disabled", listOf("brightness|0.5", "@disabled", "brightness|0.5")))
    assertEquals(0xFF326414, through("@disabled", listOf("brightness|0.5", "@disable")))
  }

  @Test
  fun `an overlay is a layer of its own with its own filters, a mod after it applies to both`() {
    val layers = packLayersOf("/Images/Lamp.png:overlay|images/X.png|grey,brightness|0.5", listOf("grey"))
    assertEquals(listOf("images/lamp.png", "images/x.png"), layers.map { it.key })
    assertEquals(listOf(false, true), layers.map { it.overlay })
    // The base: half; the overlay: grey, then half
    assertEquals(0xFF326414, applyPackMatrix(layers[0].matrix, sample))
    assertEquals(0xFF383838, applyPackMatrix(layers[1].matrix, sample))
    // A mod before the overlay is the base's alone
    val before = packLayersOf("a.png:dim,overlay|b.png", listOf("grey"))
    assertEquals(0xFF326414, applyPackMatrix(before[0].matrix, sample))
    assertNull(before[1].matrix)
  }

  @Test
  fun `an overlay's filters are names only, an argument is a name that does nothing`() {
    val layers = packLayersOf("a.png:overlay|b.png|brightness|0.9", listOf("grey"))
    assertNull(layers[0].matrix)
    // Brightness without its argument: half
    assertEquals(0xFF326414, applyPackMatrix(layers[1].matrix, sample))
    // Its disabled: the pack's list
    val disabled = packLayersOf("a.png:overlay|b.png|@disabled", listOf("dim"))
    assertEquals(0xFF326414, applyPackMatrix(disabled[1].matrix, sample))
    // No path: no overlay
    assertEquals(listOf(PackLayer("a.png")), packLayersOf("a.png:overlay", listOf("grey")))
  }

  @Test
  fun `colours are read in their four forms`() {
    assertEquals(0xFFFF0000, packColourOf("#f00"))
    assertEquals(0x88FF0000, packColourOf("#8f00"))
    assertEquals(0xFF00FF00, packColourOf(" #00ff00 "))
    assertEquals(0x80123456, packColourOf("#80123456"))
    assertNull(packColourOf("red"))
    assertNull(packColourOf("#12345"))
    assertNull(packColourOf("#ggg"))
    assertNull(packColourOf(""))
  }

  /** A made-up pack's items: a lamp, arrows (30 at most), a sword and a shield in stages, boots badged, coins. */
  private val items = PackItems(
    items = listOf(
      PackItem("lamp", "Lamp", "toggle", imageWidth = 32, imageHeight = 32),
      PackItem("arrows", "Arrows", "consumable", max = 30, overlayAlign = 0, overlaySize = 9),
      PackItem("sword", "Sword", "progressive", stages = listOf("Wooden Sword", "", "Golden Sword")),
      PackItem("shield", "Shield", "progressive", stages = listOf("Small Shield", "Big Shield"), allowDisabled = false),
      PackItem("boots", "Boots", "toggle", overlayBackground = "#000", imageWidth = 24, imageHeight = 32),
      PackItem("fast", "Fast Boots", "toggle_badged", base = 4, imageWidth = 16, imageHeight = 16),
      PackItem("coin", "", "consumable"),
    ),
  )

  @Test
  fun `a cell without a state of its item shows nothing`() {
    assertNull(packCellOf(0, items, emptyMap()))
    assertNull(packCellOf(99, items, mapOf("lamp" to PackItemState("a.png"))))
    assertNull(packCellOf(-1, items, mapOf("lamp" to PackItemState("a.png"))))
  }

  @Test
  fun `a cell is its item's icon with its mods, its name and its size`() {
    val cell = packCellOf(0, items, mapOf("lamp" to PackItemState("images/lamp.png:@disabled", "toggle")))!!
    assertEquals(packLayersOf("images/lamp.png:@disabled", listOf("grey")), cell.layers)
    assertEquals("", cell.text)
    assertEquals("Lamp", cell.name)
    assertEquals(32 to 32, cell.imageWidth to cell.imageHeight)
    assertEquals(0xFF707070, applyPackMatrix(cell.layers.single().matrix, sample))
  }

  @Test
  fun `the text is the count, green at its most, else the badge text, the badge's colour first`() {
    fun cell(index: Int, state: PackItemState) = packCellOf(index, items, mapOf(items.items[index].code to state))!!
    val full = cell(1, PackItemState("a.png", count = 30))
    assertEquals("30", full.text)
    assertEquals(PackItemMeasures.COLOUR_FULL, full.textColour)
    assertEquals(0, full.textAlign)
    assertEquals(9, full.textSize)
    assertNull(full.textBackground)
    assertEquals(PackItemMeasures.COLOUR_TEXT, cell(1, PackItemState("a.png", count = 12)).textColour)
    assertEquals("", cell(1, PackItemState("a.png", count = 0)).text)
    // The badge's colour wins where it is one
    assertEquals(0xFFFF0000, cell(1, PackItemState("a.png", count = 30, badgeColor = "#f00")).textColour)
    assertEquals(PackItemMeasures.COLOUR_FULL, cell(1, PackItemState("a.png", count = 30, badgeColor = "yellow")).textColour)
    // No most set: never green
    assertEquals(PackItemMeasures.COLOUR_TEXT, cell(6, PackItemState("a.png", count = 5)).textColour)
    assertEquals("-2", cell(6, PackItemState("a.png", count = -2)).text)
    // No count: the badge text, in its colour
    val badge = cell(6, PackItemState("a.png", badge = "Max", badgeColor = "#ffff00"))
    assertEquals("Max", badge.text)
    assertEquals(0xFFFFFF00, badge.textColour)
    assertEquals(PackItemMeasures.COLOUR_TEXT, cell(6, PackItemState("a.png", badge = "Max")).textColour)
    // A count wins over the badge text
    assertEquals("4", cell(6, PackItemState("a.png", count = 4, badge = "Max")).text)
  }

  @Test
  fun `a staged item is named by its stage, counted from off or from its first by allowDisabled`() {
    val sword = items.items[2]
    // From off: stage 0 is off, shown as its first stage
    assertEquals("Wooden Sword", packItemName(sword, PackItemState(stage = 0)))
    assertEquals("Wooden Sword", packItemName(sword, PackItemState(stage = 1)))
    assertEquals("Sword", packItemName(sword, PackItemState(stage = 2)))
    assertEquals("Golden Sword", packItemName(sword, PackItemState(stage = 3)))
    assertEquals("Sword", packItemName(sword, PackItemState(stage = 9)))
    assertEquals("Sword", packItemName(sword, null))
    // From its first
    val shield = items.items[3]
    assertEquals("Small Shield", packItemName(shield, PackItemState(stage = 0)))
    assertEquals("Big Shield", packItemName(shield, PackItemState(stage = 1)))
    assertEquals("Shield", packItemName(shield, PackItemState(stage = 2)))
    // No name: its code
    assertEquals("coin", packItemName(items.items[6], PackItemState()))
    assertEquals("Golden Sword", packCellOf(2, items, mapOf("sword" to PackItemState("a.png", stage = 3)))!!.name)
  }

  @Test
  fun `a badged cell is its base as it is now, its own image over it while active, without disabled`() {
    val base = PackItemState("images/boots.png", "toggle", active = true, count = 3)
    val badge = PackItemState("images/Fast.png:@disabled,dim", active = true, count = 7)
    val on = packCellOf(5, items, mapOf("boots" to base, "fast" to badge))!!
    assertEquals(
      listOf(PackLayer("images/boots.png"), PackLayer("images/fast.png", packModMatrix("dim"), overlay = true)),
      on.layers,
    )
    // The base's text and its overlay settings, its own name, the base's size
    assertEquals("3", on.text)
    assertEquals(0xFF000000, on.textBackground)
    assertEquals("Fast Boots", on.name)
    assertEquals(24 to 32, on.imageWidth to on.imageHeight)
    // Not active: the base alone
    val off = packCellOf(5, items, mapOf("boots" to base, "fast" to PackItemState("images/fast.png:@disabled")))!!
    assertEquals(listOf(PackLayer("images/boots.png")), off.layers)
    // The base off: greyed, the badge over it not
    val lit = PackItemState("images/fast.png", active = true)
    val baseOff = packCellOf(5, items, mapOf("boots" to PackItemState("images/boots.png:@disabled"), "fast" to lit))!!
    assertEquals(0xFF707070, applyPackMatrix(baseOff.layers[0].matrix, sample))
    assertEquals(PackLayer("images/fast.png", null, overlay = true), baseOff.layers[1])
    // The base not known: nothing to draw; the badge not known: no cell
    assertEquals(emptyList(), packCellOf(5, items, mapOf("fast" to lit))!!.layers)
    assertNull(packCellOf(5, items, mapOf("boots" to base)))
  }

  @Test
  fun `an image keeps its aspect ratio, as tall as its cell or as wide, placed by its alignment`() {
    // Tall: the height decides
    assertEquals(PackRect(0f, 0f, 16f, 32f), packImageRect(32f, 32f, 16, 32))
    assertEquals(PackRect(8f, 0f, 16f, 32f), packImageRect(32f, 32f, 16, 32, alignH = 0))
    assertEquals(PackRect(16f, 0f, 16f, 32f), packImageRect(32f, 32f, 16, 32, alignH = 1))
    // Wide: the width decides
    assertEquals(PackRect(0f, 0f, 32f, 16f), packImageRect(32f, 32f, 64, 32))
    assertEquals(PackRect(0f, 8f, 32f, 16f), packImageRect(32f, 32f, 64, 32, alignV = 0))
    assertEquals(PackRect(0f, 16f, 32f, 16f), packImageRect(32f, 32f, 64, 32, alignV = 1))
    // Small: enlarged; not known: the whole cell
    assertEquals(PackRect(0f, 0f, 32f, 32f), packImageRect(32f, 32f, 8, 8))
    assertEquals(PackRect(0f, 0f, 40f, 32f), packImageRect(40f, 32f, 0, 0))
    // The item's ratio, else its image's own
    val sprites = mapOf("images/a.png" to PackSprite(0, 0, 0, 25, 50, fullWidth = 50, fullHeight = 100))
    val sized = PackCell(listOf(PackLayer("images/a.png")), imageWidth = 64, imageHeight = 32)
    assertEquals(PackRect(0f, 0f, 32f, 16f), packCellImageRect(32f, 32f, sized, sprites))
    assertEquals(PackRect(8f, 0f, 16f, 32f), packCellImageRect(32f, 32f, sized.copy(imageWidth = 0), sprites, alignH = 0))
  }

  @Test
  fun `an overlay lies at the base's top left at its own size in the base's pixels, clipped to it`() {
    val baseSprite = PackSprite(0, 0, 0, 32, 32, fullWidth = 64, fullHeight = 64)
    // The base drawn at half its own size: the overlay too
    assertEquals(
      PackRect(8f, 0f, 8f, 8f),
      packOverlayRect(PackRect(8f, 0f, 32f, 32f), baseSprite, PackSprite(0, 32, 0, 16, 16, 16, 16)),
    )
    // Larger than the base: clipped, the part shown said
    val wide = packOverlayRect(PackRect(0f, 0f, 32f, 32f), baseSprite, PackSprite(0, 0, 32, 64, 16, 128, 32))
    assertEquals(PackRect(0f, 0f, 32f, 16f, shownWidth = 0.5f, shownHeight = 1f), wide)
  }

  /** A grid of [rows] with 32 px cells and [gapX], [gapY] (5 by default). */
  private fun grid(vararg rows: List<Int>, gapX: Int = 5, gapY: Int = 5, margin: List<Int> = emptyList(), align: Int = 0) =
    PackItemNode(PackNodeKind.GRID, rows = rows.toList(), gapX = gapX, gapY = gapY, margin = margin, align = align)

  @Test
  fun `a grid is its longest row's pitches by its rows' plus its margin, overlapping with negative gaps`() {
    val node = grid(listOf(0, -1, 2), listOf(3), gapX = -2, gapY = 1, margin = listOf(5, 5, 5, 5))
    // 3 × (32 − 4) + 10 by 2 × (32 + 2) + 10
    assertEquals(PackSize(94f, 78f), packNodeSize(node))
    // The blank cell left out; the short row centred
    assertEquals(
      listOf(PackGridCell(0, 3f, 6f, 32f, 32f), PackGridCell(2, 59f, 6f, 32f, 32f), PackGridCell(3, 31f, 40f, 32f, 32f)),
      packCellsOf(node),
    )
    assertEquals(3f, packCellsOf(node.copy(align = -1)).last().x)
    assertEquals(59f, packCellsOf(node.copy(align = 1)).last().x)
    assertEquals(PackSize(42f, 42f), packNodeSize(grid(listOf(0))))
    assertEquals(PackSize(0f, 0f), packNodeSize(grid()))
  }

  @Test
  fun `a row is its children side by side, a column below one another`() {
    val item = PackItemNode(PackNodeKind.ITEM, item = 1, width = 16, height = 24)
    val text = PackItemNode(PackNodeKind.TEXT, title = "Hello")
    val row = PackItemNode(PackNodeKind.ROW, children = listOf(item, text))
    assertEquals(PackSize(16f, 24f), packNodeSize(item))
    assertEquals(PackSize(35f, 16f), packNodeSize(text))
    assertEquals(PackSize(51f, 24f), packNodeSize(row))
    assertEquals(listOf(0f to 0f, 16f to 0f), packChildrenOf(row).map { it.x to it.y })
    assertEquals(listOf(PackGridCell(1, 0f, 0f, 16f, 24f)), packCellsOf(item))
    assertEquals(emptyList(), packCellsOf(item.copy(item = -1)))
    val hi = PackItemNode(PackNodeKind.TEXT, title = "Hi")
    val column = PackItemNode(PackNodeKind.COLUMN, children = listOf(grid(listOf(0)), hi), margin = listOf(5, 5, 5, 5))
    assertEquals(PackSize(52f, 68f), packNodeSize(column))
    assertEquals(listOf(5f to 5f, 5f to 47f), packChildrenOf(column).map { it.x to it.y })
    assertEquals(PackRect(5f, 5f, 42f, 58f), packContentRect(column))
    // One number for every side, two across and down
    assertEquals(PackSize(48f, 48f), packNodeSize(grid(listOf(0), margin = listOf(3))))
    assertEquals(PackSize(44f, 48f), packNodeSize(grid(listOf(0), margin = listOf(1, 3))))
  }

  @Test
  fun `a group is its header and its children below it, padded and spaced`() {
    val group = PackItemNode(PackNodeKind.GROUP, title = "Items", children = listOf(grid(listOf(0)), grid(listOf(1))))
    // 24 + 4 + 42 + 4 + 42 + 4 by 42 + 8
    assertEquals(PackSize(50f, 120f), packNodeSize(group))
    assertEquals(listOf(4f to 28f, 4f to 74f), packChildrenOf(group).map { it.x to it.y })
    // A long title widens it
    assertEquals(113f, packNodeSize(group.copy(title = "Very long title")).width)
  }

  @Test
  fun `tabs are their strip and room for the largest tab, only the tab shown placed`() {
    val a = PackItemNode(PackNodeKind.COLUMN, title = "A", children = listOf(grid(listOf(0))))
    val b = PackItemNode(PackNodeKind.COLUMN, title = "B", children = listOf(grid(listOf(1, 2, 3), listOf(4, 5, 6))))
    val tabs = PackItemNode(PackNodeKind.TABS, children = listOf(a, b))
    assertEquals(PackSize(126f, 112f), packNodeSize(tabs))
    assertEquals(listOf(PackPlaced(a, 0f, 28f, PackSize(42f, 42f))), packChildrenOf(tabs, 0))
    assertEquals(listOf(b), packChildrenOf(tabs, 5).map { it.node })
    assertEquals(listOf(a), packChildrenOf(tabs, -1).map { it.node })
    assertEquals(emptyList(), packChildrenOf(PackItemNode(PackNodeKind.TABS)))
    assertEquals(PackSize(0f, 28f), packNodeSize(PackItemNode(PackNodeKind.TABS)))
  }

  @Test
  fun `a node is fitted into a width, at most so large`() {
    near(0.5f, packFitScale(200f, 100f, 2f))
    near(2f, packFitScale(50f, 400f, 2f))
    near(1.5f, packFitScale(100f, 150f, 2f))
    near(1f, packFitScale(0f, 100f, 2f))
    near(0.5f, packFitScale(100f, 0f, 0.5f))
  }

  @Test
  fun `a layout's item cells are counted in every tab, blank ones not`() {
    val tabs = PackItemNode(
      PackNodeKind.TABS,
      children = listOf(
        PackItemNode(PackNodeKind.COLUMN, title = "A", children = listOf(grid(listOf(0, -1, 1), listOf(-1, 2)))),
        PackItemNode(
          PackNodeKind.COLUMN, title = "B",
          children = listOf(
            PackItemNode(PackNodeKind.ITEM, item = 3),
            PackItemNode(PackNodeKind.ITEM),
            PackItemNode(PackNodeKind.GROUP, title = "G", children = listOf(grid(listOf(4)))),
          ),
        ),
      ),
    )
    assertEquals(5, packItemCellCount(tabs))
    assertEquals(0, packItemCellCount(null))
    assertEquals(0, packItemCellCount(PackItemNode(PackNodeKind.TEXT, title = "Nothing")))
  }

  @Test
  fun `the item grid's types read without what they may leave out`() {
    val node = ApiJson.decodeFromString(PackItemNode.serializer(), """{"kind":"GRID"}""")
    assertEquals(PackItemNode(PackNodeKind.GRID), node)
    assertEquals(32 to 5, node.width to node.gapX)
    assertEquals(listOf("grey"), ApiJson.decodeFromString(PackItems.serializer(), "{}").disabled)
    assertEquals(PackItem("lamp"), ApiJson.decodeFromString(PackItem.serializer(), """{"code":"lamp"}"""))
    assertEquals(PackItemState(), ApiJson.decodeFromString(PackItemState.serializer(), "{}"))
    // Older answers and files: none of it
    assertNull(ApiJson.decodeFromString(PackLogic.serializer(), """{"status":"RUNNING"}""").items)
    assertNull(ApiJson.decodeFromString(SlotPackMap.serializer(), """{"pack":"A Pack"}""").items)
    assertNull(ApiJson.decodeFromString(PreparedPack.serializer(), """{"id":"a-1","name":"A Pack"}""").items)
    assertEquals(emptyMap(), ApiJson.decodeFromString(PopTrackerReport.serializer(), """{"status":"RUNNING"}""").items)
    val info = ApiJson.decodeFromString(TrackerPackInfo.serializer(), """{"id":"a-1","name":"A Pack"}""")
    assertEquals(0 to 0, info.itemsCompact to info.itemsAll)
    // And back again
    val pack = items.copy(
      compact = grid(listOf(0, -1, 1)),
      sheets = listOf(PackSheet("items/0-1a2b3c4d.png", hash = "1a2b3c4d", width = 64, height = 32)),
      sprites = mapOf("images/lamp.png" to PackSprite(0, 0, 0, 32, 32, 32, 32)),
    )
    assertEquals(pack, ApiJson.decodeFromString(PackItems.serializer(), ApiJson.encodeToString(PackItems.serializer(), pack)))
    val known = mapOf("lamp" to PackItemState("a.png", active = true))
    val logic = PackLogic(PackLogicStatus.SERVER_NOT_RUNNING, items = known, itemsAt = 5L)
    assertEquals(logic, ApiJson.decodeFromString(PackLogic.serializer(), ApiJson.encodeToString(PackLogic.serializer(), logic)))
  }
}
