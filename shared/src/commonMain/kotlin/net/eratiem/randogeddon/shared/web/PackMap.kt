package net.eratiem.randogeddon.shared.web

import kotlin.math.max
import kotlin.math.min
import net.eratiem.randogeddon.shared.PackMapView
import net.eratiem.randogeddon.shared.PackPlace

// A game's own map from its tracker pack, as the slot panel draws it: each place a square on the map's image, in the
// states of its checks as Randogeddon's logic sees them (never the pack's own logic). What can be worked out without
// drawing is here, so that it is tested on the JVM.

/** A location of a slot: checked, open (not reached by the logic now, or not known), or available now. */
enum class LocationState { CHECKED, OPEN, AVAILABLE }

/** What a map shows: every location, only the open ones (available now too), or only those available now. */
enum class LocationFilter { ALL, OPEN, AVAILABLE }

/** The pack's map's measures. */
object PackMeasures {
  /** A square's least edge on screen (dp): zoomed out, it can still be hit. */
  const val SQUARE_LEAST = 10f

  /** A part of a square is never narrower on screen than this (px), while its state has a check. */
  const val PART_LEAST = 2f

  /** How many checks a place's note lists at the most; the rest are counted. */
  const val NOTE_CHECKS = 12

  /** One step of the zoom buttons, and how far they go: from [ZOOM_LEAST] (or the whole map in view) to [ZOOM_MOST]. */
  const val ZOOM_STEP = 1.25f
  const val ZOOM_MOST = 4f
  const val ZOOM_LEAST = 0.05f
}

/** The order of a square's parts, from left to right: available now, open, checked. */
val PART_ORDER = listOf(LocationState.AVAILABLE, LocationState.OPEN, LocationState.CHECKED)

/** [location]'s state: checked unless it is among the [missing] ones; of those, available now or open. */
fun locationState(location: String, missing: Set<String>, available: Set<String>): LocationState = when {
  location !in missing -> LocationState.CHECKED
  location in available -> LocationState.AVAILABLE
  else -> LocationState.OPEN
}

/** How many of some checks are in each state ([open]: open and not available now). */
data class StateCounts(val available: Int = 0, val open: Int = 0, val checked: Int = 0) {
  val total: Int get() = available + open + checked

  operator fun get(state: LocationState): Int = when (state) {
    LocationState.AVAILABLE -> available
    LocationState.OPEN -> open
    LocationState.CHECKED -> checked
  }

  /**
   * Whether a square of these checks shows under [filter]: every one under *All*; under *Open* one with a check not
   * checked yet; under *Available now* one with a check available now.
   */
  fun shownBy(filter: LocationFilter): Boolean = when (filter) {
    LocationFilter.ALL -> total > 0
    LocationFilter.OPEN -> available + open > 0
    LocationFilter.AVAILABLE -> available > 0
  }
}

/** The states of [checks] counted (each name once). */
fun countStates(checks: Collection<String>, missing: Set<String>, available: Set<String>): StateCounts {
  var a = 0
  var o = 0
  var c = 0
  for (check in checks.toSet()) when (locationState(check, missing, available)) {
    LocationState.AVAILABLE -> a++
    LocationState.OPEN -> o++
    LocationState.CHECKED -> c++
  }
  return StateCounts(a, o, c)
}

/** A part of a square: its state, and where its strip runs (from its left edge, in the units the square was given in). */
data class SquarePart(val state: LocationState, val from: Float, val to: Float)

/**
 * A square of [width] divided into vertical strips by its checks' states ([counts]), in [PART_ORDER] and in proportion
 * (two of five available: two fifths). A state with a check never gets less than [least]; the others share what is left
 * in proportion. A square too narrow for that is split evenly. One state: the whole square.
 */
fun squareParts(counts: StateCounts, width: Float, least: Float = PackMeasures.PART_LEAST): List<SquarePart> {
  val states = PART_ORDER.filter { counts[it] > 0 }
  if (states.isEmpty() || width <= 0f) return emptyList()
  val widths: Map<LocationState, Float> = if (width <= least * states.size) {
    states.associateWith { width / states.size }
  } else {
    // Those whose share would be too narrow get the least; the rest is shared again, until none is too narrow
    val narrow = mutableSetOf<LocationState>()
    while (true) {
      val free = width - least * narrow.size
      val rest = states.filter { it !in narrow }.sumOf { counts[it] }
      val more = states.filter { it !in narrow && free * counts[it] / rest < least }
      if (more.isEmpty()) break
      narrow += more
    }
    val free = width - least * narrow.size
    val rest = states.filter { it !in narrow }.sumOf { counts[it] }
    states.associateWith { if (it in narrow) least else free * counts[it] / rest }
  }
  var at = 0f
  return states.mapIndexed { i, state ->
    val from = at
    // The last one ends at the edge, whatever the sums' rounding
    at = if (i == states.lastIndex) width else at + widths.getValue(state)
    SquarePart(state, from, at)
  }
}

/** How many of [map]'s checks (each once, also where two places share one) are in each state. */
fun mapCounts(map: PackMapView, missing: Set<String>, available: Set<String>): StateCounts =
  countStates(map.places.flatMap { it.checks }, missing, available)

/** The map shown first: the first with a check available now, else the first. */
fun firstMap(maps: List<PackMapView>, missing: Set<String>, available: Set<String>): Int =
  maps.indexOfFirst { mapCounts(it, missing, available).available > 0 }.coerceAtLeast(0)

/**
 * The scale (dp per image pixel) at which an image [imageWidth] wide fills a view [viewWidth] dp wide, never more than
 * its own size (1); 1 where its width isn't known.
 */
fun fitScale(viewWidth: Float, imageWidth: Int?): Float =
  if (imageWidth == null || imageWidth <= 0 || viewWidth <= 0f) 1f else min(1f, viewWidth / imageWidth)

/**
 * How far the zoom goes down: until the whole image is in a view of [viewWidth] by [viewHeight] (where that is
 * smaller than its width's fit), not below [PackMeasures.ZOOM_LEAST].
 */
fun leastZoom(viewWidth: Float, viewHeight: Float, imageWidth: Int?, imageHeight: Int?): Float {
  val across = fitScale(viewWidth, imageWidth)
  val down = if (imageHeight == null || imageHeight <= 0 || viewHeight <= 0f) across else viewHeight / imageHeight
  return min(across, down).coerceIn(PackMeasures.ZOOM_LEAST, 1f)
}

/** A step larger, at most [PackMeasures.ZOOM_MOST]. */
fun zoomIn(scale: Float): Float = min(PackMeasures.ZOOM_MOST, scale * PackMeasures.ZOOM_STEP)

/** A step smaller, not below [least] (one below it already stays). */
fun zoomOut(scale: Float, least: Float): Float = if (scale <= least) scale else max(least, scale / PackMeasures.ZOOM_STEP)

/**
 * [place]'s square's edge on screen (dp) at [scale]: its own size (the map's [PackMapView.size] where it gives none)
 * scaled, never below [PackMeasures.SQUARE_LEAST].
 */
fun squareEdge(place: PackPlace, map: PackMapView, scale: Float): Float =
  max((if (place.size > 0) place.size else map.size) * scale, PackMeasures.SQUARE_LEAST)

/** How far a square's border reaches out of it on screen (dp) at [scale]. */
fun squareBorder(map: PackMapView, scale: Float): Float = max(0, map.border) * scale

/**
 * The place whose square (with its border) is at [x], [y] (dp from the image's top left corner) at [scale], of those
 * [shown]; the one drawn last (on top) where squares overlap; `null`: none.
 */
fun placeAt(map: PackMapView, x: Float, y: Float, scale: Float, shown: (Int) -> Boolean = { true }): Int? {
  val border = squareBorder(map, scale)
  for (i in map.places.indices.reversed()) {
    if (!shown(i)) continue
    val place = map.places[i]
    val half = squareEdge(place, map, scale) / 2 + border
    if (x in (place.x * scale - half)..(place.x * scale + half) && y in (place.y * scale - half)..(place.y * scale + half)) return i
  }
  return null
}

/** The checks a note lists ([most] at the most), and how many more there are. */
fun noteChecks(checks: List<String>, most: Int = PackMeasures.NOTE_CHECKS): Pair<List<String>, Int> =
  if (checks.size <= most) checks to 0 else checks.take(most) to checks.size - most
