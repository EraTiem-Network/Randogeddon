package net.eratiem.randogeddon.shared.web

import kotlin.math.abs
import kotlin.math.max
import net.eratiem.randogeddon.shared.web.PictureMeasures.LINK_CLEAR
import net.eratiem.randogeddon.shared.web.PictureMeasures.LINK_LANE
import net.eratiem.randogeddon.shared.web.PictureMeasures.LINK_TRACK

// The lines of the Blocked check's picture, routed (since 0.24.19): only level and upright pieces. Across, the picture
// is a row of strips with rooms between them: for each step c the items' pills (P_c, strip 2c) and the column's panels
// (Q_c, strip 2c + 1); room r lies between strips r and r + 1 (an even one between a step's pills and its panels, an
// odd one between a column's panels and the next step's pills). Upright pieces run only in rooms, each on a track (an
// x); level pieces pass a strip only on a lane (a y) where nothing stands. A box's lines to its items are one fork in
// the room after its panel, an item's lines to the boxes of its own column one fork in the room after its pill: a stem,
// an upright line, a branch to each. The lines to a box in a later column share one trunk, whose lanes are chosen once
// for that box (the least travel up and down), and every other item of it joins the trunk in the room after its pill.
// Where two or more lines to one box meet in a room they merge on one upright line; every other upright piece belongs
// to its source's fork. Upright lines whose heights overlap take different tracks, and no level piece in a room lies on
// another of other ends: so lines only run on each other where they share a source or a target, and otherwise cross at
// right angles. Laid out from the heights alone; the rooms' widths follow from their tracks.

/** Heights and places closer than this are the same (the layout's sums may differ in the last bit). */
private const val EPS = 0.01f

/**
 * What a change of a trunk's height costs besides its length when its lanes are chosen: of two ways that travel about
 * as far up and down, the one with fewer bends is taken.
 */
private const val BEND = 12f

/**
 * In a room after a column of panels, the room kept free of tracks: the words "one of" or "all of" stand there beside
 * a box (from its edge, inside its panel, up to 52 dp wide, as the longer of them needs in German, on a ground a
 * little wider).
 */
internal const val ROOM_WORDS = 56f

/** In a room after a column of panels, the least room between its last track and the pills (a rounded corner fits). */
internal const val ROOM_END = 10f

/** In a room after the pills, where its first track stands. */
internal const val ROOM_START = 8f

/**
 * Room [room]'s width for [tracks] upright tracks: one after a column of panels holds [ROOM_WORDS], its tracks
 * ([LINK_TRACK] apart) and [ROOM_END]; one after the pills is [PictureMeasures.LINK_ROOM] where it needs one track or
 * none, [LINK_TRACK] wider for each further one.
 */
internal fun linkRoom(room: Int, tracks: Int): Float =
  if (room % 2 == 1) ROOM_WORDS + max(tracks - 1, 0) * LINK_TRACK + ROOM_END
  else PictureMeasures.LINK_ROOM + max(tracks - 1, 0) * LINK_TRACK

/** Where track [track] of room [room] stands, the room starting at [left]: in a room after panels at its far end. */
internal fun trackX(room: Int, left: Float, track: Int): Float =
  left + (if (room % 2 == 1) ROOM_WORDS else ROOM_START) + max(track, 0) * LINK_TRACK

/** A box as the lines see it: its [column], the height its lines leave and enter it at ([middle]), its items ([pills]). */
internal class LineBox(val column: Int, val middle: Float, val pills: List<Int>)

/**
 * An item's pill as the lines see it: its [column] (its room's step), its [middle], its rect's [top] and [bottom] (its
 * chip included), the boxes its lines end at ([to]).
 */
internal class LinePill(val column: Int, val middle: Float, val top: Float, val bottom: Float, val to: List<Int>)

/** A panel as the lines see it: its [column], [top] and [bottom]. */
internal class LinePanel(val column: Int, val top: Float, val bottom: Float)

/**
 * An upright line in a room: where the lines of one fork part, or the lines to one box merge. [lefts]: the heights its
 * lines come in at (from the room's left), [rights]: those they leave at; it runs from the [top] of them to the
 * [bottom] on its [track] (`-1`: none, all at one height: a straight line through the room).
 */
internal class LineGroup {
  val lefts = mutableListOf<Float>()
  val rights = mutableListOf<Float>()
  var top = Float.POSITIVE_INFINITY
  var bottom = Float.NEGATIVE_INFINITY
  var track = -1

  /** All at one height: no upright piece. */
  val straight: Boolean get() = bottom - top < EPS

  fun add(from: Float, to: Float) {
    lefts += from
    rights += to
    top = minOf(top, from, to)
    bottom = maxOf(bottom, from, to)
  }
}

/** A line's way through room [room]: in at height [from], on [group]'s track, out at height [to]. */
internal class LinePass(val room: Int, val group: LineGroup, val from: Float, val to: Float)

/** A line ([PictureLink]'s ends: [box], [item], [toItem]) and its way through the rooms, left to right. */
internal class LineRoute(val box: Int, val item: Int, val toItem: Boolean, val passes: List<LinePass>)

/** A box's trunk: its lanes from strip [first] on, one a strip, up to the strip of the box's own items. */
private class Trunk(val first: Int, val lanes: FloatArray) {
  fun lane(strip: Int): Float = lanes[strip - first]
}

/** A strip's heights where no lane may run (open intervals, sorted, apart from each other). */
private class Spans(val lows: FloatArray, val highs: FloatArray) {
  /** The span [h] lies inside, or `-1`. */
  fun at(h: Float): Int {
    var lo = 0
    var hi = lows.size - 1
    var found = -1
    while (lo <= hi) {
      val mid = (lo + hi) ushr 1
      if (lows[mid] < h - EPS) {
        found = mid
        lo = mid + 1
      } else {
        hi = mid - 1
      }
    }
    return if (found >= 0 && h < highs[found] - EPS) found else -1
  }
}

/**
 * The picture's lines routed ([boxes], [pills] and [panels] by their heights; [steps]: the steps across, each a strip
 * of pills and one of panels). [routes]: each line's way, in the picture's order of its links (every box to each of
 * its items, then every item to each box of its [LinePill.to]); [tracks]: how many tracks a room needs; [top] and
 * [bottom]: the highest and the lowest lane (`null`: no trunk), which may lie beyond what stands there.
 */
internal class PictureLines(
  private val boxes: List<LineBox>,
  private val pills: List<LinePill>,
  panels: List<LinePanel>,
  steps: Int,
) {
  private val strips = 2 * steps

  /** Each box's items whose lines end at it, in the items' order. */
  private val parents: List<List<Int>> = List(boxes.size) { mutableListOf<Int>() }.also { p ->
    pills.forEachIndexed { j, pill -> for (b in pill.to) p[b].add(j) }
  }

  /**
   * Per strip, where no lane may run of what stands there: its panels or pills (with [LINK_CLEAR] around them), and
   * the heights lines are fastened at in the strips beside it (with [LINK_LANE] around them).
   */
  private val blocked: List<Spans> = spans(panels)

  /** Per strip, the lanes taken in it and in the strips beside it (sorted): a lane keeps [LINK_LANE] from each. */
  private val taken: List<MutableList<Float>> = List(strips) { mutableListOf() }

  /** Each box's trunk, where lines from earlier columns end at it. */
  private val trunks = arrayOfNulls<Trunk>(boxes.size)

  /** Each room's upright lines by their key: a box's fork `3b`, an item's fork `3j + 1`, the lines to a box `3b + 2`. */
  private val rooms: List<LinkedHashMap<Int, LineGroup>> = List(max(strips - 1, 0)) { LinkedHashMap() }

  init {
    // The trunks that reach furthest first, each taking its lanes
    val order = boxes.indices.filter { t -> parents[t].any { pills[it].column < boxes[t].column } }
      .sortedWith(compareByDescending<Int> { t -> boxes[t].column - parents[t].minOf { pills[it].column } }.thenBy { it })
    for (t in order) trunks[t] = trunk(t)
  }

  val routes: List<LineRoute> = buildList {
    boxes.forEachIndexed { b, box ->
      for (j in box.pills) add(LineRoute(b, j, true, listOf(pass(2 * box.column + 1, 3 * b, box.middle, pills[j].middle))))
    }
    pills.forEachIndexed { j, pill ->
      val c = pill.column
      for (t in pill.to) {
        val target = boxes[t]
        val trunk = trunks[t]
        // The lines to the box that meet in this room: its items here, and its trunk arriving or passing from before
        val here = parents[t].count { pills[it].column == c }
        val joined = trunk != null && (target.column == c || trunk.first < 2 * c + 1)
        val key = if (here + (if (joined) 1 else 0) >= 2) 3 * t + 2 else 3 * j + 1
        if (target.column == c) {
          add(LineRoute(t, j, false, listOf(pass(2 * c, key, pill.middle, target.middle))))
        } else {
          val way = trunk!!
          val passes = mutableListOf(pass(2 * c, key, pill.middle, way.lane(2 * c + 1)))
          for (r in 2 * c + 1 until 2 * target.column) passes += pass(r, 3 * t + 2, way.lane(r), way.lane(r + 1))
          passes += pass(2 * target.column, 3 * t + 2, way.lane(2 * target.column), target.middle)
          add(LineRoute(t, j, false, passes))
        }
      }
    }
  }

  private val counts = IntArray(rooms.size) { place(rooms[it].values.toList()) }

  private val everyLane: List<Float> = trunks.filterNotNull().flatMap { it.lanes.asList() }

  val top: Float? = everyLane.minOrNull()

  val bottom: Float? = everyLane.maxOrNull()

  /** How many tracks room [room] needs. */
  fun tracks(room: Int): Int = counts.getOrElse(room) { 0 }

  private fun spans(panels: List<LinePanel>): List<Spans> {
    val raw = List(strips) { mutableListOf<Pair<Float, Float>>() }
    fun block(strip: Int, low: Float, high: Float) {
      if (strip in raw.indices) raw[strip] += low to high
    }
    for (panel in panels) block(2 * panel.column + 1, panel.top - LINK_CLEAR, panel.bottom + LINK_CLEAR)
    for (pill in pills) {
      block(2 * pill.column, pill.top - LINK_CLEAR, pill.bottom + LINK_CLEAR)
      // Its lines are fastened at its middle in the rooms on both sides: the panels' strips beside it
      block(2 * pill.column - 1, pill.middle - LINK_LANE, pill.middle + LINK_LANE)
      block(2 * pill.column + 1, pill.middle - LINK_LANE, pill.middle + LINK_LANE)
    }
    for (box in boxes) {
      block(2 * box.column, box.middle - LINK_LANE, box.middle + LINK_LANE)
      block(2 * box.column + 2, box.middle - LINK_LANE, box.middle + LINK_LANE)
    }
    return raw.map { list ->
      val lows = ArrayList<Float>()
      val highs = ArrayList<Float>()
      for ((low, high) in list.sortedBy { it.first }) {
        if (lows.isNotEmpty() && low <= highs.last() + EPS) {
          highs[highs.lastIndex] = max(highs.last(), high)
        } else {
          lows += low
          highs += high
        }
      }
      Spans(lows.toFloatArray(), highs.toFloatArray())
    }
  }

  /** The lanes taken in or beside [strip] closer to [h] than [LINK_LANE]: their first and last index, or `null`. */
  private fun close(strip: Int, h: Float): IntRange? {
    val lanes = taken[strip]
    var lo = 0
    var hi = lanes.size
    while (lo < hi) {
      val mid = (lo + hi) ushr 1
      if (lanes[mid] > h - LINK_LANE + EPS) hi = mid else lo = mid + 1
    }
    var last = lo - 1
    while (last + 1 < lanes.size && lanes[last + 1] < h + LINK_LANE - EPS) last++
    return if (last >= lo) lo..last else null
  }

  private fun free(strip: Int, h: Float): Boolean = blocked[strip].at(h) < 0 && close(strip, h) == null

  /** The nearest height at or above [from] (upwards: [up]; else at or below) where a lane may pass [strip]. */
  private fun nearest(strip: Int, from: Float, up: Boolean): Float {
    var h = from
    while (true) {
      val spans = blocked[strip]
      val span = spans.at(h)
      if (span >= 0) {
        h = if (up) spans.lows[span] else spans.highs[span]
        continue
      }
      val lanes = close(strip, h)
      if (lanes != null) {
        h = if (up) taken[strip][lanes.first] - LINK_LANE else taken[strip][lanes.last] + LINK_LANE
        continue
      }
      return h
    }
  }

  /** [h] where it is free in [strip], else the nearest free heights above and below it. */
  private fun project(strip: Int, h: Float): List<Float> =
    if (free(strip, h)) listOf(h) else listOf(nearest(strip, h, true), nearest(strip, h, false))

  /** The nearest height at or above [from] ([up]; else at or below) free in every strip from [first] to [last]. */
  private fun through(first: Int, last: Int, from: Float, up: Boolean): Float {
    var h = from
    while (true) {
      var moved = false
      for (s in first..last) {
        val next = nearest(s, h, up)
        if (next != h) {
          h = next
          moved = true
        }
      }
      if (!moved) return h
    }
  }

  private fun take(strip: Int, h: Float) {
    for (s in strip - 1..strip + 1) {
      if (s !in taken.indices) continue
      val lanes = taken[s]
      var at = 0
      while (at < lanes.size && lanes[at] < h) at++
      lanes.add(at, h)
    }
  }

  /**
   * Box [t]'s trunk: its lanes past the strips from the panels after its leftmost item's room to the pills before its
   * column, those that make its lines travel least up and down (each item's step from its pill to the trunk, the
   * trunk's changes from strip to strip, its last step to the box), among a few heights a strip: the box's and its
   * items' heights where they are free there, else the nearest free ones above and below them (also those of the
   * strips beside it, and those free in every strip, for a straight trunk).
   */
  private fun trunk(t: Int): Trunk {
    val box = boxes[t]
    val sources = parents[t].filter { pills[it].column < box.column }
    val first = 2 * sources.minOf { pills[it].column } + 1
    val last = 2 * box.column
    val n = last - first + 1
    val bases = listOf(box.middle) + sources.map { pills[it].middle }
    val own = List(n) { k -> bases.flatMap { project(first + k, it) } }
    val straight = bases.flatMap { listOf(through(first, last, it, true), through(first, last, it, false)) }
    val candidates = List(n) { k ->
      val s = first + k
      val all = ArrayList<Float>(own[k])
      all += straight
      if (k > 0) own[k - 1].filterTo(all) { free(s, it) }
      if (k < n - 1) own[k + 1].filterTo(all) { free(s, it) }
      val kept = ArrayList<Float>()
      for (h in all.sorted()) if (kept.isEmpty() || h - kept.last() >= EPS) kept += h
      kept
    }
    fun step(a: Float, b: Float): Float = abs(a - b).let { if (it < EPS) 0f else it + BEND }
    // The items of this strip's room joining the trunk past the panels after them
    fun joins(k: Int, h: Float): Float {
      val s = first + k
      if (s % 2 == 0) return 0f
      var cost = 0f
      for (j in sources) if (2 * pills[j].column + 1 == s) cost += step(pills[j].middle, h)
      return cost
    }
    val cost = ArrayList<FloatArray>(n)
    val back = ArrayList<IntArray>(n)
    cost += FloatArray(candidates[0].size) { joins(0, candidates[0][it]) }
    back += IntArray(candidates[0].size)
    for (k in 1 until n) {
      val here = candidates[k]
      val before = candidates[k - 1]
      val previous = cost[k - 1]
      val costs = FloatArray(here.size)
      val from = IntArray(here.size)
      for (i in here.indices) {
        var best = Float.POSITIVE_INFINITY
        for (p in before.indices) {
          val v = previous[p] + step(before[p], here[i])
          if (v < best) {
            best = v
            from[i] = p
          }
        }
        costs[i] = best + joins(k, here[i])
      }
      cost += costs
      back += from
    }
    var at = 0
    var best = Float.POSITIVE_INFINITY
    candidates[n - 1].forEachIndexed { i, h ->
      val v = cost[n - 1][i] + step(h, box.middle)
      if (v < best) {
        best = v
        at = i
      }
    }
    val lanes = FloatArray(n)
    for (k in n - 1 downTo 0) {
      lanes[k] = candidates[k][at]
      at = back[k][at]
    }
    for (k in 0 until n) take(first + k, lanes[k])
    return Trunk(first, lanes)
  }

  /** A line's way through room [room] on the upright line of key [key]. */
  private fun pass(room: Int, key: Int, from: Float, to: Float): LinePass {
    val group = rooms[room].getOrPut(key) { LineGroup() }
    group.add(from, to)
    return LinePass(room, group, from, to)
  }

  /**
   * Puts a room's upright lines ([all]) on tracks; returns how many it needs. Where a line leaves level at a height
   * another line comes in at (an item's pill straight beside a box), the upright lines of what comes in there stand
   * left of the one that leaves, so the two level pieces never lie on each other. Then each, from the highest, on the
   * first track it may take where nothing it would touch stands ([LINK_LANE] between two on one track).
   */
  private fun place(all: List<LineGroup>): Int {
    val groups = all.filter { !it.straight }
    if (groups.isEmpty()) return 0
    val n = groups.size
    val before = List(n) { LinkedHashSet<Int>() }
    for (g in 0 until n) for (y in groups[g].rights) for (h in 0 until n) {
      if (h != g && groups[h].lefts.any { abs(it - y) < EPS }) before[g] += h
    }
    val after = List(n) { mutableListOf<Int>() }
    for (g in 0 until n) for (h in before[g]) after[h] += g
    val waiting = IntArray(n) { before[it].size }
    val done = BooleanArray(n)
    val order = ArrayList<Int>(n)
    while (order.size < n) {
      var next = -1
      for (g in 0 until n) if (!done[g] && waiting[g] <= 0 && (next < 0 || groups[g].top < groups[next].top)) next = g
      // A circle (not in a sound picture): the highest of the rest
      if (next < 0) for (g in 0 until n) if (!done[g] && (next < 0 || groups[g].top < groups[next].top)) next = g
      done[next] = true
      order += next
      for (g in after[next]) waiting[g]--
    }
    val onTrack = mutableListOf<MutableList<LineGroup>>()
    for (g in order) {
      val group = groups[g]
      var t = (before[g].map { groups[it].track }.maxOrNull() ?: -1) + 1
      while (t < onTrack.size && onTrack[t].any { it.top < group.bottom + LINK_LANE - EPS && group.top < it.bottom + LINK_LANE - EPS }) t++
      if (t == onTrack.size) onTrack += mutableListOf<LineGroup>()
      onTrack[t] += group
      group.track = t
    }
    return onTrack.size
  }
}

private fun same(a: Float, b: Float) = abs(a - b) < EPS

/**
 * [route]'s points from [start] to [end]: in each room on its upright line's track ([x]: where track `track` of room
 * `room` stands), the pieces joined where they run on in one line, so that each two points differ in one of x and y.
 */
internal fun linePoints(route: LineRoute, start: MapPoint, end: MapPoint, x: (room: Int, track: Int) -> Float): List<MapPoint> {
  val raw = ArrayList<MapPoint>(2 * route.passes.size + 2)
  raw += start
  for (pass in route.passes) {
    val at = x(pass.room, pass.group.track)
    raw += MapPoint(at, pass.from)
    raw += MapPoint(at, pass.to)
  }
  raw += end
  val points = ArrayList<MapPoint>(raw.size)
  for (p in raw) {
    if (points.isNotEmpty() && same(points.last().x, p.x) && same(points.last().y, p.y)) continue
    while (points.size >= 2) {
      val a = points[points.size - 2]
      val b = points.last()
      if ((same(a.x, b.x) && same(b.x, p.x)) || (same(a.y, b.y) && same(b.y, p.y))) points.removeAt(points.lastIndex) else break
    }
    points += p
  }
  return points
}
