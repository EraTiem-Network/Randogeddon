package net.eratiem.randogeddon.shared.web

import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import net.eratiem.randogeddon.shared.MapView

/** The drawn map's measures, in dp. */
object MapMeasures {
  const val DOTS_PER_ROW = 12
  const val DOT = 8f
  const val DOT_STEP = 11f
  /** A row of dots, from the first one's left edge to the last one's right edge. */
  const val DOTS_WIDTH = DOTS_PER_ROW * DOT_STEP - (DOT_STEP - DOT)
  /** A box's heading: its name, or a lock panel's first item. */
  const val HEADER = 22f
  /** A lock panel's further items, each a line below the one before ([MapNode.opens]). */
  const val LOCK_LINE = 15f
  /** Below a box's dots. */
  const val PADDING = 6f
  /** Beside a box's dots and its name. */
  const val SIDE = 8f
  /** A box without inner panels. */
  const val NODE_WIDTH = 2 * SIDE + DOTS_WIDTH
  /**
   * An inner panel ([MapNode.inside]): its heading, beside its dots and its name, below its dots, and below its name
   * where it has none.
   */
  const val INNER_HEADER = 16f
  const val INNER_SIDE = 6f
  const val INNER_PADDING = 4f
  const val INNER_EMPTY = 2f
  /** Between a box's edge and its inner panels (and below the last of them), and between two of them. */
  const val INSET = 5f
  const val INNER_GAP = 4f
  /**
   * A lock panel inside a box: its heading (a second line where its items' names need one), and between its edge and
   * the panels in it, and between two of them.
   */
  const val FRAME_HEADER = 18f
  const val FRAME_LINE = 13f
  const val FRAME_INSET = 3f
  /** A region's panel inside such a lock panel; and a column of a box's inner panels, as wide as such a lock panel. */
  const val INNER_WIDTH = 2 * INNER_SIDE + DOTS_WIDTH
  const val INNER_COLUMN = INNER_WIDTH + 2 * FRAME_INSET
  /** A lock before a heading's text, with the room after it. */
  const val LOCK_ICON = 12f
  /** Kept free at the end of an inner lock panel's heading for its mark of the connections besides the tree (⇄n). */
  const val MARK_ROOM = 22f
  /**
   * Between two columns of boxes; the tree's line runs up or down this far before the next column. Where trunks of
   * one gap overlap in height, each further one runs [LANE] before the one nearer the next column, the gap wider by as
   * much.
   */
  const val COLUMN_GAP = 20f
  const val TRUNK = 10f
  const val LANE = 6f
  /**
   * Between two pieces straight across of different trunks in one gap, at the least: closer, they read as one line (a
   * box's piece out to its trunk leaves its heading off its middle by as much where it would).
   */
  const val APART = 5f
  const val ROW_GAP = 5f
  /**
   * How tall a part of the map may be, about a screen: one that today's rule (each box level with the first it leads
   * to) lays out no taller keeps that look; a taller one is as tall as this, or as its boxes risen into free space need.
   */
  const val COMFORT = 900f
  /** Between the parts of a map that aren't reached from each other. */
  const val PART_GAP = 22f
  /** Around the map, inside its panel. */
  const val MARGIN = 8f
  /** How thick the tree's lines are, and the connections besides it where they are shown. */
  const val TREE_LINE = 1.6f
  const val CONNECTION_LINE = 1.8f
  /** How strong a line to or from a box that isn't reached now is drawn, of 1. */
  const val BLOCKED_LINE = 0.7f
}

/** A region with this many locations or more is split into groups by their names, where they have groups. */
private const val SPLIT_FROM = 16

/** How many name groups a region gets at the most ([nameGroups]). */
const val MAX_GROUPS = 12

/** A region's name groups stand beside each other where together they are taller than this, in dp. */
private const val GROUPS_TALL = 260f

/** A box's other inner panels stand beside each other where together they are taller than this, in dp. */
private const val INNER_TALL = 400f

/** How many columns of inner panels a box has at the most. */
private const val INNER_COLUMNS = 3

/** About how wide a character of an inner panel's heading is, in dp: whether a lock's names need a second line. */
private const val CHARACTER = 5.6f

/**
 * What separates a location's group from the rest of its name, the first one found of these in their order:
 * `Lake Desolation (Lower): Chicken chest`, `Grub-Crossroads_Acid`.
 */
private val SEPARATORS = listOf(": ", " - ", " – ", "-")

/** What separates a name's words. */
private val WORD = Regex("[ _]+")

/** A corner of a line, or a point of the map, in dp. */
data class MapPoint(val x: Float, val y: Float)

/** A rectangle of the map, in dp. */
data class MapRect(val x: Float, val y: Float, val width: Float, val height: Float) {
  val right: Float get() = x + width
  val bottom: Float get() = y + height
  fun contains(px: Float, py: Float): Boolean = px in x..right && py in y..bottom
}

/**
 * Something the map draws, [x], [y], [width], [height] in dp: a region ([region]), a group of a big region's
 * locations by their names, or a lock panel ([lock]). It is a box of the tree in a column of its own ([box]) or an
 * inner panel inside one ([inside]).
 *
 * The map is a tree from its start: [children] are the regions and lock panels first reached from this one (drawn in
 * the next column or inside it). A lock panel stands in the tree between a region and the blocked regions behind it
 * that the same items open: [opens] are those items still to come, of which one is enough ([MapView.needs]), each
 * once and by name only; it has no locations, and its [name] is its items' joined by " / ". It counts as [blocked].
 */
class MapNode(
  val name: String,
  val locations: List<String>,
  val opens: List<String> = emptyList(),
  /** Its region's index in the map's regions; -1: a name group or a lock panel. */
  val region: Int = -1,
) {
  /** Its region isn't reached by the slot's logic now: its panel and the lines into it say so. */
  var blocked: Boolean = false
  /** The tree's column it is drawn in (an inner panel: its box's). */
  var column: Int = 0
  var x: Float = 0f
  var y: Float = 0f
  var width: Float = MapMeasures.NODE_WIDTH
  var height: Float = 0f
  /** The panel it is drawn inside (a box, or a lock panel inside a box); -1: a box of the tree. */
  var inside: Int = -1
  /** What is drawn inside it, in this order: a region's name groups, then what it leads to that leads nowhere further. */
  val inner: MutableList<Int> = mutableListOf()
  val children: MutableList<Int> = mutableListOf()
  /**
   * Its heading: from its left side to its right one, its first line's top to its last's bottom. A box's lock panel
   * has its items one a line ([opens]); a lock panel inside a box its [name] (its items joined), on [headingLines].
   */
  var heading: MapRect = MapRect(0f, 0f, 0f, 0f)
  var headingLines: Int = 1
  /** Its first dot's top left: its dots follow [MapMeasures.DOTS_PER_ROW] a row, [MapMeasures.DOT_STEP] apart. */
  var dots: MapPoint = MapPoint(0f, 0f)
  /** How many connections besides the tree it has ([MapLayout.connections]). */
  var connections: Int = 0

  /** A lock panel: what opens the regions behind it, not a region. */
  val lock: Boolean get() = opens.isNotEmpty()
  /** A name group of a big region's locations: always inside its region's panel. */
  val group: Boolean get() = region < 0 && !lock
  /** A box of the tree, in its column: not inside another. */
  val box: Boolean get() = inside < 0
  val rows: Int get() = ceil(locations.size / MapMeasures.DOTS_PER_ROW.toFloat()).toInt()
  val rect: MapRect get() = MapRect(x, y, width, height)

  fun contains(px: Float, py: Float): Boolean = rect.contains(px, py)

  /** The location whose dot is at [px], [py] (its index in [locations]), if one is. */
  fun dotAt(px: Float, py: Float): Int? {
    if (px < dots.x || py < dots.y) return null
    val across = ((px - dots.x) / MapMeasures.DOT_STEP).toInt()
    if (across >= MapMeasures.DOTS_PER_ROW) return null
    val i = ((py - dots.y) / MapMeasures.DOT_STEP).toInt() * MapMeasures.DOTS_PER_ROW + across
    return i.takeIf { it in locations.indices }
  }
}

/**
 * What a line of the tree is: its line out of a box and up or down beside the boxes it leads to ([TRUNK]; where the
 * box stands between them, a second one from the first one's corner down), or the piece from there into one of them
 * ([BRANCH]).
 */
enum class MapLineKind { TRUNK, BRANCH }

/**
 * A line of the tree through its [points] (each piece straight across or straight down), from the box [from] (a
 * [MapLineKind.TRUNK]'s [to] is the same) to the box [to]. [blocked]: an end of it isn't reached now (it is dashed);
 * [lock]: a branch into a lock panel (drawn in the lock's colour, the others in one quiet colour).
 */
class MapLine(
  val kind: MapLineKind,
  val from: Int,
  val to: Int,
  val blocked: Boolean,
  val lock: Boolean,
  val points: List<MapPoint>,
)

/**
 * A connection the tree doesn't have, between two things drawn ([from] the one first in [MapLayout.nodes]): a box,
 * an inner panel, or a lock panel for the regions behind it. Not a line of the map: shown for what is under the
 * pointer. [blocked]: an end of it isn't reached now.
 */
data class MapConnection(val from: Int, val to: Int, val blocked: Boolean)

/**
 * A map laid out: what it draws ([nodes]; in [order], each box before what is inside it), the tree's [lines], the
 * [connections] besides the tree (each once), and its size in dp.
 */
class MapLayout(
  val nodes: List<MapNode>,
  val lines: List<MapLine>,
  val connections: List<MapConnection>,
  val width: Float,
  val height: Float,
) {
  private val ends: List<List<Int>> = List(nodes.size) { mutableListOf<Int>() }.also { each ->
    for (c in connections) {
      each[c.from] += c.to
      each[c.to] += c.from
    }
  }

  /** Each box, then what is inside it (a lock panel before the panels in it): the order to draw them in. */
  val order: List<Int> = buildList {
    fun visit(i: Int) {
      add(i)
      nodes[i].inner.forEach { visit(it) }
    }
    nodes.indices.filter { nodes[it].box }.forEach { visit(it) }
  }

  /** What [node] connects to besides the tree (indices of [nodes]). */
  fun connectionsOf(node: Int): List<Int> = ends.getOrElse(node) { emptyList() }

  /**
   * The tree's lines of [node] (indices of [lines], in their order): the way into its box from the box it is reached
   * from (that box's trunk and the branch into it), and its box's own trunk with the branches to what it leads to. An
   * inner panel: those of the box it is in.
   */
  fun treeLinesOf(node: Int): List<Int> {
    var box = node
    while (box in nodes.indices && !nodes[box].box) box = nodes[box].inside
    if (box !in nodes.indices) return emptyList()
    val into = lines.indexOfFirst { it.kind == MapLineKind.BRANCH && it.to == box }
    val from = lines.getOrNull(into)?.from
    return lines.indices.filter { i ->
      val line = lines[i]
      i == into || line.from == box || (line.kind == MapLineKind.TRUNK && line.from == from)
    }
  }

  /** What is at [x], [y] (dp): the innermost panel there, or `null`. */
  fun at(x: Float, y: Float): Int? {
    var found = nodes.indices.firstOrNull { nodes[it].box && nodes[it].contains(x, y) } ?: return null
    var next = nodes[found].inner.firstOrNull { nodes[it].contains(x, y) }
    while (next != null) {
      found = next
      next = nodes[found].inner.firstOrNull { nodes[it].contains(x, y) }
    }
    return found
  }
}

/**
 * A big region's locations in groups by their names: first by the part before a separator ([SEPARATORS]; groups of
 * two or more), then what is left by a first word, then by a last word they share (`Unbreakable_Heart`,
 * `Dirtmouth_Stag`; groups of three or more). Only where that makes two groups or more; the rest stay with the
 * region. `null`: it isn't split.
 *
 * A region gets [MAX_GROUPS] at the most, not a wall of small panels: where there are more, the groups by a separator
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
 * [map] laid out as a tree of parent panels from its start, left to right. Where the logic says what it reaches
 * ([MapView.blocked]), the tree follows the open ways first. Where it knows what opens a blocked region
 * ([MapView.needs]), a lock panel stands before it ([MapNode.lock]): one for all the regions of a region that the same
 * items open, none where the panel above already stands for them.
 *
 * A region's box holds, below its own dots, its name groups ([nameGroups]) and what it leads to that leads nowhere
 * further: a region without children (unless it is split into name groups), and a lock panel all of whose regions
 * lead nowhere further (with them inside it). Where they are tall together they stand in two or three columns, the
 * box as wide as they need. What leads on is a box of its own in the next column (a lock panel before it too). A
 * column's boxes stand below each other in the tree's order (a box's children all before the next box's), each as high
 * as its column is free, then each moved back down as near as that column's boxes below it and the part's height allow
 * to where today's look has it below the box it is reached from (its first box level with it, the others below; a
 * short branch up beside a long one's far columns). A part that today's look lays out no taller than
 * [MapMeasures.COMFORT] comes out as that; a taller one closes up (what stands behind a box low in its column starts at
 * the top of its own columns). A column is as wide as its widest box. Parts that can't be reached from the start follow
 * below it, each laid out on its own.
 *
 * The tree's lines join the boxes ([MapLayout.lines]) in the gap between two columns: a box's trunk from the highest
 * to the lowest of its own height and its children's, beside another one of the gap where their heights overlap. None
 * crosses a box or lies on another trunk, and no piece straight across runs on at one height into another trunk's.
 * The connections besides the tree are listed once each ([MapLayout.connections]), not drawn as lines: one from a
 * region that is reached to a region right behind a lock panel ends at the panel (once for each region; none beside
 * the tree's own way through the panel).
 */
fun layoutMap(map: MapView): MapLayout {
  val nodes = mutableListOf<MapNode>()
  val regionNode = IntArray(map.regions.size)
  // The regions first, then the big ones' name groups, each inside its region
  val groups = mutableListOf<Triple<Int, String, List<String>>>()
  map.regions.forEachIndexed { i, region ->
    val split = nameGroups(region.locations)
    regionNode[i] = nodes.size
    nodes += MapNode(region.name, split?.first ?: region.locations, region = i).also { it.blocked = i in map.blocked }
    split?.second?.forEach { (name, locations) -> groups += Triple(regionNode[i], name, locations) }
  }
  val regions = nodes.size
  for ((parent, name, locations) in groups) {
    nodes[parent].inner += nodes.size
    nodes += MapNode(name, locations).also {
      it.blocked = nodes[parent].blocked
      it.inside = parent
    }
  }
  val split = BooleanArray(regions) { nodes[it].inner.isNotEmpty() }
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
  // (so no open region stands behind a blocked one while an open way leads to it; a region that opens may move)
  val parent = IntArray(regions) { -1 }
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

  // The lock panels: before a blocked region whose opening items are known, between it and the region the tree
  // reaches it from, unless the nearest panel above already stands for the same items (a building and its rooms that
  // one key opens). The regions of one region that the same items open share a panel, in the place of the first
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
  // A connection besides the tree from a region that is reached to a region right behind a panel ends at the panel:
  // what one item opens is reached through its panel (once for each region; none beside the tree's own way)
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
  val connections = bundled.map { (i, j) -> MapConnection(i, j, nodes[i].blocked || nodes[j].blocked) }
  for (connection in connections) {
    nodes[connection.from].connections++
    nodes[connection.to].connections++
  }

  // The parent panels: a region's box takes in what it leads to that leads nowhere further (a lock panel with the
  // regions behind it, where none of them leads on). A lock panel that stays a box takes nothing in
  fun leaf(i: Int) = nodes[i].children.isEmpty() && !split[i]
  for (at in 0 until regions) {
    for (child in nodes[at].children) {
      val node = nodes[child]
      val folds = if (node.lock) node.children.all { leaf(it) } else leaf(child)
      if (!folds) continue
      nodes[at].inner += child
      node.inside = at
      if (node.lock) for (region in node.children) {
        node.inner += region
        nodes[region].inside = child
      }
    }
  }
  // A lock panel inside a box: its items' names on one line, or two where they seem not to fit (the text isn't
  // measured here: about a character's width each)
  for (node in nodes) {
    if (node.box || !node.lock) continue
    val room = MapMeasures.INNER_COLUMN - 2 * MapMeasures.INNER_SIDE - MapMeasures.LOCK_ICON - if (node.connections > 0) MapMeasures.MARK_ROOM else 0f
    node.headingLines = if (node.name.length * CHARACTER > room) 2 else 1
  }

  // Each box's size and its inner panels' places in it (from its top left)
  val dx = FloatArray(nodes.size)
  val dy = FloatArray(nodes.size)
  fun frameHeading(node: MapNode) = MapMeasures.FRAME_HEADER + (node.headingLines - 1) * MapMeasures.FRAME_LINE
  fun panelHeight(i: Int): Float {
    val node = nodes[i]
    if (!node.lock) {
      return MapMeasures.INNER_HEADER + node.rows * MapMeasures.DOT_STEP +
        if (node.locations.isEmpty()) MapMeasures.INNER_EMPTY else MapMeasures.INNER_PADDING
    }
    return frameHeading(node) + node.inner.fold(0f) { sum, it -> sum + panelHeight(it) + MapMeasures.FRAME_INSET }
  }
  // An inner panel at [left], [top] in its box: a lock panel with its regions' panels below each other in it
  fun put(i: Int, left: Float, top: Float) {
    val node = nodes[i]
    dx[i] = left
    dy[i] = top
    node.width = if (nodes[node.inside].lock) MapMeasures.INNER_WIDTH else MapMeasures.INNER_COLUMN
    node.height = panelHeight(i)
    var y = top + frameHeading(node)
    if (node.lock) for (region in node.inner) {
      put(region, left + MapMeasures.FRAME_INSET, y)
      y += nodes[region].height + MapMeasures.FRAME_INSET
    }
  }
  // [panels] from [top] on: in one column, or where they are taller than [tall] together in two or three, each next
  // one in the column that is the shortest so far (the first of them); how many columns, and how tall they are
  fun arrange(panels: List<Int>, tall: Float, top: Float): Pair<Int, Float> {
    val total = panels.fold(0f) { sum, it -> sum + panelHeight(it) } + (panels.size - 1) * MapMeasures.INNER_GAP
    val columns = if (total <= tall) 1 else minOf(INNER_COLUMNS, panels.size, max(2, ceil(total / tall).toInt()))
    val bottom = FloatArray(columns)
    for (panel in panels) {
      val column = bottom.indices.minBy { bottom[it] }
      put(panel, MapMeasures.INSET + column * (MapMeasures.INNER_COLUMN + MapMeasures.INNER_GAP), top + bottom[column])
      bottom[column] += nodes[panel].height + MapMeasures.INNER_GAP
    }
    return columns to bottom.max() - MapMeasures.INNER_GAP
  }
  for (node in nodes) {
    if (!node.box) continue
    if (node.lock) {
      node.width = MapMeasures.NODE_WIDTH
      node.height = MapMeasures.HEADER + (node.opens.size - 1) * MapMeasures.LOCK_LINE
      continue
    }
    val own = MapMeasures.HEADER + node.rows * MapMeasures.DOT_STEP + if (node.locations.isEmpty()) 0f else MapMeasures.PADDING
    var bottom = own
    var columns = 0
    for ((panels, tall) in listOf(node.inner.filter { nodes[it].group } to GROUPS_TALL, node.inner.filter { !nodes[it].group } to INNER_TALL)) {
      if (panels.isEmpty()) continue
      val (k, height) = arrange(panels, tall, bottom)
      columns = max(columns, k)
      bottom += height + MapMeasures.INNER_GAP
    }
    node.width = max(MapMeasures.NODE_WIDTH, 2 * MapMeasures.INSET + columns * MapMeasures.INNER_COLUMN + max(0, columns - 1) * MapMeasures.INNER_GAP)
    node.height = if (node.inner.isEmpty()) own else bottom - MapMeasures.INNER_GAP + MapMeasures.INSET
  }

  // Today's look first, for each part: each box at the top of its room, the boxes it leads to below each other in the
  // next column from its own height on, each as high as each column it and what it leads to take is free there (a
  // short branch goes up beside a long one's far columns). It gives each box's wish (where it stands below the box it
  // is reached from) and the part's height by it
  val onward = List(nodes.size) { i -> nodes[i].children.filter { nodes[it].box } }
  val offset = FloatArray(nodes.size)
  // A box's room, column by column from its own: where its first box there starts and its last ends, from its top
  class Room(val top: MutableList<Float>, val bottom: MutableList<Float>)
  fun shape(at: Int): Room {
    val room = Room(mutableListOf(0f), mutableListOf(nodes[at].height))
    for (child in onward[at]) {
      val own = shape(child)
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
  // Then each box as high as its column is free: in the tree's order (a box, then what it leads to, each in the next
  // column), each at the top of what is left of its column. So a column's boxes keep the tree's order, and a box's
  // children all stand before the next box's. The part may be as tall as today's look ([MapMeasures.COMFORT] at the
  // most), or as this needs where it needs more. Then each box moves back down as near its wish (below the box it is
  // reached from, where that one stands now) as it can without making its part taller and without passing the box
  // below it (the columns from the start outwards, each from its lowest box up; none goes above where it stood): a
  // part with room comes out as today's look, a crowded one closes up. Each part on its own, below the one before
  // The box each one is reached from; -1: a part's first
  val reachedFrom = IntArray(nodes.size) { -1 }
  for (at in nodes.indices) for (child in onward[at]) reachedFrom[child] = at
  var deepest = 0
  // The part being placed: its top, where each of its columns is free from, and each column's boxes in order
  var top = MapMeasures.MARGIN
  val free = mutableListOf<Float>()
  val part = mutableListOf<MutableList<Int>>()
  fun rise(at: Int, column: Int) {
    val node = nodes[at]
    node.column = column
    deepest = max(deepest, column)
    if (column == free.size) {
      free += top
      part += mutableListOf<Int>()
    }
    node.y = free[column]
    free[column] = node.y + node.height + MapMeasures.ROW_GAP
    part[column] += at
    for (child in onward[at]) rise(child, column + 1)
  }
  for (root in roots) {
    val looks = shape(root).bottom.max()
    free.clear()
    part.clear()
    rise(root, 0)
    val height = max(free.max() - top - MapMeasures.ROW_GAP, min(looks, MapMeasures.COMFORT))
    for (boxes in part) {
      var below = top + height + MapMeasures.ROW_GAP
      for (at in boxes.asReversed()) {
        val node = nodes[at]
        val wish = reachedFrom[at].let { if (it < 0) node.y else nodes[it].y + offset[at] }
        node.y = max(node.y, min(wish, below - MapMeasures.ROW_GAP - node.height))
        below = node.y
      }
    }
    top += height + MapMeasures.PART_GAP
  }
  val bottom = top - MapMeasures.PART_GAP

  // The tree's trunks: each box's from the highest to the lowest of its piece out and its children's headings'
  // middle. A box's piece out leaves its heading at its middle; where a branch of another trunk of its gap is closer
  // than [MapMeasures.APART] to that, as far from that branch on the side away from it (branches stand further apart
  // than a heading is tall, so that side is free). Those of one gap whose heights overlap run beside each other, each
  // in a lane of its own (the first one free from the next column backwards, the trunks taken from the highest down)
  val half = MapMeasures.HEADER / 2
  val trunks = nodes.indices.filter { nodes[it].box && onward[it].isNotEmpty() }
  val branches = trunks.groupBy { nodes[it].column }.mapValues { (_, gap) -> gap.flatMap { at -> onward[at].map { at to nodes[it].y + half } } }
  val out = FloatArray(nodes.size)
  val high = FloatArray(nodes.size)
  val low = FloatArray(nodes.size)
  for (at in trunks) {
    val middle = nodes[at].y + half
    val near = branches.getValue(nodes[at].column).firstOrNull { (other, y) -> other != at && abs(y - middle) < MapMeasures.APART }?.second
    out[at] = when {
      near == null -> middle
      near >= middle -> near - MapMeasures.APART
      else -> near + MapMeasures.APART
    }
    high[at] = min(out[at], onward[at].minOf { nodes[it].y + half })
    low[at] = max(out[at], onward[at].maxOf { nodes[it].y + half })
  }
  val lane = IntArray(nodes.size)
  val lanes = IntArray(deepest + 1) { 1 }
  for ((column, gap) in trunks.groupBy { nodes[it].column }) {
    // Where each lane's last trunk ends
    val ends = mutableListOf<Float>()
    for (at in gap.sortedBy { high[it] }) {
      val open = ends.indexOfFirst { it + MapMeasures.ROW_GAP <= high[at] }
      lane[at] = if (open >= 0) open else ends.size.also { ends += 0f }
      ends[lane[at]] = low[at]
    }
    lanes[column] = max(1, ends.size)
  }

  // The columns, each as wide as its widest box, a gap between them as wide as its lanes need
  val columnWidth = FloatArray(deepest + 1)
  for (node in nodes) if (node.box) columnWidth[node.column] = max(columnWidth[node.column], node.width)
  val left = FloatArray(deepest + 1)
  left[0] = MapMeasures.MARGIN
  for (column in 1..deepest) {
    left[column] = left[column - 1] + columnWidth[column - 1] + MapMeasures.COLUMN_GAP + (lanes[column - 1] - 1) * MapMeasures.LANE
  }
  for (node in nodes) if (node.box) node.x = left[node.column]
  // The inner panels in their boxes; and each one's heading and dots
  nodes.forEachIndexed { i, node ->
    if (!node.box) {
      var box = node.inside
      while (!nodes[box].box) box = nodes[box].inside
      node.column = nodes[box].column
      node.x = nodes[box].x + dx[i]
      node.y = nodes[box].y + dy[i]
    }
  }
  for (node in nodes) {
    val side = if (node.box) MapMeasures.SIDE else MapMeasures.INNER_SIDE
    val heading = when {
      node.box && node.lock -> node.height
      node.box -> MapMeasures.HEADER
      node.lock -> frameHeading(node)
      else -> MapMeasures.INNER_HEADER
    }
    if (node.box && node.lock) node.headingLines = node.opens.size
    node.heading = MapRect(node.x + side, node.y, node.width - 2 * side, heading)
    node.dots = MapPoint(node.x + side, node.y + if (node.box) MapMeasures.HEADER else MapMeasures.INNER_HEADER)
  }

  // The tree: from each box to the boxes it leads to, out of its right edge into the gap to its lane, up or down it
  // before the next column (where the box stands between its children, both: a second line from the first one's
  // corner down), and a piece off to each target's left edge (a target at the box's own height: straight across)
  val lines = mutableListOf<MapLine>()
  for (at in trunks) {
    val node = nodes[at]
    val from = out[at]
    val trunk = left[node.column + 1] - MapMeasures.TRUNK - lane[at] * MapMeasures.LANE
    val out = listOf(MapPoint(node.x + node.width, from), MapPoint(trunk, from))
    fun trunkLine(points: List<MapPoint>) {
      lines += MapLine(MapLineKind.TRUNK, at, at, node.blocked, false, points)
    }
    when {
      from <= high[at] -> trunkLine(out + MapPoint(trunk, low[at]))
      from >= low[at] -> trunkLine(out + MapPoint(trunk, high[at]))
      else -> {
        trunkLine(out + MapPoint(trunk, high[at]))
        trunkLine(listOf(MapPoint(trunk, from), MapPoint(trunk, low[at])))
      }
    }
    for (child in onward[at]) {
      val target = nodes[child]
      val into = target.y + half
      lines += MapLine(MapLineKind.BRANCH, at, child, node.blocked || target.blocked, target.lock, listOf(MapPoint(trunk, into), MapPoint(target.x, into)))
    }
  }
  val width = left[deepest] + columnWidth[deepest] + MapMeasures.MARGIN
  return MapLayout(nodes, lines, connections, width, bottom + MapMeasures.MARGIN)
}
