package net.eratiem.randogeddon.shared.web

import java.io.File
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.MapNeedView
import net.eratiem.randogeddon.shared.MapRegionView
import net.eratiem.randogeddon.shared.MapView
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeColors
import net.eratiem.randogeddon.shared.palettes

/**
 * The map's layout: a tree of parent panels, every region and name group drawn once, the tree's lines through no box,
 * the connections besides the tree listed, not drawn. It also writes each of its maps as a page to
 * `build/map-preview/` (light and dark): a sketch of the layout with the canvas's rules (`WorldMap.kt` in the web app
 * draws the real one), to look at without the whole stack; the pictures in `.docs/map-preview/` are these pages (see
 * `.docs/DEVELOPMENT.md`). Where the environment variable `REAL_MAP` names a file with a slot's map (a [MapView] as
 * JSON, the web API's form), that map's page is written too (`real-dark.html`) and its size printed; such a file is
 * never part of the repository.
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

  /** A region not reached yet hangs at the start, and connects to three regions two columns on, behind tall boxes. */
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

  /** Long chains and many regions that lead nowhere, by chance (always the same ones). */
  private val chains = Random(11).let { random ->
    val regions = List(60) { region("Place ${it + 1}", random.nextInt(0, 15)) }
    val tree = (1 until regions.size).map { listOf(if (random.nextFloat() < 0.45f) it - 1 else random.nextInt(max(0, it - 20), it), it) }
    val more = List(12) { listOf(random.nextInt(regions.size), random.nextInt(regions.size)) }
    MapView(regions, tree + more, blocked = (20 until regions.size).filter { it % 7 == 0 })
  }

  /**
   * Four tall towers from the start fill its first column far down; below them a gate one key opens, and behind it nine
   * tall halls (each with a closet), two of them also joined besides the tree: by today's look taller than
   * [MapMeasures.COMFORT].
   */
  private val walled = MapView(
    regions = listOf(region("Start", 1)) + List(4) { region("Tower ${it + 1}", 40) } + List(4) { region("Cellar ${it + 1}", 2) } +
      region("Gate", 3) + List(9) { region("Hall ${it + 1}", 30) } + List(9) { region("Closet ${it + 1}", 2) },
    links = ((1..4).map { 0 to it } + (1..4).map { it to it + 4 } + listOf(0 to 9) + (10..18).map { 9 to it } + (10..18).map { it to it + 9 } + listOf(10 to 12))
      .map { listOf(it.first, it.second) },
    blocked = (9..27).toList(),
    needs = listOf(MapNeedView(9, "Key")),
  )

  /**
   * The walled one with a stair from the last tower to a tall loft (with a garret): the loft rises to the top of its
   * column, so the stair's piece out would run on at one height into the gate's branch into the third hall.
   */
  private val landing = walled.copy(
    regions = walled.regions + listOf(region("Stair", 1), region("Loft", 72), region("Garret", 1)),
    links = walled.links + listOf(listOf(4, 28), listOf(28, 29), listOf(29, 30)),
  )

  private val maps = listOf(
    "branching" to branching, "dense" to dense, "crowded" to crowded, "grouped" to grouped, "chains" to chains, "walled" to walled,
    "landing" to landing,
  )

  /** The pieces of [line], each from one corner to the next. */
  private fun pieces(line: MapLine) = line.points.zipWithNext()

  /** Where each node is reached from in the tree (a region behind a lock panel: the panel). */
  private fun parents(nodes: List<MapNode>) = nodes.indices.flatMap { p -> nodes[p].children.map { it to p } }.toMap()

  /** Where each box of the tree is reached from (a box behind a lock panel that is a box: the panel). */
  private fun reachedFrom(nodes: List<MapNode>) =
    nodes.indices.filter { nodes[it].box }.flatMap { p -> nodes[p].children.filter { nodes[it].box }.map { it to p } }.toMap()

  /**
   * Today's look (0.24.12, before boxes rose): where it puts each box below the box it is reached from (a first box at
   * its height, the others below; a short branch up beside a long one's far columns), and each part's height by it (by
   * its first box).
   */
  private fun todaysLook(nodes: List<MapNode>): Pair<FloatArray, Map<Int, Float>> {
    val offset = FloatArray(nodes.size)
    fun onward(i: Int) = nodes[i].children.filter { nodes[it].box }
    // Column by column from a box's own: where its first box there starts and its last ends, from its top
    fun shape(at: Int): Pair<MutableList<Float>, MutableList<Float>> {
      val top = mutableListOf(0f)
      val bottom = mutableListOf(nodes[at].height)
      for (child in onward(at)) {
        val (ownTop, ownBottom) = shape(child)
        var y = if (bottom.size > 1) bottom[1] + MapMeasures.ROW_GAP else 0f
        for (d in 1 until ownTop.size) if (d + 1 < bottom.size) y = max(y, bottom[d + 1] + MapMeasures.ROW_GAP - ownTop[d])
        offset[child] = y
        for (d in ownTop.indices) {
          if (d + 1 < top.size) {
            bottom[d + 1] = max(bottom[d + 1], y + ownBottom[d])
          } else {
            top += y + ownTop[d]
            bottom += y + ownBottom[d]
          }
        }
      }
      return top to bottom
    }
    val firsts = nodes.indices.filter { nodes[it].box } - reachedFrom(nodes).keys
    return offset to firsts.associateWith { shape(it).second.max() }
  }

  /** A region that leads nowhere further: no children, and not split into name groups. */
  private fun leaf(nodes: List<MapNode>, i: Int) = nodes[i].children.isEmpty() && nodes[i].inner.none { nodes[it].group }

  private fun links(vararg pairs: Pair<Int, Int>) = pairs.map { listOf(it.first, it.second) }

  @Test
  fun `every connection is the tree's or listed once besides it, none drawn as a line`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val nodes = layout.nodes
      // A lock panel stands for the regions behind it
      fun ends(i: Int) = if (nodes[i].lock) nodes[i].children.toSet() else setOf(i)
      val tree = nodes.indices.filter { !nodes[it].lock }.flatMap { p -> nodes[p].children.flatMap { c -> ends(c).map { setOf(p, it) } } }.toSet()
      val carried = layout.connections.map { c -> ends(c.from).flatMap { a -> ends(c.to).map { b -> setOf(a, b) } }.toSet() }
      val links = map.links.filter { it[0] != it[1] }.map { it.toSet() }.toSet()
      for (link in links) assertTrue(link in tree || carried.any { link in it }, "$name: $link is the tree's or listed")
      for (pairs in carried) assertTrue(pairs.any { it in links && it !in tree }, "$name: a connection for one besides the tree")
      val listed = layout.connections.map { setOf(it.from, it.to) }
      assertEquals(listed.size, listed.toSet().size, "$name: no connection twice")
      for (c in layout.connections) assertTrue(c.from < c.to, "$name: the one first in the nodes first")
      // The lines are the tree's only: a box and what it leads to
      for (line in layout.lines) {
        if (line.kind == MapLineKind.TRUNK) assertEquals(line.from, line.to) else assertTrue(line.to in nodes[line.from].children, name)
        assertFalse(setOf(line.from, line.to) in listed, "$name: a connection drawn as a line")
      }
      assertTrue(layout.connections.isNotEmpty(), "$name: a map with connections besides the tree")
      // Each knows how many it has, and which
      for (i in nodes.indices) {
        assertEquals(layout.connectionsOf(i).size, nodes[i].connections, "$name: ${nodes[i].name}")
        for (other in layout.connectionsOf(i)) assertTrue(setOf(i, other) in listed, name)
      }
    }
  }

  @Test
  fun `every region and every name group is drawn once, a box or inside one`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val nodes = layout.nodes
      // Each region once, the region's index its node's
      assertEquals(map.regions.indices.toList(), nodes.filter { it.region >= 0 }.map { it.region }, name)
      nodes.forEachIndexed { i, node -> if (node.region >= 0) assertEquals(i, node.region, name) }
      // Each name group once, inside its region's panel; each location once
      val groups = map.regions.map { nameGroups(it.locations)?.second.orEmpty() }
      assertEquals(groups.flatten().map { it.first }, nodes.filter { it.group }.map { it.name }, name)
      for (node in nodes.filter { it.group }) assertTrue(node.name in groups[nodes[node.inside].region].map { it.first }, "$name: ${node.name}")
      map.regions.forEachIndexed { r, region ->
        val drawn = nodes[r].locations + nodes.filter { it.group && it.inside == r }.flatMap { it.locations }
        assertEquals(region.locations.sorted(), drawn.sorted(), "$name: ${region.name}")
      }
      // A box, or in the inner panels of the one it is inside, once
      val inner = nodes.flatMap { it.inner }
      assertEquals(inner.size, inner.toSet().size, name)
      nodes.forEachIndexed { i, node ->
        if (node.box) assertFalse(i in inner, name) else assertTrue(i in nodes[node.inside].inner, "$name: ${node.name}")
      }
      assertEquals(nodes.indices.toList(), layout.order.sorted(), name)
      layout.order.forEachIndexed { k, i -> if (!nodes[i].box) assertTrue(layout.order.indexOf(nodes[i].inside) < k, "$name: drawn after its box") }
    }
  }

  @Test
  fun `a region that leads nowhere is inside the box it is reached from, one that leads on is a box of its own`() {
    for ((name, map) in maps) {
      val nodes = layoutMap(map).nodes
      val parentOf = parents(nodes)
      var inside = 0
      nodes.forEachIndexed { i, node ->
        if (node.region < 0) return@forEachIndexed
        val from = parentOf[i]
        when {
          from == null || !leaf(nodes, i) -> assertTrue(node.box, "$name: ${node.name} a box")
          // Behind a lock panel: inside it where it is inside the box, a box where the panel is one
          nodes[from].lock -> if (nodes[from].box) assertTrue(node.box, "$name: ${node.name}") else assertEquals(from, node.inside, "$name: ${node.name}")
          else -> assertEquals(from, node.inside, "$name: ${node.name} inside ${nodes[from].name}")
        }
        if (!node.box) inside++
      }
      assertTrue(inside > 0, "$name: a map with regions inside others")
    }
  }

  @Test
  fun `a lock panel is inside the box before it where all its regions lead nowhere, with them inside it`() {
    for ((name, map) in maps) {
      val nodes = layoutMap(map).nodes
      val parentOf = parents(nodes)
      nodes.forEachIndexed { i, node ->
        if (!node.lock) return@forEachIndexed
        assertEquals(node.children.any { !leaf(nodes, it) }, node.box, "$name: ${node.name}")
        if (node.box) return@forEachIndexed
        assertEquals(parentOf[i], node.inside, "$name: ${node.name}")
        assertEquals(node.children, node.inner, "$name: ${node.name}")
      }
    }
    // The start and a gate one key opens: one box, the panel inside it and the gate inside the panel, no line
    val layout = layoutMap(MapView(listOf(region("Start", 1), region("Gate", 3)), links(0 to 1), blocked = listOf(1), needs = listOf(MapNeedView(1, "Key"))))
    val (start, gate, panel) = layout.nodes
    assertEquals(listOf(true, false, false), layout.nodes.map { it.box })
    assertEquals(listOf(2), start.inner)
    assertEquals(listOf(1), panel.inner)
    assertEquals(2, gate.inside)
    assertTrue(layout.lines.isEmpty())
    assertEquals(MapMeasures.INNER_COLUMN, panel.width)
    assertEquals(MapMeasures.INNER_WIDTH, gate.width)
    assertEquals(MapMeasures.INNER_HEADER + MapMeasures.DOT_STEP + MapMeasures.INNER_PADDING, gate.height)
    assertEquals(MapMeasures.FRAME_HEADER + gate.height + MapMeasures.FRAME_INSET, panel.height)
    assertEquals(MapMeasures.HEADER + MapMeasures.DOT_STEP + MapMeasures.PADDING + panel.height + MapMeasures.INSET, start.height)
    assertEquals(2 * MapMeasures.MARGIN + 2 * MapMeasures.INSET + MapMeasures.INNER_COLUMN, layout.width)
    assertEquals(2 * MapMeasures.MARGIN + start.height, layout.height)
  }

  @Test
  fun `a lock panel before a region that leads on stands between it and the box before it, a column further`() {
    val map = MapView(
      listOf(region("Start", 1), region("Gate", 3), region("Yard", 1)), links(0 to 1, 1 to 2),
      blocked = listOf(1), needs = listOf(MapNeedView(1, "Key")),
    )
    val layout = layoutMap(map)
    assertEquals(4, layout.nodes.size)
    val (start, gate, yard, panel) = layout.nodes
    assertTrue(panel.lock)
    assertEquals(listOf("Key"), panel.opens)
    assertTrue(panel.locations.isEmpty())
    assertEquals(listOf(3), start.children)
    assertEquals(listOf(1), panel.children)
    assertTrue(start.box && panel.box && gate.box)
    assertEquals(listOf(0, 1, 2), listOf(start.column, panel.column, gate.column))
    assertEquals(MapMeasures.HEADER, panel.height)
    assertFalse(gate.lock)
    assertEquals(1, yard.inside)
    // The tree's lines into it and out of it are blocked ones; the one into it in the lock's colour
    assertTrue(layout.lines.filter { it.from == 3 || it.to == 3 }.all { it.blocked })
    assertEquals(listOf(0 to 3), layout.lines.filter { it.lock }.map { it.from to it.to })
    assertFalse(layout.lines.single { it.kind == MapLineKind.TRUNK && it.from == 0 }.blocked)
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
    assertEquals(listOf("Wing"), nodes[one].opens)
    assertEquals(listOf(2, 5), nodes[one].children)
    // None leads on: all of it inside the start's box, in the tree's order
    assertEquals(listOf(4, several, one), nodes[0].inner)
    assertEquals(listOf(1, 3), nodes[several].inner)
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
    // The hall leads on: its key's panel a box; the room and the torch's panel (with the attic) inside the hall
    assertTrue(nodes[4].box)
    assertEquals(listOf(2, 5), nodes[1].inner)
    assertEquals(5, nodes[3].inside)
  }

  @Test
  fun `no lock panel without what opens it, or where the region isn't blocked, and a region's panel counts its locations only`() {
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
    assertEquals(MapMeasures.INNER_HEADER + MapMeasures.DOT_STEP + MapMeasures.INNER_PADDING, locked.nodes[1].height)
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
    val others = layout.connections.map { setOf(it.from, it.to) }
    // The hub's two to the gate and the door: one to their panel; the cellar isn't reached, its own stays
    assertEquals(setOf(setOf(1, panel), setOf(4, 2)), others.toSet())
    assertEquals(2, others.size)
    // The start and the door have none
    assertEquals(listOf(0, 1, 1, 0, 1, 1), layout.nodes.map { it.connections })
    assertEquals(listOf(panel), layout.connectionsOf(1))
    assertTrue(layout.connections.single { it.from == 2 }.blocked)
    // The gate and the door inside their panel inside the start's box; the cellar inside the hub's
    assertEquals(listOf(0, panel, panel, 1), listOf(layout.nodes[panel].inside, layout.nodes[2].inside, layout.nodes[3].inside, layout.nodes[4].inside))
  }

  @Test
  fun `what is at a point is the innermost panel there, and a dot the location's`() {
    val map = MapView(
      regions = listOf(region("Start", 1), region("Hub", 1), region("Gate", 1), region("Door", 1), region("Cellar", 1)),
      links = links(0 to 1, 0 to 2, 0 to 3, 1 to 4, 1 to 2, 1 to 3, 4 to 2),
      blocked = listOf(2, 3, 4),
      needs = listOf(MapNeedView(2, "Key"), MapNeedView(3, "Key")),
    )
    val layout = layoutMap(map)
    val panel = layout.nodes.indexOfFirst { it.lock }
    val (start, hub, gate) = layout.nodes
    val frame = layout.nodes[panel]
    assertEquals(2, layout.at(gate.x + gate.width / 2, gate.y + gate.height / 2))
    assertEquals(panel, layout.at(frame.heading.x + 1f, frame.y + 2f))
    assertEquals(0, layout.at(start.x + 2f, start.y + 2f))
    assertEquals(1, layout.at(hub.x + 2f, hub.y + 2f))
    assertEquals(4, layout.nodes[4].let { layout.at(it.x + 2f, it.y + 2f) })
    assertNull(layout.at(0f, 0f))
    assertNull(layout.at(layout.width - 1f, layout.height - 1f))
    assertEquals(0, gate.dotAt(gate.dots.x + 1f, gate.dots.y + 1f))
    assertNull(gate.dotAt(gate.dots.x + MapMeasures.DOT_STEP + 1f, gate.dots.y + 1f))
    assertNull(gate.dotAt(gate.dots.x - 1f, gate.dots.y + 1f))
  }

  @Test
  fun `inner panels lie inside their box, below its heading and dots, and on no other`() {
    for ((name, map) in maps) {
      val nodes = layoutMap(map).nodes
      nodes.forEachIndexed { i, node ->
        // Its heading and its dots inside it
        assertTrue(node.heading.x >= node.x && node.heading.right <= node.x + node.width + 0.01f && node.heading.bottom <= node.y + node.height + 0.01f, "$name: ${node.name}")
        if (node.locations.isNotEmpty()) {
          assertTrue(node.dots.x + MapMeasures.DOTS_WIDTH <= node.x + node.width - 0.01f, "$name: ${node.name}'s dots")
          assertTrue(node.dots.y + node.rows * MapMeasures.DOT_STEP <= node.y + node.height + 0.01f, "$name: ${node.name}'s dots")
        }
        if (node.box) return@forEachIndexed
        val outer = nodes[node.inside]
        val what = "$name: ${node.name} in ${outer.name}"
        assertTrue(node.x >= outer.x + 0.01f && node.x + node.width <= outer.x + outer.width - 0.01f, what)
        assertTrue(node.y >= outer.heading.bottom - 0.01f && node.y + node.height <= outer.y + outer.height - 0.01f, what)
        if (!outer.lock) assertTrue(node.y >= outer.dots.y + outer.rows * MapMeasures.DOT_STEP, "$what: below its dots")
        for (j in i + 1 until nodes.size) {
          val other = nodes[j]
          if (other.inside != node.inside) continue
          val apart = node.x + node.width <= other.x || other.x + other.width <= node.x || node.y + node.height <= other.y || other.y + other.height <= node.y
          assertTrue(apart, "$what and ${other.name} apart")
        }
      }
    }
  }

  @Test
  fun `no box on another, and a column's boxes lead on in their order`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val nodes = layout.nodes
      fun onward(box: MapNode) = box.children.map { nodes[it] }.filter { it.box }
      for (column in nodes.filter { it.box }.groupBy { it.column }.values) {
        val boxes = column.sortedBy { it.y }
        assertEquals(1, boxes.map { it.x }.toSet().size, "$name: a column's boxes at one left edge")
        for ((a, b) in boxes.zipWithNext()) {
          assertTrue(b.y >= a.y + a.height + MapMeasures.ROW_GAP - 0.01f, "$name: ${a.name} and ${b.name} apart")
        }
        // A box's children all stand before the next box's (the tree's order)
        val parents = boxes.filter { onward(it).isNotEmpty() }
        for ((a, b) in parents.zipWithNext()) {
          assertTrue(onward(a).maxOf { it.y } < onward(b).minOf { it.y }, "$name: ${a.name}'s children before ${b.name}'s")
        }
      }
      // The columns apart, each as wide as its widest box, the gap after it as wide as its trunks' lanes need
      val columns = nodes.filter { it.box }.groupBy { it.column }.toSortedMap().map { (column, boxes) -> Triple(column, boxes.first().x, boxes.maxOf { it.width }) }
      for ((a, b) in columns.zipWithNext()) {
        val lanes = layout.lines.filter { it.kind == MapLineKind.TRUNK && nodes[it.from].column == a.first }.map { it.points.last().x }.distinct().size
        assertEquals(a.second + a.third + MapMeasures.COLUMN_GAP + (max(1, lanes) - 1) * MapMeasures.LANE, b.second, name)
      }
      assertEquals(columns.last().let { it.second + it.third } + MapMeasures.MARGIN, layout.width, name)
    }
  }

  @Test
  fun `the tree's lines go straight across or straight down, from a box to the next, through no box`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val boxes = layout.nodes.filter { it.box }
      for (line in layout.lines) {
        val (from, to) = layout.nodes[line.from] to layout.nodes[line.to]
        val what = "$name: ${from.name} to ${to.name}"
        assertTrue(from.box && to.box, what)
        for ((a, b) in pieces(line)) {
          assertTrue(a.x == b.x || a.y == b.y, "$what bends only at corners")
          for (node in boxes) {
            val inside = max(a.x, b.x) > node.x + 0.5f && min(a.x, b.x) < node.x + node.width - 0.5f &&
              max(a.y, b.y) > node.y + 0.5f && min(a.y, b.y) < node.y + node.height - 0.5f
            assertFalse(inside, "$what crosses ${node.name}")
          }
          assertTrue(listOf(a, b).all { it.x in 0f..layout.width && it.y in 0f..layout.height }, "$what stays on the map")
        }
        val (start, end) = line.points.first() to line.points.last()
        if (line.kind == MapLineKind.TRUNK) {
          // Out of its box's right edge at its heading; a second one of the box (down) from the first one's corner
          assertTrue(start.y > from.y && start.y < from.y + MapMeasures.HEADER, "$what starts at its box's height")
          val corner = layout.lines.any { it !== line && it.kind == MapLineKind.TRUNK && it.from == line.from && it.points[1] == start }
          assertTrue(start.x == from.x + from.width || corner, "$what starts at its box")
        } else {
          assertTrue(end.x == to.x && end.y > to.y && end.y < to.y + MapMeasures.HEADER, "$what ends at its box")
        }
      }
    }
  }

  @Test
  fun `a box's trunk runs from the highest to the lowest of it and its children, beside a trunk of its gap whose heights overlap`() {
    var beside = 0
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val nodes = layout.nodes
      // Each box's trunk (its lines together): where down the gap, and from where to where
      val trunks = layout.lines.filter { it.kind == MapLineKind.TRUNK }.groupBy { it.from }.mapValues { (_, lines) ->
        val x = lines.first().points.last().x
        val heights = lines.flatMap { it.points }.filter { it.x == x }.map { it.y }
        Triple(x, heights.min(), heights.max())
      }
      val right = nodes.filter { it.box }.groupBy { it.column }.mapValues { (_, boxes) -> boxes.maxOf { it.x + it.width } }
      val left = nodes.filter { it.box }.groupBy { it.column }.mapValues { (_, boxes) -> boxes.first().x }
      for ((at, trunk) in trunks) {
        val node = nodes[at]
        val what = "$name: ${node.name}'s trunk"
        val own = layout.lines.filter { it.kind == MapLineKind.TRUNK && it.from == at }
        assertTrue(own.all { line -> line.points.all { it.x == trunk.first || it == line.points.first() } }, what)
        // Its piece out of the box, and its children's headings' middle
        val out = own.first().points.first().y
        val heights = listOf(out) + node.children.map { nodes[it] }.filter { it.box }.map { it.y + MapMeasures.HEADER / 2 }
        assertEquals(heights.min(), trunk.second, "$what from the highest")
        assertEquals(heights.max(), trunk.third, "$what to the lowest")
        assertTrue(trunk.first > right.getValue(node.column) && trunk.first < left.getValue(node.column + 1), "$what in its gap")
      }
      // Two of one gap whose heights overlap: beside each other; in one lane: apart
      val list = trunks.entries.toList()
      for ((i, a) in list.withIndex()) for (b in list.drop(i + 1)) {
        if (nodes[a.key].column != nodes[b.key].column) continue
        val (p, q) = a.value to b.value
        val what = "$name: ${nodes[a.key].name}'s and ${nodes[b.key].name}'s trunks"
        if (p.second <= q.third && q.second <= p.third) {
          assertTrue(abs(p.first - q.first) > 0.01f, "$what beside each other")
          beside++
        } else if (abs(p.first - q.first) < 0.01f) {
          assertTrue(p.second >= q.third + MapMeasures.ROW_GAP || q.second >= p.third + MapMeasures.ROW_GAP, "$what apart")
        }
      }
    }
    assertTrue(beside > 0, "trunks beside each other")
    // The gate behind the key: its halls begin above it and end below it, its trunk two lines from its corner
    val layout = layoutMap(walled)
    val gate = layout.nodes[9]
    val (up, down) = layout.lines.filter { it.kind == MapLineKind.TRUNK && it.from == 9 }
    assertEquals(listOf(gate.x + gate.width, up.points[1].x), up.points.map { it.x }.distinct())
    assertTrue(up.points.last().y < gate.y)
    assertEquals(listOf(up.points[1], MapPoint(up.points[1].x, layout.nodes[18].y + MapMeasures.HEADER / 2)), down.points)
  }

  @Test
  fun `no piece straight across runs on at one height into another trunk's in its gap`() {
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val nodes = layout.nodes
      // Every piece straight across: its trunk's box, and its height
      val across = layout.lines.flatMap { line -> pieces(line).filter { (a, b) -> a.y == b.y && a.x != b.x }.map { line.from to it.first.y } }
      for ((i, a) in across.withIndex()) for (b in across.drop(i + 1)) {
        if (a.first == b.first || nodes[a.first].column != nodes[b.first].column) continue
        val what = "$name: ${nodes[a.first].name}'s and ${nodes[b.first].name}'s pieces"
        assertTrue(abs(a.second - b.second) >= MapMeasures.APART - 0.01f, "$what at ${a.second} and ${b.second}")
      }
    }
    // The stair's piece out leaves its heading above its middle: there the gate's branch into the third hall runs
    val layout = layoutMap(landing)
    val (stair, hall) = listOf(28, 12).map { layout.nodes[it] }
    val middle = stair.y + MapMeasures.HEADER / 2
    assertEquals(middle, hall.y + MapMeasures.HEADER / 2)
    assertTrue(layout.lines.any { it.kind == MapLineKind.BRANCH && it.from == 9 && it.to == 12 && it.points.all { p -> p.y == middle } })
    val out = layout.lines.first { it.kind == MapLineKind.TRUNK && it.from == 28 }.points.first()
    assertEquals(MapPoint(stair.x + stair.width, middle - MapMeasures.APART), out)
  }

  @Test
  fun `a box's tree lines are the way into it and its own trunk with its branches, an inner panel's its box's`() {
    val layout = layoutMap(walled)
    val lines = layout.lines
    fun of(vararg picks: (MapLine) -> Boolean) = lines.indices.filter { i -> picks.any { it(lines[i]) } }
    val panel = layout.nodes.indexOfFirst { it.lock }
    // The gate: the key panel's trunk and its branch into the gate, the gate's two trunk lines and nine branches
    val gate = of({ it.from == panel }, { it.from == 9 })
    assertEquals(1 + 1 + 2 + 9, gate.size)
    assertEquals(gate, layout.treeLinesOf(9))
    // A hall: the gate's trunk and the branch into it, nothing of its own (its closet is inside it)
    assertEquals(of({ it.kind == MapLineKind.TRUNK && it.from == 9 }, { it.to == 12 }), layout.treeLinesOf(12))
    // The closet inside it: the same
    assertEquals(layout.treeLinesOf(12), layout.treeLinesOf(21))
    // The start: its own trunk and its branches only
    assertEquals(of({ it.from == 0 }), layout.treeLinesOf(0))
    assertTrue(layout.treeLinesOf(0).isNotEmpty())
  }

  @Test
  fun `a line to a region that isn't reached says so, and no other does`() {
    val layout = layoutMap(branching)
    for (line in layout.lines) {
      assertEquals(layout.nodes[line.from].blocked || layout.nodes[line.to].blocked, line.blocked)
      assertEquals(line.kind == MapLineKind.BRANCH && layout.nodes[line.to].lock, line.lock)
    }
    assertEquals(setOf("Sunken Temple", "Temple Vault"), layout.nodes.filter { it.blocked && !it.lock }.map { it.name }.toSet())
    // Their lock panels too: before each, its items; each inside the box before it, the region inside the panel
    assertEquals(setOf(listOf("Diving Helmet", "Gills"), listOf("Vault Key")), layout.nodes.filter { it.lock }.map { it.opens }.toSet())
    assertTrue(layout.nodes.filter { it.lock }.all { it.blocked && !it.box })
    assertEquals(setOf("Open Sea", "Throne Room"), layout.nodes.filter { it.lock }.map { layout.nodes[it.inside].name }.toSet())
  }

  @Test
  fun `a short branch goes up beside a long one's far columns`() {
    // From the start a hall with a stair to eight rooms, each with a closet, and a yard with a shed with a barn
    val map = MapView(
      regions = listOf(region("Start", 1), region("Hall", 1), region("Yard", 1), region("Stair", 1)) + List(8) { region("Room ${it + 1}", 1) } +
        region("Shed", 1) + List(8) { region("Closet ${it + 1}", 1) } + region("Barn", 1),
      links = links(0 to 1, 0 to 2, 1 to 3, *(4..11).map { 3 to it }.toTypedArray(), 2 to 12, *(4..11).map { it to it + 9 }.toTypedArray(), 12 to 21),
    )
    val layout = layoutMap(map)
    val (hall, yard, shed) = listOf(1, 2, 12).map { layout.nodes[it] }
    val h = MapMeasures.HEADER + MapMeasures.DOT_STEP + MapMeasures.PADDING
    // A room and the shed: a box with a panel inside
    val room = h + MapMeasures.INNER_HEADER + MapMeasures.DOT_STEP + MapMeasures.INNER_PADDING + MapMeasures.INSET
    assertEquals(room, shed.height)
    assertEquals(12, layout.nodes[21].inside)
    // The yard right below the hall, not below the rooms two columns on; its shed beside it
    assertEquals(hall.y + h + MapMeasures.ROW_GAP, yard.y)
    assertEquals(yard.y, shed.y)
    // As tall as the rooms
    assertEquals(2 * MapMeasures.MARGIN + 8 * room + 7 * MapMeasures.ROW_GAP, layout.height)
  }

  @Test
  fun `what stands behind a box low in its column starts at the top of its own columns`() {
    val layout = layoutMap(walled)
    val nodes = layout.nodes
    val panel = nodes.single { it.lock }
    val (start, gate) = listOf(0, 9).map { nodes[it] }
    val halls = (10..18).map { nodes[it] }
    val inside = MapMeasures.INNER_HEADER + MapMeasures.DOT_STEP + MapMeasures.INNER_PADDING + MapMeasures.INSET
    val tower = MapMeasures.HEADER + 4 * MapMeasures.DOT_STEP + MapMeasures.PADDING + inside
    val hall = MapMeasures.HEADER + 3 * MapMeasures.DOT_STEP + MapMeasures.PADDING + inside
    assertEquals(tower, nodes[4].height)
    assertEquals(hall, halls.first().height)
    // The key's panel a box below the towers, the gate level with it a column further
    assertTrue(panel.box && gate.box)
    assertEquals(listOf(1, 2, 3), listOf(panel.column, gate.column, halls.first().column))
    assertEquals(start.y + 4 * (tower + MapMeasures.ROW_GAP), panel.y)
    assertEquals(panel.y, gate.y)
    // The halls from the top of their column on, below each other
    assertEquals(start.y, halls.first().y)
    halls.zipWithNext { a, b -> assertEquals(a.y + hall + MapMeasures.ROW_GAP, b.y) }
    // As tall as the halls (more than COMFORT). By today's look (0.24.12) the halls began at the gate's height: 1381 dp
    assertEquals(2 * MapMeasures.MARGIN + 9 * hall + 8 * MapMeasures.ROW_GAP, layout.height)
    assertTrue(layout.height > 2 * MapMeasures.MARGIN + MapMeasures.COMFORT)
    assertTrue(layout.height < 0.7f * 1381f, "${layout.height} tall")
  }

  @Test
  fun `a map with room keeps each box level with the first box it leads to, the others below, and a chain stays one row`() {
    // From the start a north and a south wing, to a tower and a well with something inside each: as before
    val map = MapView(
      listOf(region("Start", 1), region("North", 50), region("South", 50), region("Tower", 1), region("Bell", 1), region("Well", 1), region("Bucket", 1)),
      links(0 to 1, 0 to 2, 1 to 3, 3 to 4, 2 to 5, 5 to 6),
    )
    val layout = layoutMap(map)
    val nodes = layout.nodes
    var level = 0
    for (node in nodes.filter { it.box }) {
      val onward = node.children.map { nodes[it] }.filter { it.box }
      val first = onward.firstOrNull() ?: continue
      assertEquals(node.y, first.y, "${node.name} level with ${first.name}")
      for ((a, b) in onward.zipWithNext()) assertTrue(b.y > a.y, "${b.name} below ${a.name}")
      level++
    }
    assertEquals(3, level)
    val wing = MapMeasures.HEADER + 5 * MapMeasures.DOT_STEP + MapMeasures.PADDING
    assertEquals(nodes[1].y + wing + MapMeasures.ROW_GAP, nodes[2].y)
    assertEquals(2 * MapMeasures.MARGIN + 2 * wing + MapMeasures.ROW_GAP, layout.height)
    // A chain: its boxes in one row, its lines straight across
    val chain = layoutMap(MapView(listOf("A", "B", "C", "D", "E").map { region(it, 1) }, links(0 to 1, 1 to 2, 2 to 3, 3 to 4)))
    val boxes = chain.nodes.filter { it.box }
    assertEquals(4, boxes.size)
    assertEquals(1, boxes.map { it.y }.toSet().size)
    assertEquals(2 * MapMeasures.MARGIN + boxes.maxOf { it.height }, chain.height)
    assertTrue(chain.lines.all { line -> line.points.all { it.y == line.points.first().y } })
  }

  @Test
  fun `a part no taller than COMFORT by today's look comes out as that, a taller one as tall as COMFORT or its boxes need`() {
    var kept = 0
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val nodes = layout.nodes
      val from = reachedFrom(nodes)
      val (offset, looks) = todaysLook(nodes)
      fun first(i: Int): Int = from[i]?.let { first(it) } ?: i
      val boxes = nodes.indices.filter { nodes[it].box }
      for ((part, tall) in looks) {
        val own = boxes.filter { first(it) == part }
        val height = own.maxOf { nodes[it].y + nodes[it].height } - nodes[part].y
        val what = "$name: the part from ${nodes[part].name}"
        if (tall <= MapMeasures.COMFORT) {
          assertEquals(tall, height, what)
          for (i in own) if (i != part) assertEquals(nodes[from.getValue(i)].y + offset[i], nodes[i].y, "$what: ${nodes[i].name}")
          kept++
        } else {
          assertTrue(height >= MapMeasures.COMFORT - 0.01f && height < tall, "$what: $height tall, $tall by today's look")
        }
      }
    }
    // Branching, crowded, grouped and chains as before; dense (1224 dp by today's look) as tall as COMFORT
    assertTrue(kept >= 4)
    assertEquals(2 * MapMeasures.MARGIN + MapMeasures.COMFORT, layoutMap(dense).height)
  }

  @Test
  fun `a box stands as near where today's look has it below the box it is reached from as the boxes below it and the part's height allow`() {
    var moved = 0
    for ((name, map) in maps) {
      val layout = layoutMap(map)
      val nodes = layout.nodes
      val from = reachedFrom(nodes)
      val (offset, _) = todaysLook(nodes)
      fun first(i: Int): Int = from[i]?.let { first(it) } ?: i
      // Each part's lowest edge
      val boxes = nodes.indices.filter { nodes[it].box }
      val bottoms = boxes.groupBy { first(it) }.mapValues { (_, part) -> part.maxOf { nodes[it].y + nodes[it].height } }
      for (column in boxes.groupBy { nodes[it].column }.values) {
        val sorted = column.sortedBy { nodes[it].y }
        sorted.forEachIndexed { k, i ->
          val node = nodes[i]
          val near = from[i]?.let { nodes[it].y + offset[i] } ?: return@forEachIndexed
          val what = "$name: ${node.name}"
          if (abs(node.y - near) < 0.01f) return@forEachIndexed
          moved++
          if (node.y < near) {
            // Above it: further down it would pass the box below it, or make its part taller
            val below = sorted.getOrNull(k + 1)?.takeIf { first(it) == first(i) }
            val onBelow = below != null && abs(nodes[below].y - node.y - node.height - MapMeasures.ROW_GAP) < 0.01f
            assertTrue(onBelow || abs(node.y + node.height - bottoms.getValue(first(i))) < 0.01f, "$what can't go further down")
          } else {
            // Below it: it stands as high as its column is free (right below the box above it, or at its part's top)
            val above = sorted.getOrNull(k - 1)?.takeIf { first(it) == first(i) }
            val onAbove = above != null && abs(node.y - nodes[above].y - nodes[above].height - MapMeasures.ROW_GAP) < 0.01f
            assertTrue(onAbove || abs(node.y - nodes[first(i)].y) < 0.01f, "$what can't go further up")
          }
        }
      }
    }
    assertTrue(moved > 0, "boxes off their parents' height")
  }

  @Test
  fun `a region of many small name groups gets a dozen at the most, each location once and each group together`() {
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
    // On the map: the station's box with its six panels inside it
    val nodes = layoutMap(grouped).nodes
    val station = nodes.indexOfFirst { it.name == "Station" }
    assertTrue(nodes[station].box)
    assertEquals(groups.map { it.first }, nodes[station].inner.map { nodes[it].name })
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
  fun `inner panels stand in columns where they are tall together, the box as wide as they need`() {
    // The station's name groups: three columns
    val station = layoutMap(grouped).nodes.single { it.name == "Station" }
    assertEquals(2 * MapMeasures.INSET + 3 * MapMeasures.INNER_COLUMN + 2 * MapMeasures.INNER_GAP, station.width)
    // A hub with a dozen rooms that lead nowhere, each two rows of dots: two columns of six
    val map = MapView(listOf(region("Hub", 0)) + List(12) { region("Room ${it + 1}", 15) }, links(*(1..12).map { 0 to it }.toTypedArray()))
    val layout = layoutMap(map)
    val hub = layout.nodes[0]
    val panel = MapMeasures.INNER_HEADER + 2 * MapMeasures.DOT_STEP + MapMeasures.INNER_PADDING
    assertEquals(2 * MapMeasures.INSET + 2 * MapMeasures.INNER_COLUMN + MapMeasures.INNER_GAP, hub.width)
    assertEquals(MapMeasures.HEADER + 6 * panel + 5 * MapMeasures.INNER_GAP + MapMeasures.INSET, hub.height)
    assertEquals(2, layout.nodes.drop(1).map { it.x }.toSet().size)
    // A few small ones: one column, the box as wide as one
    val few = layoutMap(MapView(listOf(region("Hub", 0)) + List(3) { region("Room ${it + 1}", 2) }, links(0 to 1, 0 to 2, 0 to 3))).nodes[0]
    assertEquals(2 * MapMeasures.INSET + MapMeasures.INNER_COLUMN, few.width)
  }

  @Test
  fun `a chain is as wide as its boxes and the gaps between them`() {
    val map = MapView(listOf(region("A", 1), region("B", 1), region("C", 1)), listOf(listOf(0, 1), listOf(1, 2)))
    val layout = layoutMap(map)
    // C leads nowhere: inside B
    assertEquals(1, layout.nodes[2].inside)
    assertEquals(2 * MapMeasures.MARGIN + MapMeasures.NODE_WIDTH + MapMeasures.COLUMN_GAP + 2 * MapMeasures.INSET + MapMeasures.INNER_COLUMN, layout.width)
    assertEquals(listOf(MapLineKind.TRUNK, MapLineKind.BRANCH), layout.lines.map { it.kind })
    assertTrue(layout.connections.isEmpty())
  }

  @Test
  fun `the dense map takes clearly less room than before`() {
    // Before (0.24.11): 1100 by 1125 dp, lines and lanes between its columns
    val layout = layoutMap(dense)
    assertTrue(layout.width * layout.height < 0.9f * 1100f * 1125f, "${layout.width} by ${layout.height}")
    assertTrue(layout.width < 1100f * 0.85f, "${layout.width} wide")
  }

  private fun hex(argb: Long) = "#%06x".format(argb and 0xFFFFFF)

  private fun escape(text: String) = text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")

  /**
   * [layout] as an SVG, drawn by the canvas's rules: the tree's lines in one quiet colour (a branch into a lock panel
   * in the lock's), the boxes and their inner panels, the marks of the connections besides the tree; and, as if the
   * pointer were on it, the box or panel with the most of them, its connections as curves in the accent colour.
   */
  private fun svg(layout: MapLayout, p: ThemeColors): String = buildString {
    val nodes = layout.nodes
    append("""<svg xmlns="http://www.w3.org/2000/svg" width="${layout.width}" height="${layout.height}" font-family="sans-serif">""")
    append("""<rect width="100%" height="100%" fill="${hex(p.panelAlt)}"/>""")
    fun rect(r: MapRect, fill: String, stroke: String?, radius: Float, dashed: Boolean, width: Float = 1.2f, opacity: Double = 1.0) = append(
      """<rect x="${r.x}" y="${r.y}" width="${r.width}" height="${r.height}" rx="$radius" fill="$fill" stroke="${stroke ?: "none"}" """ +
        """stroke-width="$width" opacity="$opacity"${if (dashed) """ stroke-dasharray="4 3"""" else ""}/>""",
    )
    fun text(x: Float, y: Float, text: String, size: Float, colour: String, anchor: String = "start", weight: Int = 600) =
      append("""<text x="$x" y="$y" font-size="$size" font-weight="$weight" fill="$colour" text-anchor="$anchor">${escape(text)}</text>""")
    // A lock (8 by 10) at its top left: its body, and its shackle above
    fun lock(x: Float, y: Float, colour: String) {
      append("""<rect x="$x" y="${y + 4f}" width="8" height="6" rx="1.5" fill="$colour"/>""")
      append("""<path d="M${x + 1.5f} ${y + 3.5f}A2.5 3.5 0 0 1 ${x + 6.5f} ${y + 3.5f}" fill="none" stroke="$colour" stroke-width="1.3"/>""")
    }
    for (line in layout.lines) {
      val colour = if (line.lock) hex(p.warn) else hex(p.muted)
      append(
        """<polyline fill="none" stroke-linejoin="round" points="${line.points.joinToString(" ") { "${it.x},${it.y}" }}" stroke="$colour" """ +
          """stroke-width="${MapMeasures.TREE_LINE}" opacity="${if (line.blocked) MapMeasures.BLOCKED_LINE else 0.8f}"${if (line.blocked) """ stroke-dasharray="4 4"""" else ""}/>""",
      )
    }
    for (i in layout.order) {
      val node = nodes[i]
      val h = node.heading
      // A box's heading and dots a size larger than an inner panel's
      val (size, base) = if (node.box) (11.5f to 15f) else (10.5f to 11.5f)
      when {
        node.lock && node.box -> {
          rect(node.rect, hex(p.panel), hex(p.warn), 8f, true)
          lock(h.x, h.y + 6f, hex(p.warn))
          node.opens.forEachIndexed { k, item -> text(h.x + MapMeasures.LOCK_ICON, h.y + base + k * MapMeasures.LOCK_LINE, item, size, hex(p.warn)) }
        }
        node.lock -> {
          rect(node.rect, "none", hex(p.warn), 6f, true)
          lock(h.x, h.y + 2f, hex(p.warn))
          // Its items on one line, or in two halves on two
          val lines = if (node.headingLines == 1) listOf(node.opens) else node.opens.chunked((node.opens.size + 1) / 2)
          lines.forEachIndexed { k, items -> text(h.x + MapMeasures.LOCK_ICON, h.y + 12.5f + k * MapMeasures.FRAME_LINE, items.joinToString(" / "), size, hex(p.warn)) }
        }
        else -> {
          val edge = if (node.box) hex(p.border) else if (node.blocked) hex(p.muted) else null
          rect(node.rect, if (node.box) hex(p.panel) else hex(p.border), edge, if (node.box) 8f else 6f, node.blocked, opacity = if (node.box) 1.0 else 0.55)
          text(h.x, h.y + base, node.name, size, if (node.blocked) hex(p.muted) else hex(p.text))
          node.locations.indices.forEach { k ->
            val cx = node.dots.x + (k % MapMeasures.DOTS_PER_ROW) * MapMeasures.DOT_STEP + MapMeasures.DOT / 2
            val cy = node.dots.y + (k / MapMeasures.DOTS_PER_ROW) * MapMeasures.DOT_STEP + MapMeasures.DOT / 2
            append("""<circle cx="$cx" cy="$cy" r="3.3" fill="none" stroke="${hex(p.muted)}" stroke-width="1.4" opacity="0.6"/>""")
          }
        }
      }
      if (node.connections > 0) text(h.right, h.y + base, "⇄${node.connections}", 10f, hex(p.muted), "end", 500)
    }
    // The hovered one: an edge in the accent colour, a dashed one around each it connects to, and a curve to each
    val accent = hex(p.brandStart)
    val hovered = nodes.indices.maxByOrNull { nodes[it].connections * nodes.size - it }?.takeIf { nodes[it].connections > 0 }
    // Its own lines of the tree again, in the text's colour (a branch into a lock panel in the lock's)
    for (line in hovered?.let { layout.treeLinesOf(it) }.orEmpty().map { layout.lines[it] }) {
      append(
        """<polyline fill="none" stroke-linejoin="round" points="${line.points.joinToString(" ") { "${it.x},${it.y}" }}" """ +
          """stroke="${if (line.lock) hex(p.warn) else hex(p.text)}" stroke-width="${MapMeasures.TREE_LINE}"${if (line.blocked) """ stroke-dasharray="4 4"""" else ""}/>""",
      )
    }
    val at = hovered?.let { nodes[it].rect }
    if (hovered != null && at != null) rect(MapRect(at.x - 1.5f, at.y - 1.5f, at.width + 3f, at.height + 3f), "none", accent, 9f, false, 2f)
    for (other in hovered?.let { layout.connectionsOf(it) }.orEmpty().map { nodes[it].rect }) {
      if (at == null) break
      rect(MapRect(other.x - 1.5f, other.y - 1.5f, other.width + 3f, other.height + 3f), "none", accent, 9f, true, 1.5f)
      val right = other.x >= at.x
      val (x1, y1) = (if (right) at.right else at.x) to (at.y + 11f)
      val (x2, y2) = when {
        other.x > at.right -> other.x to (other.y + 11f)
        other.right < at.x -> other.right to (other.y + 11f)
        else -> (other.x + other.width / 2) to (if (other.y > at.y) other.y else other.bottom)
      }
      val bend = max(30f, abs(x2 - x1) * 0.4f)
      val c1 = if (right) x1 + bend else x1 - bend
      val c2 = when {
        other.x > at.right -> x2 - bend
        other.right < at.x -> x2 + bend
        else -> x2
      }
      append("""<path d="M$x1 $y1 C$c1 $y1 $c2 $y2 $x2 $y2" fill="none" stroke="$accent" stroke-width="${MapMeasures.CONNECTION_LINE}"/>""")
    }
    append("</svg>")
  }

  @Test
  fun `the maps as pages to look at`() {
    val (light, dark) = palettes(Theme.entries.first())
    val folder = File("build/map-preview").apply { mkdirs() }
    fun page(layout: MapLayout, p: ThemeColors) =
      """<!doctype html><html><head><meta charset="utf-8"></head><body style="margin:0;background:${hex(p.background)}">${svg(layout, p)}</body></html>"""
    for ((name, map) in maps) for (p in listOf(light, dark)) {
      File(folder, "$name-${if (p.dark) "dark" else "light"}.html").writeText(page(layoutMap(map), p))
    }
    // A real slot's map, where REAL_MAP names a file of one: dark only, its size printed
    val real = System.getenv("REAL_MAP")?.takeIf { it.isNotBlank() } ?: return
    val layout = layoutMap(ApiJson.decodeFromString(MapView.serializer(), File(real).readText()))
    File(folder, "real-dark.html").writeText(page(layout, dark))
    println("The real map: ${layout.width} by ${layout.height} dp")
  }
}
