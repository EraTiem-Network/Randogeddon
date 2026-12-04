package net.eratiem.randogeddon.shared.web

import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import net.eratiem.randogeddon.shared.PackLevel
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackMapView
import net.eratiem.randogeddon.shared.PackPlace

// A game's own map from its tracker pack, as the slot panel draws it: each place a square on the map's image, in the
// states of its checks as the pack's own logic sees them (PopTracker's, PackLogic, while it runs and is chosen) or as
// Randogeddon's does. What can be worked out without drawing is here, so that it is tested on the JVM.

/**
 * A location of a slot: checked, open (not reached by the logic now, or not known; by the pack's logic: not
 * reachable), or available now (the pack's: reachable). By the pack's logic alone also reachable only out of the
 * game's order ([SEQUENCE_BREAK]), or to be looked at and not taken ([INSPECT]).
 */
enum class LocationState { CHECKED, OPEN, AVAILABLE, SEQUENCE_BREAK, INSPECT }

/** What a map shows: every location, only the open ones (available now too), or only those available now. */
enum class LocationFilter { ALL, OPEN, AVAILABLE }

/**
 * The pack's own logic as the map uses it, while it runs: each check's level (a check without one has none of the
 * pack's), and the checks the pack hides now.
 */
data class PackStates(val levels: Map<String, PackLevel> = emptyMap(), val hidden: Set<String> = emptySet())

/** [logic]'s states where it runs; `null`: it doesn't (any status but running), or there is no answer. */
fun packStates(logic: PackLogic?): PackStates? =
  logic?.takeIf { it.status == PackLogicStatus.RUNNING }?.let { PackStates(it.levels, it.hidden.toSet()) }

/** The statuses of the pack's logic that say nothing on the map: no PopTracker, no pack, the game server not running. */
private val SILENT = setOf(PackLogicStatus.NO_POPTRACKER, PackLogicStatus.NO_PACK, PackLogicStatus.SERVER_NOT_RUNNING)

/**
 * Whether an answer of the pack's logic with [status] keeps a line below the map's header from then on: any but the
 * silent ones, so that the line doesn't come and go (and the map jump) while the status changes between answers.
 */
fun keepsLogicLine(status: PackLogicStatus): Boolean = status !in SILENT

/**
 * What that line says ([status]: `null`, nothing): why the pack's logic isn't there while it starts, is busy, failed or
 * can't be reached; that it is the pack's logic where it runs and is chosen ([packChosen]); else nothing.
 */
fun logicLine(status: PackLogicStatus?, packChosen: Boolean): PackLogicStatus? = when (status) {
  null -> null
  PackLogicStatus.RUNNING -> status.takeIf { packChosen }
  in SILENT -> null
  else -> status
}

/** How long the web app waits before it asks for the pack's logic again: every 3 s, and every 15 s where none can come soon. */
fun logicPollMs(logic: PackLogic?): Long =
  if (logic == null || logic.status == PackLogicStatus.NO_POPTRACKER || logic.status == PackLogicStatus.NO_PACK) 15_000 else 3_000

/** The pack's map's measures. */
object PackMeasures {
  /** A square's least edge on screen (dp): zoomed out, it can still be hit. */
  const val SQUARE_LEAST = 10f

  /** A part of a square is never narrower on screen than this (px), while its state has a check. */
  const val PART_LEAST = 2f

  /** How many checks a place's note lists at the most; the rest are counted. */
  const val NOTE_CHECKS = 12

  /** One step of the zoom buttons, and how far they go: from the whole map in view (not below [ZOOM_LEAST]) to [ZOOM_MOST] (or the fit of a small map). */
  const val ZOOM_STEP = 1.25f
  const val ZOOM_MOST = 4f
  const val ZOOM_LEAST = 0.05f

  /** The map's frame in a slot's panel: no lower than this (dp), no taller than [FRAME_MOST]. */
  const val FRAME_LEAST = 240f
  const val FRAME_MOST = 600f
}

/**
 * The order of a square's parts, from left to right: available now (reachable), sequence break, inspect, open (not
 * reachable), checked.
 */
val PART_ORDER = listOf(
  LocationState.AVAILABLE, LocationState.SEQUENCE_BREAK, LocationState.INSPECT, LocationState.OPEN, LocationState.CHECKED,
)

/** [location]'s state: checked unless it is among the [missing] ones; of those, available now or open. */
fun locationState(location: String, missing: Set<String>, available: Set<String>): LocationState = when {
  location !in missing -> LocationState.CHECKED
  location in available -> LocationState.AVAILABLE
  else -> LocationState.OPEN
}

/**
 * [location]'s state on the map. Without [pack] by Randogeddon's logic ([locationState]). By the pack's: checked unless
 * it is among the [missing] ones (whatever the pack says); not shown at all (`null`) where the pack hides it; else by its
 * level (reachable available now, not reachable open); one without a level of the pack's by Randogeddon's logic.
 */
fun checkState(location: String, missing: Set<String>, available: Set<String>, pack: PackStates?): LocationState? {
  if (pack == null || location !in missing) return locationState(location, missing, available)
  if (location in pack.hidden) return null
  return when (pack.levels[location]) {
    PackLevel.REACHABLE -> LocationState.AVAILABLE
    PackLevel.SEQUENCE_BREAK -> LocationState.SEQUENCE_BREAK
    PackLevel.INSPECT -> LocationState.INSPECT
    PackLevel.NOT_REACHABLE -> LocationState.OPEN
    null -> locationState(location, missing, available)
  }
}

/** Of [checks], those shown ([checkState] has one), in their order: the pack's hidden ones aren't. */
fun shownChecks(checks: List<String>, missing: Set<String>, available: Set<String>, pack: PackStates?): List<String> =
  if (pack == null) checks else checks.filter { checkState(it, missing, available, pack) != null }

/**
 * How many of some checks are in each state ([open]: open and not available now, by the pack's logic not reachable;
 * [sequenceBreak] and [inspect] by the pack's logic alone).
 */
data class StateCounts(
  val available: Int = 0,
  val open: Int = 0,
  val checked: Int = 0,
  val sequenceBreak: Int = 0,
  val inspect: Int = 0,
) {
  val total: Int get() = available + open + checked + sequenceBreak + inspect

  operator fun get(state: LocationState): Int = when (state) {
    LocationState.AVAILABLE -> available
    LocationState.OPEN -> open
    LocationState.CHECKED -> checked
    LocationState.SEQUENCE_BREAK -> sequenceBreak
    LocationState.INSPECT -> inspect
  }

  /**
   * Whether a square of these checks shows under [filter]: every one with a shown check under *All*; under *Open* one
   * with a check not checked yet; under *Available now* one with a check available now (by the pack's logic reachable:
   * a sequence break or one to inspect isn't).
   */
  fun shownBy(filter: LocationFilter): Boolean = when (filter) {
    LocationFilter.ALL -> total > 0
    LocationFilter.OPEN -> total - checked > 0
    LocationFilter.AVAILABLE -> available > 0
  }
}

/** The states of [checks] counted (each name once); by the pack's logic ([pack]) its hidden ones aren't. */
fun countStates(checks: Collection<String>, missing: Set<String>, available: Set<String>, pack: PackStates? = null): StateCounts {
  var a = 0
  var o = 0
  var c = 0
  var s = 0
  var i = 0
  for (check in checks.toSet()) when (checkState(check, missing, available, pack)) {
    LocationState.AVAILABLE -> a++
    LocationState.OPEN -> o++
    LocationState.CHECKED -> c++
    LocationState.SEQUENCE_BREAK -> s++
    LocationState.INSPECT -> i++
    null -> {}
  }
  return StateCounts(a, o, c, s, i)
}

/**
 * Whether [place] is drawn (and listed) under [filter]: not where none of its checks is shown (all of them hidden by
 * the pack), nor where the filter leaves it out.
 */
fun placeShown(place: PackPlace, filter: LocationFilter, missing: Set<String>, available: Set<String>, pack: PackStates?): Boolean =
  countStates(place.checks, missing, available, pack).shownBy(filter)

/**
 * The states a map's legend lists, in its order: by Randogeddon's logic checked, open, available now; by the pack's
 * ([pack]) checked, not reachable, inspect, sequence break, reachable, each of the middle three only where [counts] has
 * one of it.
 */
fun legendStates(counts: StateCounts, pack: Boolean): List<LocationState> =
  if (!pack) listOf(LocationState.CHECKED, LocationState.OPEN, LocationState.AVAILABLE)
  else listOf(LocationState.CHECKED, LocationState.OPEN, LocationState.INSPECT, LocationState.SEQUENCE_BREAK, LocationState.AVAILABLE)
    .filter { it == LocationState.CHECKED || it == LocationState.AVAILABLE || counts[it] > 0 }

/** A place's name as shown, and the area above it (empty: none). */
data class PlaceTitle(val area: String, val name: String)

/**
 * [place]'s name and area as a note and the lists show them: as the pack gives them; a place without a name (a
 * location the pack doesn't name) is called by its area's last part, the rest of its area above it.
 */
fun placeTitle(place: PackPlace): PlaceTitle {
  if (place.name.isNotEmpty() || place.area.isEmpty()) return PlaceTitle(place.area, place.name)
  val cut = place.area.lastIndexOf('/')
  return if (cut < 0) PlaceTitle("", place.area) else PlaceTitle(place.area.substring(0, cut), place.area.substring(cut + 1))
}

/** What following the pack's map gives: the map to show, and the pack's map followed from now on. */
data class Followed(val show: String?, val followed: String?)

/**
 * The map to show while the viewer may follow the one the pack shows ([map], [PackLogic.map]; `null`: it says none).
 * On ([on]): a map the pack moves on to (another than [followed], the one it showed when last followed) is shown; while
 * it stays there or says none, the map [shown] (picked by hand, perhaps) stays. Off: the map shown stays and nothing is
 * followed, so that switched on again the pack's map now is shown.
 */
fun followMap(followed: String?, map: String?, on: Boolean, shown: String?): Followed = when {
  !on -> Followed(shown, null)
  map == null || map == followed -> Followed(shown, followed)
  else -> Followed(map, map)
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

/** How many of [map]'s checks (each once, also where two places share one) are in each state ([pack]: by its logic). */
fun mapCounts(map: PackMapView, missing: Set<String>, available: Set<String>, pack: PackStates? = null): StateCounts =
  countStates(map.places.flatMap { it.checks }, missing, available, pack)

/** The map shown first: the first with a check available now (by the pack's logic with [pack]: reachable), else the first. */
fun firstMap(maps: List<PackMapView>, missing: Set<String>, available: Set<String>, pack: PackStates? = null): Int =
  maps.indexOfFirst { mapCounts(it, missing, available, pack).available > 0 }.coerceAtLeast(0)

/**
 * Where a map's image lies in its frame: [scale] dp an image pixel, its top left corner [x] and [y] dp from the
 * frame's.
 */
data class MapView(val scale: Float, val x: Float, val y: Float)

/**
 * The whole image ([imageWidth] by [imageHeight] pixels) in a frame [frameWidth] by [frameHeight] dp: as large as it
 * fits (a small image enlarged), its shape kept, in the middle; within [PackMeasures.ZOOM_LEAST] and
 * [PackMeasures.ZOOM_MOST]. Its own size at the top left while a size isn't known.
 */
fun fitView(frameWidth: Float, frameHeight: Float, imageWidth: Int, imageHeight: Int): MapView {
  if (imageWidth <= 0 || imageHeight <= 0 || frameWidth <= 0f || frameHeight <= 0f) return MapView(1f, 0f, 0f)
  val scale = min(frameWidth / imageWidth, frameHeight / imageHeight).coerceIn(PackMeasures.ZOOM_LEAST, PackMeasures.ZOOM_MOST)
  return MapView(scale, (frameWidth - imageWidth * scale) / 2, (frameHeight - imageHeight * scale) / 2)
}

/**
 * [view] kept on the frame: along each side, an image no larger than the frame is in its middle, a larger one covers
 * it (no gap at either edge).
 */
fun keepInFrame(view: MapView, frameWidth: Float, frameHeight: Float, imageWidth: Int, imageHeight: Int): MapView {
  fun along(at: Float, frame: Float, shown: Float) = if (shown <= frame) (frame - shown) / 2 else at.coerceIn(frame - shown, 0f)
  return view.copy(x = along(view.x, frameWidth, imageWidth * view.scale), y = along(view.y, frameHeight, imageHeight * view.scale))
}

/** [view] zoomed to [scale], the image's point under [atX], [atY] (dp in the frame) left where it is, kept on the frame. */
fun zoomAt(
  view: MapView, scale: Float, atX: Float, atY: Float, frameWidth: Float, frameHeight: Float, imageWidth: Int, imageHeight: Int,
): MapView {
  val ratio = scale / view.scale
  val moved = MapView(scale, atX - (atX - view.x) * ratio, atY - (atY - view.y) * ratio)
  return keepInFrame(moved, frameWidth, frameHeight, imageWidth, imageHeight)
}

/** [view] moved by [dx], [dy] dp, kept on the frame. */
fun panBy(view: MapView, dx: Float, dy: Float, frameWidth: Float, frameHeight: Float, imageWidth: Int, imageHeight: Int): MapView =
  keepInFrame(view.copy(x = view.x + dx, y = view.y + dy), frameWidth, frameHeight, imageWidth, imageHeight)

/** How far the zoom goes down from a view whose fit is [fit]: the whole image in the frame. */
fun leastZoom(fit: Float): Float = min(fit, 1f).coerceAtLeast(PackMeasures.ZOOM_LEAST)

/** How far it goes up: [PackMeasures.ZOOM_MOST], or the fit where a small image is already larger. */
fun mostZoom(fit: Float): Float = max(fit, PackMeasures.ZOOM_MOST)

/** A step larger, at most [most]. */
fun zoomIn(scale: Float, most: Float = PackMeasures.ZOOM_MOST): Float = if (scale >= most) scale else min(most, scale * PackMeasures.ZOOM_STEP)

/**
 * The wheel's zoom: [delta] its turn (down, positive, smaller), at most a step an event however far it reports it
 * turned; within [least] and [most].
 */
fun wheelZoom(scale: Float, delta: Float, least: Float, most: Float): Float {
  if (delta == 0f) return scale
  val step = PackMeasures.ZOOM_STEP.toDouble().pow(-delta.coerceIn(-1f, 1f).toDouble()).toFloat()
  return (scale * step).coerceIn(min(least, scale), max(most, scale))
}

/**
 * The frame's height (dp) in a slot's panel, [frameWidth] wide: as tall as the image at that width, within
 * [PackMeasures.FRAME_LEAST] and [PackMeasures.FRAME_MOST].
 */
fun panelFrameHeight(frameWidth: Float, imageWidth: Int, imageHeight: Int): Float {
  val tall = if (imageWidth <= 0 || imageHeight <= 0) PackMeasures.FRAME_MOST else imageHeight * frameWidth / imageWidth
  return tall.coerceIn(PackMeasures.FRAME_LEAST, PackMeasures.FRAME_MOST)
}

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
