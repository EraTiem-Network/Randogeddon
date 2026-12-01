package net.eratiem.randogeddon.shared.web

import java.io.File
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.MapNeedView
import net.eratiem.randogeddon.shared.MapRegionView
import net.eratiem.randogeddon.shared.MapView
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeColors
import net.eratiem.randogeddon.shared.palettes

/**
 * The map's layout: every connection a line that crosses no box, the lines beside each other, the branches told
 * apart. It also writes each of its maps as a page to `build/map-preview/` (light and dark): a sketch of the layout
 * with the canvas's rules (`WorldMap.kt` in the web app draws the real one), to look at without the whole stack; the
 * pictures in `.docs/map-preview/` are these pages (see `.docs/DEVELOPMENT.md`).
 */
class WorldMapTest {
  private fun region(name: String, locations: Int) = MapRegionView(name, List(locations) { "$name ${it + 1}" })

  /** A game with several branches from its start, ways back between them, and two regions not reached yet. */
  private val branching = MapView(
    regions = listOf(
      region("Menu", 0), region("Village", 9), region("Forest", 14), region("Old Mine", 7), region("Harbour", 5),
      region("Deep Forest", 11), region("Witch's Hut", 3), region("Mine Shaft", 12), region("Crystal Cave", 6),
      region("Lighthouse", 4), region("Open Sea", 8), region("Sunken Temple", 13), region("Temple Vault", 2),
      region("Swamp", 10), region("Ruins", 9), region("Throne Room", 1), region("Smithy", 2), region("Market", 6),
      region("Underground Lake", 5), region("Lava Tunnels", 8), region("Island", 7), region("Shrine", 3), region("Gem Hall", 4),
    ),
    links = listOf(
      0 to 1, 1 to 2, 1 to 3, 1 to 4, 1 to 16, 1 to 17, 2 to 5, 2 to 6, 5 to 13, 13 to 14, 14 to 15, 3 to 7, 7 to 8,
      7 to 18, 18 to 19, 4 to 9, 4 to 10, 10 to 11, 11 to 12, 10 to 20, 20 to 21, 8 to 22,
      // Besides the tree: ways back and second ways in
      8 to 13, 18 to 11, 19 to 15, 6 to 3, 9 to 20, 12 to 15, 21 to 15, 5 to 7, 17 to 4,
    ).map { listOf(it.first, it.second) },
    blocked = listOf(11, 12),
    needs = listOf(MapNeedView(11, "Diving Helmet"), MapNeedView(11, "Gills"), MapNeedView(12, "Vault Key")),
  )

  /** Many regions with many connections, by chance (always the same ones). */
  private val dense = Random(23).let { random ->
    val regions = List(48) { region("Region ${it + 1}", random.nextInt(0, 30)) }
    val tree = (1 until regions.size).map { listOf(random.nextInt(max(0, it - 9), it), it) }
    val more = List(40) { listOf(random.nextInt(regions.size), random.nextInt(regions.size)) }
    // A third of them not reached yet: those hang behind the open ones, so their connections span columns
    MapView(regions, tree + more, blocked = (9 until regions.size).filter { it % 3 == 0 })
  }

  /**
   * Three lines that all want the same way: a region not reached yet hangs at the start, and connects to three
   * regions two columns on; the column between is full of tall boxes, with room for one line between two of them.
   */
  private val crowded = MapView(
    regions = listOf(region("Start", 0), region("Hall", 0)) + List(4) { region("Tower ${it + 1}", 40) } +
      List(3) { region("Vault ${it + 1}", 2) } + region("Cellar", 3),
    links = listOf(0 to 1, 1 to 2, 1 to 3, 1 to 4, 1 to 5, 2 to 6, 2 to 7, 2 to 8, 0 to 9, 9 to 6, 9 to 7, 9 to 8).map { listOf(it.first, it.second) },
    blocked = listOf(9),
  )

  /** A station's checks named `{Kind} {Area}: {Thing}`: five kinds in two dozen areas, each two to six things. */
  private val stationChecks = Random(5).let { random ->
    listOf("Chest", "Vending", "Totem", "Lamp", "Crate").flatMap { kind ->
      (1..24).flatMap { area -> List(random.nextInt(2, 7)) { "$kind Zone$area: Thing ${it + 1}" } }
    } + List(6) { "Lever ${it + 1}" }
  }

  /** A game whose most locations are in one region, split by their names into many small groups. */
  private val grouped = MapView(
    regions = listOf(region("Gate", 0), MapRegionView("Station", stationChecks)) + listOf(
      "Yard", "Tunnel", "Depot", "Tower", "Roof", "Cellar", "Bridge", "Canal", "Market", "Garden", "Office", "Vault", "Archive", "Lab", "Core",
    ).mapIndexed { i, name -> region(name, 2 + i % 7) },
    links = listOf(
      0 to 1, 0 to 2, 2 to 3, 2 to 4, 3 to 5, 5 to 6, 4 to 7, 7 to 8, 8 to 9, 1 to 10, 10 to 11, 11 to 12, 4 to 13, 13 to 14,
      14 to 15, 15 to 16,
      // Besides the tree
      6 to 9, 12 to 3, 16 to 5,
    ).map { listOf(it.first, it.second) },
    blocked = listOf(15, 16),
    needs = listOf(MapNeedView(15, "Lab Pass")),
  )

  /** Long chains and many boxes that lead nowhere, by chance (always the same ones). */
  private val chains = Random(11).let { random ->
    val regions = List(60) { region("Place ${it + 1}", random.nextInt(0, 15)) }
    val tree = (1 until regions.size).map { listOf(if (random.nextFloat() < 0.45f) it - 1 else random.nextInt(max(0, it - 20), it), it) }
    val more = List(12) { listOf(random.nextInt(regions.size), random.nextInt(regions.size)) }
    MapView(regions, tree + more, blocked = (20 until regions.size).filter { it % 7 == 0 })
  }

  private val maps = listOf("branching" to branching, "dense" to dense, "crowded" to crowded, "grouped" to grouped, "chains" to chains)

  /** The pieces of [line], each from one corner to the next. */
  private fun pieces(line: MapLine) = line.points.zipWithNext()

  @Test
  fun `every connection is a line, once`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val nodes = layout.nodes
      val parentOf = nodes.indices.flatMap { p -> nodes[p].children.map { it to p } }.toMap()
      fun group(i: Int) = i >= map.regions.size && !nodes[i].lock
      // A lock panel stands for the regions behind it; the tree's line out of it, for the one from the box before it
      fun ends(i: Int) = if (nodes[i].lock) nodes[i].children.toSet() else setOf(i)
      val lines = layout.lines.filter { it.kind != MapLineKind.TRUNK && !group(it.from) && !group(it.to) }
      val carried = lines.filter { !(it.kind == MapLineKind.BRANCH && nodes[it.to].lock) }.map { line ->
        val from = if (line.kind == MapLineKind.BRANCH && nodes[line.from].lock) setOf(parentOf.getValue(line.from)) else ends(line.from)
        from.flatMap { a -> ends(line.to).map { b -> setOf(a, b) } }.toSet()
      }
      val links = map.links.filter { it[0] != it[1] }.map { it.toSet() }.toSet()
      for (link in links) assertTrue(carried.any { link in it }, "$name: $link is drawn")
      for (pairs in carried) assertTrue(pairs.any { it in links }, "$name: a line for a connection")
      val drawn = lines.map { setOf(it.from, it.to) }
      assertEquals(drawn.size, drawn.toSet().size, "$name: no connection twice")
    }
  }

  @Test
  fun `a line goes straight across or straight down, from its box to the other, through no box`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      for (line in layout.lines) {
        val what = "$name: ${layout.nodes[line.from].name} to ${layout.nodes[line.to].name}"
        for ((a, b) in pieces(line)) {
          assertTrue(a.x == b.x || a.y == b.y, "$what bends only at corners")
          for (node in layout.nodes) {
            val inside = max(a.x, b.x) > node.x + 0.5f && min(a.x, b.x) < node.x + MapMeasures.NODE_WIDTH - 0.5f &&
              max(a.y, b.y) > node.y + 0.5f && min(a.y, b.y) < node.y + node.height - 0.5f
            assertFalse(inside, "$what crosses ${node.name}")
          }
          assertTrue(listOf(a, b).all { it.x in 0f..layout.width && it.y in 0f..layout.height }, "$what stays on the map")
        }
        if (line.kind == MapLineKind.TRUNK) continue
        val (from, to) = layout.nodes[line.from] to layout.nodes[line.to]
        val (start, end) = line.points.first() to line.points.last()
        assertTrue(end.x == to.x && end.y > to.y && end.y < to.y + MapMeasures.HEADER, "$what ends at its box")
        if (line.kind == MapLineKind.OTHER) {
          assertTrue(start.x == from.x || start.x == from.x + MapMeasures.NODE_WIDTH, "$what starts at its box's side")
          assertTrue(start.y > from.y && start.y < from.y + MapMeasures.HEADER, "$what starts at its box")
        }
      }
    }
  }

  @Test
  fun `lines down the same gap run beside each other, not on each other`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val down = layout.lines.filter { it.kind != MapLineKind.BRANCH }.flatMap { line ->
        pieces(line).filter { (a, b) -> a.x == b.x && a.y != b.y }.map { (a, b) -> line to Triple(a.x, min(a.y, b.y), max(a.y, b.y)) }
      }
      for ((i, first) in down.withIndex()) for (second in down.drop(i + 1)) {
        val (a, b) = first.second to second.second
        if (first.first === second.first || abs(a.first - b.first) >= MapMeasures.LANE - 0.01f) continue
        assertTrue(a.second >= b.third || b.second >= a.third, "$name: two lines on each other at x=${a.first}, ${a.second} to ${a.third}")
      }
    }
  }

  @Test
  fun `lines across a column each have a way of their own between its boxes`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val across = layout.lines.filter { !it.tree }.flatMap { line ->
        pieces(line).filter { (a, b) -> a.y == b.y && abs(a.x - b.x) >= MapMeasures.NODE_WIDTH }.map { (a, b) -> line to Triple(a.y, min(a.x, b.x), max(a.x, b.x)) }
      }
      // The chains' other connections (by chance) join boxes of one column or the next
      if (map !== chains) assertTrue(across.isNotEmpty(), "$name: a map with lines across a column")
      if (map === crowded) assertEquals(3, across.size, "the three lines each cross the towers' column once")
      for ((i, first) in across.withIndex()) for (second in across.drop(i + 1)) {
        val (a, b) = first.second to second.second
        if (first.first === second.first || abs(a.first - b.first) >= MapMeasures.SLOT - 0.01f) continue
        assertTrue(a.second >= b.third || b.second >= a.third, "$name: two lines on each other at y=${a.first}, ${a.second} to ${a.third}")
      }
    }
  }

  @Test
  fun `where the ways part, each branch has its own colour and mark, and keeps them`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      var splits = 0
      for (node in layout.nodes) {
        val children = node.children.map { layout.nodes[it] }
        val onward = children.filter { it.children.isNotEmpty() }
        // One way on, and the boxes nothing leads on from: still the box's own branch
        for (child in children) if (onward.size < 2 || child !in onward) assertEquals(node.branch, child.branch, "$name: ${child.name}")
        if (onward.size < 2) continue
        splits++
        val colours = (onward + node).map { it.branch % MAP_COLOURS }
        assertEquals(colours.size, colours.toSet().size, "$name: the branches' colours at ${node.name}")
        assertEquals(onward.size, onward.map { it.branch }.toSet().size, "$name: the branches at ${node.name}")
      }
      if (map !== crowded) assertTrue(splits >= 2, "$name: a map with branches")
      // A line into a box has the box's branch; one out of it and down, its own
      for (line in layout.lines) {
        val of = if (line.kind == MapLineKind.BRANCH) line.to else line.from
        assertEquals(layout.nodes[of].branch, line.branch, name)
      }
    }
    // The same colour again has another mark
    val pairs = (0 until MAP_COLOURS * MapMark.entries.size).map { it % MAP_COLOURS to mapMark(it) }
    assertEquals(pairs.size, pairs.toSet().size)
  }

  @Test
  fun `a line to a region that isn't reached says so, and no other does`() {
    val layout = layoutMap(branching)
    for (line in layout.lines) {
      assertEquals(layout.nodes[line.from].blocked || layout.nodes[line.to].blocked, line.blocked)
    }
    assertEquals(setOf("Sunken Temple", "Temple Vault"), layout.nodes.filter { it.blocked && !it.lock }.map { it.name }.toSet())
    // Their lock panels too: before each, its items
    assertEquals(setOf(listOf("Diving Helmet", "Gills"), listOf("Vault Key")), layout.nodes.filter { it.lock }.map { it.opens }.toSet())
    assertTrue(layout.nodes.filter { it.lock }.all { it.blocked })
  }

  private fun links(vararg pairs: Pair<Int, Int>) = pairs.map { listOf(it.first, it.second) }

  @Test
  fun `a blocked region with what opens it has a lock panel between it and the box before it, a column further`() {
    val map = MapView(listOf(region("Start", 1), region("Gate", 3)), links(0 to 1), blocked = listOf(1), needs = listOf(MapNeedView(1, "Key")))
    val layout = layoutMap(map)
    assertEquals(3, layout.nodes.size)
    val (start, gate, panel) = layout.nodes
    assertTrue(panel.lock)
    assertEquals(listOf("Key"), panel.opens)
    assertTrue(panel.locations.isEmpty())
    assertEquals(listOf(2), start.children)
    assertEquals(listOf(1), panel.children)
    assertEquals(listOf(0, 1, 2), listOf(start.column, panel.column, gate.column))
    assertEquals(MapMeasures.HEADER, panel.height)
    assertFalse(gate.lock)
    // The tree's lines into it and out of it are blocked ones
    assertTrue(layout.lines.filter { it.tree && (it.from == 2 || it.to == 2) }.all { it.blocked })
  }

  @Test
  fun `the regions of a box that the same items open share a panel, other items have one each`() {
    val map = MapView(
      regions = listOf(region("Start", 1), region("Cave", 2), region("Pit", 1), region("Sky", 1), region("Field", 2), region("Den", 1)),
      links = links(0 to 1, 0 to 2, 0 to 3, 0 to 4, 0 to 5),
      blocked = listOf(1, 2, 3, 5),
      needs = listOf(
        MapNeedView(1, "Hook"), MapNeedView(1, "Claw"), MapNeedView(1, "Hook"), MapNeedView(2, "Wing"),
        MapNeedView(3, "Claw"), MapNeedView(3, "Hook"), MapNeedView(5, "Wing"), MapNeedView(9, "Nothing"),
      ),
    )
    val nodes = layoutMap(map).nodes
    val panels = nodes.indices.filter { nodes[it].lock }
    assertEquals(2, panels.size)
    val (several, one) = panels
    // The open one first, then the panels in the place of the first region each opens
    assertEquals(listOf(4, several, one), nodes[0].children)
    // Each item once, in the tracker's order (of the first region): one of them is enough
    assertEquals(listOf("Hook", "Claw"), nodes[several].opens)
    assertEquals(listOf(1, 3), nodes[several].children)
    assertEquals(MapMeasures.HEADER + MapMeasures.LOCK_LINE, nodes[several].height)
    assertEquals(listOf("Wing"), nodes[one].opens)
    assertEquals(listOf(2, 5), nodes[one].children)
  }

  @Test
  fun `a region behind the panel of the same items has none of its own`() {
    val map = MapView(
      regions = listOf(region("Start", 1), region("Hall", 2), region("Room", 1), region("Attic", 1)),
      links = links(0 to 1, 1 to 2, 1 to 3),
      blocked = listOf(1, 2, 3),
      needs = listOf(MapNeedView(1, "Key"), MapNeedView(2, "Key"), MapNeedView(3, "Torch")),
    )
    val nodes = layoutMap(map).nodes
    assertEquals(listOf(listOf("Key"), listOf("Torch")), nodes.filter { it.lock }.map { it.opens })
    // The room right behind the hall; the attic behind a panel of its own
    assertEquals(listOf(2, 5), nodes[1].children)
    assertEquals(listOf(3), nodes[5].children)
  }

  @Test
  fun `no lock panel without what opens it, or where the region isn't blocked, and a region's box counts its locations only`() {
    val regions = listOf(region("Start", 1), region("Gate", MapMeasures.DOTS_PER_ROW))
    val links = links(0 to 1)
    val plain = layoutMap(MapView(regions, links))
    for (map in listOf(MapView(regions, links, blocked = listOf(1)), MapView(regions, links, needs = listOf(MapNeedView(1, "Key"))))) {
      val layout = layoutMap(map)
      assertEquals(2, layout.nodes.size)
      assertTrue(layout.nodes.none { it.lock })
    }
    // A full row of dots: no row more for what opens it, that stands on its panel
    val locked = layoutMap(MapView(regions, links, blocked = listOf(1), needs = listOf(MapNeedView(1, "Key"))))
    assertEquals(plain.nodes[1].height, locked.nodes[1].height)
    assertEquals(MapMeasures.HEADER + MapMeasures.DOT_STEP + MapMeasures.PADDING, locked.nodes[1].height)
  }

  @Test
  fun `a connection besides the tree from a box that is reached to a region behind a panel ends at the panel, once`() {
    val map = MapView(
      regions = listOf(region("Start", 1), region("Hub", 1), region("Gate", 1), region("Door", 1), region("Cellar", 1)),
      links = links(0 to 1, 0 to 2, 0 to 3, 1 to 4, 1 to 2, 1 to 3, 4 to 2),
      blocked = listOf(2, 3, 4),
      needs = listOf(MapNeedView(2, "Key"), MapNeedView(3, "Key")),
    )
    val layout = layoutMap(map)
    val panel = layout.nodes.indexOfFirst { it.lock }
    assertEquals(listOf(2, 3), layout.nodes[panel].children)
    val others = layout.lines.filter { !it.tree }.map { setOf(it.from, it.to) }
    // The hub's two to the gate and the door: one to their panel; the cellar isn't reached, its own stays
    assertEquals(setOf(setOf(1, panel), setOf(4, 2)), others.toSet())
    assertEquals(2, others.size)
  }

  @Test
  fun `no box on another, and a column's boxes lead on in their order`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      for (column in layout.nodes.groupBy { it.column }.values) {
        val boxes = column.sortedBy { it.y }
        for ((a, b) in boxes.zipWithNext()) {
          assertTrue(b.y >= a.y + a.height + MapMeasures.ROW_GAP - 0.01f, "$name: ${a.name} and ${b.name} apart")
        }
        // A box's children all stand before the next box's: the tree's lines down the gap don't run on each other
        val parents = boxes.filter { it.children.isNotEmpty() }
        for ((a, b) in parents.zipWithNext()) {
          val last = a.children.maxOf { layout.nodes[it].y }
          assertTrue(last < b.children.minOf { layout.nodes[it].y } && last < b.y, "$name: ${a.name}'s children before ${b.name}'s")
        }
        for (box in parents) assertEquals(box.y, box.children.minOf { layout.nodes[it].y }, "$name: ${box.name}'s first child at its height")
      }
    }
  }

  @Test
  fun `a short branch goes up beside a long one's far columns`() {
    // From the start a hall with a stair to eight rooms, and a yard with a shed
    val map = MapView(
      regions = listOf(region("Start", 1), region("Hall", 1), region("Yard", 1), region("Stair", 1)) + List(8) { region("Room ${it + 1}", 1) } +
        region("Shed", 1),
      links = links(0 to 1, 0 to 2, 1 to 3, *(4..11).map { 3 to it }.toTypedArray(), 2 to 12),
    )
    val layout = layoutMap(map)
    val (hall, yard, shed) = listOf(1, 2, 12).map { layout.nodes[it] }
    val h = MapMeasures.HEADER + MapMeasures.DOT_STEP + MapMeasures.PADDING
    // The yard right below the hall, not below the rooms two columns on; its shed beside it
    assertEquals(hall.y + h + MapMeasures.ROW_GAP, yard.y)
    assertEquals(yard.y, shed.y)
    // As tall as the rooms: before, the yard stood below them (a box and a gap more)
    assertEquals(2 * MapMeasures.MARGIN + 8 * h + 7 * MapMeasures.ROW_GAP, layout.height)
  }

  @Test
  fun `a region of many small name groups gets a dozen boxes at the most, each location once and each group together`() {
    val (rest, groups) = nameGroups(stationChecks)!!
    assertTrue(groups.size <= MAX_GROUPS)
    // The groups by `{Kind} {Area}` merged by their kind; the levers by their first word as before
    assertEquals(listOf("Chest", "Vending", "Totem", "Lamp", "Crate", "Lever"), groups.map { it.first })
    assertEquals(emptyList(), rest)
    assertEquals(stationChecks.sorted(), (rest + groups.flatMap { it.second }).sorted())
    for ((name, names) in groups) {
      val areas = names.map { it.substringBefore(": ") }
      assertEquals(areas.distinct().size, areas.zipWithNext().count { (a, b) -> a != b } + 1, "$name: each area's together")
    }
    // On the map: the station and its six boxes
    assertEquals(1 + 6, layoutMap(grouped).nodes.count { it.name == "Station" || it.name in groups.map { g -> g.first } })
  }

  @Test
  fun `where merging isn't enough, the smallest name groups go back to the region`() {
    val names = (1..20).flatMap { i -> List(if (i <= 4) 3 else 2) { "Room$i: Thing ${it + 1}" } }
    val (rest, groups) = nameGroups(names)!!
    assertEquals((1..12).map { "Room$it" }, groups.map { it.first })
    assertEquals(names.drop(4 * 3 + 8 * 2), rest)
  }

  @Test
  fun `a region within the cap is split as before`() {
    val names = List(6) { "Cave: Thing $it" } + List(6) { "Lake: Thing $it" } + List(4) { "Peak: Thing $it" } + listOf("Lever", "Torch")
    assertEquals(
      listOf("Lever", "Torch") to listOf("Cave" to names.subList(0, 6), "Lake" to names.subList(6, 12), "Peak" to names.subList(12, 16)),
      nameGroups(names),
    )
    val twelve = (1..MAX_GROUPS).flatMap { i -> List(2) { "Area$i: Thing $it" } }
    assertEquals((1..MAX_GROUPS).map { "Area$it" }, nameGroups(twelve)?.second?.map { it.first })
  }

  @Test
  fun `a map without connections besides the tree is as narrow as before`() {
    val map = MapView(listOf(region("A", 1), region("B", 1), region("C", 1)), listOf(listOf(0, 1), listOf(1, 2)))
    val layout = layoutMap(map)
    assertEquals(2 * MapMeasures.MARGIN + 3 * MapMeasures.NODE_WIDTH + 2 * MapMeasures.COLUMN_GAP, layout.width)
    assertEquals(listOf(0, 0, 0), layout.nodes.map { it.branch })
  }

  private fun luminance(argb: Long): Double {
    fun channel(shift: Int): Double {
      val v = ((argb shr shift) and 0xFF) / 255.0
      return if (v <= 0.03928) v / 12.92 else ((v + 0.055) / 1.055).pow(2.4)
    }
    return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
  }

  @Test
  fun `the branches' colours stand out on every theme's map`() {
    for (theme in Theme.entries) for (p in palettes(theme).let { (light, dark) -> listOf(light, dark) }) {
      for (branch in 0 until MAP_COLOURS) {
        val (hi, lo) = listOf(luminance(mapBranchColour(branch, p.dark)), luminance(p.panelAlt)).sortedDescending()
        val contrast = (hi + 0.05) / (lo + 0.05)
        assertTrue(contrast >= 3.0, "$theme ${if (p.dark) "dark" else "light"}: colour $branch has $contrast")
      }
    }
  }

  private fun hex(argb: Long) = "#%06x".format(argb and 0xFFFFFF)

  /** [layout] as an SVG, drawn by the canvas's rules. */
  private fun svg(layout: MapLayout, p: ThemeColors): String = buildString {
    append("""<svg xmlns="http://www.w3.org/2000/svg" width="${layout.width}" height="${layout.height}" font-family="sans-serif">""")
    append("""<rect width="100%" height="100%" fill="${hex(p.panelAlt)}"/>""")
    fun stroke(line: MapLine, colour: String, width: Float, dashed: Boolean, opacity: Float = 1f) = append(
      """<polyline fill="none" stroke-linejoin="round" points="${line.points.joinToString(" ") { "${it.x},${it.y}" }}" stroke="$colour" """ +
        """stroke-width="$width" opacity="$opacity"${if (dashed) """ stroke-dasharray="4 4"""" else ""}/>""",
    )
    fun colour(line: MapLine) = hex(mapBranchColour(line.branch, p.dark))
    for (line in layout.lines.filter { !it.tree }) {
      stroke(line, hex(p.panelAlt), MapMeasures.OTHER_LINE + MapMeasures.LINE_GROUND, false)
      stroke(line, colour(line), MapMeasures.OTHER_LINE, line.blocked, if (line.blocked) MapMeasures.BLOCKED_LINE else 1f)
    }
    for (line in layout.lines.filter { it.tree }) stroke(line, hex(p.panelAlt), MapMeasures.TREE_LINE + MapMeasures.LINE_GROUND, false)
    for (line in layout.lines.filter { it.tree }) {
      stroke(line, colour(line), MapMeasures.TREE_LINE, line.blocked, if (line.blocked) MapMeasures.BLOCKED_LINE else 1f)
      if (line.kind != MapLineKind.BRANCH) continue
      val (x, y) = line.points.last().let { it.x - MapMeasures.MARK_BEFORE to it.y }
      val r = MapMeasures.MARK / 2
      val fill = """fill="${colour(line)}""""
      append("""<circle cx="$x" cy="$y" r="${r + 1.5f}" fill="${hex(p.panelAlt)}"/>""")
      append(
        when (mapMark(line.branch)) {
          MapMark.CIRCLE -> """<circle cx="$x" cy="$y" r="$r" $fill/>"""
          MapMark.RING -> """<circle cx="$x" cy="$y" r="${r - 0.8f}" fill="none" stroke="${colour(line)}" stroke-width="1.6"/>"""
          MapMark.SQUARE -> """<rect x="${x - r * 0.88f}" y="${y - r * 0.88f}" width="${r * 1.76f}" height="${r * 1.76f}" $fill/>"""
          MapMark.DIAMOND -> """<path d="M$x ${y - r * 1.15f}L${x + r * 1.15f} ${y}L$x ${y + r * 1.15f}L${x - r * 1.15f} ${y}Z" $fill/>"""
          MapMark.TRIANGLE -> """<path d="M$x ${y - r * 1.1f}L${x + r * 1.1f} ${y + r * 0.9f}L${x - r * 1.1f} ${y + r * 0.9f}Z" $fill/>"""
          MapMark.BAR -> """<rect x="${x - r * 0.45f}" y="${y - r * 1.1f}" width="${r * 0.9f}" height="${r * 2.2f}" $fill/>"""
        },
      )
    }
    // A lock (8 by 10) at its top left: its body, and its shackle above
    fun lock(x: Float, y: Float, colour: String) {
      append("""<rect x="$x" y="${y + 4f}" width="8" height="6" rx="1.5" fill="$colour"/>""")
      append("""<path d="M${x + 1.5f} ${y + 3.5f}A2.5 3.5 0 0 1 ${x + 6.5f} ${y + 3.5f}" fill="none" stroke="$colour" stroke-width="1.3"/>""")
    }
    for (node in layout.nodes) {
      val edge = if (node.blocked) hex(p.muted) else hex(p.border)
      // A lock panel at full strength: a blocked region's box fainter
      append("""<g opacity="${if (node.blocked && !node.lock) 0.6 else 1.0}">""")
      append(
        """<rect x="${node.x}" y="${node.y}" width="${MapMeasures.NODE_WIDTH}" height="${node.height}" rx="8" fill="${hex(p.panel)}" """ +
          """stroke="$edge" stroke-width="1.2"${if (node.blocked) """ stroke-dasharray="4 4"""" else ""}/>""",
      )
      // A lock panel: a lock, then its items one below the other; a box: its name
      if (node.lock) lock(node.x + MapMeasures.SIDE, node.y + 6f, hex(p.warn))
      val names = if (node.lock) node.opens else listOf(node.name)
      names.forEachIndexed { i, text ->
        val x = node.x + MapMeasures.SIDE + if (node.lock) 11f else 0f
        val y = node.y + 15 + i * MapMeasures.LOCK_LINE
        append("""<text x="$x" y="$y" font-size="11.5" font-weight="600" fill="${hex(p.text)}">$text</text>""")
      }
      node.locations.indices.forEach { i ->
        val cx = node.x + MapMeasures.SIDE + (i % MapMeasures.DOTS_PER_ROW) * MapMeasures.DOT_STEP + MapMeasures.DOT / 2
        val cy = node.y + MapMeasures.HEADER + (i / MapMeasures.DOTS_PER_ROW) * MapMeasures.DOT_STEP + MapMeasures.DOT / 2
        append("""<circle cx="$cx" cy="$cy" r="3.3" fill="none" stroke="${hex(p.muted)}" stroke-width="1.4" opacity="0.6"/>""")
      }
      append("</g>")
    }
    append("</svg>")
  }

  @Test
  fun `the maps as pages to look at`() {
    val (light, dark) = palettes(Theme.entries.first())
    val folder = File("build/map-preview").apply { mkdirs() }
    for ((name, map) in maps) for (p in listOf(light, dark)) {
      val page = """<!doctype html><html><body style="margin:0;background:${hex(p.background)}">${svg(layoutMap(map), p)}</body></html>"""
      File(folder, "$name-${if (p.dark) "dark" else "light"}.html").writeText(page)
    }
  }
}
