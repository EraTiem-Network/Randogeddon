package net.eratiem.randogeddon.shared.web

import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import net.eratiem.randogeddon.shared.MapView

/** The drawn map's measures, in dp. */
object MapMeasures {
  const val DOTS_PER_ROW = 12
  const val DOT = 8f
  const val DOT_STEP = 11f
  const val HEADER = 22f
  /** A lock panel's further items, each a line below the one before ([MapNode.opens]). */
  const val LOCK_LINE = 15f
  const val PADDING = 6f
  /** Beside a box's dots and its name. */
  const val SIDE = 8f
  const val NODE_WIDTH = 2 * SIDE + DOTS_PER_ROW * DOT_STEP - (DOT_STEP - DOT)
  /** Between two columns at the least: wider where more lines run down it beside each other ([LANE]). */
  const val COLUMN_GAP = 26f
  const val ROW_GAP = 6f
  /** Between the parts of a map that aren't reached from each other. */
  const val PART_GAP = 28f
  /** Around the map, inside its panel. */
  const val MARGIN = 8f
  /** Before a column: where the line of the tree runs down that branches off to the column's boxes. */
  const val TRUNK = 13f
  /** From a column to the first of the other connections' lines beside it, and from one of them to the next. */
  const val LANE_START = 5f
  const val LANE = 4f
  /** Above and below the middle of a box's name: where its other connections leave it (the tree's in the middle). */
  const val ATTACH = 6f
  /** From a box to a line passing between it and the next one below, and from that line to one more beside it. */
  const val SLOT = 3f
  /** A branch's mark: its size, and how far before the box its line leads into. */
  const val MARK = 7f
  const val MARK_BEFORE = 6f
  /** How thick the lines are: the tree's, the other connections', and the ground left free around one that crosses. */
  const val TREE_LINE = 2.5f
  const val OTHER_LINE = 1.5f
  const val LINE_GROUND = 2.5f
  /** How strong a line to or from a box that isn't reached now is drawn, of 1. */
  const val BLOCKED_LINE = 0.7f
}

/** A region with this many locations or more is split into groups by their names, where they have groups. */
private const val SPLIT_FROM = 16

/** How many boxes of its name groups a region gets at the most ([nameGroups]). */
const val MAX_GROUPS = 12

/** What a line that finds no free way between two boxes may go round for one, in dp, before it asks for room there. */
private const val CROWDED = 40f

/** How often the boxes are moved apart for the lines that found no way of their own between them, at the most. */
private const val GROWS = 4

/**
 * What separates a location's group from the rest of its name, the first one found of these in their order:
 * `Lake Desolation (Lower): Chicken chest`, `Grub-Crossroads_Acid`.
 */
private val SEPARATORS = listOf(": ", " - ", " – ", "-")

/** What separates a name's words. */
private val WORD = Regex("[ _]+")

/**
 * The branches' colours, on a light ground and on a dark one: told apart with a colour blindness too (each from the
 * ones beside it), none the green of what is available. A branch takes them in turn ([mapBranchColour]); there are
 * more branches than colours, so each has a mark as well ([MapMark]).
 */
private val LIGHT = listOf(0xFF2A78D6, 0xFFD95926, 0xFF008F9C, 0xFFB57700, 0xFFD55181, 0xFF6250D6, 0xFFC93A3A)
private val DARK = listOf(0xFF3987E5, 0xFFD95926, 0xFF1A9FB0, 0xFFC98500, 0xFFD55181, 0xFF9085E9, 0xFFE66767)

/** How many colours the branches have. */
const val MAP_COLOURS = 7

/** The colour (ARGB) of the lines of a branch ([MapNode.branch], [MapLine.branch]) on a [dark] ground or a light one. */
fun mapBranchColour(branch: Int, dark: Boolean): Long = (if (dark) DARK else LIGHT)[branch % MAP_COLOURS]

/**
 * A branch's mark, on its line before each box of it: a shape beside its colour (one fewer than the colours, so
 * the same colour comes back with another shape: 42 pairs).
 */
enum class MapMark { CIRCLE, SQUARE, DIAMOND, TRIANGLE, RING, BAR }

fun mapMark(branch: Int): MapMark = MapMark.entries[branch % MapMark.entries.size]

/**
 * A box of the drawn map: a region, a group of a big region's locations by their names, or a lock panel ([lock]);
 * [x], [y] in dp. The map is a tree from its start: [children] are the boxes first reached from this one.
 *
 * A lock panel stands in the tree between a box and the blocked regions behind it that the same items open: [opens]
 * are those items still to come, of which one is enough ([MapView.needs]), each once and by name only; it has no
 * locations, and its [name] is its items'. It counts as [blocked].
 */
class MapNode(val name: String, val locations: List<String>, val opens: List<String> = emptyList()) {
  /** Its region isn't reached by the slot's logic now: its box and the lines into it say so. */
  var blocked: Boolean = false
  var column: Int = 0
  var x: Float = 0f
  var y: Float = 0f
  /**
   * Which branch of the tree it is on: where two or more ways lead on from a box, each is a branch of its own from
   * there on (its colour and its mark, [mapBranchColour] and [mapMark]); a box nothing leads on from, and a single
   * way on, stay on their box's.
   */
  var branch: Int = 0
  val children: MutableList<Int> = mutableListOf()
  /** A lock panel: what opens the regions behind it, not a region. */
  val lock: Boolean get() = opens.isNotEmpty()
  val rows: Int get() = ceil(locations.size / MapMeasures.DOTS_PER_ROW.toFloat()).toInt()
  /** A lock panel: its header with the first item, and a line for each further one. */
  val height: Float get() = when {
    lock -> MapMeasures.HEADER + (opens.size - 1) * MapMeasures.LOCK_LINE
    else -> MapMeasures.HEADER + rows * MapMeasures.DOT_STEP + if (locations.isEmpty()) 0f else MapMeasures.PADDING
  }
}

/** A corner of a line, in dp. */
data class MapPoint(val x: Float, val y: Float)

/**
 * What a line of the map is: the tree's line out of a box and down beside the boxes it leads to ([TRUNK]), the piece
 * from there into one of them ([BRANCH]), or a connection between two boxes that the tree doesn't have ([OTHER]).
 */
enum class MapLineKind { TRUNK, BRANCH, OTHER }

/**
 * A line of the map through its [points] (each piece straight across or straight down), in its [branch]'s colour:
 * a [MapLineKind.TRUNK] in its box's ([from] and [to] both), a [MapLineKind.BRANCH] in that of the box it leads [to],
 * a [MapLineKind.OTHER] in that of [from], its end nearer the start. [blocked]: an end of it isn't reached now.
 */
class MapLine(
  val kind: MapLineKind,
  val from: Int,
  val to: Int,
  val branch: Int,
  val blocked: Boolean,
  val points: List<MapPoint>,
) {
  val tree: Boolean get() = kind != MapLineKind.OTHER
}

/**
 * A map laid out: its boxes, its [lines] (the other connections first, then the tree's: drawn in this order, the
 * tree lies on top), and its size in dp.
 */
class MapLayout(val nodes: List<MapNode>, val lines: List<MapLine>, val width: Float, val height: Float)

/**
 * A big region's locations in groups by their names: first by the part before a separator ([SEPARATORS]; groups of
 * two or more), then what is left by a first word, then by a last word they share (`Unbreakable_Heart`,
 * `Dirtmouth_Stag`; groups of three or more). Only where that makes two groups or more; the rest stay with the
 * region. `null`: it isn't split.
 *
 * A region gets [MAX_GROUPS] at the most, not a wall of small boxes: where there are more, the groups by a separator
 * are merged by the first word of their part before it, where two or more share one (`Vending Dust: …` and
 * `Vending Fridge: …` into `Vending`, each one's locations next to each other); then, while there are still too many,
 * the smallest go back to the region (after its own, each together). A split within the cap stays as it is.
 */
fun nameGroups(locations: List<String>): Pair<List<String>, List<Pair<String, List<String>>>>? {
  if (locations.size < SPLIT_FROM) return null
  var groups = mutableListOf<Pair<String, List<String>>>()
  var rest = locations
  fun take(least: Int, key: (String) -> String?) {
    val found = rest.groupBy(key).filterKeys { it != null }.filterValues { it.size >= least }
    found.forEach { (name, names) -> groups += name!! to names }
    val grouped = found.values.flatten().toSet()
    rest = rest.filter { it !in grouped }
  }
  take(2) { name -> SEPARATORS.firstNotNullOfOrNull { separator -> name.indexOf(separator).takeIf { it > 0 } }?.let { name.substring(0, it) } }
  val bySeparator = groups.size
  take(3) { name -> name.split(WORD).takeIf { it.size > 1 }?.first() }
  take(3) { name -> name.split(WORD).takeIf { it.size > 1 }?.last() }
  if (groups.size > MAX_GROUPS) {
    // The groups by a separator that share a first word as one, in the place of the first of them; then any of the
    // same name as one
    val first = { group: Pair<String, List<String>> -> group.first.split(WORD).first() }
    val shared = groups.take(bySeparator).groupingBy(first).eachCount().filterValues { it >= 2 }.keys
    groups = groups.mapIndexed { i, group -> if (i < bySeparator && first(group) in shared) first(group) to group.second else group }
      .groupBy({ it.first }, { it.second }).map { (name, parts) -> name to parts.flatten() }.toMutableList()
    // The smallest back to the region, while there are too many (of the same size, the later first)
    if (groups.size > MAX_GROUPS) {
      val back = groups.withIndex().sortedWith(compareBy({ it.value.second.size }, { -it.index })).take(groups.size - MAX_GROUPS).map { it.index }.toSet()
      rest = rest + groups.filterIndexed { i, _ -> i in back }.flatMap { it.second }
      groups = groups.filterIndexed { i, _ -> i !in back }.toMutableList()
    }
  }
  return if (groups.size < 2) null else rest to groups
}

/**
 * The room between two boxes of a column (or above its first, below its last): the lines that pass through it, each
 * at a place of its own. [above]: the box over it (-1: none); [shared]: how many found no place of their own.
 */
private class Gap(val lo: Float, val hi: Float, val above: Int) {
  var shared = 0
  val used = BooleanArray(max(1, ((hi - lo - 2 * MapMeasures.SLOT) / MapMeasures.SLOT).toInt() + 1))
  fun y(slot: Int) = lo + MapMeasures.SLOT + slot * MapMeasures.SLOT
}

/** A connection besides the tree on its way: the heights it runs at ([ys]), and where it changes between them. */
private class Way(val from: Int, val to: Int) {
  val ys = mutableListOf<Float>()
  val lanes = mutableListOf<Int>()
}

/**
 * [map] laid out as a tree from its start, left to right: a box's column is how far it is from the start, and the
 * boxes first reached from it (and a big region's name groups) stand in the next column, one below the other from
 * its own height on; the next one stands as high as each column it and what it leads to take is free there (one
 * that leads nowhere right below the box before it; one that leads on below what the ones before lead to in its own
 * columns only, so a short branch goes up beside a long one's far columns). A big region's name groups are a dozen
 * boxes at the most ([nameGroups]). Parts that can't be reached
 * from the start follow below it, each from its own first box. Where the logic says what it reaches
 * ([MapView.blocked]), the tree follows the open ways first. Where it knows what opens a blocked region
 * ([MapView.needs]), a lock panel stands before it ([MapNode.lock]): one for all the regions of a box that the same
 * items open, none where the panel above already stands for them; it is a box of the tree like the others, its lines
 * blocked, and a connection besides the tree from a box that is reached to a region behind it ends at the panel.
 *
 * Every connection is a line ([MapLayout.lines]). The tree's stay in the gap between two columns, beside the boxes
 * they join: none crosses a box or another of the tree. What a box connects to besides (a way back, a second way in)
 * goes out of its side, down the gap between the columns in a place of its own (the gap grows with them), and
 * across a column between two of its boxes: never through a box, and beside the others rather than on them (where
 * more pass between two boxes than fit there, the lower one moves down for them). Where the ways part at a box, each is a
 * branch with its own colour and mark ([MapNode.branch]).
 */
fun layoutMap(map: MapView): MapLayout {
  val nodes = mutableListOf<MapNode>()
  val regionNode = IntArray(map.regions.size)
  // The regions first, then the big ones' groups: a group is its region's first child
  val groups = mutableListOf<Triple<Int, String, List<String>>>()
  map.regions.forEachIndexed { i, region ->
    val split = nameGroups(region.locations)
    regionNode[i] = nodes.size
    nodes += MapNode(region.name, split?.first ?: region.locations).also { it.blocked = i in map.blocked }
    split?.second?.forEach { (name, locations) -> groups += Triple(regionNode[i], name, locations) }
  }
  val regions = nodes.size
  for ((parent, name, locations) in groups) {
    nodes[parent].children += nodes.size
    nodes += MapNode(name, locations).also { it.blocked = nodes[parent].blocked }
  }
  val neighbours = Array(regions) { mutableListOf<Int>() }
  for (pair in map.links) {
    val a = pair.getOrNull(0)?.let { regionNode.getOrNull(it) } ?: continue
    val b = pair.getOrNull(1)?.let { regionNode.getOrNull(it) } ?: continue
    if (a == b) continue
    neighbours[a] += b
    neighbours[b] += a
  }

  // The tree: breadth first from the start, then from each part that isn't reached from it. The open ways first:
  // a region the logic reaches hangs under one it reaches where they connect, and what is blocked follows from there
  // (so no open box stands behind a blocked one while an open way leads to it; a region that opens may move)
  val parent = IntArray(nodes.size) { -1 }
  val seen = BooleanArray(regions)
  val roots = mutableListOf<Int>()
  for (root in 0 until regions) {
    if (seen[root]) continue
    seen[root] = true
    roots += root
    val open = mutableListOf<Int>()
    var queue = ArrayDeque(listOf(root))
    while (queue.isNotEmpty()) {
      val at = queue.removeFirst()
      open += at
      if (nodes[at].blocked) continue
      for (next in neighbours[at]) if (!seen[next] && !nodes[next].blocked) {
        seen[next] = true
        parent[next] = at
        nodes[at].children += next
        queue += next
      }
    }
    queue = ArrayDeque(open)
    while (queue.isNotEmpty()) {
      val at = queue.removeFirst()
      for (next in neighbours[at]) if (!seen[next]) {
        seen[next] = true
        parent[next] = at
        nodes[at].children += next
        queue += next
      }
    }
  }
  // The connections the tree doesn't have, each once
  val others = linkedSetOf<Pair<Int, Int>>()
  for (a in 0 until regions) for (b in neighbours[a]) {
    if (a < b && parent[b] != a && parent[a] != b) others += a to b
  }

  // The lock panels: before a blocked region whose opening items are known, between it and the box the tree reaches
  // it from, unless the nearest panel above already stands for the same items (a building and its rooms that one key
  // opens). The regions of one box that the same items open share a panel, in the place of the first of them
  val opens = map.needs.filter { it.region in regionNode.indices }.groupBy({ regionNode[it.region] }, { it.item })
  // A region right behind a panel: that panel
  val behind = mutableMapOf<Int, Int>()
  val lockParent = mutableMapOf<Int, Int>()
  fun locks(at: Int, above: Set<String>) {
    val node = nodes[at]
    val panels = mutableMapOf<Set<String>, Int>()
    val children = node.children.toList()
    node.children.clear()
    for (child in children) {
      val items = if (child < regions && nodes[child].blocked) opens[child].orEmpty().distinct() else emptyList()
      if (items.isEmpty() || items.toSet() == above) {
        node.children += child
        locks(child, above)
        continue
      }
      val panel = panels.getOrPut(items.toSet()) {
        node.children += nodes.size
        lockParent[nodes.size] = at
        nodes += MapNode(items.joinToString(" / "), emptyList(), items).also { it.blocked = true }
        nodes.size - 1
      }
      nodes[panel].children += child
      behind[child] = panel
    }
    for ((items, panel) in panels) for (child in nodes[panel].children) locks(child, items)
  }
  for (root in roots) locks(root, emptySet())
  // A connection besides the tree from a box that is reached to a region right behind a panel ends at the panel: the
  // lines into what one item opens run through its panel (once for each box; none beside the tree's own line)
  val bundled = linkedSetOf<Pair<Int, Int>>()
  for ((a, b) in others) {
    val (i, j) = when {
      !nodes[a].blocked && b in behind -> a to behind.getValue(b)
      !nodes[b].blocked && a in behind -> b to behind.getValue(a)
      else -> a to b
    }
    if (lockParent[j] == i || lockParent[i] == j) continue
    bundled += min(i, j) to max(i, j)
  }
  others.clear()
  others += bundled

  // Each box at the top of its room; its children below each other in the next column from its own height on (a box
  // may have more room below it than the usual: for the lines that pass under it, see below). A child stands as high
  // as each column its own boxes and what they lead to take is free there: below the boxes before it in every one of
  // them, not below all that the ones before it lead to (a short branch goes up beside a long one's far columns). So a
  // column's boxes keep the tree's order, and a box's children all stand before the next box's
  val extra = FloatArray(nodes.size)
  // Where each box stands below the one it is reached from
  val offset = FloatArray(nodes.size)
  var deepest = 0
  // A box's room, column by column from its own: where its first box there starts and its last ends, from its top
  class Room(val top: MutableList<Float>, val bottom: MutableList<Float>)
  fun shape(at: Int, column: Int): Room {
    val node = nodes[at]
    node.column = column
    deepest = max(deepest, column)
    val room = Room(mutableListOf(0f), mutableListOf(node.height + extra[at]))
    for (child in node.children) {
      val own = shape(child, column + 1)
      // Its first box at the box's height at the earliest, and below what stands before it in each of its columns
      var y = if (room.bottom.size > 1) room.bottom[1] + MapMeasures.ROW_GAP else 0f
      for (d in 1 until own.top.size) if (d + 1 < room.bottom.size) y = max(y, room.bottom[d + 1] + MapMeasures.ROW_GAP - own.top[d])
      offset[child] = y
      for (d in own.top.indices) {
        if (d + 1 < room.top.size) {
          room.bottom[d + 1] = max(room.bottom[d + 1], y + own.bottom[d])
        } else {
          room.top += y + own.top[d]
          room.bottom += y + own.bottom[d]
        }
      }
    }
    return room
  }
  fun place(at: Int, top: Float) {
    nodes[at].y = top
    for (child in nodes[at].children) place(child, top + offset[child])
  }
  // The branches: where two or more ways lead on from a box, each gets the next colour that isn't the box's own or
  // one of the others there (while there are colours left), and its mark with it
  var branch = 0
  fun branches(at: Int) {
    val node = nodes[at]
    val onward = node.children.filter { nodes[it].children.isNotEmpty() }.toSet()
    val taken = mutableSetOf(node.branch % MAP_COLOURS)
    for (child in node.children) {
      if (onward.size < 2 || child !in onward) {
        nodes[child].branch = node.branch
      } else {
        if (taken.size < MAP_COLOURS) while (branch % MAP_COLOURS in taken) branch++
        taken += branch % MAP_COLOURS
        nodes[child].branch = branch++
      }
    }
    for (child in onward) branches(child)
  }
  for (root in roots) {
    nodes[root].branch = branch++
    branches(root)
  }

  // The other connections' ways, from the box nearer the start: across each column between, through the room
  // between two of its boxes that takes it the least out of its way (a free place in it before a taken one). The boxes are
  // placed first; where more lines pass between two of them than fit, the lower one gets its room further down, and
  // boxes and ways are laid out again (a few times at the most: then the lines left over share a way)
  var bottom = 0f
  var routes = emptyList<Way>()
  for (pass in 0..GROWS) {
    var y = MapMeasures.MARGIN
    for (root in roots) {
      val room = shape(root, 0)
      place(root, y)
      y += room.bottom.max() + MapMeasures.PART_GAP
    }
    bottom = y - MapMeasures.PART_GAP
    val gaps = List(deepest + 1) { column ->
      buildList {
        val boxes = nodes.indices.filter { nodes[it].column == column }.sortedBy { nodes[it].y }
        var lo = nodes[boxes.first()].y - MapMeasures.ROW_GAP
        var above = -1
        for (box in boxes) {
          add(Gap(lo, nodes[box].y, above))
          lo = nodes[box].y + nodes[box].height
          above = box
        }
        add(Gap(lo, max(lo + MapMeasures.ROW_GAP, bottom), above))
      }
    }
    routes = others.mapNotNull { (i, j) ->
      val forward = nodes[i].column < nodes[j].column || (nodes[i].column == nodes[j].column && nodes[i].y <= nodes[j].y)
      val route = if (forward) Way(i, j) else Way(j, i)
      val from = nodes[route.from]
      val to = nodes[route.to]
      // Two boxes of the first column are two parts: nothing connects them
      if (to.column == 0) return@mapNotNull null
      // Out of a box above the tree's line where it goes up, below where it goes down; into one the other way round
      var at = from.y + MapMeasures.HEADER / 2 + if (to.y >= from.y) MapMeasures.ATTACH else -MapMeasures.ATTACH
      val end = to.y + MapMeasures.HEADER / 2 + if (to.y > from.y) -MapMeasures.ATTACH else MapMeasures.ATTACH
      route.ys += at
      for (column in from.column + 1 until to.column) {
        var best: Gap? = null
        var bestSlot = 0
        var bestCost = Float.MAX_VALUE
        var bestFull = false
        for (gap in gaps[column]) {
          val slots = gap.used.size
          val ideal = ((at - gap.lo - MapMeasures.SLOT) / MapMeasures.SLOT).roundToInt().coerceIn(0, slots - 1)
          var slot = -1
          for (step in 0 until slots) {
            val lower = ideal - step
            val upper = ideal + step
            if (lower >= 0 && !gap.used[lower]) { slot = lower; break }
            if (upper < slots && !gap.used[upper]) { slot = upper; break }
            if (lower < 0 && upper >= slots) break
          }
          val full = slot < 0
          if (full) slot = ideal
          val cost = abs(gap.y(slot) - at) + abs(gap.y(slot) - end) + if (full) CROWDED else 0f
          if (cost < bestCost) { best = gap; bestSlot = slot; bestCost = cost; bestFull = full }
        }
        val gap = best ?: break
        gap.used[bestSlot] = true
        if (bestFull) gap.shared++
        at = gap.y(bestSlot)
        route.ys += at
      }
      route.ys += end
      route
    }
    val crowded = gaps.flatten().filter { it.shared > 0 && it.above >= 0 }
    if (crowded.isEmpty() || pass == GROWS) break
    for (gap in crowded) extra[gap.above] += gap.shared * MapMeasures.SLOT
  }

  // Where they run down a gap between two columns, each has a place of its own beside the others that run there at
  // its height: the first free one from the column on
  class Run(val route: Way, val index: Int, val lo: Float, val hi: Float)
  val runs = List(deepest) { mutableListOf<Run>() }
  fun firstGap(route: Way) = nodes[route.from].column - if (nodes[route.from].column == nodes[route.to].column) 1 else 0
  for (route in routes) {
    for (i in 0 until route.ys.size - 1) {
      route.lanes += -1
      val lo = min(route.ys[i], route.ys[i + 1])
      val hi = max(route.ys[i], route.ys[i + 1])
      if (lo < hi) runs[firstGap(route) + i] += Run(route, i, lo, hi)
    }
  }
  val lanes = IntArray(deepest)
  runs.forEachIndexed { gap, there ->
    val ends = mutableListOf<Float>()
    for (run in there.sortedBy { it.lo }) {
      var lane = ends.indexOfFirst { it + MapMeasures.LANE < run.lo }
      if (lane < 0) {
        lane = ends.size
        ends += run.hi
      } else {
        ends[lane] = run.hi
      }
      run.route.lanes[run.index] = lane
    }
    lanes[gap] = ends.size
  }

  // The columns, each gap as wide as its lines need
  val left = FloatArray(deepest + 1)
  left[0] = MapMeasures.MARGIN
  for (column in 1..deepest) {
    val gap = max(MapMeasures.COLUMN_GAP, MapMeasures.LANE_START + lanes[column - 1] * MapMeasures.LANE + MapMeasures.TRUNK)
    left[column] = left[column - 1] + MapMeasures.NODE_WIDTH + gap
  }
  for (node in nodes) node.x = left[node.column]

  val lines = mutableListOf<MapLine>()
  for (route in routes) {
    val from = nodes[route.from]
    val to = nodes[route.to]
    // Two boxes of one column: out of the left of the upper one and into the left of the lower one
    val points = mutableListOf(MapPoint(if (from.column == to.column) from.x else from.x + MapMeasures.NODE_WIDTH, route.ys.first()))
    for (i in route.lanes.indices) {
      if (route.lanes[i] < 0) continue
      val x = left[firstGap(route) + i] + MapMeasures.NODE_WIDTH + MapMeasures.LANE_START + route.lanes[i] * MapMeasures.LANE
      points += MapPoint(x, route.ys[i])
      points += MapPoint(x, route.ys[i + 1])
    }
    points += MapPoint(to.x, route.ys.last())
    lines += MapLine(MapLineKind.OTHER, route.from, route.to, from.branch, from.blocked || to.blocked, points)
  }
  // The tree: one line from each box to what it leads to: out of its right edge into the gap, down it before the
  // next column, and a piece off to each target's left edge (its first target stands at its own height: straight
  // across)
  nodes.forEachIndexed { at, node ->
    if (node.children.isEmpty()) return@forEachIndexed
    val from = node.y + MapMeasures.HEADER / 2
    val trunk = left[node.column + 1] - MapMeasures.TRUNK
    val last = node.children.maxOf { nodes[it].y } + MapMeasures.HEADER / 2
    lines += MapLine(
      MapLineKind.TRUNK, at, at, node.branch, node.blocked,
      listOf(MapPoint(node.x + MapMeasures.NODE_WIDTH, from), MapPoint(trunk, from), MapPoint(trunk, last)),
    )
    for (child in node.children) {
      val target = nodes[child]
      val into = target.y + MapMeasures.HEADER / 2
      lines += MapLine(
        MapLineKind.BRANCH, at, child, target.branch, node.blocked || target.blocked,
        listOf(MapPoint(trunk, into), MapPoint(target.x, into)),
      )
    }
  }
  return MapLayout(nodes, lines, left[deepest] + MapMeasures.NODE_WIDTH + MapMeasures.MARGIN, bottom + MapMeasures.MARGIN)
}
