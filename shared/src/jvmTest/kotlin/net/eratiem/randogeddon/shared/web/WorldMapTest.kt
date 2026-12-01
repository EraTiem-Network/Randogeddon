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

  private val maps = listOf("branching" to branching, "dense" to dense, "crowded" to crowded)

  /** The pieces of [line], each from one corner to the next. */
  private fun pieces(line: MapLine) = line.points.zipWithNext()

  @Test
  fun `every connection is a line, once`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val drawn = layout.lines.filter { it.kind != MapLineKind.TRUNK && it.to < map.regions.size }.map { setOf(it.from, it.to) }
      val links = map.links.filter { it[0] != it[1] }.map { it.toSet() }.toSet()
      assertEquals(links, drawn.toSet(), name)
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
      assertTrue(across.isNotEmpty(), "$name: a map with lines across a column")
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
    assertEquals(setOf("Sunken Temple", "Temple Vault"), layout.nodes.filter { it.blocked }.map { it.name }.toSet())
  }

  @Test
  fun `a blocked region's box has a lock entry with the items of which one opens it, each once`() {
    val map = MapView(
      regions = listOf(region("Start", 1), region("Cave", 2), region("Sky", 1)),
      links = listOf(listOf(0, 1), listOf(0, 2)),
      blocked = listOf(1, 2),
      needs = listOf(MapNeedView(2, "Wing"), MapNeedView(1, "Sword"), MapNeedView(1, "Torch"), MapNeedView(1, "Sword"), MapNeedView(9, "X")),
    )
    val nodes = layoutMap(map).nodes.associateBy { it.name }
    assertEquals(listOf("Sword", "Torch"), nodes.getValue("Cave").opens)
    assertEquals(listOf("Wing"), nodes.getValue("Sky").opens)
    assertEquals(emptyList(), nodes.getValue("Start").opens)
    assertEquals(3, nodes.getValue("Cave").entries)
  }

  @Test
  fun `a lock entry that starts a row makes its box a row taller, one with room in its last row keeps its height`() {
    val step = MapMeasures.DOT_STEP
    fun heights(locations: Int): Pair<Float, Float> {
      val regions = listOf(region("Start", 1), region("Gate", locations))
      val links = listOf(listOf(0, 1))
      val without = layoutMap(MapView(regions, links, blocked = listOf(1))).nodes[1].height
      val with = layoutMap(MapView(regions, links, blocked = listOf(1), needs = listOf(MapNeedView(1, "Key")))).nodes[1].height
      return without to with
    }
    // A full row of dots: the lock starts the next one
    heights(MapMeasures.DOTS_PER_ROW).let { (without, with) -> assertEquals(without + step, with) }
    heights(2 * MapMeasures.DOTS_PER_ROW).let { (without, with) -> assertEquals(without + step, with) }
    // Room left in the last row: the same height
    heights(5).let { (without, with) -> assertEquals(without, with) }
    heights(MapMeasures.DOTS_PER_ROW + 1).let { (without, with) -> assertEquals(without, with) }
    // No locations: a row for the lock, and the padding under it as under dots
    heights(0).let { (without, with) ->
      assertEquals(MapMeasures.HEADER, without)
      assertEquals(MapMeasures.HEADER + step + MapMeasures.PADDING, with)
    }
  }

  @Test
  fun `no lock entry without what opens it, or where the region isn't blocked`() {
    val regions = listOf(region("Start", 1), region("Gate", MapMeasures.DOTS_PER_ROW))
    val links = listOf(listOf(0, 1))
    val plain = layoutMap(MapView(regions, links)).nodes[1]
    val blockedOnly = layoutMap(MapView(regions, links, blocked = listOf(1))).nodes[1]
    val open = layoutMap(MapView(regions, links, needs = listOf(MapNeedView(1, "Key")))).nodes[1]
    for (node in listOf(blockedOnly, open)) {
      assertFalse(node.lock)
      assertEquals(plain.height, node.height)
    }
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
    for (node in layout.nodes) {
      val edge = if (node.blocked) hex(p.muted) else hex(p.border)
      append("""<g opacity="${if (node.blocked) 0.6 else 1.0}">""")
      append(
        """<rect x="${node.x}" y="${node.y}" width="${MapMeasures.NODE_WIDTH}" height="${node.height}" rx="8" fill="${hex(p.panel)}" """ +
          """stroke="$edge" stroke-width="1.2"${if (node.blocked) """ stroke-dasharray="4 4"""" else ""}/>""",
      )
      append("""<text x="${node.x + MapMeasures.SIDE}" y="${node.y + 15}" font-size="11.5" font-weight="600" fill="${hex(p.text)}">${node.name}</text>""")
      node.locations.indices.forEach { i ->
        val cx = node.x + MapMeasures.SIDE + (i % MapMeasures.DOTS_PER_ROW) * MapMeasures.DOT_STEP + MapMeasures.DOT / 2
        val cy = node.y + MapMeasures.HEADER + (i / MapMeasures.DOTS_PER_ROW) * MapMeasures.DOT_STEP + MapMeasures.DOT / 2
        append("""<circle cx="$cx" cy="$cy" r="3.3" fill="none" stroke="${hex(p.muted)}" stroke-width="1.4" opacity="0.6"/>""")
      }
      // Its lock entry after the dots: a lock in a dot's cell
      if (node.lock) {
        val i = node.locations.size
        val x = node.x + MapMeasures.SIDE + (i % MapMeasures.DOTS_PER_ROW) * MapMeasures.DOT_STEP + 0.8f
        val y = node.y + MapMeasures.HEADER + (i / MapMeasures.DOTS_PER_ROW) * MapMeasures.DOT_STEP
        append("""<rect x="$x" y="${y + 3.2f}" width="6.4" height="4.8" rx="1.2" fill="${hex(p.warn)}"/>""")
        append("""<path d="M${x + 1.2f} ${y + 4.6f}A2 2.8 0 0 1 ${x + 5.2f} ${y + 4.6f}" fill="none" stroke="${hex(p.warn)}" stroke-width="1"/>""")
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
