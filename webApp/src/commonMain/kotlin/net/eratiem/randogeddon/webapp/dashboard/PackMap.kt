package net.eratiem.randogeddon.webapp.dashboard

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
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
import net.eratiem.randogeddon.shared.web.PackStates
import net.eratiem.randogeddon.shared.web.StateCounts
import net.eratiem.randogeddon.shared.web.checkState
import net.eratiem.randogeddon.shared.web.countStates
import net.eratiem.randogeddon.shared.web.firstMap
import net.eratiem.randogeddon.shared.web.fitScale
import net.eratiem.randogeddon.shared.web.followMap
import net.eratiem.randogeddon.shared.web.keepsLogicLine
import net.eratiem.randogeddon.shared.web.leastZoom
import net.eratiem.randogeddon.shared.web.legendStates
import net.eratiem.randogeddon.shared.web.logicLine
import net.eratiem.randogeddon.shared.web.mapCounts
import net.eratiem.randogeddon.shared.web.noteChecks
import net.eratiem.randogeddon.shared.web.packStates
import net.eratiem.randogeddon.shared.web.placeAt
import net.eratiem.randogeddon.shared.web.placeTitle
import net.eratiem.randogeddon.shared.web.shownChecks
import net.eratiem.randogeddon.shared.web.squareBorder
import net.eratiem.randogeddon.shared.web.squareEdge
import net.eratiem.randogeddon.shared.web.squareParts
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
import net.eratiem.randogeddon.webapp.ui.PageButton
import net.eratiem.randogeddon.webapp.ui.Paged
import net.eratiem.randogeddon.webapp.ui.Palette
import net.eratiem.randogeddon.webapp.ui.Select
import net.eratiem.randogeddon.webapp.ui.Tip
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.focusRing
import net.eratiem.randogeddon.webapp.ui.hand
import net.eratiem.randogeddon.webapp.ui.scrolling
import net.eratiem.randogeddon.webapp.ui.scrollingBoth

/** Left free beside the image for the bars that scroll it. */
private const val SCROLL_ROOM = 10f

/** The view onto the image in its panel at its tallest: a taller image scrolls in it. */
private const val PANEL_VIEW = 600f

/** The squares' outlines, the same on every image (none of the theme's colours, which a map's could match). */
private val SQUARE_DARK = Color(0xE6000000)
private val SQUARE_LIGHT = Color(0xF2FFFFFF)

private const val MAP_SOURCE_KEY = "ap-map-source"
private const val MAP_LOGIC_KEY = "ap-map-logic"
private const val MAP_FOLLOW_KEY = "ap-map-follow"

/** The space between the maps' buttons, and between them (or the dropdown) and the toggle after them. */
private val CHOICE_GAP = 6.dp

/**
 * Which map a slot's panel shows where its game has a tracker pack: the game's own (first, by default) or the one
 * generated from the logic; on the game's map, whose logic colours it where the pack's own runs (the pack's, by default,
 * or Randogeddon's), and whether the map shown follows the one the pack shows (on, by default). Remembered in this
 * browser, one choice of each for all slots.
 */
internal object MapSource {
  var game: Boolean by mutableStateOf(Platform.loadSetting(MAP_SOURCE_KEY) != "generated")
    private set
  var packLogic: Boolean by mutableStateOf(Platform.loadSetting(MAP_LOGIC_KEY) != "ours")
    private set
  var follow: Boolean by mutableStateOf(Platform.loadSetting(MAP_FOLLOW_KEY) != "off")
    private set

  fun choose(game: Boolean) {
    this.game = game
    Platform.saveSetting(MAP_SOURCE_KEY, if (game) null else "generated")
  }

  fun chooseLogic(pack: Boolean) {
    packLogic = pack
    Platform.saveSetting(MAP_LOGIC_KEY, if (pack) null else "ours")
  }

  fun chooseFollow(on: Boolean) {
    follow = on
    Platform.saveSetting(MAP_FOLLOW_KEY, if (on) null else "off")
  }

  /** Back to the defaults, the game's map by the pack's logic, followed (without a login). */
  fun reset() {
    game = true
    packLogic = true
    follow = true
    Platform.saveSetting(MAP_SOURCE_KEY, null)
    Platform.saveSetting(MAP_LOGIC_KEY, null)
    Platform.saveSetting(MAP_FOLLOW_KEY, null)
  }
}

/**
 * What a slot's map keeps while its panel is open, for the panel and the map over the window alike: the pack's answer
 * (`null`: not asked yet), the pack's own logic's last answer (`null`: none, or not asked yet), the map chosen (`null`:
 * the first one shown, [firstMap]), the filter, each map's zoom (none: as wide as the view) and whether the checks not
 * on the maps are unfolded.
 */
@Stable
internal class SlotMapState {
  var pack by mutableStateOf<PackAnswer?>(null)
  var logic by mutableStateOf<PackLogic?>(null)
    private set

  /** The pack's logic answered running or starting once: the Follow toggle shows from then on. */
  var logicSeen by mutableStateOf(false)
    private set

  /** It answered once with a status that can bring a line below the header ([keepsLogicLine]): the line keeps its room. */
  var logicLine by mutableStateOf(false)
    private set

  /** The pack's map followed last ([followMap]); not drawn, so no state. */
  var followed: String? = null
  var chosen by mutableStateOf<Int?>(null)
  var filter by mutableStateOf(LocationFilter.ALL)
  val zooms = mutableStateMapOf<Int, Float>()
  var unplacedOpen by mutableStateOf(false)

  /** The pack's logic's answer, as it came (`null`: none, a 404 or a failure). */
  fun take(answer: PackLogic?) {
    logic = answer
    val status = answer?.status ?: return
    if (status == PackLogicStatus.RUNNING || status == PackLogicStatus.STARTING) logicSeen = true
    if (keepsLogicLine(status)) logicLine = true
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

/** Blue for a check to inspect: the useful items' colour, unless that is a green (the N64 theme's), then its progression's blue. */
private val Palette.inspectColour: Color get() = if (useful.green > useful.blue) progression else useful

/** A state's name in the legend: by the pack's logic ([pack]) open is "not reachable". */
private fun DialogTexts.stateName(state: LocationState, pack: Boolean): String = when (state) {
  LocationState.CHECKED -> mapChecked
  LocationState.OPEN -> if (pack) mapBlocked else mapOpen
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

/**
 * A slot's *Map* tab: where its game has a tracker pack in use, a switch between the map generated from the logic and
 * the game's own maps (which show first; the choice is kept in the browser, [MapSource]); else the generated map as
 * before. [state]: what both of its places (the panel, the window) share.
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
  val p = LocalPalette.current
  val t = LocalTexts.current
  val generated = detail.map?.takeIf { it.regions.isNotEmpty() }
  val pack = (state.pack as? PackAnswer.Found)?.map?.takeIf { it.maps.isNotEmpty() }
  val switch: (@Composable () -> Unit)? = if (pack != null) ({ MapSwitch(MapSource.game, MapSource::choose) }) else null
  when {
    pack != null && MapSource.game -> PackMap(pack, missing, available, detail.sentItems, state, size, onSize, switch!!)
    // The game's map first: while it is asked for, nothing else in its place
    MapSource.game && state.pack == null -> Txt(t.dialogs.loading, size = 13.sp, color = p.muted)
    generated != null -> WorldMap(generated, missing, available, detail.sentItems, size, onSize, switch)
    else -> Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
      if (switch != null || size != MapSize.PANEL) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp), itemVerticalAlignment = Alignment.CenterVertically) {
          if (size != MapSize.PANEL) SizeButtons(size, onSize)
          switch?.invoke()
        }
      }
      Txt(t.dialogs.mapNone, size = 13.sp, color = p.muted)
    }
  }
}

/** The map's two ways, side by side in one frame: the generated map, the game's map ([game]). */
@Composable
private fun MapSwitch(game: Boolean, onChange: (Boolean) -> Unit) {
  val t = LocalTexts.current
  Segments(listOf(false to t.dialogs.mapGenerated, true to t.dialogs.mapGame), game, onChange)
}

/** The game's map's two logics, side by side in one frame: the pack's own ([pack]), Randogeddon's. */
@Composable
private fun LogicSwitch(pack: Boolean, onChange: (Boolean) -> Unit) {
  val t = LocalTexts.current
  Segments(listOf(true to t.dialogs.mapPackLogicOn, false to t.dialogs.mapOurLogic), pack, onChange)
}

/** Two (or a few) ways side by side in one frame, the one in use ([value]) filled. */
@Composable
private fun Segments(options: List<Pair<Boolean, String>>, value: Boolean, onChange: (Boolean) -> Unit) {
  val p = LocalPalette.current
  val shape = RoundedCornerShape(10.dp)
  Row(Modifier.clip(shape).background(p.accent.copy(alpha = 0.1f))) {
    for ((option, label) in options) {
      val active = option == value
      Txt(
        label, size = 13.sp, weight = FontWeight.SemiBold, maxLines = 1, color = if (active) p.onBrand else p.accent,
        modifier = Modifier.heightIn(min = FIELD_HEIGHT).focusRing(shape).clip(shape)
          .background(if (active) p.accent else Color.Transparent)
          .hand().selectable(active, role = Role.Tab) { if (!active) onChange(option) }
          .padding(horizontal = 12.dp, vertical = 8.dp),
      )
    }
  }
}

/** A step larger (its panel, the window, full screen) and a step back, as on the generated map. */
@Composable
private fun SizeButtons(size: MapSize, onSize: (MapSize) -> Unit) {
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
 * The game's maps from its tracker pack: its header (size, the switch, the logic's switch where the pack's own runs, the
 * filters, the zoom, what the colours mean), a line on the pack's logic once it can say something, the pack's maps to
 * pick from where it has several (each with how many of its checks are available now; buttons, or a dropdown where they
 * don't fit in a line) with the Follow toggle, the map's image with a square for each place, split by its checks' states,
 * and below it the slot's checks on none of the maps. Coloured by the pack's own logic where it runs and is chosen,
 * else by Randogeddon's.
 */
@Composable
private fun PackMap(
  pack: SlotPackMap,
  missing: Set<String>,
  available: Set<String>,
  sent: List<SentItemView>,
  state: SlotMapState,
  size: MapSize,
  onSize: (MapSize) -> Unit,
  switch: @Composable () -> Unit,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val large = size != MapSize.PANEL
  val running = remember(state.logic) { packStates(state.logic) }
  // The pack's logic where it runs and is chosen; else ours, as before
  val used = running?.takeIf { MapSource.packLogic }
  val counts = remember(pack, missing, available, used) { pack.maps.map { mapCounts(it, missing, available, used) } }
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
  val places = remember(map, missing, available, used) { map.places.map { countStates(it.checks, missing, available, used) } }
  val shown = { i: Int -> places[i].shownBy(state.filter) }

  BoxWithConstraints(if (large) Modifier.fillMaxSize() else Modifier.fillMaxWidth()) {
    val viewWidth = maxWidth.value
    val width = map.width ?: (image as? MapImage.Shown)?.image?.width
    val height = map.height ?: (image as? MapImage.Shown)?.image?.height
    val fit = fitScale(viewWidth - SCROLL_ROOM, width)
    val scale = state.zooms[index] ?: fit
    // The view's own size (dp) once laid out, for the zoom's least and its middle
    var view by remember { mutableStateOf(Size.Zero) }
    val across = remember(index) { ScrollState(0) }
    val down = remember(index) { ScrollState(0) }
    // A zoom keeps the view's middle where it was: its scroll is set once the image has its new size
    var middle by remember(index) { mutableStateOf<Offset?>(null) }
    LaunchedEffect(middle) {
      val at = middle ?: return@LaunchedEffect
      withFrameNanos { }
      across.scrollTo(at.x.roundToInt())
      down.scrollTo(at.y.roundToInt())
      middle = null
    }
    fun zoomTo(next: Float) {
      if (next == scale) return
      val ratio = next / scale
      val px = view.width
      val py = view.height
      middle = Offset((across.value + px / 2) * ratio - px / 2, (down.value + py / 2) * ratio - py / 2)
      state.zooms[index] = next
    }

    Column(if (large) Modifier.fillMaxSize() else Modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) {
      Column {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp), itemVerticalAlignment = Alignment.CenterVertically) {
          SizeButtons(size, onSize)
          switch()
          if (running != null) LogicSwitch(MapSource.packLogic, MapSource::chooseLogic)
          LocationFilter.entries.forEach { f ->
            val label = when (f) {
              LocationFilter.ALL -> t.dialogs.mapAll
              LocationFilter.OPEN -> t.dialogs.mapOpen
              LocationFilter.AVAILABLE -> t.dialogs.mapAvailable
            }
            PageButton(label, f == state.filter) { state.filter = f }
          }
          // Smaller, larger, as wide as the view: only over an image
          if (image is MapImage.Shown && width != null && height != null) {
            val pixels = LocalDensity.current.density
            val least = leastZoom(view.width / pixels, view.height / pixels, width, height)
            Tip(t.dialogs.mapZoomOut) { IconButton({ zoomTo(zoomOut(scale, min(least, fit))) }, Icon.ZOOM_OUT, Modifier.size(30.dp)) }
            Tip(t.dialogs.mapZoomIn) { IconButton({ zoomTo(zoomIn(scale)) }, Icon.ZOOM_IN, Modifier.size(30.dp)) }
            Tip(t.dialogs.mapFit) {
              IconButton({ if (state.zooms[index] != null) { zoomTo(fit); state.zooms.remove(index) } }, Icon.ZOOM_FIT, Modifier.size(30.dp))
            }
          }
          // What the colours mean, with how many of this map's checks there are
          val mapCounts = counts[index]
          legendStates(mapCounts, used != null).forEach { s ->
            Row(Modifier.padding(start = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
              Dot(p.packColour(s), 9.dp)
              Txt("${t.dialogs.stateName(s, used != null)} (${t.number(mapCounts[s])})", size = 12.sp, color = p.muted)
            }
          }
        }
        // The pack's logic in a line: why it isn't there, or that it is. Once it can say something, its room is kept
        // (empty while it says nothing), so the map doesn't move as its status changes between answers
        if (state.logicLine) {
          val line = logicLine(state.logic?.status, MapSource.packLogic)
          Txt(line?.let { t.dialogs.mapPackLogic(it) } ?: " ", size = 12.sp, color = p.muted, maxLines = 1, modifier = Modifier.padding(top = 6.dp))
        }
      }
      // The pack's maps, where it has more than one: each with what is available on it now
      if (pack.maps.size > 1) {
        val labels = pack.maps.mapIndexed { i, m ->
          val now = counts[i].available
          if (now > 0) "${m.name} (${t.number(now)})" else m.name
        }
        MapChoice(labels, index, { state.chosen = it }) {
          if (state.logicSeen) {
            Tip(t.dialogs.mapFollowTip) { Check(t.dialogs.mapFollow, MapSource.follow) { MapSource.chooseFollow(it) } }
          }
        }
      }
      val shownImage = image
      if (shownImage == MapImage.Missing || width == null || height == null) {
        // No image: what it would show, as a list
        Column(if (large) Modifier.fillMaxWidth().weight(1f).scrolling() else Modifier.fillMaxWidth()) {
          Txt(t.dialogs.mapImageMissing, size = 13.sp, color = p.muted, modifier = Modifier.padding(bottom = 6.dp))
          val listed = map.places.indices.filter(shown)
          Paged(listed, 20, reset = state.filter to index) { i -> PlaceRow(map.places[i], missing, available, used, sent) }
        }
      } else {
        // A view onto the image (its panel's as tall as the image at its start, no taller than the panel's view: it
        // keeps that height while the image loads and when it is zoomed); larger than it, it scrolls
        val panelHeight = min(PANEL_VIEW, height * fit + SCROLL_ROOM)
        Box(
          (if (large) Modifier.fillMaxWidth().weight(1f) else Modifier.fillMaxWidth().height(panelHeight.dp))
            .onSizeChanged { view = Size(it.width.toFloat(), it.height.toFloat()) }
            .clip(RoundedCornerShape(12.dp)).background(p.panelAlt),
        ) {
          Box(Modifier.fillMaxSize().scrollingBoth(across, down)) {
            PackPicture(map, (shownImage as? MapImage.Shown)?.image, width, height, scale, places, state.filter, missing, available, used, sent)
          }
          if (shownImage == MapImage.Loading) Txt(t.dialogs.loading, size = 13.sp, color = p.muted, modifier = Modifier.padding(12.dp))
        }
      }
      UnplacedChecks(pack.unplaced, missing, available, used, sent, state, large)
    }
  }
}

/**
 * The pack's maps to pick from ([labels], [index] the one shown) and [after] them (the Follow toggle): a row of buttons
 * where they all fit in one line of the width there is beside it, else one dropdown. The buttons are measured at their
 * own widths before anything is placed (laid out, not shown, while they don't fit), so no frame shows the row and then
 * the dropdown.
 */
@Composable
private fun MapChoice(labels: List<String>, index: Int, onPick: (Int) -> Unit, after: @Composable () -> Unit) {
  SubcomposeLayout { constraints ->
    val gap = CHOICE_GAP.roundToPx()
    val most = constraints.maxWidth
    val tail = subcompose("after", after).map { it.measure(Constraints(maxWidth = most)) }
    val tailWidth = tail.sumOf { it.width + gap }
    val buttons = subcompose("buttons") {
      labels.forEachIndexed { i, label -> PageButton(label, i == index) { onPick(i) } }
    }.map { it.measure(Constraints()) }
    val row = buttons.sumOf { it.width } + gap * (buttons.size - 1).coerceAtLeast(0)
    val parts = if (most == Constraints.Infinity || row + tailWidth <= most) buttons + tail else {
      val room = (most - tailWidth).coerceAtLeast(0)
      // The selected label's room: the dropdown's own padding and chevron beside it
      val label = (room.toDp() - 40.dp).coerceAtLeast(60.dp)
      subcompose("dropdown") {
        Select(labels.indices.map { it to labels[it] }, index, onPick, minHeight = FIELD_HEIGHT, maxLabel = label)
      }.map { it.measure(Constraints(maxWidth = room)) } + tail
    }
    val height = parts.maxOfOrNull { it.height } ?: 0
    val width = (parts.sumOf { it.width } + gap * (parts.size - 1).coerceAtLeast(0)).coerceIn(constraints.minWidth, most)
    layout(width, height) {
      var x = 0
      for (part in parts) {
        part.placeRelative(x, (height - part.height) / 2)
        x += part.width + gap
      }
    }
  }
}

/**
 * The image at [scale] (dp an image pixel) with a square for each place [filter] shows, and the note of the one under
 * the pointer (or tapped): drawn on one canvas, the note beside it. The image and the squares are drawn again only when
 * they change; the pointer moves only the note and the hovered square's ring. [pack]: the pack's logic, where it
 * colours the map.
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
  available: Set<String>,
  pack: PackStates?,
  sent: List<SentItemView>,
) {
  val p = LocalPalette.current
  val shownW = width * scale
  val shownH = height * scale
  var hovered by remember(map, filter) { mutableStateOf<Int?>(null) }
  var pointer by remember(map) { mutableStateOf(Offset.Zero) }
  Box(Modifier.size((shownW + SCROLL_ROOM).dp, (shownH + SCROLL_ROOM).dp)) {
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
          val colour = p.packColour(part.state).let { if (part.state == LocationState.CHECKED) it.copy(alpha = 0.55f) else it }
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
        PlaceText(place, missing, available, pack, sent, short = true)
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
  available: Set<String>,
  pack: PackStates?,
  sent: List<SentItemView>,
  short: Boolean,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val found = remember(sent) { sent.associateBy { it.location } }
  val title = placeTitle(place)
  if (title.area.isNotEmpty()) Txt(title.area, size = 11.5.sp, color = p.muted)
  Txt(title.name, size = 12.5.sp, weight = FontWeight.SemiBold)
  val listed = shownChecks(place.checks, missing, available, pack)
  val (checks, more) = if (short) noteChecks(listed) else listed to 0
  for (check in checks) {
    val state = checkState(check, missing, available, pack) ?: continue
    CheckLine(check, state, found[check], if (short) t.dialogs.noteWord(state) else null)
  }
  if (more > 0) Txt(t.dialogs.mapMore(more), size = 12.sp, color = p.muted)
}

/**
 * A check with a dot in its [state]'s colour (and [word] after it, muted); a checked one with what it held and for whom,
 * where that is known.
 */
@Composable
private fun CheckLine(check: String, state: LocationState, found: SentItemView?, word: String? = null) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    Box(Modifier.padding(top = 5.dp)) { Dot(p.packColour(state), 7.dp) }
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
private fun PlaceRow(place: PackPlace, missing: Set<String>, available: Set<String>, pack: PackStates?, sent: List<SentItemView>) {
  Column(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
    PlaceText(place, missing, available, pack, sent, short = false)
  }
}

/**
 * The slot's checks no place on the game's maps stands for (none the pack hides): a folded line with how many (and how
 * many of them are available now); unfolded, each with its state, a page at a time. Nothing where there are none.
 */
@Composable
private fun UnplacedChecks(
  unplaced: List<String>,
  missing: Set<String>,
  available: Set<String>,
  pack: PackStates?,
  sent: List<SentItemView>,
  state: SlotMapState,
  large: Boolean,
) {
  val listed = remember(unplaced, missing, available, pack) { shownChecks(unplaced, missing, available, pack) }
  if (listed.isEmpty()) return
  val t = LocalTexts.current
  val counts = remember(listed, missing, available, pack) { countStates(listed, missing, available, pack) }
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
      Paged(listed, 50) { check ->
        checkState(check, missing, available, pack)?.let { CheckLine(check, it, found[check]) }
      }
    }
  }
}
