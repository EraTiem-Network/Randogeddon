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
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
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
import net.eratiem.randogeddon.shared.PackMapView
import net.eratiem.randogeddon.shared.PackPlace
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.SentItemView
import net.eratiem.randogeddon.shared.SlotPackMap
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.shared.web.LocationFilter
import net.eratiem.randogeddon.shared.web.LocationState
import net.eratiem.randogeddon.shared.web.StateCounts
import net.eratiem.randogeddon.shared.web.countStates
import net.eratiem.randogeddon.shared.web.firstMap
import net.eratiem.randogeddon.shared.web.fitScale
import net.eratiem.randogeddon.shared.web.leastZoom
import net.eratiem.randogeddon.shared.web.locationState
import net.eratiem.randogeddon.shared.web.mapCounts
import net.eratiem.randogeddon.shared.web.noteChecks
import net.eratiem.randogeddon.shared.web.placeAt
import net.eratiem.randogeddon.shared.web.squareBorder
import net.eratiem.randogeddon.shared.web.squareEdge
import net.eratiem.randogeddon.shared.web.squareParts
import net.eratiem.randogeddon.shared.web.zoomIn
import net.eratiem.randogeddon.shared.web.zoomOut
import net.eratiem.randogeddon.webapp.api.PackAnswer
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.manage.FIELD_HEIGHT
import net.eratiem.randogeddon.webapp.ui.Dot
import net.eratiem.randogeddon.webapp.ui.FoldRow
import net.eratiem.randogeddon.webapp.ui.Icon
import net.eratiem.randogeddon.webapp.ui.IconButton
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.PageButton
import net.eratiem.randogeddon.webapp.ui.Paged
import net.eratiem.randogeddon.webapp.ui.Palette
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

/**
 * Which map a slot's panel shows where its game has a tracker pack: the game's own (first, by default) or the one
 * generated from the logic; remembered in this browser, one choice for all slots.
 */
internal object MapSource {
  var game: Boolean by mutableStateOf(Platform.loadSetting(MAP_SOURCE_KEY) != "generated")
    private set

  fun choose(game: Boolean) {
    this.game = game
    Platform.saveSetting(MAP_SOURCE_KEY, if (game) null else "generated")
  }

  /** Back to the default, the game's map (without a login). */
  fun reset() {
    game = true
    Platform.saveSetting(MAP_SOURCE_KEY, null)
  }
}

/**
 * What a slot's map keeps while its panel is open, for the panel and the map over the window alike: the pack's answer
 * (`null`: not asked yet), the map chosen (`null`: the first one shown, [firstMap]), the filter, each map's zoom
 * (none: as wide as the view) and whether the checks not on the maps are unfolded.
 */
@Stable
internal class SlotMapState {
  var pack by mutableStateOf<PackAnswer?>(null)
  var chosen by mutableStateOf<Int?>(null)
  var filter by mutableStateOf(LocationFilter.ALL)
  val zooms = mutableStateMapOf<Int, Float>()
  var unplacedOpen by mutableStateOf(false)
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

/** A check's colour on the game's map: available now in the colour of our map, open in red (it stays seen on a colourful image), checked fainter. */
private fun Palette.packColour(state: LocationState): Color = when (state) {
  LocationState.AVAILABLE -> ok
  LocationState.OPEN -> trap
  LocationState.CHECKED -> muted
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
  val p = LocalPalette.current
  val t = LocalTexts.current
  val shape = RoundedCornerShape(10.dp)
  Row(Modifier.clip(shape).background(p.accent.copy(alpha = 0.1f))) {
    for ((value, label) in listOf(false to t.dialogs.mapGenerated, true to t.dialogs.mapGame)) {
      val active = value == game
      Txt(
        label, size = 13.sp, weight = FontWeight.SemiBold, maxLines = 1, color = if (active) p.onBrand else p.accent,
        modifier = Modifier.heightIn(min = FIELD_HEIGHT).focusRing(shape).clip(shape)
          .background(if (active) p.accent else Color.Transparent)
          .hand().selectable(active, role = Role.Tab) { if (!active) onChange(value) }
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
 * The game's maps from its tracker pack: its header (size, the switch, the filters, the zoom, what the colours mean),
 * the pack's maps to pick from where it has several (each with how many of its checks are available now), the map's
 * image with a square for each place, split by its checks' states, and below it the slot's checks on none of the maps.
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
  val counts = remember(pack, missing, available) { pack.maps.map { mapCounts(it, missing, available) } }
  // The first shown is fixed once: a map doesn't change under the viewer when its last available check is done
  LaunchedEffect(pack) { if (state.chosen == null) state.chosen = firstMap(pack.maps, missing, available) }
  val index = (state.chosen ?: firstMap(pack.maps, missing, available)).coerceIn(0, pack.maps.lastIndex)
  val map = pack.maps[index]
  val path = map.image
  var image by remember(path) { mutableStateOf(path?.let { MapImages.cached(it) }?.let { MapImage.Shown(it) } ?: if (path == null) MapImage.Missing else MapImage.Loading) }
  LaunchedEffect(path) {
    if (path != null && image == MapImage.Loading) image = MapImages.load(path)?.let { MapImage.Shown(it) } ?: MapImage.Missing
  }
  // Each place's checks by state, worked out once for the checks known (also what decides whether a filter shows it)
  val places = remember(map, missing, available) { map.places.map { countStates(it.checks, missing, available) } }
  val shown = { i: Int -> places[i].shownBy(state.filter) }
  val stateText = { s: LocationState ->
    when (s) {
      LocationState.CHECKED -> t.dialogs.mapChecked
      LocationState.OPEN -> t.dialogs.mapOpen
      LocationState.AVAILABLE -> t.dialogs.mapAvailable
    }
  }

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
      FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp), itemVerticalAlignment = Alignment.CenterVertically) {
        SizeButtons(size, onSize)
        switch()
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
        listOf(LocationState.CHECKED, LocationState.OPEN, LocationState.AVAILABLE).forEach { s ->
          Row(Modifier.padding(start = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            Dot(p.packColour(s), 9.dp)
            Txt("${stateText(s)} (${t.number(mapCounts[s])})", size = 12.sp, color = p.muted)
          }
        }
      }
      // The pack's maps, where it has more than one: each with what is available on it now
      if (pack.maps.size > 1) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
          pack.maps.forEachIndexed { i, m ->
            val now = counts[i].available
            PageButton(if (now > 0) "${m.name} (${t.number(now)})" else m.name, i == index) { state.chosen = i }
          }
        }
      }
      val shownImage = image
      if (shownImage == MapImage.Missing || width == null || height == null) {
        // No image: what it would show, as a list
        Column(if (large) Modifier.fillMaxWidth().weight(1f).scrolling() else Modifier.fillMaxWidth()) {
          Txt(t.dialogs.mapImageMissing, size = 13.sp, color = p.muted, modifier = Modifier.padding(bottom = 6.dp))
          val listed = map.places.indices.filter(shown)
          Paged(listed, 20, reset = state.filter to index) { i -> PlaceRow(map.places[i], missing, available, sent) }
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
            PackPicture(map, (shownImage as? MapImage.Shown)?.image, width, height, scale, places, state.filter, missing, available, sent)
          }
          if (shownImage == MapImage.Loading) Txt(t.dialogs.loading, size = 13.sp, color = p.muted, modifier = Modifier.padding(12.dp))
        }
      }
      UnplacedChecks(pack.unplaced, missing, available, sent, state, large)
    }
  }
}

/**
 * The image at [scale] (dp an image pixel) with a square for each place [filter] shows, and the note of the one under
 * the pointer (or tapped): drawn on one canvas, the note beside it. The image and the squares are drawn again only when
 * they change; the pointer moves only the note and the hovered square's ring.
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
      // one: seen on a dark map and a light one alike. Within, its parts: available, open, checked (fainter)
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
        PlaceText(place, missing, available, sent, short = true)
      }
    }
  }
}

/**
 * A place's name (its area above it, muted), then its checks one a line, each with a dot in its state's colour; a
 * checked one says what it held. [short]: a note, a dozen checks at the most and how many more.
 */
@Composable
private fun PlaceText(place: PackPlace, missing: Set<String>, available: Set<String>, sent: List<SentItemView>, short: Boolean) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val found = remember(sent) { sent.associateBy { it.location } }
  if (place.area.isNotEmpty()) Txt(place.area, size = 11.5.sp, color = p.muted)
  Txt(place.name, size = 12.5.sp, weight = FontWeight.SemiBold)
  val (checks, more) = if (short) noteChecks(place.checks) else place.checks to 0
  for (check in checks) CheckLine(check, locationState(check, missing, available), found[check])
  if (more > 0) Txt(t.dialogs.mapMore(more), size = 12.sp, color = p.muted)
}

/** A check with a dot in its [state]'s colour; a checked one with what it held and for whom, where that is known. */
@Composable
private fun CheckLine(check: String, state: LocationState, found: SentItemView?) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    Box(Modifier.padding(top = 5.dp)) { Dot(p.packColour(state), 7.dp) }
    Column {
      Txt(check, size = 12.sp, color = if (state == LocationState.CHECKED) p.muted else p.text)
      if (state == LocationState.CHECKED && found != null) Txt(t.dialogs.mapFound(found.item, found.to), size = 11.5.sp, color = p.muted)
    }
  }
}

/** A place in the list of a map without its image. */
@Composable
private fun PlaceRow(place: PackPlace, missing: Set<String>, available: Set<String>, sent: List<SentItemView>) {
  Column(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
    PlaceText(place, missing, available, sent, short = false)
  }
}

/**
 * The slot's checks no place on the game's maps stands for: a folded line with how many (and how many of them are
 * available now); unfolded, each with its state, a page at a time. Nothing where there are none.
 */
@Composable
private fun UnplacedChecks(
  unplaced: List<String>,
  missing: Set<String>,
  available: Set<String>,
  sent: List<SentItemView>,
  state: SlotMapState,
  large: Boolean,
) {
  if (unplaced.isEmpty()) return
  val t = LocalTexts.current
  val counts = remember(unplaced, missing, available) { countStates(unplaced, missing, available) }
  val found = remember(sent) { sent.associateBy { it.location } }
  FoldRow(state.unplacedOpen, { state.unplacedOpen = !state.unplacedOpen }, narrow = true) {
    Txt(t.dialogs.mapUnplaced(unplaced.size, counts.available), size = 13.sp, modifier = Modifier.weight(1f))
  }
  if (state.unplacedOpen) {
    // Over the window the image keeps the room: the list scrolls below it
    Column(
      (if (large) Modifier.heightIn(max = 220.dp).scrolling() else Modifier).fillMaxWidth().padding(horizontal = 12.dp),
      verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
      Paged(unplaced, 50) { check -> CheckLine(check, locationState(check, missing, available), found[check]) }
    }
  }
}
