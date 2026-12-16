package net.eratiem.randogeddon.shared.web

import kotlin.math.max
import net.eratiem.randogeddon.shared.PackItemNode
import net.eratiem.randogeddon.shared.PackItems
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.ThemeColors
import net.eratiem.randogeddon.shared.i18n.DialogTexts
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.ago

// A slot's maps as the old web app draws them (webApp's dashboard/PackMap.kt, MapViewFrame.kt, WorldMap.kt and
// PackItemGrid.kt), what of it isn't drawing: the states' colours and names, the views' names and the line under the
// frame, what the browser keeps of the maps, when the pack's logic is asked for, where a note goes, how the frame's
// top strip and the views' tabs fit, and where the pack's item grid goes with the large map. Copied from webApp/ for
// the new web app (0.25.6), so both draw by the same rules; tested on the JVM.

/** How large the map is shown: in its panel, over the whole window, or with the page in full screen. */
enum class MapSize { PANEL, WINDOW, FULL_SCREEN }

/** A step larger (its panel, the window, full screen); full screen stays. */
fun MapSize.larger(): MapSize = MapSize.entries[minOf(ordinal + 1, MapSize.entries.lastIndex)]

/** A step back; the panel stays. */
fun MapSize.smaller(): MapSize = MapSize.entries[maxOf(ordinal - 1, 0)]

/**
 * A colour of the maps: [colour] a palette's colour by its name in ThemeColors (`ok`), or a fixed one as `#rrggbb`,
 * drawn at [alpha] (of 1).
 */
data class MapPaint(val colour: String, val alpha: Float = 1f)

/** The pack's map's fixed colours: none of the theme's, which a map's image could match. */
object MapPaints {
  /** The squares' outlines, the same on every image: a dark line around, a light one inside. */
  val SQUARE_DARK = MapPaint("#000000", 0xE6 / 255f)
  val SQUARE_LIGHT = MapPaint("#ffffff", 0xF2 / 255f)

  /**
   * An open check where nothing says whether it can be reached (the pack's view before the pack ever reported):
   * neither the available green nor the blocked red; the same on every image and theme.
   */
  val OPEN_NEUTRAL = MapPaint("#7d8796")

  /** How strongly the pack's last known states are drawn (squares and the legend's dots): clearly fainter than live. */
  const val LAST_KNOWN_ALPHA = 0.45f

  /** A checked part of a square: fainter. */
  const val CHECKED_ALPHA = 0.55f
}

/**
 * Blue for a check to inspect: [palette]'s useful items' colour, unless that is a green (the N64 theme's), then its
 * progression's blue. Its name in ThemeColors.
 */
fun inspectColour(palette: ThemeColors): String =
  if (((palette.useful shr 8) and 0xFF) > (palette.useful and 0xFF)) "progression" else "useful"

/**
 * A check's colour on the game's map: available now (reachable) in the colour of our map, open (not reachable) in red
 * (it stays seen on a colourful image), checked fainter; by the pack's logic a sequence break in the palette's yellow
 * (its keys' colour: its warning colour is an orange close to the red in several themes), one to inspect in blue
 * ([inspect], [inspectColour]).
 */
fun packColour(state: LocationState, inspect: String): String = when (state) {
  LocationState.AVAILABLE -> "ok"
  LocationState.OPEN -> "trap"
  LocationState.CHECKED -> "muted"
  LocationState.SEQUENCE_BREAK -> "key"
  LocationState.INSPECT -> inspect
}

/**
 * A check's colour by the [logic] of the view ([packColour]): open in a neutral colour where nothing is known of the
 * pack's logic; the pack's last known states (all but checked) muted.
 */
fun statePaint(state: LocationState, logic: MapLogic, inspect: String): MapPaint {
  val paint = if (state == LocationState.OPEN && logic == MapLogic.NONE) MapPaints.OPEN_NEUTRAL
  else MapPaint(packColour(state, inspect))
  return if (logic.muted && state != LocationState.CHECKED) {
    paint.copy(alpha = paint.alpha * MapPaints.LAST_KNOWN_ALPHA)
  } else paint
}

/** A part of a square in [state]: as [statePaint], a checked one fainter. */
fun squarePaint(state: LocationState, logic: MapLogic, inspect: String): MapPaint =
  statePaint(state, logic, inspect).let {
    if (state == LocationState.CHECKED) it.copy(alpha = MapPaints.CHECKED_ALPHA) else it
  }

/** A location's colour on the generated map and its legend: checked muted, open the text's faintly, available green. */
fun worldPaint(state: LocationState): MapPaint = when (state) {
  LocationState.CHECKED -> MapPaint("muted")
  LocationState.AVAILABLE -> MapPaint("ok")
  else -> MapPaint("text", 0.45f)
}

/** A state's name in the pack's map's legend: by the pack's logic (live or last known) open is "not reachable". */
fun DialogTexts.stateName(state: LocationState, logic: MapLogic): String = when (state) {
  LocationState.CHECKED -> mapChecked
  LocationState.OPEN -> if (logic.packs) mapBlocked else mapOpen
  LocationState.AVAILABLE -> mapAvailable
  LocationState.SEQUENCE_BREAK -> mapSequenceBreak
  LocationState.INSPECT -> mapInspect
}

/** A state's name on the generated map (its legend, its note): checked, open, available now. */
fun DialogTexts.worldStateName(state: LocationState): String = when (state) {
  LocationState.CHECKED -> mapChecked
  LocationState.AVAILABLE -> mapAvailable
  else -> mapOpen
}

/** The word after a check in a note, for the pack's states that are neither plain reachable nor not reachable. */
fun DialogTexts.noteWord(state: LocationState): String? = when (state) {
  LocationState.SEQUENCE_BREAK -> mapSequenceBreakNote
  LocationState.INSPECT -> mapInspectNote
  else -> null
}

/** The line under the map's frame ([viewLine]) in words. */
fun DialogTexts.lineText(line: ViewLine): String = when (line.kind) {
  ViewLineKind.GENERATED -> mapLineGenerated
  ViewLineKind.MIXED -> mapLineMixed
  ViewLineKind.PACK_LIVE -> mapLinePackLive
  ViewLineKind.PACK_LAST_KNOWN -> mapLastKnown(mapPackWhy(line.status, line.answered))
  ViewLineKind.PACK_NOT_KNOWN -> mapNotKnown(mapPackWhy(line.status, line.answered))
  ViewLineKind.SLOT_LOCKED -> mapSlotLocked
}

/** A view's name on its tab. */
fun DialogTexts.viewName(view: SlotMapView): String = when (view) {
  SlotMapView.GENERATED -> mapGenerated
  SlotMapView.MIXED -> mapMixed
  SlotMapView.PACK_LOGIC -> mapPackView
}

/** What a view is: its tab's tip. */
fun DialogTexts.viewTip(view: SlotMapView): String = when (view) {
  SlotMapView.GENERATED -> mapGeneratedTip
  SlotMapView.MIXED -> mapMixedTip
  SlotMapView.PACK_LOGIC -> mapPackViewTip
}

/** The map's filter's choices: every check, the open ones, those available now. */
fun DialogTexts.filterName(filter: LocationFilter): String = when (filter) {
  LocationFilter.ALL -> mapAll
  LocationFilter.OPEN -> mapOpen
  LocationFilter.AVAILABLE -> mapAvailable
}

/** The keys of what the browser keeps of a slot's Map tab, the old web app's. */
object MapSettingKeys {
  /** The view chosen (since 0.24.12); before it, the map and the logic were chosen apart (read once, then gone). */
  const val VIEW = "ap-map-view"
  const val OLD_SOURCE = "ap-map-source"
  const val OLD_LOGIC = "ap-map-logic"
  const val FOLLOW = "ap-map-follow"
  const val AUTO_FIT = "ap-map-autofit"
  const val ITEMS = "ap-map-items"
  const val LINKS = "ap-map-links"
  const val ITEMS_LAYOUT = "ap-items-layout"
}

/**
 * What a slot's Map tab shows, one choice of each for all slots: its [view] (the pack's logic by default); whether the
 * pack's map shown [follow]s the one the pack shows and is kept whole in its frame ([autoFit]); where the pack has an
 * item grid, whether it shows beside the large map ([items]) and in its compact layout ([compactItems]); whether the
 * generated map draws all its connections besides the tree at once ([links]).
 */
data class MapChoices(
  val view: SlotMapView = SlotMapView.PACK_LOGIC,
  val follow: Boolean = true,
  val autoFit: Boolean = true,
  val items: Boolean = true,
  val compactItems: Boolean = true,
  val links: Boolean = false,
)

/** The choices as the browser keeps them, [setting] by its key ([MapSettingKeys]; `null`: none kept). */
fun mapChoices(setting: (String) -> String?): MapChoices = MapChoices(
  view = storedMapView(
    setting(MapSettingKeys.VIEW), setting(MapSettingKeys.OLD_SOURCE), setting(MapSettingKeys.OLD_LOGIC),
  ),
  follow = setting(MapSettingKeys.FOLLOW) != "off",
  autoFit = setting(MapSettingKeys.AUTO_FIT) != "off",
  items = setting(MapSettingKeys.ITEMS) != "off",
  compactItems = setting(MapSettingKeys.ITEMS_LAYOUT) != "all",
  links = setting(MapSettingKeys.LINKS) == "on",
)

/**
 * What the browser keeps for [choices], by key (`null`: removed, the default): read back by [mapChoices] as they are.
 * The two settings before the views go once a view is kept.
 */
fun mapChoiceSettings(choices: MapChoices): List<Pair<String, String?>> = listOf(
  MapSettingKeys.VIEW to mapViewSetting(choices.view),
  MapSettingKeys.OLD_SOURCE to null,
  MapSettingKeys.OLD_LOGIC to null,
  MapSettingKeys.FOLLOW to if (choices.follow) null else "off",
  MapSettingKeys.AUTO_FIT to if (choices.autoFit) null else "off",
  MapSettingKeys.ITEMS to if (choices.items) null else "off",
  MapSettingKeys.ITEMS_LAYOUT to if (choices.compactItems) null else "all",
  MapSettingKeys.LINKS to if (choices.links) "on" else null,
)

/**
 * Whether the pack's item grid shows: the pack has one ([hasGrid]) and the [view] has it with the pack's maps or
 * without them ([packMaps], [itemGridWith]); in the panel while its Map tab is shown ([mapTab]), over the window
 * unless hidden there ([itemsChosen]).
 */
fun gridShown(
  hasGrid: Boolean,
  view: SlotMapView,
  packMaps: Boolean,
  size: MapSize,
  mapTab: Boolean,
  itemsChosen: Boolean,
): Boolean =
  hasGrid && itemGridWith(view, packMaps) && if (size == MapSize.PANEL) mapTab else itemsChosen

/**
 * Whether the pack's own logic is asked for (every few seconds, [logicPollMs]): while the map is shown ([mapShown]),
 * the game's map in it (a view of the pack's maps, [packMaps]) or the pack's item grid ([gridShown]).
 */
fun logicAsked(mapShown: Boolean, view: SlotMapView, packMaps: Boolean, gridShown: Boolean): Boolean =
  mapShown && ((view != SlotMapView.GENERATED && packMaps) || gridShown)

/** How far a note keeps from the pointer, beside it and below or above it. */
const val NOTE_GAP = 14f

/**
 * Where a note [noteWidth] by [noteHeight] goes beside the pointer at [pointerX], [pointerY], all in one area's
 * coordinates: [NOTE_GAP] right of it, kept left of [right] and right of [least]; below it, or above it where it
 * doesn't fit below [bottom], else as low as it fits.
 */
fun notePlace(
  pointerX: Float,
  pointerY: Float,
  noteWidth: Float,
  noteHeight: Float,
  right: Float,
  bottom: Float,
  least: Float = 4f,
): MapPoint {
  val x = (pointerX + NOTE_GAP).coerceAtMost(right - noteWidth).coerceAtLeast(least)
  val below = pointerY + NOTE_GAP
  val above = pointerY - NOTE_GAP - noteHeight
  val y = when {
    below + noteHeight <= bottom -> below
    above >= 0f -> above
    else -> (bottom - noteHeight).coerceAtLeast(0f)
  }
  return MapPoint(x, y)
}

/** The frame's measures (MapViewFrame.kt's): between its parts, its chips' gap, the dropdown's least room. */
object MapFrameMeasures {
  const val PART_GAP = 8f
  const val TAB_GAP = 2f
  const val CHIP_GAP = 4f
  const val DROPDOWN_LEAST = 140f

  /** The dropdown's own padding and chevron beside its label. */
  const val DROPDOWN_SIDES = 40f
  const val DROPDOWN_LABEL_LEAST = 60f
}

/**
 * How the frame's top strip fits [most] across: [chips] the pack's maps as chips (else one dropdown [dropdownWidth]
 * wide at most, its label [dropdownLabel] at most), all on [oneLine] (else the filter goes on a second line).
 */
data class StripFit(
  val chips: Boolean,
  val oneLine: Boolean,
  val dropdownWidth: Float = 0f,
  val dropdownLabel: Float = 0f,
)

/**
 * The top strip in [most] across: the maps' chips [chipsWidth] wide together (their gaps in it; 0: none), what follows
 * them [afterWidth] (each part with the gap before it: Follow, the connections' button), the filter [endWidth] at the
 * end. The chips where they fit beside what follows them, else a dropdown: beside it all where it keeps
 * [MapFrameMeasures.DROPDOWN_LEAST] there, else with the filter on a line of its own.
 */
fun stripFit(most: Float, chipsWidth: Float, afterWidth: Float, endWidth: Float): StripFit {
  val gap = MapFrameMeasures.PART_GAP
  if (chipsWidth + afterWidth <= most) {
    return StripFit(chips = true, oneLine = chipsWidth + afterWidth + gap + endWidth <= most)
  }
  val beside = most - afterWidth - gap - endWidth
  val oneLine = beside >= MapFrameMeasures.DROPDOWN_LEAST
  val room = (if (oneLine) beside else most - afterWidth).coerceAtLeast(0f)
  val label = (room - MapFrameMeasures.DROPDOWN_SIDES).coerceAtLeast(MapFrameMeasures.DROPDOWN_LABEL_LEAST)
  return StripFit(chips = false, oneLine = oneLine, dropdownWidth = room, dropdownLabel = label)
}

/** Whether the views' tabs, [tabsWidth] at their own width, need less room at their sides beside [tailWidth]. */
fun viewTabsNarrow(tabsWidth: Float, tailWidth: Float, most: Float): Boolean =
  tabsWidth > 0f && tabsWidth + MapFrameMeasures.PART_GAP + tailWidth > most

/** The pack's item grid's measures with the map (PackItemGrid.kt's), in dp. */
object ItemGridMeasures {
  /** The room around the grid inside its surface, and beside it for a scroll bar where it scrolls. */
  const val SURFACE_PAD = 8f
  const val SCROLL_ROOM = 10f

  /** Below the large map, the grid takes this share of the height at most. */
  const val BELOW_SHARE = 0.4f

  /** Beside the large map: the grid's column at least, and never more than this share of the width. */
  const val BESIDE_LEAST = 260f
  const val BESIDE_SHARE = 0.4f

  /** The least scale the layout is drawn at beside the large map: a layout smaller there goes below the map. */
  const val BESIDE_LEAST_SCALE = 0.75f

  /** The largest scale (dp a pack pixel) the grid is drawn at: in the panel, and with the large map. */
  const val MOST_PANEL = 1.5f
  const val MOST_BESIDE = 1.25f
}

/** Whether a pack has an item grid: a layout with an item. */
fun hasItemGrid(items: PackItems?): Boolean = items != null && (items.compact != null || items.all != null)

/** The layout shown: the compact one ([compact]) or all of the main one, the other where the pack has only that. */
fun itemRoot(items: PackItems, compact: Boolean): PackItemNode? =
  if (compact) items.compact ?: items.all else items.all ?: items.compact

/**
 * The grid's column beside the large map, within the room [width] there is: as wide as the layout shown ([compact])
 * needs at the largest scale beside the map, [ItemGridMeasures.BESIDE_LEAST] at least, never more than
 * [ItemGridMeasures.BESIDE_SHARE] of [width].
 */
fun itemsColumnWidth(items: PackItems, compact: Boolean, width: Float): Float {
  val share = width * ItemGridMeasures.BESIDE_SHARE
  val root = itemRoot(items, compact) ?: return minOf(ItemGridMeasures.BESIDE_LEAST, share)
  val wanted = packNodeSize(root).width * ItemGridMeasures.MOST_BESIDE + ItemGridMeasures.SURFACE_PAD * 2 +
    ItemGridMeasures.SCROLL_ROOM
  return minOf(max(wanted, ItemGridMeasures.BESIDE_LEAST), share)
}

/**
 * Whether the grid goes beside the large map in an area [width] by [height]: where it is wider than high and the
 * layout shown ([compact]) is drawn at [ItemGridMeasures.BESIDE_LEAST_SCALE] at least in its column
 * ([itemsColumnWidth]); else it goes below the map, across the width, where a wide layout is drawn larger.
 */
fun itemsBesideMap(items: PackItems, compact: Boolean, width: Float, height: Float): Boolean {
  if (width <= height) return false
  val root = itemRoot(items, compact) ?: return true
  val inside = itemsColumnWidth(items, compact, width) - ItemGridMeasures.SURFACE_PAD * 2 -
    ItemGridMeasures.SCROLL_ROOM
  val scale = packFitScale(packNodeSize(root).width, inside, ItemGridMeasures.MOST_BESIDE)
  return scale >= ItemGridMeasures.BESIDE_LEAST_SCALE
}

/** The statuses the grid's line says as the map's logic line does: locked, busy, failed, not here, not reached. */
private val SAID_BY_LOGIC_LINE = setOf(
  PackLogicStatus.SLOT_LOCKED, PackLogicStatus.BUSY, PackLogicStatus.FAILED, PackLogicStatus.NO_POPTRACKER,
  PackLogicStatus.GATEWAY_UNAVAILABLE,
)

/**
 * The item grid's line: nothing while the items are PopTracker's now ([itemsLive]); as it last saw them and when
 * ([itemsAt], to [now]), where they are known from before ([itemsKnown]); else why nothing is known (the slot still
 * locked, PopTracker starting, busy, failed, not on this server or not reached, else not running with the game server
 * asleep), by the last answer's [status] (`null`: none, as with the game server asleep). Nothing before the first
 * answer ([answered]).
 */
fun Texts.itemsLine(
  itemsLive: Boolean,
  itemsKnown: Boolean,
  itemsAt: Long?,
  answered: Boolean,
  status: PackLogicStatus?,
  now: Long,
): String? {
  val shown = status ?: PackLogicStatus.SERVER_NOT_RUNNING
  return when {
    itemsLive -> null
    itemsKnown -> dialogs.itemsLastKnown(ago(itemsAt ?: now, now))
    !answered -> null
    shown == PackLogicStatus.STARTING || shown == PackLogicStatus.RUNNING -> dialogs.itemsStarting
    shown in SAID_BY_LOGIC_LINE -> dialogs.mapPackLogic(shown)
    else -> dialogs.itemsNotKnown
  }
}
