@file:JsExport

package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.KSerializer
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.PackItemNode
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackItems
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackMapView
import net.eratiem.randogeddon.shared.PackNodeKind
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.SentItemView
import net.eratiem.randogeddon.shared.SlotPackMap
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.shared.palettes
import net.eratiem.randogeddon.shared.web.ItemGridMeasures
import net.eratiem.randogeddon.shared.web.LocationFilter
import net.eratiem.randogeddon.shared.web.LocationState
import net.eratiem.randogeddon.shared.web.MapChoices
import net.eratiem.randogeddon.shared.web.MapColouring
import net.eratiem.randogeddon.shared.web.MapLayout
import net.eratiem.randogeddon.shared.web.MapLogic
import net.eratiem.randogeddon.shared.web.MapMeasures
import net.eratiem.randogeddon.shared.web.MapPaint
import net.eratiem.randogeddon.shared.web.MapPaints
import net.eratiem.randogeddon.shared.web.MapPoint
import net.eratiem.randogeddon.shared.web.MapSize
import net.eratiem.randogeddon.shared.web.PackItemMeasures
import net.eratiem.randogeddon.shared.web.PackMeasures
import net.eratiem.randogeddon.shared.web.PART_ORDER
import net.eratiem.randogeddon.shared.web.PackRect
import net.eratiem.randogeddon.shared.web.SlotMapView
import net.eratiem.randogeddon.shared.web.StateCounts
import net.eratiem.randogeddon.shared.web.checkState
import net.eratiem.randogeddon.shared.web.countStates
import net.eratiem.randogeddon.shared.web.filterName
import net.eratiem.randogeddon.shared.web.hasItemGrid
import net.eratiem.randogeddon.shared.web.itemRoot
import net.eratiem.randogeddon.shared.web.itemsBesideMap
import net.eratiem.randogeddon.shared.web.itemsColumnWidth
import net.eratiem.randogeddon.shared.web.larger
import net.eratiem.randogeddon.shared.web.layoutMap
import net.eratiem.randogeddon.shared.web.legendStates
import net.eratiem.randogeddon.shared.web.lineText
import net.eratiem.randogeddon.shared.web.locationState
import net.eratiem.randogeddon.shared.web.mapChoiceSettings as mapChoiceSettingsOf
import net.eratiem.randogeddon.shared.web.mapColouring
import net.eratiem.randogeddon.shared.web.mapCounts
import net.eratiem.randogeddon.shared.web.mapKeys
import net.eratiem.randogeddon.shared.web.noteChecks
import net.eratiem.randogeddon.shared.web.noteWord
import net.eratiem.randogeddon.shared.web.packCellImageRect
import net.eratiem.randogeddon.shared.web.packCellOf
import net.eratiem.randogeddon.shared.web.packCellsOf
import net.eratiem.randogeddon.shared.web.packChildrenOf
import net.eratiem.randogeddon.shared.web.packContentRect
import net.eratiem.randogeddon.shared.web.packNodeSize
import net.eratiem.randogeddon.shared.web.packOverlayRect
import net.eratiem.randogeddon.shared.web.pinnedNodes
import net.eratiem.randogeddon.shared.web.placeTitle
import net.eratiem.randogeddon.shared.web.shownChecks
import net.eratiem.randogeddon.shared.web.smaller
import net.eratiem.randogeddon.shared.web.squareBorder
import net.eratiem.randogeddon.shared.web.squareEdge
import net.eratiem.randogeddon.shared.web.squarePaint
import net.eratiem.randogeddon.shared.web.squareParts
import net.eratiem.randogeddon.shared.web.stateName
import net.eratiem.randogeddon.shared.web.statePaint
import net.eratiem.randogeddon.shared.web.viewLine
import net.eratiem.randogeddon.shared.web.viewName
import net.eratiem.randogeddon.shared.web.viewTip
import net.eratiem.randogeddon.shared.web.worldPaint
import net.eratiem.randogeddon.shared.web.worldStateName
import net.eratiem.randogeddon.shared.web.MapView as FrameView
import net.eratiem.randogeddon.shared.web.clickPins as clickPinsOf
import net.eratiem.randogeddon.shared.web.connectionCurve as connectionCurveOf
import net.eratiem.randogeddon.shared.web.firstMap as firstMapOf
import net.eratiem.randogeddon.shared.web.fitView as fitViewOf
import net.eratiem.randogeddon.shared.web.followMap as followMapOf
import net.eratiem.randogeddon.shared.web.gridShown as gridShownOf
import net.eratiem.randogeddon.shared.web.inspectColour as inspectColourOf
import net.eratiem.randogeddon.shared.web.itemGridWith as itemGridWithOf
import net.eratiem.randogeddon.shared.web.itemsLine as itemsLineOf
import net.eratiem.randogeddon.shared.web.keepInFrame as keepInFrameOf
import net.eratiem.randogeddon.shared.web.keptLogic as keptLogicOf
import net.eratiem.randogeddon.shared.web.keptPins as keptPinsOf
import net.eratiem.randogeddon.shared.web.keptUntil as keptUntilOf
import net.eratiem.randogeddon.shared.web.leastZoom as leastZoomOf
import net.eratiem.randogeddon.shared.web.logicAsked as logicAskedOf
import net.eratiem.randogeddon.shared.web.logicPollMs as logicPollMsOf
import net.eratiem.randogeddon.shared.web.mapChoices as mapChoicesOf
import net.eratiem.randogeddon.shared.web.mapClick as mapClickOf
import net.eratiem.randogeddon.shared.web.mostZoom as mostZoomOf
import net.eratiem.randogeddon.shared.web.notePlace as notePlaceOf
import net.eratiem.randogeddon.shared.web.packFitScale as packFitScaleOf
import net.eratiem.randogeddon.shared.web.panBy as panByOf
import net.eratiem.randogeddon.shared.web.panelFrameHeight as panelFrameHeightOf
import net.eratiem.randogeddon.shared.web.placeAt as placeAtOf
import net.eratiem.randogeddon.shared.web.stripFit as stripFitOf
import net.eratiem.randogeddon.shared.web.viewTabsNarrow as viewTabsNarrowOf
import net.eratiem.randogeddon.shared.web.wheelZoom as wheelZoomOf
import net.eratiem.randogeddon.shared.web.zoomAt as zoomAtOf
import net.eratiem.randogeddon.shared.web.zoomIn as zoomInOf
import net.eratiem.randogeddon.shared.web.zoomOut as zoomOutOf

/*
 * A slot's maps in its panel (the old app's dashboard/PackMap.kt, MapViewFrame.kt, WorldMap.kt and PackItemGrid.kt):
 * the game's maps from its tracker pack (`…/player/{slot}/pack`) and the pack's own logic (`…/pack/logic`)
 * decoded by ApiJson, and everything the maps show worked out by shared's web/ (PackMap.kt, PackMapViews.kt,
 * WorldMap.kt, MapPins.kt, PackItems.kt, MapDraw.kt), so the web app only draws it. Views, filters, logics, sizes and
 * statuses go in and out by their enums' names (`PACK_LOGIC`, `AVAILABLE`, `WINDOW`, `RUNNING`); colours as
 * [PaintJs]; images' paths from the origin (`/api/…`; the server's are relative to the old page). Sizes are dp, which
 * are CSS pixels.
 */

/** [json] decoded with ApiJson; `null`: it isn't one. */
private fun <T> decodeOf(serializer: KSerializer<T>, json: String): T? =
  runCatching { ApiJson.decodeFromString(serializer, json) }.getOrNull()

/** A path the server gives relative to the old page (`api/…`), from the origin. */
private fun originPath(path: String): String = if (path.startsWith("/") || "://" in path) path else "/$path"

private fun viewOf(code: String): SlotMapView =
  SlotMapView.entries.firstOrNull { it.name == code } ?: SlotMapView.PACK_LOGIC

private fun filterOf(code: String): LocationFilter =
  LocationFilter.entries.firstOrNull { it.name == code } ?: LocationFilter.ALL

private fun sizeOf(code: String): MapSize = MapSize.entries.firstOrNull { it.name == code } ?: MapSize.PANEL
private fun statusOf(code: String?): PackLogicStatus? = PackLogicStatus.entries.firstOrNull { it.name == code }

// Colours

/**
 * A colour of the maps: [colour] for HTML and SVG (a palette's `var(--c-ok)`, or a fixed `#rrggbb`) and [variable] its
 * CSS variable for a canvas (`--c-ok`; `null`: a fixed one, [colour] is it), drawn at [alpha]; [css] the two together.
 */
class PaintJs internal constructor(p: MapPaint) {
  private val fixed = p.colour.startsWith("#")
  val variable: String? = if (fixed) null else cssVariable(p.colour)
  val colour: String = if (fixed) p.colour else "var(${cssVariable(p.colour)})"
  val alpha: Double = p.alpha.toDouble()
  val css: String = if (p.alpha >= 1f) colour else "color-mix(in srgb, $colour ${percent(p.alpha)}%, transparent)"
}

private fun percent(alpha: Float): String = (kotlin.math.round(alpha * 1000) / 10.0).toString().removeSuffix(".0")

/** An ARGB colour of the pack's (`0xAARRGGBB`) as CSS: `#rrggbb`, or `rgba(r, g, b, a)` where it isn't opaque. */
internal fun packCssColour(argb: Long): String {
  val a = (argb shr 24) and 0xFF
  val r = (argb shr 16) and 0xFF
  val g = (argb shr 8) and 0xFF
  val b = argb and 0xFF
  if (a == 0xFFL) return "#" + listOf(r, g, b).joinToString("") { it.toString(16).padStart(2, '0') }
  return "rgba($r, $g, $b, ${kotlin.math.round(a / 255.0 * 1000) / 1000})"
}

/** The squares' fixed outlines: the dark one around, the light one inside. */
fun squareDark(): PaintJs = PaintJs(MapPaints.SQUARE_DARK)
fun squareLight(): PaintJs = PaintJs(MapPaints.SQUARE_LIGHT)

/**
 * The palette's colour a check to inspect is drawn in (`useful`, or `progression` where that is a green) in [theme]
 * (its id) and [mode] (`light`, `dark`).
 */
fun mapInspectColour(theme: String, mode: String): String {
  val (light, dark) = palettes(Theme.of(theme) ?: Theme.DEFAULT)
  return inspectColourOf(if (mode == "dark") dark else light)
}

// What the browser keeps

/** A setting to keep: its [key], its [value] (`null`: removed). */
class SettingJs internal constructor(val key: String, val value: String?)

/** The Map tab's choices (shared's `MapChoices`); [view] by its name. */
class MapChoicesJs internal constructor(c: MapChoices) {
  val view: String = c.view.name
  val follow: Boolean = c.follow
  val autoFit: Boolean = c.autoFit
  val items: Boolean = c.items
  val compactItems: Boolean = c.compactItems
  val links: Boolean = c.links
}

/** The choices as the browser keeps them, [setting] by its key (`null`: none). */
fun mapChoices(setting: (String) -> String?): MapChoicesJs = MapChoicesJs(mapChoicesOf(setting))

/** What the browser keeps for these choices (each key; `null`: removed). */
fun mapChoiceSettings(
  view: String,
  follow: Boolean,
  autoFit: Boolean,
  items: Boolean,
  compactItems: Boolean,
  links: Boolean,
): Array<SettingJs> = mapChoiceSettingsOf(MapChoices(viewOf(view), follow, autoFit, items, compactItems, links))
  .map { (key, value) -> SettingJs(key, value) }.toTypedArray()

// The views, the filter, the sizes

/** A view's tab: [value] its name, [label] on the tab, [tip] what it is. */
class ViewTabJs internal constructor(val value: String, val label: String, val tip: String)

/** The Map tab's three views, in their order. */
fun mapViews(t: TextsJs): Array<ViewTabJs> = SlotMapView.entries.map {
  ViewTabJs(it.name, t.texts.dialogs.viewName(it), t.texts.dialogs.viewTip(it))
}.toTypedArray()

/** The map's filter: every check, the open ones, those available now. */
fun mapFilters(t: TextsJs): Array<OptionJs> =
  LocationFilter.entries.map { OptionJs(it.name, t.texts.dialogs.filterName(it)) }.toTypedArray()

/** The size a step larger than [size] (`PANEL`, `WINDOW`, `FULL_SCREEN`), and a step back. */
fun mapSizeLarger(size: String): String = sizeOf(size).larger().name
fun mapSizeSmaller(size: String): String = sizeOf(size).smaller().name

/** Whether the pack's item grid shows with [view] (with the pack's maps, [packMaps], or the generated map alone). */
fun itemGridWith(view: String, packMaps: Boolean): Boolean = itemGridWithOf(viewOf(view), packMaps)

/** Whether the pack's item grid shows (shared's `gridShown`). */
fun gridShown(
  hasGrid: Boolean,
  view: String,
  packMaps: Boolean,
  size: String,
  mapTab: Boolean,
  itemsChosen: Boolean,
): Boolean = gridShownOf(hasGrid, viewOf(view), packMaps, sizeOf(size), mapTab, itemsChosen)

/** Whether the pack's logic is asked for (shared's `logicAsked`). */
fun logicAsked(mapShown: Boolean, view: String, packMaps: Boolean, gridShown: Boolean): Boolean =
  logicAskedOf(mapShown, viewOf(view), packMaps, gridShown)

// The pack's map and its logic

/** `GET …/player/{slot}/pack`: the game's maps from its tracker pack, and its item grid. */
class PackMapJs internal constructor(internal val m: SlotPackMap) {
  val pack: String = m.pack
  /** It has maps (else the generated map stands alone). */
  val hasMaps: Boolean = m.maps.isNotEmpty()
  /** Its item grid; `null`: none (no layout with an item). */
  val items: PackItemsJs? = m.items?.takeIf { hasItemGrid(it) }?.let(::PackItemsJs)
}

fun decodePackMap(json: String): PackMapJs? = decodeOf(SlotPackMap.serializer(), json)?.let(::PackMapJs)

/** The items' states of the pack's item grid as PopTracker has them, by code. */
class ItemStatesJs internal constructor(internal val states: Map<String, PackItemState>) {
  val count: Int = states.size
}

/** `GET …/player/{slot}/pack/logic`: the pack's own logic (PopTracker's). */
class PackLogicJs internal constructor(internal val l: PackLogic) {
  /** Its status by name (`RUNNING`, `STARTING`, `SLOT_LOCKED`, …). */
  val status: String = l.status.name
  val running: Boolean = l.status == PackLogicStatus.RUNNING
  /** Running or starting: the Follow toggle shows from then on. */
  val seen: Boolean = l.status == PackLogicStatus.RUNNING || l.status == PackLogicStatus.STARTING
  /** The map the pack shows now; `null`: none said. */
  val map: String? = l.map
  /** Its items' states where it has some (asked for with `?items=true`); `null`: none. */
  val items: ItemStatesJs? = l.items?.takeIf { it.isNotEmpty() }?.let(::ItemStatesJs)
  /** When PopTracker reported them (ms); `null`: not known. */
  val itemsAt: Double? = l.itemsAt?.toDouble()
}

fun decodePackLogic(json: String): PackLogicJs? = decodeOf(PackLogic.serializer(), json)?.let(::PackLogicJs)

/** How long (ms) before the pack's logic is asked for again after [logic] (`null`: none came): 3 s, else 15 s. */
fun logicPollMs(logic: PackLogicJs?): Double = logicPollMsOf(logic?.l).toDouble()

/**
 * The pack's logic the map shows at [now]: [latest] where it runs; else PopTracker's last running answer ([running],
 * come at [runningAt]) for a few seconds; else [latest].
 */
fun keptLogic(latest: PackLogicJs?, running: PackLogicJs?, runningAt: Double, now: Double): PackLogicJs? {
  val kept = keptLogicOf(latest?.l, running?.l, runningAt.toLong(), now.toLong())
  return if (kept != null && kept === running?.l) running else latest
}

/** When [keptLogic] stops showing [running] (ms); `null`: nothing is kept for it. */
fun keptUntil(latest: PackLogicJs?, running: PackLogicJs?, runningAt: Double): Double? =
  keptUntilOf(latest?.l, running?.l, runningAt.toLong())?.toDouble()

/** What following the pack's map gives: the map to [show], the one [followed] from now on. */
class FollowedJs internal constructor(val show: String?, val followed: String?)

/** Shared's `followMap`: the map to show while the viewer may follow the pack's ([on]). */
fun followMap(followed: String?, map: String?, on: Boolean, shown: String?): FollowedJs =
  followMapOf(followed, map, on, shown).let { FollowedJs(it.show, it.followed) }

/** One of the legend's states: its [name], how many there are ([count], and as the language writes it) and colour. */
class LegendItemJs internal constructor(
  val name: String,
  val count: Int,
  val countText: String,
  val paint: PaintJs,
  /** Not a dot but a lock (the generated map's regions not reached now). */
  val lock: Boolean = false,
)

/**
 * A check of a place's note or a list: its name, a dot in its state's [paint], its text muted where it is checked,
 * [word] after it (a sequence break, one to inspect; `null`: none) and, checked, what it held ([found]; `null`: not
 * known).
 */
class CheckLineJs internal constructor(
  val check: String,
  val state: String,
  val paint: PaintJs,
  val word: String?,
  val found: String?,
) {
  val checked: Boolean = state == LocationState.CHECKED.name
}

/** A place's note, or its row in a map's list: its [area] above (empty: none), its [name], its checks, and [more]. */
class PlaceNoteJs internal constructor(
  val area: String,
  val name: String,
  val checks: Array<CheckLineJs>,
  val more: String?,
)

/** A part of a square: its state, where its strip runs (px from the square's left), its colour. */
class SquarePartJs internal constructor(val state: String, val from: Double, val to: Double, val paint: PaintJs)

/** What colours a view's checks, with the slot's checks and what its locations held. */
internal class Colours(
  val missing: Set<String>,
  val colouring: MapColouring,
  sent: List<SentItemView>,
  val t: Texts,
  val inspect: String,
) {
  private val found = sent.associateBy { it.location }

  fun line(check: String, short: Boolean): CheckLineJs? {
    val state = checkState(check, missing, colouring.available, colouring.pack) ?: return null
    val held = if (state == LocationState.CHECKED) found[check]?.let { t.dialogs.mapFound(it.item, it.to) } else null
    return CheckLineJs(
      check, state.name, PaintJs(statePaint(state, colouring.logic, inspect)),
      if (short) t.dialogs.noteWord(state) else null, held,
    )
  }
}

/** One place on a map: its name as shown, its square's centre and own edge in the image's pixels (0: the map's). */
class PlaceJs internal constructor(
  internal val counts: StateCounts,
  val name: String,
  val x: Int,
  val y: Int,
  val size: Int,
) {
  /** Its checks' states, in the order of a square's parts (each state once). */
  val states: Array<String> = PART_ORDER.filter { counts[it] > 0 }.map { it.name }.toTypedArray()

  /** Whether its square shows under [filter] (`ALL`, `OPEN`, `AVAILABLE`). */
  fun shownBy(filter: String): Boolean = counts.shownBy(filterOf(filter))
}

/** One of the pack's maps as a view colours it. */
class PackMapViewJs internal constructor(private val map: PackMapView, counts: StateCounts, private val c: Colours) {
  val name: String = map.name
  /** Its image's path from the origin; `null`: none (its places are listed then). */
  val image: String? = map.image?.let(::originPath)
  /** The image's size in its own pixels; `null`: not known (from the image once loaded). */
  val width: Int? = map.width
  val height: Int? = map.height
  val places: Array<PlaceJs> = map.places.map {
    val counts = countStates(it.checks, c.missing, c.colouring.available, c.colouring.pack)
    PlaceJs(counts, placeTitle(it).name, it.x, it.y, it.size)
  }.toTypedArray()

  /** What the colours mean, with this map's counts. */
  val legend: Array<LegendItemJs> = legendStates(counts, c.colouring.logic).map {
    LegendItemJs(
      c.t.dialogs.stateName(it, c.colouring.logic), counts[it], c.t.number(counts[it]),
      PaintJs(statePaint(it, c.colouring.logic, c.inspect)),
    )
  }.toTypedArray()

  /** [place]'s square's edge on screen at [scale], and how far its border reaches out of it. */
  fun edge(place: Int, scale: Double): Double = squareEdge(map.places[place], map, scale.toFloat()).toDouble()
  fun border(scale: Double): Double = squareBorder(map, scale.toFloat()).toDouble()

  /** The place whose square is at [x], [y] (from the image's corner, at [scale]) of those [filter] shows. */
  fun placeAt(x: Double, y: Double, scale: Double, filter: String): Int? {
    val shown = filterOf(filter)
    return placeAtOf(map, x.toFloat(), y.toFloat(), scale.toFloat()) { places[it].counts.shownBy(shown) }
  }

  /** The places [filter] shows, in their order (the list where the image is missing). */
  fun listed(filter: String): Array<Int> = places.indices.filter { places[it].shownBy(filter) }.toTypedArray()

  /** [place]'s square [width] across in its parts, left to right, each in its state's colour. */
  fun parts(place: Int, width: Double): Array<SquarePartJs> =
    squareParts(places[place].counts, width.toFloat()).map {
      val paint = PaintJs(squarePaint(it.state, c.colouring.logic, c.inspect))
      SquarePartJs(it.state.name, it.from.toDouble(), it.to.toDouble(), paint)
    }.toTypedArray()

  /** [place]'s note ([short]: a dozen checks at most, a word after some) or its row in the list. */
  fun note(place: Int, short: Boolean): PlaceNoteJs {
    val p = map.places[place]
    val title = placeTitle(p)
    val listed = shownChecks(p.checks, c.missing, c.colouring.available, c.colouring.pack)
    val (checks, more) = if (short) noteChecks(listed) else listed to 0
    return PlaceNoteJs(
      title.area, title.name, checks.mapNotNull { c.line(it, short) }.toTypedArray(),
      if (more > 0) c.t.dialogs.mapMore(more) else null,
    )
  }
}

/**
 * The pack's maps of [detail]'s slot as [view] colours them: by the pack's logic [logic] (the one kept for the map),
 * the line under the frame by the last answer's [status] (`null`: none) and whether one came ([answered]); [inspect]
 * the palette's colour of a check to inspect ([mapInspectColour]).
 */
class PackViewJs internal constructor(
  detail: PlayerDetail,
  private val pack: SlotPackMap,
  view: SlotMapView,
  logic: PackLogic?,
  status: PackLogicStatus?,
  answered: Boolean,
  t: Texts,
  inspect: String,
) {
  private val colours = Colours(
    detail.missing.toSet(),
    mapColouring(view, detail.availableLocations.toSet(), detail.packAvailableLocations?.toSet(), logic),
    detail.sentItems, t, inspect,
  )
  private val c = colours.colouring
  private val counts = pack.maps.map { mapCounts(it, colours.missing, c.available, c.pack) }

  /** The logic that colours it: `OURS`, `PACK`, `PACK_LAST_KNOWN`, `NONE`. */
  val logic: String = c.logic.name
  /** The line under the frame. */
  val line: String = t.dialogs.lineText(viewLine(view, c.logic, status, answered))
  /** The map shown first: the first with a check available now. */
  val first: Int = firstMapOf(pack.maps, colours.missing, c.available, c.pack)
  /** The maps' names, and as their chips say them: with how many checks are available on each now. */
  val names: Array<String> = pack.maps.map { it.name }.toTypedArray()
  val labels: Array<String> = pack.maps.mapIndexed { i, m ->
    val now = counts[i].available
    if (now > 0) "${m.name} (${t.number(now)})" else m.name
  }.toTypedArray()

  /** The map at [index] (kept among them). */
  fun map(index: Int): PackMapViewJs {
    val i = index.coerceIn(0, pack.maps.lastIndex)
    return PackMapViewJs(pack.maps[i], counts[i], colours)
  }

  private val unplacedList = shownChecks(pack.unplaced, colours.missing, c.available, c.pack)

  /** The slot's checks on none of the maps (none the pack hides), each with its state. */
  val unplaced: Array<CheckLineJs> = unplacedList.mapNotNull { colours.line(it, short = false) }.toTypedArray()

  /** Their folded line: how many, and how many of them are available now. */
  val unplacedLine: String = t.dialogs.mapUnplaced(
    unplacedList.size, countStates(unplacedList, colours.missing, c.available, c.pack).available,
  )
}

/**
 * [detail]'s pack's maps ([pack]) in [view] (`MIXED`, `PACK_LOGIC`), coloured by the pack's [logic] the map keeps, the
 * line by the last answer's [status]; `null`: the pack has no maps.
 */
fun packView(
  detail: PlayerDetailJs,
  pack: PackMapJs,
  view: String,
  logic: PackLogicJs?,
  status: String?,
  answered: Boolean,
  t: TextsJs,
  inspect: String,
): PackViewJs? = if (!pack.hasMaps) null else
  PackViewJs(detail.d, pack.m, viewOf(view), logic?.l, statusOf(status), answered, t.texts, inspect)

/** The line under the generated map's frame. */
fun generatedLine(t: TextsJs): String =
  t.texts.dialogs.lineText(viewLine(SlotMapView.GENERATED, MapLogic.OURS, null, false))

// The frame's view onto a map's image

/** Where a map's image lies in its frame: [scale] px an image pixel, its top left corner [x], [y] px from the frame. */
class FrameViewJs(val scale: Double, val x: Double, val y: Double) {
  internal val v: FrameView get() = FrameView(scale.toFloat(), x.toFloat(), y.toFloat())

  /** The same view as [other]. */
  fun same(other: FrameViewJs?): Boolean = other != null && other.scale == scale && other.x == x && other.y == y
}

private fun FrameView.frameViewJs() = FrameViewJs(scale.toDouble(), x.toDouble(), y.toDouble())

/** The whole image (pixels) in a frame (px): as large as it fits, in the middle. */
fun fitView(frameWidth: Double, frameHeight: Double, imageWidth: Int, imageHeight: Int): FrameViewJs =
  fitViewOf(frameWidth.toFloat(), frameHeight.toFloat(), imageWidth, imageHeight).frameViewJs()

/** [view] kept on the frame. */
fun keepInFrame(
  view: FrameViewJs,
  frameWidth: Double,
  frameHeight: Double,
  imageWidth: Int,
  imageHeight: Int,
): FrameViewJs = keepInFrameOf(view.v, frameWidth.toFloat(), frameHeight.toFloat(), imageWidth, imageHeight).frameViewJs()

/** [view] zoomed to [scale] at [atX], [atY] (px in the frame), kept on the frame. */
fun zoomAt(
  view: FrameViewJs,
  scale: Double,
  atX: Double,
  atY: Double,
  frameWidth: Double,
  frameHeight: Double,
  imageWidth: Int,
  imageHeight: Int,
): FrameViewJs = zoomAtOf(
  view.v, scale.toFloat(), atX.toFloat(), atY.toFloat(), frameWidth.toFloat(), frameHeight.toFloat(), imageWidth,
  imageHeight,
).frameViewJs()

/** [view] moved by [dx], [dy] px, kept on the frame. */
fun panBy(
  view: FrameViewJs,
  dx: Double,
  dy: Double,
  frameWidth: Double,
  frameHeight: Double,
  imageWidth: Int,
  imageHeight: Int,
): FrameViewJs = panByOf(
  view.v, dx.toFloat(), dy.toFloat(), frameWidth.toFloat(), frameHeight.toFloat(), imageWidth, imageHeight,
).frameViewJs()

fun leastZoom(fit: Double): Double = leastZoomOf(fit.toFloat()).toDouble()
fun mostZoom(fit: Double): Double = mostZoomOf(fit.toFloat()).toDouble()
fun zoomIn(scale: Double, most: Double): Double = zoomInOf(scale.toFloat(), most.toFloat()).toDouble()
fun zoomOut(scale: Double, least: Double): Double = zoomOutOf(scale.toFloat(), least.toFloat()).toDouble()

/** The wheel's zoom: [delta] its turn (down positive), a step an event at most. */
fun wheelZoom(scale: Double, delta: Double, least: Double, most: Double): Double =
  wheelZoomOf(scale.toFloat(), delta.toFloat(), least.toFloat(), most.toFloat()).toDouble()

/** The frame's height in a slot's panel [frameWidth] wide: as tall as the image there, within bounds. */
fun panelFrameHeight(frameWidth: Double, imageWidth: Int, imageHeight: Int): Double =
  panelFrameHeightOf(frameWidth.toFloat(), imageWidth, imageHeight).toDouble()

// The frame's parts

/** A point (px). */
class PointJs internal constructor(val x: Double, val y: Double)

/** Where a note goes beside the pointer (shared's `notePlace`). */
fun notePlace(
  pointerX: Double,
  pointerY: Double,
  noteWidth: Double,
  noteHeight: Double,
  right: Double,
  bottom: Double,
  least: Double,
): PointJs = notePlaceOf(
  pointerX.toFloat(), pointerY.toFloat(), noteWidth.toFloat(), noteHeight.toFloat(), right.toFloat(),
  bottom.toFloat(), least.toFloat(),
).let { PointJs(it.x.toDouble(), it.y.toDouble()) }

/** How the top strip fits (shared's `StripFit`). */
class StripFitJs internal constructor(
  val chips: Boolean,
  val oneLine: Boolean,
  val dropdownWidth: Double,
  val dropdownLabel: Double,
)

fun stripFit(most: Double, chipsWidth: Double, afterWidth: Double, endWidth: Double): StripFitJs =
  stripFitOf(most.toFloat(), chipsWidth.toFloat(), afterWidth.toFloat(), endWidth.toFloat()).let {
    StripFitJs(it.chips, it.oneLine, it.dropdownWidth.toDouble(), it.dropdownLabel.toDouble())
  }

fun viewTabsNarrow(tabsWidth: Double, tailWidth: Double, most: Double): Boolean =
  viewTabsNarrowOf(tabsWidth.toFloat(), tailWidth.toFloat(), most.toFloat())

/** The pack's map's measures (PackMeasures). */
class PackMeasuresJs internal constructor() {
  val frameMost: Double = PackMeasures.FRAME_MOST.toDouble()
  val frameLeast: Double = PackMeasures.FRAME_LEAST.toDouble()
}

fun packMeasures(): PackMeasuresJs = PackMeasuresJs()

// The generated map

/** The generated map's measures (MapMeasures). */
class WorldMeasuresJs internal constructor() {
  val dotsPerRow: Int = MapMeasures.DOTS_PER_ROW
  val dot: Double = MapMeasures.DOT.toDouble()
  val dotStep: Double = MapMeasures.DOT_STEP.toDouble()
  val lockIcon: Double = MapMeasures.LOCK_ICON.toDouble()
  val lockLine: Double = MapMeasures.LOCK_LINE.toDouble()
  val treeLine: Double = MapMeasures.TREE_LINE.toDouble()
  val connectionLine: Double = MapMeasures.CONNECTION_LINE.toDouble()
  val blockedLine: Double = MapMeasures.BLOCKED_LINE.toDouble()
  val header: Double = MapMeasures.HEADER.toDouble()
}

fun worldMeasures(): WorldMeasuresJs = WorldMeasuresJs()

/**
 * Something the generated map draws (shared's `MapNode`): its box ([x], [y], [width], [height]), its heading, its
 * dots' first corner, its locations' states (`CHECKED`, `OPEN`, `AVAILABLE`), its count ("3/12"; `null`: no
 * locations) and its mark of the connections besides the tree ("⇄2"; `null`: none).
 */
class WorldNodeJs internal constructor(layout: MapLayout, i: Int, missing: Set<String>, available: Set<String>) {
  private val node = layout.nodes[i]
  val x: Double = node.x.toDouble()
  val y: Double = node.y.toDouble()
  val width: Double = node.width.toDouble()
  val height: Double = node.height.toDouble()
  /** A box of the tree (else an inner panel inside one). */
  val box: Boolean = node.box
  /** A lock panel (what opens the regions behind it). */
  val lock: Boolean = node.lock
  /** Not reached by the slot's logic now. */
  val blocked: Boolean = node.blocked
  val name: String = node.name
  /** A lock panel's items, one a line in a box. */
  val opens: Array<String> = node.opens.toTypedArray()
  val headingX: Double = node.heading.x.toDouble()
  val headingY: Double = node.heading.y.toDouble()
  val headingWidth: Double = node.heading.width.toDouble()
  val headingHeight: Double = node.heading.height.toDouble()
  val headingLines: Int = node.headingLines
  val dotsX: Double = node.dots.x.toDouble()
  val dotsY: Double = node.dots.y.toDouble()
  val states: Array<String> = node.locations.map { locationState(it, missing, available).name }.toTypedArray()
  val locations: Array<String> = node.locations.toTypedArray()
  val count: String? =
    if (node.locations.isEmpty()) null else "${node.locations.count { it !in missing }}/${node.locations.size}"
  val mark: String? = if (node.connections == 0) null else "⇄${node.connections}"
  /** Something in it is available now. */
  val available: Boolean = states.any { it == LocationState.AVAILABLE.name }
}

/** A line of the tree through its points (`x0, y0, x1, y1, …`); dashed where [blocked]; into a lock panel [lock]. */
class WorldLineJs internal constructor(val points: Array<Double>, val blocked: Boolean, val lock: Boolean)

/** The note of what the pointer is on: its [title], [detail] (green where [available]), and the rest of it. */
class WorldNoteJs internal constructor(
  /** A lock panel's items (then [opensWith] under them); else empty. */
  val opens: Array<String>,
  val opensWith: String?,
  val title: String,
  val detail: String?,
  val available: Boolean,
  /** The region isn't reached now. */
  val blocked: String?,
  /** On a panel (not a dot): how many connections besides the tree it has. */
  val connections: String?,
)

/** A slot's generated map, laid out by shared's `layoutMap` (WorldMap.kt), with its locations' states. */
class WorldMapJs internal constructor(
  map: net.eratiem.randogeddon.shared.MapView,
  detail: PlayerDetail,
  private val t: Texts,
) {
  private val layout = layoutMap(map)
  private val missing = detail.missing.toSet()
  private val keyList = mapKeys(layout)
  private val available = detail.availableLocations.toSet()
  private val found = detail.sentItems.associateBy { it.location }
  val width: Double = layout.width.toDouble()
  val height: Double = layout.height.toDouble()
  val nodes: Array<WorldNodeJs> =
    layout.nodes.indices.map { WorldNodeJs(layout, it, missing, available) }.toTypedArray()
  /** Each box, then what is inside it: the order to draw them in. */
  val order: Array<Int> = layout.order.toTypedArray()
  val lines: Array<WorldLineJs> = layout.lines.map { line ->
    val points = line.points.flatMap { listOf(it.x.toDouble(), it.y.toDouble()) }.toTypedArray()
    WorldLineJs(points, line.blocked, line.lock)
  }.toTypedArray()
  /** The connections besides the tree: each one's two ends ([from], [to] alternately). */
  val connections: Array<Int> = layout.connections.flatMap { listOf(it.from, it.to) }.toTypedArray()
  /** Each node's key, what it is pinned by. */
  val keys: Array<String> = keyList.toTypedArray()

  /** What its colours mean, with how many of its locations are in each state; the regions not reached, if any. */
  val legend: Array<LegendItemJs> = run {
    val counts = map.regions.flatMap { it.locations }.groupingBy { locationState(it, missing, available) }.eachCount()
    val states = listOf(LocationState.CHECKED, LocationState.OPEN, LocationState.AVAILABLE).map { state ->
      val n = counts[state] ?: 0
      LegendItemJs(t.dialogs.worldStateName(state), n, t.number(n), PaintJs(worldPaint(state)))
    }
    val n = map.blocked.size
    val blocked = if (n == 0) emptyList() else listOf(
      LegendItemJs(t.dialogs.mapBlocked, n, t.number(n), PaintJs(MapPaint("muted")), lock = true),
    )
    (states + blocked).toTypedArray()
  }

  /** What is at [x], [y]: the innermost panel there; `null`: none. */
  fun at(x: Double, y: Double): Int? = layout.at(x.toFloat(), y.toFloat())

  /** The location of [node] whose dot is at [x], [y]; `null`: none. */
  fun dotAt(node: Int, x: Double, y: Double): Int? = layout.nodes.getOrNull(node)?.dotAt(x.toFloat(), y.toFloat())

  /** [node]'s lines of the tree (indices of [lines]). */
  fun treeLinesOf(node: Int): Array<Int> = layout.treeLinesOf(node).toTypedArray()

  /** What [node] connects to besides the tree. */
  fun connectionsOf(node: Int): Array<Int> = layout.connectionsOf(node).toTypedArray()

  /** The curve of a connection from [from] to [to]: start, two control points, end (`x, y` each). */
  fun curve(from: Int, to: Int): Array<Double> =
    connectionCurveOf(layout.nodes[from].rect, layout.nodes[to].rect)
      .flatMap { listOf(it.x.toDouble(), it.y.toDouble()) }.toTypedArray()

  /** The nodes [pins] pin. */
  fun pinned(pins: Array<String>): Array<Int> = pinnedNodes(keyList, pins.toSet()).toTypedArray()

  /** The [pins] still on this map. */
  fun keptPins(pins: Array<String>): Array<String> = keptPinsOf(pins.toSet(), keyList).toTypedArray()

  /** The pins after a click on [clicked] (`null`: empty space), [add] with Ctrl or Command. */
  fun clickPins(pins: Array<String>, clicked: Int?, add: Boolean): Array<String> =
    clickPinsOf(pins.toSet(), clicked?.let { keyList.getOrNull(it) }, add).toTypedArray()

  /** The note of [node], or of its location [location]'s dot; its states the current ones. */
  fun note(node: Int, location: Int?): WorldNoteJs {
    val n = layout.nodes[node]
    val d = t.dialogs
    if (n.lock) {
      return WorldNoteJs(
        n.opens.toTypedArray(), d.mapOpensWith(n.opens.size > 1), "", null, false, null,
        connectionsLine(n.connections, location),
      )
    }
    val name = location?.let { n.locations.getOrNull(it) }
    val state = location?.let { nodes[node].states.getOrNull(it) }?.let { LocationState.valueOf(it) }
    val detail = when (state) {
      null -> d.mapRegion(n.locations.count { it !in missing }, n.locations.size)
      LocationState.CHECKED ->
        found[name]?.let { d.mapFound(it.item, it.to) } ?: d.worldStateName(LocationState.CHECKED)
      else -> d.worldStateName(state)
    }
    return WorldNoteJs(
      emptyArray(), null, name ?: n.name, detail, state == LocationState.AVAILABLE,
      if (n.blocked) d.mapBlocked else null, connectionsLine(n.connections, location),
    )
  }

  private fun connectionsLine(count: Int, location: Int?): String? =
    if (location == null && count > 0) t.dialogs.mapConnections(count) else null
}

/** [detail]'s generated map; `null`: none known (no map, or one without regions). */
fun worldMap(detail: PlayerDetailJs, t: TextsJs): WorldMapJs? =
  detail.d.map?.takeIf { it.regions.isNotEmpty() }?.let { WorldMapJs(it, detail.d, t.texts) }

/** A press at [pressX], [pressY] released at [releaseX], [releaseY] (px on the page): a click, not a drag. */
fun mapClick(pressX: Double, pressY: Double, releaseX: Double, releaseY: Double): Boolean =
  mapClickOf(MapPoint(pressX.toFloat(), pressY.toFloat()), MapPoint(releaseX.toFloat(), releaseY.toFloat()))

// The pack's item grid

/** The item grid's measures (PackItemMeasures, ItemGridMeasures). */
class ItemGridMeasuresJs internal constructor() {
  val surfacePad: Double = ItemGridMeasures.SURFACE_PAD.toDouble()
  val scrollRoom: Double = ItemGridMeasures.SCROLL_ROOM.toDouble()
  val belowShare: Double = ItemGridMeasures.BELOW_SHARE.toDouble()
  val mostPanel: Double = ItemGridMeasures.MOST_PANEL.toDouble()
  val mostBeside: Double = ItemGridMeasures.MOST_BESIDE.toDouble()
  val groupHeader: Double = PackItemMeasures.GROUP_HEADER.toDouble()
  val tabStrip: Double = PackItemMeasures.TAB_STRIP.toDouble()
  val textFont: Double = PackItemMeasures.TEXT_FONT.toDouble()
}

fun itemGridMeasures(): ItemGridMeasuresJs = ItemGridMeasuresJs()

/** A rectangle in the pack's pixels; an image in it shows [shownWidth] by [shownHeight] of itself (fractions). */
class ItemRectJs internal constructor(
  val x: Double,
  val y: Double,
  val width: Double,
  val height: Double,
  val shownWidth: Double,
  val shownHeight: Double,
) {
  internal val r: PackRect get() = PackRect(
    x.toFloat(), y.toFloat(), width.toFloat(), height.toFloat(), shownWidth.toFloat(), shownHeight.toFloat(),
  )
}

private fun PackRect.itemRectJs() = ItemRectJs(
  x.toDouble(), y.toDouble(), width.toDouble(), height.toDouble(), shownWidth.toDouble(), shownHeight.toDouble(),
)

/** A node placed in its parent: its corner from the parent's, and the node. */
class PlacedNodeJs internal constructor(val x: Double, val y: Double, val node: ItemNodeJs)

/** An item cell of a grid or item node: its item's index, its corner in the node and its size. */
class GridCellJs internal constructor(
  val item: Int,
  val x: Double,
  val y: Double,
  val width: Double,
  val height: Double,
)

/** A node of an item layout (shared's `PackItemNode`) with what `:shared` works out of it. */
class ItemNodeJs internal constructor(internal val node: PackItemNode) {
  /** `ROW`, `COLUMN`, `GROUP`, `TABS`, `GRID`, `ITEM`, `TEXT`. */
  val kind: String = node.kind.name
  private val size = packNodeSize(node)
  private val box = packContentRect(node)
  val width: Double = size.width.toDouble()
  val height: Double = size.height.toDouble()
  val boxX: Double = box.x.toDouble()
  val boxY: Double = box.y.toDouble()
  val boxWidth: Double = box.width.toDouble()
  val boxHeight: Double = box.height.toDouble()
  val title: String = node.title.orEmpty()
  val imageH: Int = node.imageH
  val imageV: Int = node.imageV
  /** A tabs node's tabs' titles (a tab without one: its number). */
  val tabs: Array<String> = if (node.kind != PackNodeKind.TABS) emptyArray() else
    node.children.mapIndexed { i, tab -> tab.title?.takeIf { it.isNotBlank() } ?: "${i + 1}" }.toTypedArray()
  /** Its item cells (a grid's, an item's). */
  val cells: Array<GridCellJs> = packCellsOf(node).map {
    GridCellJs(it.item, it.x.toDouble(), it.y.toDouble(), it.width.toDouble(), it.height.toDouble())
  }.toTypedArray()

  /** Its children where they lie, of tabs only the tab [tab]. */
  fun children(tab: Int): Array<PlacedNodeJs> = packChildrenOf(node, tab).map {
    PlacedNodeJs(it.x.toDouble(), it.y.toDouble(), ItemNodeJs(it.node))
  }.toTypedArray()
}

/** An image of a cell: its sprite's [key], its colour matrix (20 numbers, `null`: as it is), an [overlay] or not. */
class LayerJs internal constructor(val key: String, val matrix: Array<Double>?, val overlay: Boolean)

/** An item image on a sheet: the sheet's index, where it is on it (pixels) and its own size. */
class SpriteJs internal constructor(
  val sheet: Int,
  val x: Int,
  val y: Int,
  val width: Int,
  val height: Int,
  val fullWidth: Int,
  val fullHeight: Int,
)

/** What a cell shows now (shared's `PackCell`); colours as CSS. */
class CellJs internal constructor(
  val layers: Array<LayerJs>,
  val text: String,
  val textColour: String,
  val textAlign: Int,
  val textSize: Int,
  val textBackground: String?,
  val name: String,
  internal val imageWidth: Int,
  internal val imageHeight: Int,
)

/** A pack's item grid: its layouts, its items' images, and what each cell shows now. */
class PackItemsJs internal constructor(internal val items: PackItems) {
  val hasCompact: Boolean = items.compact != null
  val hasAll: Boolean = items.all != null
  /** Its sheets' paths, from the origin, by index. */
  val sheets: Array<String> = items.sheets.map { originPath(it.file) }.toTypedArray()

  /** The layout shown: the compact one ([compact]) or all of the main one, the other where it has one alone. */
  fun root(compact: Boolean): ItemNodeJs? = itemRoot(items, compact)?.let(::ItemNodeJs)

  /** Its column beside the large map in [width]; and whether it goes there in [width] by [height]. */
  fun columnWidth(compact: Boolean, width: Double): Double =
    itemsColumnWidth(items, compact, width.toFloat()).toDouble()
  fun besideMap(compact: Boolean, width: Double, height: Double): Boolean =
    itemsBesideMap(items, compact, width.toFloat(), height.toFloat())

  /** The image of [key]; `null`: none. */
  fun sprite(key: String): SpriteJs? = items.sprites[key]?.let {
    SpriteJs(it.sheet, it.x, it.y, it.width, it.height, it.fullWidth, it.fullHeight)
  }

  /** What the cell of item [item] shows with [states]; `null`: nothing known of it (an empty cell). */
  fun cell(item: Int, states: ItemStatesJs?): CellJs? =
    packCellOf(item, items, states?.states.orEmpty())?.let { c ->
      CellJs(
        c.layers.map { l ->
          LayerJs(l.key, l.matrix?.map { it.toDouble() }?.toTypedArray(), l.overlay)
        }.toTypedArray(),
        c.text, packCssColour(c.textColour), c.textAlign, c.textSize, c.textBackground?.let(::packCssColour), c.name,
        c.imageWidth, c.imageHeight,
      )
    }

  /** Where [cell]'s image lies in a cell [width] by [height] (aligned by its node's [alignH], [alignV]). */
  fun imageRect(cell: CellJs, width: Double, height: Double, alignH: Int, alignV: Int): ItemRectJs {
    val shown = net.eratiem.randogeddon.shared.web.PackCell(
      cell.layers.map { net.eratiem.randogeddon.shared.web.PackLayer(it.key, null, it.overlay) },
      imageWidth = cell.imageWidth, imageHeight = cell.imageHeight,
    )
    return packCellImageRect(width.toFloat(), height.toFloat(), shown, items.sprites, alignH, alignV).itemRectJs()
  }

  /** Where the overlay [overlay] lies over the base image [base] (its key) drawn into [rect]; `null`: not known. */
  fun overlayRect(rect: ItemRectJs, base: String, overlay: String): ItemRectJs? {
    val baseSprite = items.sprites[base] ?: return null
    val sprite = items.sprites[overlay] ?: return null
    return packOverlayRect(rect.r, baseSprite, sprite).itemRectJs()
  }

  /** The note of item [item]'s cell: its name now and, for a count, how many; `null`: no name. */
  fun note(item: Int, states: ItemStatesJs?, t: TextsJs): ItemNoteJs? {
    val known = states?.states.orEmpty()
    val entry = items.items.getOrNull(item) ?: return null
    val name = packCellOf(item, items, known)?.name ?: entry.name
    if (name.isEmpty()) return null
    // A badged item counts as its base does (its text is the base's)
    val counted = items.items.getOrNull(entry.base) ?: entry
    val count = known[counted.code]?.takeIf { it.count != 0 || counted.type == "consumable" }?.count
    return ItemNoteJs(name, count?.let { t.texts.dialogs.itemCount(it, counted.max) })
  }
}

/** An item's note on the grid: its name, and how many (of how many) where it counts. */
class ItemNoteJs internal constructor(val name: String, val count: String?)

/** The scale (px a pack pixel) that fits a node [width] wide into [available], at most [most]. */
fun itemFitScale(width: Double, available: Double, most: Double): Double =
  packFitScaleOf(width.toFloat(), available.toFloat(), most.toFloat()).toDouble()

/**
 * The item grid's line (shared's `itemsLine`): the last answer's [status] by name (`null`: none), [itemsAt] when the
 * items known ([itemsKnown]) were reported, [now] the clock; `null`: no line.
 */
fun itemsLine(
  t: TextsJs,
  itemsLive: Boolean,
  itemsKnown: Boolean,
  itemsAt: Double?,
  answered: Boolean,
  status: String?,
  now: Double,
): String? =
  t.texts.itemsLineOf(itemsLive, itemsKnown, itemsAt?.toLong(), answered, statusOf(status), now.toLong())
