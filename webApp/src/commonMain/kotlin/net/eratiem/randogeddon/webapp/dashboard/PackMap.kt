package net.eratiem.randogeddon.webapp.dashboard

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackMapView
import net.eratiem.randogeddon.shared.PackPlace
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.SentItemView
import net.eratiem.randogeddon.shared.SlotPackMap
import net.eratiem.randogeddon.shared.i18n.DialogTexts
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.shared.web.LocationFilter
import net.eratiem.randogeddon.shared.web.LocationState
import net.eratiem.randogeddon.shared.web.MapColouring
import net.eratiem.randogeddon.shared.web.MapLogic
import net.eratiem.randogeddon.shared.web.MapView
import net.eratiem.randogeddon.shared.web.SlotMapView
import net.eratiem.randogeddon.shared.web.StateCounts
import net.eratiem.randogeddon.shared.web.ViewLine
import net.eratiem.randogeddon.shared.web.ViewLineKind
import net.eratiem.randogeddon.shared.web.checkState
import net.eratiem.randogeddon.shared.web.countStates
import net.eratiem.randogeddon.shared.web.firstMap
import net.eratiem.randogeddon.shared.web.fitView
import net.eratiem.randogeddon.shared.web.itemGridWith
import net.eratiem.randogeddon.shared.web.followMap
import net.eratiem.randogeddon.shared.web.keepInFrame
import net.eratiem.randogeddon.shared.web.keptLogic
import net.eratiem.randogeddon.shared.web.keptUntil
import net.eratiem.randogeddon.shared.web.leastZoom
import net.eratiem.randogeddon.shared.web.legendStates
import net.eratiem.randogeddon.shared.web.mapColouring
import net.eratiem.randogeddon.shared.web.mapCounts
import net.eratiem.randogeddon.shared.web.mapViewSetting
import net.eratiem.randogeddon.shared.web.mostZoom
import net.eratiem.randogeddon.shared.web.noteChecks
import net.eratiem.randogeddon.shared.web.panBy
import net.eratiem.randogeddon.shared.web.panelFrameHeight
import net.eratiem.randogeddon.shared.web.placeAt
import net.eratiem.randogeddon.shared.web.placeTitle
import net.eratiem.randogeddon.shared.web.shownChecks
import net.eratiem.randogeddon.shared.web.squareBorder
import net.eratiem.randogeddon.shared.web.squareEdge
import net.eratiem.randogeddon.shared.web.squareParts
import net.eratiem.randogeddon.shared.web.storedMapView
import net.eratiem.randogeddon.shared.web.viewLine
import net.eratiem.randogeddon.shared.web.wheelZoom
import net.eratiem.randogeddon.shared.web.zoomAt
import net.eratiem.randogeddon.shared.web.zoomIn
import net.eratiem.randogeddon.shared.web.zoomOut
import net.eratiem.randogeddon.webapp.api.PackAnswer
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.manage.FIELD_HEIGHT
import net.eratiem.randogeddon.webapp.ui.Check
import net.eratiem.randogeddon.webapp.ui.Dot
import net.eratiem.randogeddon.webapp.ui.FoldRow
import net.eratiem.randogeddon.webapp.ui.Icon
import net.eratiem.randogeddon.webapp.ui.IconButton
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.Palette
import net.eratiem.randogeddon.webapp.ui.Tip
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.WindowedColumn
import net.eratiem.randogeddon.webapp.ui.card
import net.eratiem.randogeddon.webapp.ui.focusRing
import net.eratiem.randogeddon.webapp.ui.hand
import net.eratiem.randogeddon.webapp.ui.scrolling



/** The squares' outlines, the same on every image (none of the theme's colours, which a map's could match). */
private val SQUARE_DARK = Color(0xE6000000)
private val SQUARE_LIGHT = Color(0xF2FFFFFF)

/**
 * An open check where nothing says whether it can be reached (the pack's view before the pack ever reported): neither
 * the available green nor the blocked red; the same on every image and theme.
 */
private val OPEN_NEUTRAL = Color(0xFF7D8796)

/** How strongly the pack's last known states are drawn (squares and the legend's dots): clearly fainter than live ones. */
private const val LAST_KNOWN_ALPHA = 0.45f

/** The map's view chosen (since 0.24.12); before it, the map and the logic were chosen apart (read once, then gone). */
private const val MAP_VIEW_KEY = "ap-map-view"
private const val OLD_MAP_SOURCE_KEY = "ap-map-source"
private const val OLD_MAP_LOGIC_KEY = "ap-map-logic"
private const val MAP_FOLLOW_KEY = "ap-map-follow"
private const val MAP_AUTO_FIT_KEY = "ap-map-autofit"
private const val MAP_ITEMS_KEY = "ap-map-items"
private const val MAP_LINKS_KEY = "ap-map-links"
private const val ITEMS_LAYOUT_KEY = "ap-items-layout"

/** A small segmented control's least height (the filter in the map's top strip). */
private val SEGMENT_SMALL = 26.dp

/**
 * What a slot's Map tab shows: its view ([SlotMapView]: the pack's logic, by default, where its game has a tracker pack
 * with maps); whether the pack's map shown follows the one the pack shows (on, by default) and whether it is kept whole
 * in its frame (auto-fit, on by default); where the pack has an item grid, whether it shows beside the large map (on,
 * by default) and which of its layouts it shows (the compact one, by default); whether the generated map draws all its
 * connections besides the tree at once (off, by default). Remembered in this browser, one choice of each for all slots.
 */
internal object MapSource {
  var view: SlotMapView by mutableStateOf(
    storedMapView(
      Platform.loadSetting(MAP_VIEW_KEY), Platform.loadSetting(OLD_MAP_SOURCE_KEY), Platform.loadSetting(OLD_MAP_LOGIC_KEY),
    ),
  )
    private set

  /** One of the pack's views is chosen (its game's map, where it has one): the pack's logic is asked for. */
  val game: Boolean get() = view != SlotMapView.GENERATED
  var follow: Boolean by mutableStateOf(Platform.loadSetting(MAP_FOLLOW_KEY) != "off")
    private set
  var autoFit: Boolean by mutableStateOf(Platform.loadSetting(MAP_AUTO_FIT_KEY) != "off")
    private set
  var items: Boolean by mutableStateOf(Platform.loadSetting(MAP_ITEMS_KEY) != "off")
    private set
  var compactItems: Boolean by mutableStateOf(Platform.loadSetting(ITEMS_LAYOUT_KEY) != "all")
    private set
  var links: Boolean by mutableStateOf(Platform.loadSetting(MAP_LINKS_KEY) == "on")
    private set

  fun chooseView(view: SlotMapView) {
    this.view = view
    Platform.saveSetting(MAP_VIEW_KEY, mapViewSetting(view))
    // The settings before the views stand for a view only while none is kept: once one is chosen they are gone
    Platform.saveSetting(OLD_MAP_SOURCE_KEY, null)
    Platform.saveSetting(OLD_MAP_LOGIC_KEY, null)
  }

  fun chooseFollow(on: Boolean) {
    follow = on
    Platform.saveSetting(MAP_FOLLOW_KEY, if (on) null else "off")
  }

  fun chooseAutoFit(on: Boolean) {
    autoFit = on
    Platform.saveSetting(MAP_AUTO_FIT_KEY, if (on) null else "off")
  }

  fun chooseItems(on: Boolean) {
    items = on
    Platform.saveSetting(MAP_ITEMS_KEY, if (on) null else "off")
  }

  fun chooseItemsLayout(compact: Boolean) {
    compactItems = compact
    Platform.saveSetting(ITEMS_LAYOUT_KEY, if (compact) null else "all")
  }

  fun chooseLinks(on: Boolean) {
    links = on
    Platform.saveSetting(MAP_LINKS_KEY, if (on) "on" else null)
  }

  /**
   * Back to the defaults, the pack's logic's view, followed, fitted, the items beside it in their compact layout, the
   * generated map's connections besides the tree only where asked for (without a login).
   */
  fun reset() {
    view = SlotMapView.PACK_LOGIC
    follow = true
    autoFit = true
    items = true
    compactItems = true
    links = false
    Platform.saveSetting(MAP_LINKS_KEY, null)
    Platform.saveSetting(MAP_ITEMS_KEY, null)
    Platform.saveSetting(ITEMS_LAYOUT_KEY, null)
    Platform.saveSetting(MAP_AUTO_FIT_KEY, null)
    Platform.saveSetting(MAP_VIEW_KEY, null)
    Platform.saveSetting(OLD_MAP_SOURCE_KEY, null)
    Platform.saveSetting(OLD_MAP_LOGIC_KEY, null)
    Platform.saveSetting(MAP_FOLLOW_KEY, null)
  }
}

/**
 * What a slot's map keeps while its panel is open, for the panel and the map over the window alike: the pack's answer
 * (`null`: not asked yet), the pack's own logic's last answer (`null`: none, or not asked yet) and the one the map shows
 * ([mapLogic]), the map chosen (`null`: the first one shown, [firstMap]), the filter, each map's zoom (none: as wide as
 * the view) and whether the checks not on the maps are unfolded; for the pack's item grid its items' last states, its
 * sheets and its tabs chosen.
 */
@Stable
internal class SlotMapState {
  var pack by mutableStateOf<PackAnswer?>(null)
  var logic by mutableStateOf<PackLogic?>(null)
    private set

  /**
   * The pack's logic the map shows: the last answer, but PopTracker's last running one for a few seconds after it came
   * while the answers since aren't running ([keptLogic]), so one failed answer between two doesn't turn the map.
   */
  var mapLogic by mutableStateOf<PackLogic?>(null)
    private set

  /** PopTracker's last running answer, and when it came (epoch ms). */
  private var running: PackLogic? = null
  private var runningAt = 0L

  /** When the map stops showing the running answer it keeps (epoch ms, [settle] then); `null`: none is kept. */
  val runningKeptUntil: Long? get() = keptUntil(logic, running, runningAt)

  /** An answer of the pack's logic came (or failed) since the panel opened: the item grid's line can say why it is empty. */
  var answered by mutableStateOf(false)
    private set

  /**
   * The item grid's states as they came last with some items in them ([PackLogic.items]), and when PopTracker reported
   * them ([PackLogic.itemsAt]): kept through answers without any (a failure, a status without them, an empty map while
   * PopTracker hasn't reported its items yet). `null`: none known.
   */
  var items by mutableStateOf<Map<String, PackItemState>?>(null)
    private set
  var itemsAt by mutableStateOf<Long?>(null)
    private set

  /** The last answer had the items as PopTracker has them now (running, with items): no line about them. */
  var itemsLive by mutableStateOf(false)
    private set

  /** The item grid's sheets, decoded, by their path: kept while the panel is open (the images' cache may drop them). */
  val sheets = mutableStateMapOf<String, ImageBitmap>()

  /** The tab chosen in each tabs node of the item grid, by the node's path in its layout's tree (none: the first). */
  val itemTabs = mutableStateMapOf<String, Int>()

  /** The pack's logic answered running or starting once: the Follow toggle shows from then on. */
  var logicSeen by mutableStateOf(false)
    private set

  /** The pack's map followed last ([followMap]); not drawn, so no state. */
  var followed: String? = null
  var chosen by mutableStateOf<Int?>(null)
  var filter by mutableStateOf(LocationFilter.ALL)
  /** The generated map's pinned panels, by their keys (`mapKeys`): their connections besides the tree stay shown. */
  var pins by mutableStateOf<Set<String>>(emptySet())
  /** Each map's view zoomed or moved by hand (none: fitted to its frame). */
  val views = mutableStateMapOf<Int, MapView>()
  var unplacedOpen by mutableStateOf(false)

  /** The pack's logic's answer, as it came (`null`: none, a 404 or a failure). */
  fun take(answer: PackLogic?) {
    logic = answer
    answered = true
    if (answer?.status == PackLogicStatus.RUNNING) {
      running = answer
      runningAt = Platform.now()
    }
    settle()
    val fresh = answer?.items?.takeIf { it.isNotEmpty() }
    if (fresh != null) {
      items = fresh
      itemsAt = answer?.itemsAt
    }
    itemsLive = fresh != null && answer?.status == PackLogicStatus.RUNNING
    val status = answer?.status ?: return
    if (status == PackLogicStatus.RUNNING || status == PackLogicStatus.STARTING) logicSeen = true
  }

  /** [mapLogic] as of now: a running answer kept is let go once its time is up. */
  fun settle() {
    mapLogic = keptLogic(logic, running, runningAt, Platform.now())
  }
}

/**
 * The maps' images, decoded, for as long as the page is open: the last few used (the least recently used goes first,
 * also while they are many pixels together: a big map is a hundred MB decoded). One image asked for twice at once
 * (the panel and the window) is fetched once; a fetch goes on when its view closes, and is kept.
 */
internal object MapImages {
  private const val MOST = 6
  private const val MOST_PIXELS = 64_000_000L

  /** In the order used, the least recent first. */
  private val kept = LinkedHashMap<String, ImageBitmap>()
  private val loading = mutableMapOf<String, Deferred<ImageBitmap?>>()
  private val scope = MainScope()

  /** The image of [path] if it is decoded already. */
  fun cached(path: String): ImageBitmap? = kept.remove(path)?.also { kept[path] = it }

  /** The image of [path], fetched and decoded unless it is kept; `null`: it can't be had, or doesn't decode. */
  suspend fun load(path: String): ImageBitmap? {
    cached(path)?.let { return it }
    val running = loading.getOrPut(path) {
      scope.async {
        val image = Platform.bytes(path)?.let { Platform.decodeImage(it) }
        loading.remove(path)
        if (image != null) keep(path, image)
        image
      }
    }
    return running.await()
  }

  private fun keep(path: String, image: ImageBitmap) {
    kept.remove(path)
    kept[path] = image
    // The newest stays, however large it is
    while (kept.size > 1 && (kept.size > MOST || kept.values.sumOf { it.width.toLong() * it.height } > MOST_PIXELS)) {
      kept.remove(kept.keys.first())
    }
  }
}

/**
 * A check's colour on the game's map: available now (reachable) in the colour of our map, open (not reachable) in red
 * (it stays seen on a colourful image), checked fainter; by the pack's logic a sequence break in the palette's yellow
 * (its keys' colour: its warning colour is an orange close to the red in several themes), one to inspect in blue.
 */
private fun Palette.packColour(state: LocationState): Color = when (state) {
  LocationState.AVAILABLE -> ok
  LocationState.OPEN -> trap
  LocationState.CHECKED -> muted
  LocationState.SEQUENCE_BREAK -> key
  LocationState.INSPECT -> inspectColour
}

/**
 * A check's colour by the [logic] of the view ([packColour]): open in a neutral colour where nothing is known of the
 * pack's logic; the pack's last known states (all but checked) muted.
 */
private fun Palette.stateColour(state: LocationState, logic: MapLogic): Color {
  val colour = if (state == LocationState.OPEN && logic == MapLogic.NONE) OPEN_NEUTRAL else packColour(state)
  return if (logic.muted && state != LocationState.CHECKED) colour.copy(alpha = colour.alpha * LAST_KNOWN_ALPHA) else colour
}

/** Blue for a check to inspect: the useful items' colour, unless that is a green (the N64 theme's), then its progression's blue. */
private val Palette.inspectColour: Color get() = if (useful.green > useful.blue) progression else useful

/** A state's name in the legend: by the pack's logic (live or last known) open is "not reachable". */
private fun DialogTexts.stateName(state: LocationState, logic: MapLogic): String = when (state) {
  LocationState.CHECKED -> mapChecked
  LocationState.OPEN -> if (logic.packs) mapBlocked else mapOpen
  LocationState.AVAILABLE -> mapAvailable
  LocationState.SEQUENCE_BREAK -> mapSequenceBreak
  LocationState.INSPECT -> mapInspect
}

/** The word after a check in a note, for the pack's states that are neither plain reachable nor not reachable. */
private fun DialogTexts.noteWord(state: LocationState): String? = when (state) {
  LocationState.SEQUENCE_BREAK -> mapSequenceBreakNote
  LocationState.INSPECT -> mapInspectNote
  else -> null
}

/** The line under the map's frame ([viewLine]) in words. */
private fun DialogTexts.lineText(line: ViewLine): String = when (line.kind) {
  ViewLineKind.GENERATED -> mapLineGenerated
  ViewLineKind.MIXED -> mapLineMixed
  ViewLineKind.PACK_LIVE -> mapLinePackLive
  ViewLineKind.PACK_LAST_KNOWN -> mapLastKnown(mapPackWhy(line.status, line.answered))
  ViewLineKind.PACK_NOT_KNOWN -> mapNotKnown(mapPackWhy(line.status, line.answered))
  ViewLineKind.SLOT_LOCKED -> mapSlotLocked
}

/**
 * A slot's *Map* tab: its three views ([SlotMapView], the browser's choice, [MapSource.view]) as the tabs of the map's
 * frame where its game has a tracker pack with maps; else the generated map alone in the same frame. Where the pack has
 * an item grid ([hasItemGrid]), it is with the pack's two views, not with the generated map ([itemGridWith]): below the
 * map in the panel; over the window
 * beside it on the right where there is more room across than down and the layout shown is large enough there
 * ([itemsBesideMap]), else below it, shown or hidden by a button in the map's bar ([MapSource.items]). [state]: what both
 * of its places (the panel, the window) share.
 */
@Composable
internal fun SlotMap(
  detail: PlayerDetail,
  missing: Set<String>,
  available: Set<String>,
  state: SlotMapState,
  size: MapSize,
  onSize: (MapSize) -> Unit,
) {
  val found = (state.pack as? PackAnswer.Found)?.map
  val pack = found?.takeIf { it.maps.isNotEmpty() }
  // The pack's item grid with the pack's views only ([itemGridWith]); its button over the window likewise
  val items = found?.items?.takeIf { hasItemGrid(it) && itemGridWith(MapSource.view, pack != null) }
  val large = size != MapSize.PANEL
  // At the end of the views' row after the size buttons: over the window the items' button
  val itemsButton = large && items != null
  val map: @Composable () -> Unit = { SlotMapViews(detail, pack, missing, available, state, size, onSize, itemsButton) }
  when {
    items == null -> map()
    // In the panel below the map, across its width
    !large -> Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(16.dp)) {
      map()
      PackItemGrid(items, state, ItemGridMost.PANEL, Modifier.fillMaxWidth())
    }
    !MapSource.items -> map()
    else -> BoxWithConstraints(Modifier.fillMaxSize()) {
      // Read here: the Row's and Column's own scopes below don't give the box's constraints
      val areaWidth = maxWidth
      val areaHeight = maxHeight
      if (itemsBesideMap(items, areaWidth, areaHeight)) {
        // Beside the map: as wide as the grid needs (within bounds), scrolled down where it is taller
        Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
          Box(Modifier.weight(1f).fillMaxHeight()) { map() }
          Column(Modifier.width(itemsColumnWidth(items, areaWidth)).fillMaxHeight().scrolling()) {
            PackItemGrid(items, state, ItemGridMost.BESIDE, Modifier.fillMaxWidth().padding(end = ITEMS_SCROLL_ROOM))
          }
        }
      } else {
        // Below the map (higher than wide, or a layout too wide for the column): across the width, a part of the
        // height at most, scrolled down where it is taller
        Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
          Box(Modifier.weight(1f).fillMaxWidth()) { map() }
          Column(Modifier.fillMaxWidth().heightIn(max = areaHeight * ITEMS_BELOW_SHARE).scrolling()) {
            PackItemGrid(items, state, ItemGridMost.BESIDE, Modifier.fillMaxWidth().padding(end = ITEMS_SCROLL_ROOM))
          }
        }
      }
    }
  }
}

/**
 * The view chosen in the map's frame: the generated map where it is chosen or the slot's game has no pack's map
 * ([pack] `null`), else the pack's maps coloured as the view says ([mapColouring]); while the pack's maps are asked
 * for, nothing else in their place. [itemsButton]: the item grid's button after the size buttons.
 */
@Composable
private fun SlotMapViews(
  detail: PlayerDetail,
  pack: SlotPackMap?,
  missing: Set<String>,
  available: Set<String>,
  state: SlotMapState,
  size: MapSize,
  onSize: (MapSize) -> Unit,
  itemsButton: Boolean,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val large = size != MapSize.PANEL
  val tail: @Composable () -> Unit = {
    SizeButtons(size, onSize)
    if (itemsButton) ItemsButton()
  }
  // A running answer kept over a failed one is let go once its time is up, also without another answer
  val until = state.runningKeptUntil
  LaunchedEffect(until) {
    if (until == null) return@LaunchedEffect
    delay((until - Platform.now()).coerceAtLeast(0L))
    state.settle()
  }
  val chosen = MapSource.view
  when {
    // The game's map first: while it is asked for, nothing else in its place
    pack == null && chosen != SlotMapView.GENERATED && state.pack == null ->
      MapViewFrame(null, chosen, large, tail) { Txt(t.dialogs.loading, size = 13.sp, color = p.muted, modifier = Modifier.padding(12.dp)) }
    pack == null || chosen == SlotMapView.GENERATED -> {
      val line = viewLine(SlotMapView.GENERATED, MapLogic.OURS, state.logic?.status, state.answered)
      GeneratedView(
        detail.map?.takeIf { it.regions.isNotEmpty() }, if (pack != null) SlotMapView.entries else null, t.dialogs.lineText(line),
        missing, available, detail.sentItems, state, large, tail,
      )
    }
    else -> {
      val packAvailable = remember(detail.packAvailableLocations) { detail.packAvailableLocations?.toSet() }
      val colouring = remember(chosen, available, packAvailable, state.mapLogic) {
        mapColouring(chosen, available, packAvailable, state.mapLogic)
      }
      val line = viewLine(chosen, colouring.logic, state.logic?.status, state.answered)
      PackView(pack, chosen, colouring, t.dialogs.lineText(line), missing, detail.sentItems, state, large, tail)
    }
  }
}

/** The large map's button that shows or hides the pack's item grid with it: filled while it is shown. */
@Composable
private fun ItemsButton() {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val on = MapSource.items
  Tip(t.dialogs.itemsToggle) {
    IconButton(
      { MapSource.chooseItems(!on) }, Icon.GRID, Modifier.size(30.dp),
      tint = if (on) p.onBrand else p.muted, background = if (on) p.accent else null,
    )
  }
}

/** Two (or a few) ways side by side in one frame, the one in use ([value]) filled. */
@Composable
internal fun Segments(options: List<Pair<Boolean, String>>, value: Boolean, onChange: (Boolean) -> Unit) {
  SegmentedChoice(options, value, onChange)
}

/** A few ways side by side in one frame, the one in use ([value]) filled; [small]: lower and narrower (the map's strip). */
@Composable
internal fun <T> SegmentedChoice(options: List<Pair<T, String>>, value: T, onChange: (T) -> Unit, small: Boolean = false) {
  val p = LocalPalette.current
  val shape = RoundedCornerShape(if (small) 8.dp else 10.dp)
  Row(Modifier.clip(shape).background(p.accent.copy(alpha = 0.1f))) {
    for ((option, label) in options) {
      val active = option == value
      Txt(
        label, size = if (small) 12.sp else 13.sp, weight = FontWeight.SemiBold, maxLines = 1,
        color = if (active) p.onBrand else p.accent,
        modifier = Modifier.heightIn(min = if (small) SEGMENT_SMALL else FIELD_HEIGHT).focusRing(shape).clip(shape)
          .background(if (active) p.accent else Color.Transparent)
          .hand().selectable(active, role = Role.Tab) { if (!active) onChange(option) }
          .padding(horizontal = if (small) 9.dp else 12.dp, vertical = if (small) 5.dp else 8.dp),
      )
    }
  }
}

/** A step larger (its panel, the window, full screen) and a step back. */
@Composable
internal fun SizeButtons(size: MapSize, onSize: (MapSize) -> Unit) {
  val t = LocalTexts.current
  if (size != MapSize.FULL_SCREEN) {
    Tip(if (size == MapSize.PANEL) t.dialogs.mapToWindow else t.dialogs.mapToFullScreen) {
      IconButton({ onSize(MapSize.entries[size.ordinal + 1]) }, Icon.EXPAND, Modifier.size(30.dp))
    }
  }
  if (size != MapSize.PANEL) Tip(t.dialogs.mapSmaller) { IconButton({ onSize(MapSize.entries[size.ordinal - 1]) }, Icon.SHRINK, Modifier.size(30.dp)) }
}

/** Where a map's image is: on its way, decoded, or not to be had (none, or it didn't load or decode). */
private sealed interface MapImage {
  data object Loading : MapImage
  data class Shown(val image: ImageBitmap) : MapImage
  data object Missing : MapImage
}

/**
 * The game's maps from its tracker pack in the map's frame, coloured as [view] says ([colouring]): in the top strip the
 * pack's maps to pick from where it has several (each with how many of its checks are available now by the view's
 * logic; chips, or a dropdown where they don't fit), the Follow toggle once the pack's logic was seen, and the filter;
 * the map's image with a square for each place, split by its checks' states; in the foot what the colours mean with
 * this map's counts; under it [line], then the slot's checks on none of the maps.
 */
@Composable
private fun PackView(
  pack: SlotPackMap,
  view: SlotMapView,
  colouring: MapColouring,
  line: String,
  missing: Set<String>,
  sent: List<SentItemView>,
  state: SlotMapState,
  large: Boolean,
  tail: @Composable () -> Unit,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val available = colouring.available
  val used = colouring.pack
  val counts = remember(pack, missing, colouring) { pack.maps.map { mapCounts(it, missing, available, used) } }
  // The first shown is fixed once: a map doesn't change under the viewer when its last available check is done
  LaunchedEffect(pack) { if (state.chosen == null) state.chosen = firstMap(pack.maps, missing, available, used) }
  val index = (state.chosen ?: firstMap(pack.maps, missing, available, used)).coerceIn(0, pack.maps.lastIndex)
  // Following the pack: a map it moves on to is shown (with that map's own zoom); one picked by hand stays until then
  val packMap = state.logic?.map
  LaunchedEffect(pack, packMap, MapSource.follow) {
    val current = pack.maps[index].name
    val next = followMap(state.followed, packMap, MapSource.follow, current)
    state.followed = next.followed
    if (next.show != current) pack.maps.indexOfFirst { it.name == next.show }.takeIf { it >= 0 }?.let { state.chosen = it }
  }
  val map = pack.maps[index]
  val path = map.image
  var image by remember(path) { mutableStateOf(path?.let { MapImages.cached(it) }?.let { MapImage.Shown(it) } ?: if (path == null) MapImage.Missing else MapImage.Loading) }
  LaunchedEffect(path) {
    if (path != null && image == MapImage.Loading) image = MapImages.load(path)?.let { MapImage.Shown(it) } ?: MapImage.Missing
  }
  // Each place's checks by state, worked out once for the checks known (also what decides whether a filter shows it)
  val places = remember(map, missing, colouring) { map.places.map { countStates(it.checks, missing, available, used) } }
  val shown = { i: Int -> places[i].shownBy(state.filter) }
  // Auto-fit: another map shown starts fitted (one zoomed by hand before goes back to its fit too)
  LaunchedEffect(index) { if (MapSource.autoFit) state.views.keys.removeAll { it != index } }

  // The pack's maps, each with what is available on it now
  val labels = pack.maps.mapIndexed { i, m ->
    val now = counts[i].available
    if (now > 0) "${m.name} (${t.number(now)})" else m.name
  }
  val follow: (@Composable () -> Unit)? = if (state.logicSeen) ({
    Tip(t.dialogs.mapFollowTip) { Check(t.dialogs.mapFollow, MapSource.follow) { MapSource.chooseFollow(it) } }
  }) else null
  val strip: @Composable () -> Unit = {
    StripRow(labels, index, { state.chosen = it }, follow) { FilterChoice(state.filter) { state.filter = it } }
  }
  // What the colours mean, with how many of this map's checks there are
  val foot: @Composable () -> Unit = {
    val mapCounts = counts[index]
    LegendRow {
      legendStates(mapCounts, colouring.logic).forEach { s ->
        LegendItem(t.dialogs.stateName(s, colouring.logic), mapCounts[s]) { Dot(p.stateColour(s, colouring.logic), 9.dp) }
      }
    }
  }
  val below: @Composable () -> Unit = { UnplacedChecks(pack.unplaced, missing, colouring, sent, state, large) }
  MapViewFrame(SlotMapView.entries, view, large, tail, strip, foot, line, below) {
    BoxWithConstraints(if (large) Modifier.fillMaxSize() else Modifier.fillMaxWidth()) {
      val viewWidth = maxWidth.value
      val width = map.width ?: (image as? MapImage.Shown)?.image?.width
      val height = map.height ?: (image as? MapImage.Shown)?.image?.height
      val shownImage = image
      if (shownImage == MapImage.Missing || width == null || height == null) {
        // No image: what it would show, as a list
        Column((if (large) Modifier.fillMaxSize().scrolling() else Modifier.fillMaxWidth()).padding(12.dp)) {
          Txt(t.dialogs.mapImageMissing, size = 13.sp, color = p.muted, modifier = Modifier.padding(bottom = 6.dp))
          val listed = map.places.indices.filter(shown)
          WindowedColumn(listed) { i -> PlaceRow(map.places[i], missing, colouring, sent) }
        }
      } else {
        // In the panel as tall as the image at its width (within bounds), over the window all there is
        MapFrame(
          if (large) Modifier.fillMaxSize() else Modifier.fillMaxWidth().height(panelFrameHeight(viewWidth, width, height).dp),
          state, index, width, height,
          over = { if (shownImage == MapImage.Loading) Txt(t.dialogs.loading, size = 13.sp, color = p.muted, modifier = Modifier.padding(12.dp)) },
        ) { scale ->
          PackPicture(map, (shownImage as? MapImage.Shown)?.image, width, height, scale, places, state.filter, missing, colouring, sent)
        }
      }
    }
  }
}

/**
 * The frame's view onto a map's image ([imageWidth] by [imageHeight] pixels; [picture] draws it at a scale): the whole
 * image in it while auto-fit is on and it isn't zoomed or moved by hand ([SlotMapState.views]), else as it was left
 * (with auto-fit off, a change of the frame's size leaves the view as it was), kept on the frame. The wheel and a pinch
 * zoom at the pointer, a drag moves it, a double click shows it whole; a bar in its corner zooms, shows it whole and
 * switches auto-fit. [over]: above the image (e.g. that it loads).
 */
@Composable
private fun MapFrame(
  modifier: Modifier,
  state: SlotMapState,
  index: Int,
  imageWidth: Int,
  imageHeight: Int,
  over: @Composable BoxScope.() -> Unit,
  picture: @Composable (Float) -> Unit,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val density = LocalDensity.current.density
  // The frame's size (dp) once laid out
  var frame by remember { mutableStateOf(Size.Zero) }
  val fitted = fitView(frame.width, frame.height, imageWidth, imageHeight)
  val manual = state.views[index]
  val view = manual?.let { keepInFrame(it, frame.width, frame.height, imageWidth, imageHeight) } ?: fitted
  val current by rememberUpdatedState(view)
  fun least() = leastZoom(fitView(frame.width, frame.height, imageWidth, imageHeight).scale)
  fun most() = mostZoom(fitView(frame.width, frame.height, imageWidth, imageHeight).scale)
  fun show(next: MapView) { if (next != current) state.views[index] = next }
  fun zoomTo(scale: Float, atX: Float = frame.width / 2, atY: Float = frame.height / 2) =
    show(zoomAt(current, scale, atX, atY, frame.width, frame.height, imageWidth, imageHeight))
  fun whole() { state.views.remove(index) }

  Box(
    // The image moved or zoomed beyond the frame stays inside it (not over its strips)
    modifier.clipToBounds()
      .onSizeChanged {
        // Auto-fit off: the view stays as it was shown before the frame changed
        if (!MapSource.autoFit && state.views[index] == null && frame != Size.Zero) state.views[index] = fitView(frame.width, frame.height, imageWidth, imageHeight)
        frame = Size(it.width / density, it.height / density)
      }
      .pointerInput(index) { detectTapGestures(onDoubleTap = { whole() }) }
      .pointerInput(index, imageWidth, imageHeight) {
        detectTransformGestures { centroid, pan, zoom, _ ->
          var next = current
          if (zoom != 1f) {
            val scale = (next.scale * zoom).coerceIn(min(least(), next.scale), max(most(), next.scale))
            next = zoomAt(next, scale, centroid.x / density, centroid.y / density, frame.width, frame.height, imageWidth, imageHeight)
          }
          if (pan != Offset.Zero) next = panBy(next, pan.x / density, pan.y / density, frame.width, frame.height, imageWidth, imageHeight)
          show(next)
        }
      }
      .pointerInput(index, imageWidth, imageHeight) {
        awaitPointerEventScope {
          while (true) {
            val event = awaitPointerEvent()
            if (event.type != PointerEventType.Scroll) continue
            val change = event.changes.firstOrNull() ?: continue
            zoomTo(wheelZoom(current.scale, change.scrollDelta.y, least(), most()), change.position.x / density, change.position.y / density)
            event.changes.forEach { it.consume() }
          }
        }
      },
  ) {
    if (frame != Size.Zero) {
      Box(
        Modifier.offset { IntOffset((view.x * density).roundToInt(), (view.y * density).roundToInt()) }
          .wrapContentSize(Alignment.TopStart, unbounded = true),
      ) { picture(view.scale) }
    }
    over()
    // The view's bar: smaller, larger, the whole map, and auto-fit (filled while it holds this view)
    val bar = RoundedCornerShape(10.dp)
    Row(
      Modifier.align(Alignment.BottomEnd).padding(8.dp).card(p, bar).padding(3.dp),
      horizontalArrangement = Arrangement.spacedBy(2.dp),
      verticalAlignment = Alignment.CenterVertically,
    ) {
      Tip(t.dialogs.mapZoomOut) { IconButton({ zoomTo(zoomOut(view.scale, least())) }, Icon.ZOOM_OUT, Modifier.size(30.dp), background = p.panel) }
      Tip(t.dialogs.mapZoomIn) { IconButton({ zoomTo(zoomIn(view.scale, most())) }, Icon.ZOOM_IN, Modifier.size(30.dp), background = p.panel) }
      Tip(t.dialogs.mapFit) {
        IconButton({ whole() }, Icon.ZOOM_FIT, Modifier.size(30.dp), tint = if (manual == null) p.muted else null, background = p.panel)
      }
      Box(Modifier.padding(horizontal = 2.dp).width(1.dp).height(20.dp).background(p.border))
      val fitting = MapSource.autoFit && manual == null
      Tip(t.dialogs.mapAutoFit) {
        IconButton(
          {
            when {
              fitting -> MapSource.chooseAutoFit(false)
              MapSource.autoFit -> whole()
              else -> { MapSource.chooseAutoFit(true); state.views.clear() }
            }
          },
          Icon.AUTO_FIT, Modifier.size(30.dp), tint = if (fitting) p.onBrand else p.muted, background = if (fitting) p.accent else p.panel,
        )
      }
    }
  }
}

/**
 * The image at [scale] (dp an image pixel) with a square for each place [filter] shows, and the note of the one under
 * the pointer (or tapped): drawn on one canvas, the note beside it. The image and the squares are drawn again only when
 * they change; the pointer moves only the note and the hovered square's ring. [colouring]: how the view colours the
 * checks (the pack's last known muted).
 */
@Composable
private fun PackPicture(
  map: PackMapView,
  image: ImageBitmap?,
  width: Int,
  height: Int,
  scale: Float,
  places: List<StateCounts>,
  filter: LocationFilter,
  missing: Set<String>,
  colouring: MapColouring,
  sent: List<SentItemView>,
) {
  val p = LocalPalette.current
  val logic = colouring.logic
  val shownW = width * scale
  val shownH = height * scale
  var hovered by remember(map, filter) { mutableStateOf<Int?>(null) }
  var pointer by remember(map) { mutableStateOf(Offset.Zero) }
  Box(Modifier.size(shownW.dp, shownH.dp)) {
    Canvas(Modifier.size(shownW.dp, shownH.dp)) {
      val d = density
      if (image != null) {
        drawImage(
          image, IntOffset.Zero, IntSize(image.width, image.height), IntOffset.Zero,
          IntSize(ceil(size.width).toInt(), ceil(size.height).toInt()), filterQuality = FilterQuality.Medium,
        )
      }
      val border = squareBorder(map, scale) * d
      // Around each square a dark line (as far out as the pack's border, a dp and a half at least), inside it a light
      // one: seen on a dark map and a light one alike. Within, its parts: available, sequence break, inspect, open,
      // checked (fainter)
      val outer = max(border, 1.5f * d)
      val inner = 1f * d
      map.places.forEachIndexed { i, place ->
        val counts = places[i]
        if (!counts.shownBy(filter)) return@forEachIndexed
        val edge = squareEdge(place, map, scale) * d
        val left = place.x * scale * d - edge / 2
        val top = place.y * scale * d - edge / 2
        drawRect(SQUARE_DARK, Offset(left - outer, top - outer), Size(edge + 2 * outer, edge + 2 * outer))
        drawRect(SQUARE_LIGHT, Offset(left, top), Size(edge, edge))
        val inside = edge - 2 * inner
        for (part in squareParts(counts, inside)) {
          val colour = p.stateColour(part.state, logic).let { if (part.state == LocationState.CHECKED) it.copy(alpha = 0.55f) else it }
          drawRect(colour, Offset(left + inner + part.from, top + inner), Size(part.to - part.from, inside))
        }
      }
    }
    // The hovered square's ring, on its own canvas: the pointer doesn't draw the image again
    Canvas(Modifier.size(shownW.dp, shownH.dp)) {
      val i = hovered ?: return@Canvas
      val place = map.places.getOrNull(i) ?: return@Canvas
      val d = density
      val reach = squareEdge(place, map, scale) * d / 2 + max(squareBorder(map, scale) * d, 1.5f * d) + 2f * d
      val centre = Offset(place.x * scale * d, place.y * scale * d)
      drawRect(SQUARE_LIGHT, Offset(centre.x - reach, centre.y - reach), Size(2 * reach, 2 * reach), style = Stroke(2f * d))
      drawRect(SQUARE_DARK, Offset(centre.x - reach - 2f * d, centre.y - reach - 2f * d), Size(2 * reach + 4f * d, 2 * reach + 4f * d), style = Stroke(1f * d))
    }
    // Over it, what follows the pointer: the square it is on
    Box(
      Modifier.size(shownW.dp, shownH.dp).pointerInput(map, scale, places, filter) {
        awaitPointerEventScope {
          while (true) {
            val event = awaitPointerEvent()
            if (event.type == PointerEventType.Exit) { hovered = null; continue }
            val at = event.changes.firstOrNull()?.position ?: continue
            val x = at.x / density
            val y = at.y / density
            pointer = Offset(x, y)
            val next = placeAt(map, x, y, scale) { places[it].shownBy(filter) }
            if (next != hovered) hovered = next
          }
        }
      },
    )
    hovered?.let { i ->
      val place = map.places.getOrNull(i) ?: return@let
      // Beside the pointer, kept inside the image: below it, or above it where it doesn't fit below
      Column(
        Modifier.layout { measurable, constraints ->
          val note = measurable.measure(constraints)
          val noteWidth = note.width / density
          val noteHeight = note.height / density
          val x = (pointer.x + 14f).coerceAtMost(shownW - noteWidth).coerceAtLeast(4f)
          val below = pointer.y + 14f
          val above = pointer.y - 14f - noteHeight
          val y = when {
            below + noteHeight <= shownH -> below
            above >= 0f -> above
            else -> (shownH - noteHeight).coerceAtLeast(0f)
          }
          layout(note.width, note.height) { note.place((x * density).toInt(), (y * density).toInt()) }
        }
          .widthIn(max = 300.dp).clip(RoundedCornerShape(8.dp)).background(p.panel).border(1.dp, p.border, RoundedCornerShape(8.dp))
          .padding(horizontal = 10.dp, vertical = 6.dp),
      ) {
        PlaceText(place, missing, colouring, sent, short = true)
      }
    }
  }
}

/**
 * A place's name (its area above it, muted; a place without a name is called by its area's last part), then its checks
 * one a line (none the pack hides), each with a dot in its state's colour; a checked one says what it held. [short]: a
 * note, a dozen checks at the most and how many more, and a word after a check that is a sequence break or to inspect.
 */
@Composable
private fun PlaceText(
  place: PackPlace,
  missing: Set<String>,
  colouring: MapColouring,
  sent: List<SentItemView>,
  short: Boolean,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val found = remember(sent) { sent.associateBy { it.location } }
  val title = placeTitle(place)
  if (title.area.isNotEmpty()) Txt(title.area, size = 11.5.sp, color = p.muted)
  Txt(title.name, size = 12.5.sp, weight = FontWeight.SemiBold)
  val listed = shownChecks(place.checks, missing, colouring.available, colouring.pack)
  val (checks, more) = if (short) noteChecks(listed) else listed to 0
  for (check in checks) {
    val state = checkState(check, missing, colouring.available, colouring.pack) ?: continue
    CheckLine(check, state, colouring.logic, found[check], if (short) t.dialogs.noteWord(state) else null)
  }
  if (more > 0) Txt(t.dialogs.mapMore(more), size = 12.sp, color = p.muted)
}

/**
 * A check with a dot in its [state]'s colour by the view's [logic] (and [word] after it, muted); a checked one with
 * what it held and for whom, where that is known.
 */
@Composable
private fun CheckLine(check: String, state: LocationState, logic: MapLogic, found: SentItemView?, word: String? = null) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    Box(Modifier.padding(top = 5.dp)) { Dot(p.stateColour(state, logic), 7.dp) }
    Column {
      if (word == null) Txt(check, size = 12.sp, color = if (state == LocationState.CHECKED) p.muted else p.text)
      else Txt(buildAnnotatedString {
        append(check)
        withStyle(SpanStyle(color = p.muted)) { append(" · $word") }
      }, size = 12.sp)
      if (state == LocationState.CHECKED && found != null) Txt(t.dialogs.mapFound(found.item, found.to), size = 11.5.sp, color = p.muted)
    }
  }
}

/** A place in the list of a map without its image. */
@Composable
private fun PlaceRow(place: PackPlace, missing: Set<String>, colouring: MapColouring, sent: List<SentItemView>) {
  Column(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
    PlaceText(place, missing, colouring, sent, short = false)
  }
}

/**
 * The slot's checks no place on the game's maps stands for (none the pack hides): a folded line with how many (and how
 * many of them are available now by the view's logic); unfolded, each with its state. Nothing where there are none.
 */
@Composable
private fun UnplacedChecks(
  unplaced: List<String>,
  missing: Set<String>,
  colouring: MapColouring,
  sent: List<SentItemView>,
  state: SlotMapState,
  large: Boolean,
) {
  val available = colouring.available
  val pack = colouring.pack
  val listed = remember(unplaced, missing, colouring) { shownChecks(unplaced, missing, available, pack) }
  if (listed.isEmpty()) return
  val t = LocalTexts.current
  val counts = remember(listed, missing, colouring) { countStates(listed, missing, available, pack) }
  val found = remember(sent) { sent.associateBy { it.location } }
  FoldRow(state.unplacedOpen, { state.unplacedOpen = !state.unplacedOpen }, narrow = true) {
    Txt(t.dialogs.mapUnplaced(listed.size, counts.available), size = 13.sp, modifier = Modifier.weight(1f))
  }
  if (state.unplacedOpen) {
    // Over the window the image keeps the room: the list scrolls below it
    Column(
      (if (large) Modifier.heightIn(max = 220.dp).scrolling() else Modifier).fillMaxWidth().padding(horizontal = 12.dp),
      verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
      WindowedColumn(listed) { check ->
        checkState(check, missing, available, pack)?.let { CheckLine(check, it, colouring.logic, found[check]) }
      }
    }
  }
}
