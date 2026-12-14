package net.eratiem.randogeddon.shared.web

import java.io.File
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sign
import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedNeed
import net.eratiem.randogeddon.shared.BlockedNote
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.ItemKind
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeColors
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.itemKind
import net.eratiem.randogeddon.shared.palettes
import net.eratiem.randogeddon.shared.web.PictureMeasures.BOX_GAP
import net.eratiem.randogeddon.shared.web.PictureMeasures.BOX_LINE
import net.eratiem.randogeddon.shared.web.PictureMeasures.BOX_PADDING
import net.eratiem.randogeddon.shared.web.PictureMeasures.BOX_WIDTH
import net.eratiem.randogeddon.shared.web.PictureMeasures.CHIP_HEIGHT
import net.eratiem.randogeddon.shared.web.PictureMeasures.ITEM_HEIGHT
import net.eratiem.randogeddon.shared.web.PictureMeasures.ITEM_MAX
import net.eratiem.randogeddon.shared.web.PictureMeasures.ITEM_MIN
import net.eratiem.randogeddon.shared.web.PictureMeasures.LINK_ROOM
import net.eratiem.randogeddon.shared.web.PictureMeasures.PANEL_HEADER
import net.eratiem.randogeddon.shared.web.PictureMeasures.PANEL_INSET

/**
 * What blocks a check, as a picture: its columns, panels and items, nothing on anything else, the lines in the room
 * between, the short form taking the text chain's way, the way of what is hovered. Since 0.24.19 the routed lines:
 * level and upright pieces from edge to edge, through nothing, on each other only where they share a source or a
 * target, one arrow into a box, one stem out of a source, left to right, the tree's layout kept; on the fixtures and on
 * a large generated answer. It also writes each of its samples as a page to `build/blocked-preview/` (light and dark,
 * and dark with the way of the last box shown): a sketch of the picture with the canvas's rules
 * (`BlockedPictureView.kt` in the web app draws the real one), to look at without the whole stack.
 */
class BlockedPictureTest {
  private fun step(
    slot: String,
    state: BlockedState,
    location: String? = null,
    by: BlockedBy? = null,
    needs: List<BlockedNeed> = emptyList(),
    more: Int = 0,
    enough: Boolean = true,
    note: BlockedNote? = null,
  ) = BlockedStep(slot.hashCode(), slot, "Game of $slot", location, state, by, needs, more, enough, note)

  private fun reachable(slot: String, location: String? = null) = step(slot, BlockedState.REACHABLE, location)

  private fun blocked(slot: String, vararg needs: BlockedNeed, by: BlockedBy = BlockedBy.ANY, location: String? = null) =
    step(slot, BlockedState.BLOCKED, location, by, needs.toList())

  /** An item; whose it is: the waiting check's slot unless [owner] says otherwise ([owned]). */
  private fun need(item: String, vararg at: BlockedStep, copies: Int = at.size, flags: Int = 1, owner: String = "") =
    BlockedNeed(item, flags, owner, at.toList(), copies)

  /** [step] with each item without an owner given the slot of the check that waits for it. */
  private fun owned(step: BlockedStep): BlockedStep = step.copy(needs = step.needs.map { owned(it, step.slotName) })

  private fun owned(need: BlockedNeed, slot: String): BlockedNeed = need.copy(playerName = need.playerName.ifEmpty { slot }, at = need.at.map { owned(it) })

  /** A short chain of three slots: Alice's door behind Bob's well behind Carol's tree, which Carol can reach now. */
  private val chain = owned(
    blocked("Alice", need("Glass Key", blocked("Bob", need("Rope Ladder", reachable("Carol", "Tall Tree")), location = "Old Well")), location = "Sunken Door"),
  )

  /** Every way: three items any one of which opens the vault, with several copies, one of them not named; one more item not named. */
  private val vault = owned(
    step(
      "Alice", BlockedState.BLOCKED, "Vault", BlockedBy.ANY,
      listOf(
        need("Bronze Key", reachable("Bob", "Shed"), blocked("Carol", need("Lantern", reachable("Dave", "Market")), location = "Cellar")),
        need(
          "Silver Key",
          blocked("Erin", need("Moon Boots", reachable("Erin", "Cliff")), need("Feather", reachable("Bob", "Nest"), owner = "Bob"), by = BlockedBy.ALL, location = "Tower"),
          flags = 2,
        ),
        need("Iron Key", reachable("Bob", "Mill"), step("Fay", BlockedState.UNKNOWN, "Cave", note = BlockedNote.NO_LOGIC), reachable("Bob", "Barn"), copies = 4),
      ),
      more = 1,
    ),
  )

  /** Alice's Glass Key asked about: three copies still to come, at Bob's, Dave's and Erin's. */
  private val key = BlockedItemStep(
    "Alice".hashCode(), "Alice", "Game of Alice",
    owned(
      need(
        "Glass Key",
        blocked("Bob", need("Boat Hook", reachable("Carol", "Dock"), owner = "Bob"), location = "Pier"),
        reachable("Dave", "Crypt"),
        step("Erin", BlockedState.BLOCKED, "Lighthouse", BlockedBy.UNCLEAR),
      ),
      "Alice",
    ),
    placed = 4,
  )

  /**
   * A deep chain: five steps down to a loop back to the check asked about; a check that needs more than it names, items
   * with copies not named, a check with another item that would do. Nothing on it leads to what can be done now (the
   * other ways neither), so the short form follows the first of each, all the way down to the loop.
   */
  private val deep: BlockedStep = run {
    val loop = step("Alice", BlockedState.UNKNOWN, "Sunken Door", note = BlockedNote.LOOP)
    val ruins = step("Erin", BlockedState.BLOCKED, "Ruins", BlockedBy.ALL, listOf(need("Glass Key", loop)), more = 2)
    val camp = step("Fay", BlockedState.BLOCKED, "Camp", BlockedBy.NEVER)
    val bridge = blocked("Dave", need("Map Piece", ruins, camp, copies = 5, flags = 0), location = "Bridge")
    val fort = blocked("Carol", need("Compass", bridge, copies = 3), location = "Fort")
    val quarry = step("Gus", BlockedState.BLOCKED, "Quarry", BlockedBy.UNCLEAR)
    val mine = blocked("Bob", need("Shovel", fort), need("Pickaxe", quarry), location = "Mine")
    owned(blocked("Alice", need("Torch", mine), location = "Sunken Door"))
  }

  /** One check that needs all of several items, and more besides. */
  private val gate = owned(
    step(
      "Alice", BlockedState.BLOCKED, "Gate", BlockedBy.ALL,
      listOf(
        need("Red Gem", reachable("Bob", "Altar")),
        need("Blue Gem", reachable("Carol", "Pool"), flags = 4),
        need("Green Gem", blocked("Dave", need("Lever", reachable("Bob", "Crank")), location = "Vault")),
      ),
      enough = false,
    ),
  )

  /** [this] as the answer numbers it ([BlockedStep.ref]). */
  private fun BlockedStep.numbered(n: Int) = copy(ref = n)

  /** Where the chain comes to [step] again: its stub (its slot, check, state and number only). */
  private fun again(step: BlockedStep) =
    BlockedStep(step.slot, step.slotName, step.game, step.location, step.state, ref = step.ref, again = true)

  /**
   * Two ways to Carol's crank (behind the oil at Dave's well): under the rope of Bob's tower, where the answer has it in
   * full, and under the lamp, the door's nearer way, as a stub.
   */
  private val shared: BlockedStep = run {
    val crank = blocked("Carol", need("Oil", reachable("Dave", "Well").numbered(1)), location = "Crank").numbered(2)
    val tower = blocked("Bob", need("Rope", crank), location = "Tower").numbered(3)
    owned(blocked("Alice", need("Sword", tower), need("Lamp", again(crank)), location = "Door").numbered(4))
  }

  /** 40 levels, each check opened by either of two items that both lie at the next check (the second as a stub). */
  private val wide: BlockedStep = run {
    var next = reachable("Slot 40", "Check 40").numbered(41)
    for (k in 39 downTo 0) next = blocked("Slot $k", need("Left $k", next), need("Right $k", again(next)), location = "Check $k").numbered(k + 1)
    owned(next)
  }

  /**
   * The mockup's merge: Erin's chest holds a copy of the copper key, of the iron key and of the bow, three items in
   * three rooms one after the other, with Bob's hall and Carol's tower (their panels) between them. The chest stands in
   * the bow's column, laid out under it; the lines of the two keys run across to it.
   */
  private val merge: BlockedStep = run {
    val chest = reachable("Erin", "Chest").numbered(1)
    val field = reachable("Dave", "Field").numbered(2)
    val tower = blocked("Carol", need("Bow", again(chest), field), location = "Tower").numbered(3)
    val hall = blocked("Bob", need("Iron Key", tower, again(chest)), location = "Hall").numbered(4)
    owned(blocked("Alice", need("Copper Key", hall, chest), location = "Door").numbered(5))
  }

  /** A sample: its name, and how it is laid out with its lines ([lay] `true`) or as the tree alone. */
  private class Sample(val name: String, val lay: (Boolean) -> BlockedPicture)

  /** Every fixture in both forms. */
  private val samples: List<Sample> = buildList {
    for (all in listOf(false, true)) {
      val form = if (all) "every-way" else "short"
      fun check(name: String, top: BlockedStep, max: Int = MAX_PICTURE_BOXES) =
        add(Sample("$name-$form") { lines -> if (lines) blockedPicture(top, all, max) else blockedTree(top, all, max) })
      check("chain", chain)
      check("vault", vault)
      add(Sample("key-$form") { lines -> if (lines) blockedItemPicture(key, all) else blockedItemTree(key, all) })
      check("deep", deep)
      check("gate", gate)
      check("shared", shared)
      check("wide", wide, MAX_PICTURE_BOXES_FULL)
      check("merge", merge)
    }
  }

  /** Every fixture in both forms, laid out. */
  private val pictures: Map<String, BlockedPicture> = samples.associate { it.name to it.lay(true) }

  /** The fixtures and the large generated answer in both forms, laid out: what the routed lines are tested on. */
  private val routed: Map<String, BlockedPicture>
    get() = pictures + mapOf("large-every-way" to largeAll, "large-short" to largeShort)

  private fun near(a: Float, b: Float) = abs(a - b) < 0.01f

  private fun overlap(a: MapRect, b: MapRect) = a.x < b.right - 0.01f && b.x < a.right - 0.01f && a.y < b.bottom - 0.01f && b.y < a.bottom - 0.01f

  private fun inside(inner: MapRect, outer: MapRect) =
    inner.x >= outer.x - 0.01f && inner.right <= outer.right + 0.01f && inner.y >= outer.y - 0.01f && inner.bottom <= outer.bottom + 0.01f

  private fun BlockedPicture.box(check: String) = boxes.indexOfFirst { it.check == check }

  private fun BlockedPicture.item(name: String) = items.indexOfFirst { it.item == name }

  @Test
  fun `the check asked about stands alone in the first column, what it waits for in the room before the next`() {
    val picture = blockedPicture(chain)
    assertEquals(listOf(0, 1, 2), picture.boxes.map { it.column })
    assertEquals(listOf(1, 2), picture.items.map { it.column })
    assertEquals(listOf(true, false, false), picture.boxes.map { it.start })
    assertEquals(3, picture.columns)
    // Left to right: the box, the item, the next box
    val (a, b, c) = picture.boxes.map { it.rect }
    val (x, y) = picture.items.map { it.rect }
    assertTrue(a.right < x.x && x.right < b.x && b.right < y.x && y.right < c.x)
    for ((name, p) in pictures) {
      val first = p.boxes.filter { it.column == 0 }
      if (name.startsWith("key")) {
        assertTrue(first.all { !it.start && it.parent == 0 }, name)
      } else {
        assertEquals(listOf(true), first.map { it.start }, name)
        assertEquals(-1, first.single().parent, name)
      }
      for (item in p.items) if (item.from >= 0) assertEquals(p.boxes[item.from].column + 1, item.column, name)
      for (box in p.boxes) if (box.parent >= 0) assertEquals(p.items[box.parent].column, box.column, name)
      assertEquals(p.boxes.maxOf { it.column } + 1, p.columns, name)
    }
  }

  @Test
  fun `an item asked about starts the picture with its pill, its copies' checks in the first column`() {
    val picture = blockedItemPicture(key, all = true)
    val start = picture.items.first()
    assertTrue(start.start)
    assertEquals(Triple(0, -1, 3), Triple(start.column, start.from, start.copies))
    assertEquals(0, start.morePlaces)
    assertEquals(listOf("Pier", "Crypt", "Lighthouse"), start.to.map { picture.boxes[it].check })
    assertTrue(picture.boxes.filter { it.parent == 0 }.all { it.column == 0 && start.rect.right < it.rect.x })
    assertEquals("i", picture.keys.getValue(PictureSpot(true, 0)))
    // The short form: its nearest place (Dave's crypt, reachable now; Bob's pier is an item further), the others as a chip
    val short = blockedItemPicture(key)
    assertEquals(listOf("Crypt"), short.items.first().to.map { short.boxes[it].check })
    assertEquals(2, short.items.first().morePlaces)
    assertEquals(ITEM_HEIGHT + CHIP_HEIGHT, short.items.first().rect.height)
    // All found: the pill alone
    val found = blockedItemPicture(BlockedItemStep(1, "Alice", "Game of Alice", need("Lamp", copies = 0, owner = "Alice"), placed = 2))
    assertEquals(1 to 0, found.items.size to found.boxes.size)
    assertEquals(0, found.columns)
    assertTrue(found.width > ITEM_MIN && found.height > ITEM_HEIGHT)
  }

  @Test
  fun `a chain without branches is one straight row`() {
    for (picture in listOf(blockedPicture(chain), blockedPicture(deep), blockedPicture(chain, all = true))) {
      val middle = picture.boxes.first().middle
      assertTrue(picture.boxes.all { near(it.middle, middle) }, picture.boxes.map { it.middle }.toString())
      assertTrue(picture.items.all { near(it.middle, middle) }, picture.items.map { it.middle }.toString())
    }
    assertFalse(blockedPicture(deep, all = true).items.all { near(it.middle, blockedPicture(deep, all = true).boxes.first().middle) })
  }

  @Test
  fun `a box stands at the middle of what it waits for, an item at the middle of its copies' checks`() {
    for ((name, p) in pictures) {
      p.boxes.indices.forEach { b ->
        val waits = p.items.filter { it.from == b }
        if (waits.isNotEmpty()) assertTrue(near(p.boxes[b].middle, (waits.first().middle + waits.last().middle) / 2), "$name box $b")
      }
      p.items.forEachIndexed { j, item ->
        // The boxes laid out under it (its lines to others are drawn across)
        val under = item.to.filter { p.boxes[it].parent == j }
        if (under.isNotEmpty()) assertTrue(near(item.middle, (p.boxes[under.first()].middle + p.boxes[under.last()].middle) / 2), "$name ${item.item}")
      }
    }
  }

  @Test
  fun `nothing overlaps, and the lines run only in the room between the panels and the items`() {
    for ((name, p) in pictures) {
      val boxes = p.boxes.map { it.rect }
      val panels = p.panels.map { it.rect }
      val items = p.items.map { it.rect }
      for (list in listOf(boxes, panels, items)) {
        for (i in list.indices) for (j in i + 1 until list.size) assertFalse(overlap(list[i], list[j]), "$name: ${list[i]} on ${list[j]}")
      }
      for (item in items) for (panel in panels) assertFalse(overlap(item, panel), "$name: $item on $panel")
      for (r in boxes + panels + items) assertTrue(r.x >= 0f && r.y >= 0f && r.right <= p.width && r.bottom <= p.height, "$name: $r")
      for (link in p.links) {
        val box = p.boxes[link.box]
        val item = p.items[link.item]
        val start = link.points.first()
        val end = link.points.last()
        // From the facing edges' middles
        if (link.toItem) {
          assertEquals(MapPoint(box.rect.right, box.middle), start, name)
          assertEquals(MapPoint(item.rect.x, item.middle), end, name)
        } else {
          assertEquals(MapPoint(item.rect.right, item.middle), start, name)
          assertEquals(MapPoint(box.rect.x, box.middle), end, name)
        }
        assertTrue(link.points.size >= 2, name)
        assertTrue(link.points.all { it.x >= start.x && it.x <= end.x }, "$name: ${link.points}")
        assertTrue(end.x - start.x >= LINK_ROOM, name)
        // Nothing but the panel's own inset in that room (a line drawn across to a box laid out elsewhere passes others)
        if (!link.toItem && box.parent != link.item) continue
        for (r in boxes + items) assertTrue(r.right <= start.x + 0.01f || r.x >= end.x - 0.01f, "$name: $r in ${start.x}..${end.x}")
        for (r in panels) assertTrue(r.right <= start.x + PANEL_INSET + 0.01f || r.x >= end.x - PANEL_INSET - 0.01f, "$name: $r in ${start.x}..${end.x}")
      }
      // Every line once: a box to each item it waits for, an item to each of its copies' boxes
      assertEquals(p.items.count { it.from >= 0 } + p.items.sumOf { it.to.size }, p.links.size, name)
    }
  }

  @Test
  fun `a panel holds one slot's boxes directly below each other, an item's copies of one slot together`() {
    val picture = blockedPicture(vault, all = true)
    val iron = picture.items[picture.item("Iron Key")]
    // The answer's order Bob, Fay, Bob: Bob's together, in one panel
    assertEquals(listOf("Mill", "Barn", "Cave"), iron.to.map { picture.boxes[it].check })
    val (mill, barn) = iron.to.map { picture.boxes[it] }
    assertEquals(mill.panel, barn.panel)
    assertTrue(near(barn.rect.y - mill.rect.bottom, BOX_GAP))
    for ((name, p) in pictures) {
      p.panels.forEachIndexed { k, panel ->
        val boxes = panel.boxes.map { p.boxes[it] }
        assertTrue(boxes.all { it.slot == panel.slot && it.column == panel.column && it.panel == k }, name)
        assertTrue(boxes.all { inside(it.rect, panel.rect) }, name)
        // Its heading above the first
        assertTrue(near(panel.rect.y + PANEL_HEADER + PANEL_INSET, boxes.first().rect.y), name)
        assertTrue(near(boxes.last().rect.bottom + PANEL_INSET, panel.rect.bottom), name)
        boxes.zipWithNext().forEach { (a, b) -> assertTrue(near(b.rect.y - a.rect.bottom, BOX_GAP), "$name ${panel.slotName}") }
      }
      // Every box in one panel
      assertEquals(p.boxes.indices.toList(), p.panels.flatMap { it.boxes }.sorted(), name)
    }
  }

  @Test
  fun `a box's height comes from its lines, a pill's width from its item's name`() {
    val two = 2 * BOX_PADDING + 2 * BOX_LINE
    val three = 2 * BOX_PADDING + 3 * BOX_LINE
    for ((name, p) in pictures) assertTrue(p.boxes.all { it.rect.width == BOX_WIDTH }, name)
    // All of these and more besides: a third line
    val allOf = blockedPicture(gate)
    assertEquals(three, allOf.boxes.first().rect.height)
    assertTrue(allOf.boxes.drop(1).all { it.rect.height == two })
    val every = blockedPicture(deep, all = true)
    // The loop: a third line for its note; more items than named: a chip
    assertEquals(three, every.boxes[every.boxes.indexOfLast { it.check == "Sunken Door" }].rect.height)
    assertEquals(two + CHIP_HEIGHT, every.boxes[every.box("Ruins")].rect.height)
    assertEquals(2, every.boxes[every.box("Ruins")].more)
    // The short form: another item would do
    val short = blockedPicture(deep)
    assertEquals(1 to two + CHIP_HEIGHT, short.boxes[short.box("Mine")].otherItems to short.boxes[short.box("Mine")].rect.height)
    // Copies not drawn: a chip below the pill
    assertEquals(3, every.items[every.item("Map Piece")].morePlaces)
    assertEquals(4, short.items[short.item("Map Piece")].morePlaces)
    assertEquals(ITEM_HEIGHT + CHIP_HEIGHT, every.items[every.item("Map Piece")].rect.height)
    // A room's pills as wide as its widest, within the least and the most
    for ((name, p) in pictures) {
      p.items.groupBy { it.column }.values.forEach { room -> assertEquals(1, room.map { it.rect.width }.distinct().size, name) }
      assertTrue(p.items.all { it.rect.width in ITEM_MIN..ITEM_MAX }, name)
    }
    // A name is cut only where it is longer than the widest pill allows: its room holds it at the pill's own measure
    for ((name, p) in pictures) for (item in p.items) {
      val room = item.rect.width - 2 * PictureMeasures.ITEM_SIDE - (if (item.start) badgeWidth(item.copies) else 0f) -
        if (item.own) 0f else ownerWidth(item.playerName)
      if (item.rect.width < ITEM_MAX) assertTrue(item.item.length * PictureMeasures.ITEM_CHARACTER <= room + 0.01f, "$name: ${item.item}")
    }
    assertEquals(9 * PictureMeasures.ITEM_CHARACTER + 2 * PictureMeasures.ITEM_SIDE, itemWidth("Glass Key", "Alice", own = true, start = false, copies = 1))
    // The item asked about: its name and its badge both
    val start = blockedItemPicture(key).items.first()
    assertTrue(near(start.rect.width, 9 * PictureMeasures.ITEM_CHARACTER + badgeWidth(3) + 2 * PictureMeasures.ITEM_SIDE), "${start.rect.width}")
    assertEquals(ITEM_MIN, itemWidth("Gem", "Alice", own = true, start = false, copies = 1))
    assertEquals(ITEM_MAX, itemWidth("A Very Long Item Name That Goes On And On", "Alice", own = true, start = false, copies = 1))
    // Whose it is, where it isn't the waiting check's slot, makes it wider
    assertTrue(itemWidth("Feather Of A Bird", "Bob", own = false, start = false, copies = 1) > itemWidth("Feather Of A Bird", "Bob", own = true, start = false, copies = 1))
    assertEquals(listOf("Feather"), blockedPicture(vault, all = true).items.filter { !it.own }.map { it.item })
  }

  @Test
  fun `a long chain is cut, whole branches from the end, never an item without its box`() {
    var long: BlockedStep = reachable("Last")
    repeat(200) { long = blocked("Slot $it", need("Item $it", long)) }
    val cut = blockedPicture(owned(long))
    assertTrue(cut.cut)
    assertEquals(MAX_PICTURE_BOXES, cut.boxes.size)
    assertTrue(cut.items.all { it.to.isNotEmpty() })
    // Wide: the first ones kept, the last left out
    val wide = owned(step("Alice", BlockedState.BLOCKED, "Door", BlockedBy.ALL, List(200) { need("Gem $it", reachable("Bob", "Place $it")) }))
    val picture = blockedPicture(wide, all = true)
    assertTrue(picture.cut)
    assertEquals(MAX_PICTURE_BOXES, picture.boxes.size)
    assertEquals(List(MAX_PICTURE_BOXES - 1) { "Gem $it" }, picture.items.map { it.item })
    assertTrue(picture.items.all { it.to.size == 1 })
    assertFalse(blockedPicture(chain).cut)
  }

  @Test
  fun `the way of a box or an item runs back to the start and down everything below it`() {
    val p = blockedPicture(vault, all = true)
    val market = p.wayOf(PictureSpot(false, p.box("Market")))
    assertEquals(setOf("Vault", "Cellar", "Market"), market.boxes.map { p.boxes[it].check }.toSet())
    assertEquals(setOf("Bronze Key", "Lantern"), market.items.map { p.items[it].item }.toSet())
    assertEquals(4, market.links.size)
    val silver = p.wayOf(PictureSpot(true, p.item("Silver Key")))
    assertEquals(setOf("Vault", "Tower", "Cliff", "Nest"), silver.boxes.map { p.boxes[it].check }.toSet())
    assertEquals(setOf("Silver Key", "Moon Boots", "Feather"), silver.items.map { p.items[it].item }.toSet())
    assertEquals(6, silver.links.size)
    // The start's way: everything
    val start = p.wayOf(PictureSpot(false, 0))
    assertEquals(p.boxes.indices.toSet() to p.items.indices.toSet(), start.boxes to start.items)
    assertEquals(p.links.indices.toSet(), start.links)
    // Nothing there, nothing shown
    assertTrue(p.wayOf(PictureSpot(false, 999)).boxes.isEmpty())
  }

  @Test
  fun `what is at a point is the box or the pill there`() {
    val p = blockedPicture(chain)
    val box = p.boxes[1].rect
    val item = p.items[0].rect
    assertEquals(PictureSpot(false, 1), p.at(box.x + box.width / 2, box.y + box.height / 2))
    assertEquals(PictureSpot(true, 0), p.at(item.x + item.width / 2, item.y + item.height / 2))
    assertNull(p.at(0f, 0f))
    // Its panel's heading is no box
    val panel = p.panels[p.boxes[1].panel].rect
    assertNull(p.at(panel.x + panel.width / 2, panel.y + 4f))
  }

  @Test
  fun `the keys are the same in both forms for what both draw`() {
    for ((short, all) in listOf(
      blockedPicture(vault) to blockedPicture(vault, true),
      blockedPicture(deep) to blockedPicture(deep, true),
      blockedItemPicture(key) to blockedItemPicture(key, true),
      blockedPicture(shared) to blockedPicture(shared, true),
      blockedPicture(wide) to blockedPicture(wide, true),
    )) {
      assertEquals(short.keys.size, short.keys.values.toSet().size)
      assertEquals(all.keys.size, all.keys.values.toSet().size)
      val byKey = all.keys.entries.associate { (spot, key) -> key to spot }
      for ((spot, key) in short.keys) {
        val other = byKey.getValue(key)
        assertEquals(spot.item, other.item)
        if (spot.item) assertEquals(short.items[spot.index].item, all.items[other.index].item)
        else assertEquals(short.boxes[spot.index].check, all.boxes[other.index].check)
      }
    }
  }

  @Test
  fun `the short form takes the way the text chain takes`() {
    for (top in listOf(chain, vault, deep, gate, shared)) for (all in listOf(false, true)) {
      val picture = blockedPicture(top, all)
      val lines = blockedLines(top, all)
      val items = picture.items.map { it.item }
      val needs = lines.filter { it.kind == BlockedLineKind.NEEDS }.map { it.item }
      // Each item once, in the chain's order (every way: an item's copies of one slot together, so as a set)
      if (all) assertEquals(needs.sortedBy { it }, items.sortedBy { it }) else assertEquals(needs, items)
      assertEquals(
        lines.filter { it.kind == BlockedLineKind.OTHER_ITEMS }.map { it.count }.sorted(),
        picture.boxes.map { it.otherItems }.filter { it > 0 }.sorted(),
      )
      assertEquals(
        lines.filter { it.kind == BlockedLineKind.MORE_PLACES }.map { it.count }.sorted(),
        if (all) emptyList() else picture.items.map { it.morePlaces }.filter { it > 0 }.sorted(),
      )
    }
    // An item asked about likewise
    for (all in listOf(false, true)) {
      val picture = blockedItemPicture(key, all)
      val lines = blockedItemLines(key, all)
      assertEquals(lines.filter { it.kind == BlockedLineKind.NEEDS }.map { it.item }, picture.items.drop(1).map { it.item })
      assertEquals(lines.count { it.kind == BlockedLineKind.PLACE }, picture.items.first().to.size)
    }
  }

  @Test
  fun `where a box's lines part, one of them is enough or all are needed`() {
    assertEquals(BlockedBy.ANY, blockedPicture(vault, all = true).fork(0))
    assertNull(blockedPicture(vault).fork(0))
    assertEquals(BlockedBy.ALL, blockedPicture(gate).fork(0))
    assertNull(blockedPicture(chain).fork(0))
    val tower = blockedPicture(vault, all = true)
    assertEquals(BlockedBy.ALL, tower.fork(tower.box("Tower")))
  }

  /** The keys of the boxes of the checks named [checks]: every box of each (a check can stand in several). */
  private fun BlockedPicture.keysOf(vararg checks: String) = checks.flatMap { c -> boxes.filter { it.check == c }.map { it.key } }

  @Test
  fun `a release takes the kept boxes with a name, in the picture's order`() {
    val p = blockedPicture(vault, all = true)
    // Kept in another order than the picture's: the picture's wins
    val kept = p.keysOf("Market", "Cave", "Vault", "Shed").toSet()
    assertEquals(
      listOf(
        PictureCheck("Alice".hashCode(), "Alice", "Vault"), PictureCheck("Bob".hashCode(), "Bob", "Shed"),
        PictureCheck("Dave".hashCode(), "Dave", "Market"), PictureCheck("Fay".hashCode(), "Fay", "Cave"),
      ),
      p.toRelease(kept),
    )
    // Nothing kept, nothing taken
    assertTrue(p.toRelease(emptySet()).isEmpty())
  }

  @Test
  fun `a release leaves out kept items, boxes without a name and checked ones`() {
    val p = blockedPicture(vault, all = true)
    // A kept pill (and its way) counts for nothing
    assertTrue(p.toRelease(setOf(p.items[p.item("Silver Key")].key)).isEmpty())
    assertEquals(listOf("Tower"), p.toRelease(setOf(p.items[p.item("Silver Key")].key) + p.keysOf("Tower")).map { it.check })
    // Without the checks' names: only the check asked about has one
    val unnamed = blockedPicture(
      owned(blocked("Alice", need("Glass Key", reachable("Bob"), blocked("Carol", need("Rope", reachable("Dave")))), location = "Door")),
      all = true,
    )
    assertEquals(4, unnamed.boxes.size)
    assertEquals(listOf("Door"), unnamed.toRelease(unnamed.boxes.map { it.key }.toSet()).map { it.check })
    // Checked already: left out; reachable, blocked and unknown ones taken
    val unknown = step("Dave", BlockedState.UNKNOWN, "Cave", note = BlockedNote.DEPTH)
    val checked = blockedPicture(
      owned(blocked("Alice", need("Bronze Key", step("Bob", BlockedState.CHECKED, "Shed"), reachable("Carol", "Pool"), unknown), location = "Gate")),
      all = true,
    )
    assertEquals(listOf("Gate", "Pool", "Cave"), checked.toRelease(checked.boxes.map { it.key }.toSet()).map { it.check })
  }

  @Test
  fun `a release takes a check that stands in several boxes once`() {
    // Carol's crank lies on both ways to the gate
    val twice = owned(
      step(
        "Alice", BlockedState.BLOCKED, "Gate", BlockedBy.ALL,
        listOf(
          need("Red Gem", blocked("Bob", need("Lever", reachable("Carol", "Crank")), location = "Altar")),
          need("Blue Gem", blocked("Dave", need("Rope", reachable("Carol", "Crank")), location = "Pool")),
        ),
      ),
    )
    val p = blockedPicture(twice, all = true)
    assertEquals(2, p.boxes.count { it.check == "Crank" })
    assertEquals(listOf("Gate", "Altar", "Crank", "Pool"), p.toRelease(p.boxes.map { it.key }.toSet()).map { it.check })
    // Either of its boxes kept alone takes it
    for (key in p.keysOf("Crank")) assertEquals(listOf(PictureCheck("Carol".hashCode(), "Carol", "Crank")), p.toRelease(setOf(key)))
    // The same name in another slot is another check
    val two = owned(
      step(
        "Alice", BlockedState.BLOCKED, "Gate", BlockedBy.ALL,
        listOf(need("Red Gem", reachable("Bob", "Crank")), need("Blue Gem", reachable("Carol", "Crank"))),
      ),
    )
    val q = blockedPicture(two, all = true)
    assertEquals(listOf("Bob", "Carol"), q.toRelease(q.keysOf("Crank").toSet()).map { it.slotName })
  }

  @Test
  fun `a check two items lie at is one box, laid out under the deeper, the other line drawn across to it`() {
    val p = blockedPicture(shared, all = true)
    assertEquals(listOf("Door", "Tower", "Crank", "Well"), p.boxes.map { it.check })
    val crank = p.boxes[p.box("Crank")]
    // Two items lie at it: two parents, two lines ending at it
    assertEquals(setOf("Rope", "Lamp"), crank.parents.map { p.items[it].item }.toSet())
    assertEquals(2, p.links.count { !it.toItem && it.box == p.box("Crank") })
    // Its column by the longest way: after the tower, not after the door; laid out under the rope
    assertEquals(listOf(0, 1, 2, 3), p.boxes.map { it.column })
    assertEquals("Rope", p.items[crank.parent].item)
    val lamp = p.items[p.item("Lamp")]
    assertEquals(1 to listOf(p.box("Crank")), lamp.column to lamp.to)
    // The lamp's line runs across the tower's column to it
    val tower = p.boxes[p.box("Tower")]
    assertTrue(lamp.rect.right < tower.rect.x && tower.rect.right < crank.rect.x)
    // A box without a second parent has its one
    assertEquals(listOf(tower.parent), tower.parents)
    assertEquals(listOf(-1), listOf(p.boxes[0].parent) + p.boxes[0].parents)
  }

  @Test
  fun `every line runs left to right, a box's items in the room after it`() {
    for ((name, p) in pictures) {
      for (link in p.links) {
        val box = p.boxes[link.box]
        val item = p.items[link.item]
        if (link.toItem) assertEquals(box.column + 1, item.column, name) else assertTrue(item.column <= box.column, name)
        assertTrue(link.points.first().x < link.points.last().x, name)
      }
      // A box one column after the deepest of the boxes that wait for it: in the room of its deepest item
      for (box in p.boxes) if (box.parents.isNotEmpty()) assertEquals(box.parents.maxOf { p.items[it].column }, box.column, name)
      for (box in p.boxes) if (box.parent >= 0) assertTrue(box.parent in box.parents, name)
    }
  }

  @Test
  fun `the short form draws a stub's check where it comes to it first`() {
    val short = blockedPicture(shared)
    // The lamp is the nearer way: the crank drawn after it, with what it waits for, though the answer has it under the rope
    assertEquals(listOf("Door", "Crank", "Well"), short.boxes.map { it.check })
    assertEquals(listOf("Lamp", "Oil"), short.items.map { it.item })
    assertEquals(listOf(0, 1, 2), short.boxes.map { it.column })
    assertEquals(1, short.boxes[0].otherItems)
    val crank = short.boxes[short.box("Crank")]
    assertEquals(BlockedState.BLOCKED to BlockedBy.ANY, crank.state to crank.by)
    // Known by its number: the same key as in every way
    val all = blockedPicture(shared, all = true)
    assertEquals(all.boxes[all.box("Crank")].key, crank.key)
  }

  @Test
  fun `the way of a box several items lie at runs up each of them`() {
    val p = blockedPicture(shared, all = true)
    val crank = p.wayOf(PictureSpot(false, p.box("Crank")))
    assertEquals(setOf("Door", "Tower", "Crank", "Well"), crank.boxes.map { p.boxes[it].check }.toSet())
    assertEquals(setOf("Sword", "Rope", "Lamp", "Oil"), crank.items.map { p.items[it].item }.toSet())
    assertEquals(p.links.indices.toSet(), crank.links)
    // The tower's way: down through the crank, not up the lamp's line to it
    val tower = p.wayOf(PictureSpot(false, p.box("Tower")))
    assertEquals(setOf("Door", "Tower", "Crank", "Well"), tower.boxes.map { p.boxes[it].check }.toSet())
    assertEquals(setOf("Sword", "Rope", "Oil"), tower.items.map { p.items[it].item }.toSet())
    assertEquals(6, tower.links.size)
    assertTrue(tower.links.none { p.links[it].item == p.item("Lamp") })
  }

  @Test
  fun `a release takes a check several items lie at once, from its one box`() {
    val p = blockedPicture(shared, all = true)
    assertEquals(1, p.boxes.count { it.check == "Crank" })
    assertEquals(listOf("Door", "Tower", "Crank", "Well"), p.toRelease(p.boxes.map { it.key }.toSet()).map { it.check })
    assertEquals(listOf("Crank"), p.toRelease(p.keysOf("Crank").toSet()).map { it.check })
  }

  @Test
  fun `a stub the answer has no full step for is a box of its state without items`() {
    val lost = BlockedStep("Bob".hashCode(), "Bob", "Game of Bob", "Altar", BlockedState.BLOCKED, ref = 9, again = true)
    for (all in listOf(false, true)) {
      val p = blockedPicture(owned(blocked("Alice", need("Key", lost), location = "Door").numbered(1)), all)
      assertEquals(listOf("Door", "Altar"), p.boxes.map { it.check })
      val altar = p.boxes[1]
      assertEquals(Triple(BlockedState.BLOCKED, null, false), Triple(altar.state, altar.by, altar.third))
      assertTrue(p.items.none { it.from == 1 })
    }
  }

  @Test
  fun `a wide answer with many stubs to one check is laid out once a check`() {
    // Walked as a tree, the work would double at each level
    val p = pictures.getValue("wide-every-way")
    assertEquals(41 to 80, p.boxes.size to p.items.size)
    assertEquals(160, p.links.size)
    assertEquals((0..40).toList(), p.boxes.map { it.column })
    assertTrue(p.boxes.drop(1).all { it.parents.size == 2 })
    assertFalse(p.cut)
    // The last check's way up runs through everything
    val way = p.wayOf(PictureSpot(false, p.box("Check 40")))
    assertEquals(Triple(41, 80, 160), Triple(way.boxes.size, way.items.size, way.links.size))
    // The short form: the first of the two at each level
    val short = pictures.getValue("wide-short")
    assertEquals(41 to 40, short.boxes.size to short.items.size)
    // Cut with the most boxes asked for: whole branches from the end, never an item without its box
    val cut = blockedPicture(wide, all = true, max = 10)
    assertTrue(cut.cut)
    assertEquals(10, cut.boxes.size)
    assertTrue(cut.items.all { it.to.isNotEmpty() })
    assertTrue(cut.links.all { it.box in cut.boxes.indices && it.item in cut.items.indices })
    assertEquals(cut.items.count { it.from >= 0 } + cut.items.sumOf { it.to.size }, cut.links.size)
  }

  @Test
  fun `the same answer gives the same picture`() {
    val makers = listOf<(Boolean) -> BlockedPicture>({ blockedPicture(vault, it) }, { blockedPicture(deep, it) }, { blockedItemPicture(key, it) }, { blockedPicture(merge, it) })
    for (all in listOf(false, true)) for (lay in makers) {
      val make = { lay(all) }
      val a = make()
      val b = make()
      assertEquals(a.boxes.map { it.rect }, b.boxes.map { it.rect })
      assertEquals(a.items.map { it.rect }, b.items.map { it.rect })
      assertEquals(a.panels.map { it.rect }, b.panels.map { it.rect })
      assertEquals(a.links.map { it.points }, b.links.map { it.points })
      assertEquals(a.width to a.height, b.width to b.height)
    }
  }

  /** A line's source and its target, each as a spot. */
  private fun PictureLink.source() = PictureSpot(!toItem, if (toItem) box else item)

  private fun PictureLink.target() = PictureSpot(toItem, if (toItem) item else box)

  /** A piece of line [link]: level ([level], at height [at]) or upright (at [at] across), from [from] to [to] along it. */
  private class Piece(val link: Int, val level: Boolean, val at: Float, val from: Float, val to: Float)

  private fun BlockedPicture.pieces(): List<Piece> = links.flatMapIndexed { i, link ->
    link.points.zipWithNext { a, b ->
      if (near(a.y, b.y)) Piece(i, true, a.y, min(a.x, b.x), max(a.x, b.x)) else Piece(i, false, a.x, min(a.y, b.y), max(a.y, b.y))
    }
  }

  /** Whether the piece from [a] to [b] runs through [r]'s inside (along its edge is outside). */
  private fun through(a: MapPoint, b: MapPoint, r: MapRect) =
    max(a.x, b.x) > r.x + 0.01f && min(a.x, b.x) < r.right - 0.01f && max(a.y, b.y) > r.y + 0.01f && min(a.y, b.y) < r.bottom - 0.01f

  /** Whether the piece from [c] to [d] holds the piece from [a] to [b] (in one line with it, as long or longer). */
  private fun covers(c: MapPoint, d: MapPoint, a: MapPoint, b: MapPoint): Boolean =
    if (near(a.y, b.y)) {
      near(c.y, d.y) && near(c.y, a.y) && min(c.x, d.x) <= min(a.x, b.x) + 0.01f && max(c.x, d.x) >= max(a.x, b.x) - 0.01f
    } else {
      near(c.x, d.x) && near(c.x, a.x) && min(c.y, d.y) <= min(a.y, b.y) + 0.01f && max(c.y, d.y) >= max(a.y, b.y) - 0.01f
    }

  @Test
  fun `every line is level and upright pieces from its source's edge to its target's edge`() {
    for ((name, p) in routed) for (link in p.links) {
      val points = link.points
      assertTrue(points.size >= 2, "$name: $points")
      // Each two in a row differ in one of x and y, never three in one line
      for ((a, b) in points.zipWithNext()) assertTrue(near(a.x, b.x) != near(a.y, b.y), "$name: $points")
      for ((a, b, c) in points.windowed(3)) {
        assertFalse((near(a.x, b.x) && near(b.x, c.x)) || (near(a.y, b.y) && near(b.y, c.y)), "$name: $points")
      }
      val box = p.boxes[link.box]
      val item = p.items[link.item]
      val boxEdge = MapPoint(if (link.toItem) box.rect.right else box.rect.x, box.middle)
      val itemEdge = MapPoint(if (link.toItem) item.rect.x else item.rect.right, item.middle)
      assertEquals(if (link.toItem) boxEdge else itemEdge, points.first(), name)
      assertEquals(if (link.toItem) itemEdge else boxEdge, points.last(), name)
      assertTrue(points.all { it.x in 0f..p.width && it.y in 0f..p.height }, "$name: $points")
    }
  }

  @Test
  fun `no line runs through a box, a panel or a pill`() {
    for ((name, p) in routed) {
      // What stands, by where it starts across: a strip's panels, its boxes, a step's pills
      val strips = (p.boxes.map { it.rect } + p.items.map { it.rect } + p.panels.map { it.rect }).groupBy { it.x }.values
        .map { rects -> Triple(rects.minOf { it.x }, rects.maxOf { it.right }, rects) }
      for (link in p.links) {
        val panel = p.panels[p.boxes[link.box].panel].rect
        val pieces = link.points.zipWithNext()
        pieces.forEachIndexed { k, (a, b) ->
          for ((left, right, rects) in strips) {
            if (left >= max(a.x, b.x) || right <= min(a.x, b.x)) continue
            for (r in rects) {
              // Its own box's panel: the first piece from a box out of it, the last one into a box
              if (r == panel && ((link.toItem && k == 0) || (!link.toItem && k == pieces.lastIndex))) continue
              assertFalse(through(a, b, r), "$name: $a to $b through $r")
            }
          }
        }
      }
    }
  }

  @Test
  fun `two lines run on each other only where they share a source or a target`() {
    for ((name, p) in routed) {
      val pieces = p.pieces().sortedWith(compareBy<Piece>({ it.level }, { it.at }, { it.from }))
      for (i in pieces.indices) {
        val a = pieces[i]
        var k = i + 1
        while (k < pieces.size && pieces[k].level == a.level && pieces[k].at - a.at < 0.01f) {
          val b = pieces[k++]
          if (a.link == b.link || min(a.to, b.to) - max(a.from, b.from) <= 0.01f) continue
          val one = p.links[a.link]
          val other = p.links[b.link]
          assertTrue(one.source() == other.source() || one.target() == other.target(), "$name: ${one.points} on ${other.points}")
        }
      }
    }
  }

  @Test
  fun `the lines to one box arrive as one, the lines from one item or box leave as one`() {
    for ((name, p) in routed) {
      for ((b, lines) in p.links.filter { !it.toItem }.groupBy { it.box }) {
        val end = lines.first().points.last()
        for (line in lines) {
          assertEquals(end, line.points.last(), "$name: box $b")
          assertTrue(near(line.points[line.points.size - 2].y, end.y), "$name: ${line.points}")
        }
        // One last piece: the lines that bend into it all do so at one point; a straight one runs along it
        val bends = lines.filter { it.points.size > 2 }.map { it.points[it.points.size - 2] }
        bends.firstOrNull()?.let { bend ->
          assertTrue(bends.all { near(it.x, bend.x) && near(it.y, bend.y) }, "$name: box $b, ${lines.map { it.points }}")
          assertTrue(lines.filter { it.points.size == 2 }.all { it.points.first().x <= bend.x + 0.01f }, "$name: box $b")
        }
      }
      for ((source, lines) in p.links.groupBy { it.source() }) {
        val start = lines.first().points.first()
        for (line in lines) {
          assertEquals(start, line.points.first(), "$name: $source")
          assertTrue(near(line.points[1].y, start.y), "$name: ${line.points}")
        }
      }
    }
  }

  @Test
  fun `no piece of a line runs back to the left`() {
    for ((name, p) in routed) for (link in p.links) {
      assertTrue(link.points.zipWithNext().all { (a, b) -> b.x >= a.x - 0.01f }, "$name: ${link.points}")
    }
  }

  @Test
  fun `the lines keep the tree's layout, only the rooms between the columns grow`() {
    val big = listOf(
      Sample("large-every-way") { if (it) largeAll else largeAllTree },
      Sample("large-short") { if (it) largeShort else largeShortTree },
    )
    for (sample in samples + big) {
      val name = sample.name
      val p = sample.lay(true)
      val tree = sample.lay(false)
      assertTrue(tree.links.isEmpty(), name)
      assertEquals(Triple(tree.boxes.size, tree.items.size, tree.panels.size), Triple(p.boxes.size, p.items.size, p.panels.size), name)
      // Everything at its height, or all moved down together where a lane runs above them
      val shift = (p.boxes.firstOrNull()?.rect ?: p.items.first().rect).y - (tree.boxes.firstOrNull()?.rect ?: tree.items.first().rect).y
      assertTrue(shift >= -0.01f, "$name: $shift")
      fun rects(q: BlockedPicture) = q.boxes.map { it.rect } + q.items.map { it.rect } + q.panels.map { it.rect }
      rects(p).zip(rects(tree)).forEach { (r, t) ->
        assertTrue(near(r.y, t.y + shift) && near(r.height, t.height) && near(r.width, t.width), "$name: $r, before $t")
        // Across only the rooms grow: nothing moves left
        assertTrue(r.x >= t.x - 0.01f, "$name: $r, before $t")
      }
      assertEquals(tree.keys, p.keys, name)
      assertEquals(tree.boxes.map { Triple(it.column, it.parent, it.parents) }, p.boxes.map { Triple(it.column, it.parent, it.parents) }, name)
      assertEquals(tree.items.map { it.to }, p.items.map { it.to }, name)
      assertTrue(p.width >= tree.width - 0.01f && p.height >= tree.height - 0.01f, name)
    }
  }

  @Test
  fun `the lines to one check from items in several rooms meet on one trunk`() {
    val p = blockedPicture(merge, all = true)
    assertEquals(listOf("Door", "Hall", "Tower", "Chest", "Field"), p.boxes.map { it.check })
    assertEquals(listOf(0, 1, 2, 3, 3), p.boxes.map { it.column })
    val lines = p.links.filter { !it.toItem && it.box == p.box("Chest") }
    assertEquals(listOf("Copper Key", "Iron Key", "Bow"), lines.map { p.items[it.item].item })
    // One last piece, one arrow
    assertEquals(1, lines.map { it.points.takeLast(2) }.distinct().size, lines.map { it.points }.toString())
    // The iron key's line, once it has joined the copper key's, runs on it to the end: their trunk
    val (copper, iron) = lines
    val pieces = copper.points.zipWithNext()
    for ((a, b) in iron.points.drop(1).zipWithNext().drop(1)) {
      assertTrue(pieces.any { (c, d) -> covers(c, d, a, b) }, "${iron.points} on ${copper.points}")
    }
    // The copper key's line passes the hall's and the tower's columns, between or around their panels
    val hall = p.panels[p.boxes[p.box("Hall")].panel].rect
    val tower = p.panels[p.boxes[p.box("Tower")].panel].rect
    assertTrue(copper.points.first().x < hall.x && copper.points.last().x > tower.right, copper.points.toString())
    for ((a, b) in pieces) for (r in listOf(hall, tower)) assertFalse(through(a, b, r), "$a to $b through $r")
  }

  @Test
  fun `a large answer reached on many ways is laid out fast, the same each time`() {
    val start = System.nanoTime()
    val p = blockedPicture(large, all = true, max = MAX_PICTURE_BOXES_FULL)
    val took = (System.nanoTime() - start) / 1_000_000
    assertTrue(took < 3000, "$took ms")
    assertFalse(p.cut)
    assertTrue(p.boxes.size in 900..MAX_PICTURE_BOXES_FULL, "${p.boxes.size}")
    // Many checks reached on several ways from different columns
    val across = p.boxes.count { box -> box.parents.map { p.items[it].column }.distinct().size >= 2 }
    assertTrue(across >= 50, "$across")
    assertEquals(largeAll.boxes.map { it.rect }, p.boxes.map { it.rect })
    assertEquals(largeAll.links.map { it.points }, p.links.map { it.points })
  }

  private fun hex(argb: Long) = "#%06x".format(argb and 0xFFFFFF)

  private fun escape(text: String) = text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")

  /** [text] cut with "…" where it is wider than [width] at [size] (about half a size a character). */
  private fun fit(text: String, width: Float, size: Float): String {
    val most = (width / (size * 0.55f)).toInt()
    return if (text.length <= most) text else text.take(maxOf(1, most - 1)) + "…"
  }

  private fun ThemeColors.item(flags: Int) = when (itemKind(flags)) {
    ItemKind.PROGRESSION -> progression
    ItemKind.USEFUL -> useful
    ItemKind.TRAP -> trap
    ItemKind.FILLER -> muted
  }

  /** From [from] [by] along the piece towards [to] (level or upright: along its longer side). */
  private fun toward(from: MapPoint, to: MapPoint, by: Float): MapPoint =
    if (abs(to.x - from.x) >= abs(to.y - from.y)) MapPoint(from.x + (to.x - from.x).sign * by, from.y)
    else MapPoint(from.x, from.y + (to.y - from.y).sign * by)

  private fun length(a: MapPoint, b: MapPoint) = abs(a.x - b.x) + abs(a.y - b.y)

  /**
   * A line's [points] as an SVG path: its pieces, each corner rounded with [PictureMeasures.LINK_CORNER] (at most half
   * of the shorter piece beside it), as the web app rounds them.
   */
  private fun path(points: List<MapPoint>): String = buildString {
    append("M${points.first().x} ${points.first().y}")
    for (k in 1 until points.lastIndex) {
      val (a, b, c) = Triple(points[k - 1], points[k], points[k + 1])
      val r = minOf(PictureMeasures.LINK_CORNER, length(a, b) / 2, length(b, c) / 2)
      val enter = toward(b, a, r)
      val leave = toward(b, c, r)
      append(" L${enter.x} ${enter.y} Q${b.x} ${b.y} ${leave.x} ${leave.y}")
    }
    append(" L${points.last().x} ${points.last().y}")
  }

  /**
   * [picture] as an SVG, drawn by the canvas's rules: the panels with their slots' names, the boxes with how they stand
   * (what can be reached now green, what is checked muted with a check mark, what wasn't followed dashed, the check asked
   * about in the accent), the items' pills in their classification's colour, the lines with their arrow heads and the
   * words where a box's lines part; with [shown], that way in the accent and the rest dimmed.
   */
  private fun svg(picture: BlockedPicture, p: ThemeColors, shown: PictureSpot?): String = buildString {
    val t = English.sessionAdmin
    val way = shown?.let { picture.wayOf(it) }
    fun strength(on: Boolean) = if (way == null || on) 1.0 else 0.35
    val accent = hex(p.brandEnd)
    append("""<svg xmlns="http://www.w3.org/2000/svg" width="${picture.width}" height="${picture.height}" font-family="sans-serif">""")
    append("""<rect width="100%" height="100%" fill="${hex(p.panelAlt)}"/>""")
    fun rect(r: MapRect, fill: String, fillOpacity: Double, stroke: String, width: Float, radius: Float, dashed: Boolean, opacity: Double) = append(
      """<rect x="${r.x}" y="${r.y}" width="${r.width}" height="${r.height}" rx="$radius" fill="$fill" fill-opacity="$fillOpacity" """ +
        """stroke="$stroke" stroke-width="$width" opacity="$opacity"${if (dashed) """ stroke-dasharray="4 3"""" else ""}/>""",
    )
    fun text(x: Float, y: Float, text: String, size: Float, colour: String, opacity: Double, weight: Int = 500) =
      append("""<text x="$x" y="$y" font-size="$size" font-weight="$weight" fill="$colour" opacity="$opacity">${escape(text)}</text>""")
    for (panel in picture.panels) {
      val o = strength(way != null && panel.boxes.any { it in way.boxes })
      rect(panel.rect, hex(p.panel), 1.0, hex(p.border), 1.2f, 8f, false, o)
      val r = panel.rect
      append(
        """<text x="${r.x + 8f}" y="${r.y + 15f}" font-size="11.5" opacity="$o"><tspan font-weight="600" fill="${hex(p.text)}">""" +
          """${escape(fit(panel.slotName, r.width - 16f, 11.5f))}</tspan><tspan dx="6" font-size="10" fill="${hex(p.muted)}">""" +
          """${escape(fit(panel.game, r.width - 24f - panel.slotName.length * 6.3f, 10f))}</tspan></text>""",
      )
    }
    // The lines as the web app draws them: the quiet ones as one path, the shown way's over them as another (each
    // stroked once, so lines that run together look like one), one arrow head a target
    val quiet = StringBuilder()
    val lit = StringBuilder()
    val heads = LinkedHashMap<MapPoint, Boolean>()
    picture.links.forEachIndexed { i, link ->
      val on = way != null && i in way.links
      (if (on) lit else quiet).append(path(link.points)).append(' ')
      heads[link.points.last()] = heads[link.points.last()] == true || on
    }
    val round = """fill="none" stroke-linejoin="round" stroke-linecap="round""""
    append("""<path d="$quiet" $round stroke="${hex(p.muted)}" stroke-width="${PictureMeasures.LINE}" opacity="${if (way == null) 0.85 else 0.25}"/>""")
    if (lit.isNotEmpty()) append("""<path d="$lit" $round stroke="$accent" stroke-width="${PictureMeasures.LINE_SHOWN}" opacity="0.85"/>""")
    for ((d, on) in heads) {
      val colour = if (on) accent else hex(p.muted)
      val o = if (way == null || on) 0.85 else 0.25
      append("""<polygon points="${d.x},${d.y} ${d.x - 6f},${d.y - 3.5f} ${d.x - 6f},${d.y + 3.5f}" fill="$colour" opacity="$o"/>""")
    }
    picture.boxes.forEachIndexed { i, box ->
      val o = strength(way != null && i in way.boxes)
      val frame = MapRect(box.rect.x, box.rect.y, box.rect.width, box.frame)
      val reach = box.state == BlockedState.REACHABLE
      val (stroke, width) = when {
        box.start -> accent to 2f
        reach -> hex(p.ok) to 1.4f
        box.state == BlockedState.CHECKED || box.state == BlockedState.UNKNOWN -> hex(p.muted) to 1.2f
        else -> hex(p.border) to 1.2f
      }
      rect(frame, if (reach) hex(p.ok) else hex(p.panelAlt), if (reach) 0.14 else 1.0, stroke, width, 6f, box.state == BlockedState.UNKNOWN, o)
      val x = box.rect.x + PictureMeasures.BOX_PADDING
      val muted = box.state == BlockedState.CHECKED
      text(x, box.rect.y + 19f, fit(box.check ?: t.blockedSomeCheck, BOX_WIDTH - 30f, 11.5f), 11.5f, if (box.check == null || muted) hex(p.muted) else hex(p.text), o, 600)
      val stateColour = when (box.state) {
        BlockedState.REACHABLE -> hex(p.ok)
        BlockedState.BLOCKED -> hex(p.trap)
        else -> hex(p.muted)
      }
      text(x, box.rect.y + 35f, t.blockedState(box.state), 11f, stateColour, o)
      if (box.third) {
        val note = box.note
        val words = when {
          note != null -> t.blockedBoxNote(note)
          box.by == BlockedBy.UNCLEAR -> t.blockedBoxUnclear
          box.by == BlockedBy.NEVER -> t.blockedBoxNever
          else -> t.blockedBoxMoreBesides
        }
        text(x, box.rect.y + 51f, fit(words, BOX_WIDTH - 14f, 11f), 11f, hex(p.muted), o)
      }
      if (muted) {
        val r = frame.right - 12f
        append("""<polyline points="${r - 4f},${frame.y + 11f} ${r - 1f},${frame.y + 14f} ${r + 5f},${frame.y + 7f}" fill="none" stroke="${hex(p.muted)}" stroke-width="1.6" opacity="$o"/>""")
      }
      if (box.chip) {
        val words = if (box.more > 0) t.blockedMore(box.more) else t.blockedOtherItems(box.otherItems)
        text(x, frame.bottom + 11f, fit(words, BOX_WIDTH - 10f, 10f), 10f, hex(p.muted), o)
      }
      picture.fork(i)?.let { by ->
        text(box.rect.right + 3f, box.middle - 5f, if (by == BlockedBy.ANY) t.blockedOneOf else t.blockedAllOf, 9.5f, hex(p.muted), o)
      }
    }
    picture.items.forEachIndexed { i, item ->
      val o = strength(way != null && i in way.items)
      val colour = hex(p.item(item.flags))
      val pill = MapRect(item.rect.x, item.rect.y, item.rect.width, ITEM_HEIGHT)
      rect(pill, colour, if (item.start) 0.28 else 0.15, colour, if (item.start) 2f else 1.2f, ITEM_HEIGHT / 2, false, o)
      // As the layout counts the room: the name cut only where it is longer than what is left of the pill's inner width
      val badge = if (item.start) badgeWidth(item.copies) else 0f
      val owner = if (item.own) 0f else ownerWidth(item.playerName)
      val room = pill.width - 2 * PictureMeasures.ITEM_SIDE - badge - owner
      // A little slack: the layout's sum and this difference may differ in the last bit (61.2 / 6.8 is 8.99… as floats)
      val most = ((room + 0.01f) / PictureMeasures.ITEM_CHARACTER).toInt()
      val name = if (item.item.length <= most) item.item else item.item.take(maxOf(1, most - 1)) + "…"
      append(
        """<text x="${pill.x + PictureMeasures.ITEM_SIDE}" y="${pill.y + 15f}" font-size="11" opacity="$o"><tspan font-weight="600" fill="$colour">""" +
          """${escape(name)}</tspan>${if (item.own) "" else """<tspan font-size="10.5" fill="${hex(p.muted)}"> · ${escape(item.playerName)}</tspan>"""}</text>""",
      )
      if (item.start) {
        val bx = pill.right - PictureMeasures.ITEM_SIDE / 2 - badge + 3f
        append("""<rect x="$bx" y="${pill.y + 4f}" width="${badge - 3f}" height="14" rx="7" fill="$colour" opacity="$o"/>""")
        text(bx + 4f, pill.y + 15f, item.copies.toString(), 10f, hex(p.onBrand), o, 700)
      }
      if (item.chip) text(pill.x + 4f, pill.bottom + 11f, t.blockedMorePlaces(item.morePlaces), 10f, hex(p.muted), o)
    }
    append("</svg>")
  }

  @Test
  fun `the pictures as pages to look at`() {
    val (light, dark) = palettes(Theme.entries.first())
    val folder = File("build/blocked-preview").apply { mkdirs() }
    fun page(picture: BlockedPicture, p: ThemeColors, shown: PictureSpot? = null) =
      """<!doctype html><html><head><meta charset="utf-8"></head><body style="margin:0;background:${hex(p.background)}">${svg(picture, p, shown)}</body></html>"""
    val samples = listOf(
      "short-chain" to blockedPicture(chain),
      "every-way" to blockedPicture(vault, all = true),
      "every-way-short" to blockedPicture(vault),
      "item" to blockedItemPicture(key, all = true),
      "deep" to blockedPicture(deep),
      "deep-every-way" to blockedPicture(deep, all = true),
      "all-of" to blockedPicture(gate),
      "shared-every-way" to blockedPicture(shared, all = true),
      "wide-every-way" to pictures.getValue("wide-every-way"),
      "merge" to blockedPicture(merge, all = true),
      "large-every-way" to largeAll,
      "large-short" to largeShort,
    )
    for ((name, picture) in samples) {
      for (p in listOf(light, dark)) File(folder, "$name-${if (p.dark) "dark" else "light"}.html").writeText(page(picture, p))
      // As if the pointer were on the last box: its way stands out
      File(folder, "$name-way-dark.html").writeText(page(picture, dark, PictureSpot(false, picture.boxes.lastIndex)))
    }
    assertTrue(File(folder, "item-dark.html").readText().contains("Glass Key"))
  }

  private companion object {
    /**
     * A large made-up answer (a fixed seed): 958 checks in 25 layers, each check but the last layer's waiting for one
     * to three items (all of them or one of them), each item lying at a check of the next layer and often at others
     * up to three layers further, which the answer then has as stubs: so many checks are reached on several ways from
     * different columns. Every check is reached (each lies under an item of the layer before).
     */
    val large: BlockedStep by lazy {
      val random = Random(24019)
      val sizes = listOf(1, 3, 8, 16, 30) + List(20) { 45 }
      val starts = sizes.runningFold(0) { sum, size -> sum + size }
      val layerOf = sizes.flatMapIndexed { layer, size -> List(size) { layer } }
      fun inLayer(layer: Int) = starts[layer] + random.nextInt(sizes[layer])
      // Each check's items, each the checks it lies at
      val items = layerOf.map { layer ->
        if (layer == sizes.lastIndex) mutableListOf<MutableList<Int>>() else MutableList(1 + random.nextInt(3)) { mutableListOf<Int>() }
      }
      for (n in 1 until layerOf.size) {
        val from = inLayer(layerOf[n] - 1)
        items[from][random.nextInt(items[from].size)] += n
      }
      for (n in layerOf.indices) for (places in items[n]) {
        repeat(random.nextInt(3)) {
          val m = inLayer(minOf(layerOf[n] + 1 + random.nextInt(3), sizes.lastIndex))
          if (m !in places) places += m
        }
        if (places.isEmpty()) places += inLayer(layerOf[n] + 1)
      }
      // The answer: each check in full where the chain comes to it first, a stub after that
      val seen = HashSet<Int>()
      fun place(n: Int): BlockedStep {
        val slot = "Slot ${n % 23}"
        val state = if (items[n].isEmpty()) BlockedState.REACHABLE else BlockedState.BLOCKED
        if (!seen.add(n)) return BlockedStep(slot.hashCode(), slot, "Game of $slot", "Check $n", state, ref = n + 1, again = true)
        if (items[n].isEmpty()) return BlockedStep(slot.hashCode(), slot, "Game of $slot", "Check $n", state, ref = n + 1)
        val by = if (random.nextInt(3) == 0) BlockedBy.ALL else BlockedBy.ANY
        val needs = items[n].mapIndexed { i, places ->
          BlockedNeed("Item $n-$i", 1 shl random.nextInt(3), slot, places.map { place(it) }, places.size)
        }
        return BlockedStep(slot.hashCode(), slot, "Game of $slot", "Check $n", state, by, needs, ref = n + 1)
      }
      place(0)
    }

    val largeAll: BlockedPicture by lazy { blockedPicture(large, all = true, max = MAX_PICTURE_BOXES_FULL) }
    val largeShort: BlockedPicture by lazy { blockedPicture(large, all = false, max = MAX_PICTURE_BOXES_FULL) }
    val largeAllTree: BlockedPicture by lazy { blockedTree(large, all = true, max = MAX_PICTURE_BOXES_FULL) }
    val largeShortTree: BlockedPicture by lazy { blockedTree(large, all = false, max = MAX_PICTURE_BOXES_FULL) }
  }
}
