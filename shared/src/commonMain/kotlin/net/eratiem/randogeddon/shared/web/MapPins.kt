package net.eratiem.randogeddon.shared.web

import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

// The generated map's pinned panels: a click on a panel keeps its connections besides the tree shown, as the pointer on
// it does ([MapLayout.connectionsOf]), until a click into empty space or on another panel; with Ctrl (or Command) a
// click adds the panel to those shown, or takes it out again. Pinned by name, so a pin stays with its region when the
// map is laid out anew (a region moves when it opens) and goes with it.

/** How far (dp) the pointer may move between a press on the generated map and its release for it to be a click. */
const val MAP_CLICK_SLOP = 4f

/** A press at [press] and its release at [release] (dp, on the page): a click, not a drag (the map scrolled, text chosen). */
fun mapClick(press: MapPoint, release: MapPoint): Boolean = hypot(release.x - press.x, release.y - press.y) <= MAP_CLICK_SLOP

/**
 * Each node's key in [layout] (by index), what it is pinned by: a region by its name, a name group by its region's and
 * its own, a lock panel by the region it stands under and its items (inside a box or a box of its own alike).
 */
fun mapKeys(layout: MapLayout): List<String> {
  val nodes = layout.nodes
  val parent = IntArray(nodes.size) { -1 }
  nodes.forEachIndexed { p, node -> node.children.forEach { parent[it] = p } }
  return nodes.mapIndexed { i, node ->
    when {
      node.lock -> "lock:${parent[i].takeIf { it >= 0 }?.let { nodes[it].name }.orEmpty()}:${node.opens.joinToString("/")}"
      node.group -> "group:${nodes[node.inside].name}:${node.name}"
      else -> "region:${node.name}"
    }
  }
}

/**
 * The pins after a click on [clicked] (its key; `null`: empty space): that one alone, or with [add] (Ctrl held) the
 * others too, or the others without it where it was pinned; empty space clears them (with Ctrl it changes nothing).
 */
fun clickPins(pins: Set<String>, clicked: String?, add: Boolean): Set<String> = when {
  clicked == null -> if (add) pins else emptySet()
  add -> if (clicked in pins) pins - clicked else pins + clicked
  else -> setOf(clicked)
}

/** The [pins] still on the map of these [keys] ([mapKeys]): a region gone, or a lock panel opened, takes its pin along. */
fun keptPins(pins: Set<String>, keys: List<String>): Set<String> {
  val there = keys.toSet()
  return pins.filterTo(linkedSetOf()) { it in there }
}

/** The nodes pinned by [pins], by their [keys] ([mapKeys]). */
fun pinnedNodes(keys: List<String>, pins: Set<String>): List<Int> = keys.indices.filter { keys[it] in pins }

/**
 * A connection's curve from the panel at [from] to the one at [to] (dp): a cubic's start, its two control points and its
 * end. Between panels beside each other it leaves and enters at the sides that face each other, at the height of their
 * headings; between panels one above the other (overlapping across), at the bottom and top that face each other.
 */
fun connectionCurve(from: MapRect, to: MapRect): List<MapPoint> {
  fun heading(r: MapRect) = r.y + min(MapMeasures.HEADER / 2, r.height / 2)
  return when {
    to.x >= from.right || to.right <= from.x -> {
      val right = to.x >= from.right
      val start = MapPoint(if (right) from.right else from.x, heading(from))
      val end = MapPoint(if (right) to.x else to.right, heading(to))
      val bend = max(30f, abs(end.x - start.x) * 0.4f) * if (right) 1f else -1f
      listOf(start, MapPoint(start.x + bend, start.y), MapPoint(end.x - bend, end.y), end)
    }
    else -> {
      val below = to.y + to.height / 2 >= from.y + from.height / 2
      val start = MapPoint(from.x + from.width / 2, if (below) from.bottom else from.y)
      val end = MapPoint(to.x + to.width / 2, if (below) to.y else to.bottom)
      val bend = max(20f, abs(end.y - start.y) * 0.4f) * if (below) 1f else -1f
      listOf(start, MapPoint(start.x, start.y + bend), MapPoint(end.x, end.y - bend), end)
    }
  }
}
