package net.eratiem.randogeddon.webapp.dashboard

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.isCtrlPressed
import androidx.compose.ui.input.pointer.isMetaPressed
import androidx.compose.ui.input.pointer.isPrimaryPressed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.ceil
import kotlin.math.max
import net.eratiem.randogeddon.shared.MapView
import net.eratiem.randogeddon.shared.SentItemView
import net.eratiem.randogeddon.shared.i18n.DialogTexts
import net.eratiem.randogeddon.shared.web.LocationFilter
import net.eratiem.randogeddon.shared.web.MapLine
import net.eratiem.randogeddon.shared.web.MapMeasures.BLOCKED_LINE
import net.eratiem.randogeddon.shared.web.MapMeasures.CONNECTION_LINE
import net.eratiem.randogeddon.shared.web.MapMeasures.DOT
import net.eratiem.randogeddon.shared.web.MapMeasures.DOTS_PER_ROW
import net.eratiem.randogeddon.shared.web.MapMeasures.DOT_STEP
import net.eratiem.randogeddon.shared.web.MapMeasures.LOCK_ICON
import net.eratiem.randogeddon.shared.web.MapMeasures.LOCK_LINE
import net.eratiem.randogeddon.shared.web.MapMeasures.TREE_LINE
import net.eratiem.randogeddon.shared.web.MapPoint
import net.eratiem.randogeddon.shared.web.MapRect
import net.eratiem.randogeddon.shared.web.SlotMapView
import net.eratiem.randogeddon.shared.web.clickPins
import net.eratiem.randogeddon.shared.web.connectionCurve
import net.eratiem.randogeddon.shared.web.keptPins
import net.eratiem.randogeddon.shared.web.layoutMap
import net.eratiem.randogeddon.shared.web.mapClick
import net.eratiem.randogeddon.shared.web.mapKeys
import net.eratiem.randogeddon.shared.web.pinnedNodes
import net.eratiem.randogeddon.webapp.app.LocalFonts
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.ui.Dot
import net.eratiem.randogeddon.webapp.ui.DrawnIcon
import net.eratiem.randogeddon.webapp.ui.Icon
import net.eratiem.randogeddon.webapp.ui.IconButton
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.Palette
import net.eratiem.randogeddon.webapp.ui.Tip
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.scrollingBoth

/** A location on the map: checked, open, or open and reached by the logic now. */
internal enum class MapState { CHECKED, OPEN, AVAILABLE }

/** How large the map is shown: in its panel, over the whole window, or with the page in full screen. */
internal enum class MapSize { PANEL, WINDOW, FULL_SCREEN }

/**
 * A view's [MapSize] (the map's, the Blocked check's picture's) with the page's full screen going along: [change] takes
 * the page into full screen and out of it on the way to and from [MapSize.FULL_SCREEN] (the browser allows the way in only
 * from a click, so only a click changes it there). Esc leaves full screen past the page: the size is over the window
 * then. Made by [rememberMapSize], which leaves full screen when the view goes.
 */
@Stable
internal class MapSizing {
  var size by mutableStateOf(MapSize.PANEL)
    private set

  fun change(to: MapSize) {
    if ((to == MapSize.FULL_SCREEN) != (size == MapSize.FULL_SCREEN)) Platform.fullScreen(to == MapSize.FULL_SCREEN)
    size = to
  }

  /** The page entered ([on]) or left full screen: left past the page (Esc), the size is over the window. */
  fun fullScreenChanged(on: Boolean) {
    if (!on && size == MapSize.FULL_SCREEN) size = MapSize.WINDOW
  }
}

/**
 * A [MapSizing], in its panel at first and anew for each [key]; one that goes (or whose [key] changes) in full screen
 * leaves it.
 */
@Composable
internal fun rememberMapSize(key: Any?): MapSizing {
  val sizing = remember(key) { MapSizing() }
  DisposableEffect(sizing) {
    val stop = Platform.onFullScreenChange(sizing::fullScreenChanged)
    onDispose {
      stop()
      if (sizing.size == MapSize.FULL_SCREEN) Platform.fullScreen(false)
    }
  }
  return sizing
}

/** [location]'s state on the map: checked unless it is among the [missing] ones, of those available now or open. */
private fun worldState(location: String, missing: Set<String>, available: Set<String>): MapState = when {
  location !in missing -> MapState.CHECKED
  location in available -> MapState.AVAILABLE
  else -> MapState.OPEN
}

/** A state's colour on the map and in its legend. */
private fun Palette.worldColour(state: MapState): Color = when (state) {
  MapState.CHECKED -> muted
  MapState.OPEN -> text.copy(alpha = 0.45f)
  MapState.AVAILABLE -> ok
}

/** A state's name in the legend and the hover's text. */
private fun DialogTexts.worldStateName(state: MapState): String = when (state) {
  MapState.CHECKED -> mapChecked
  MapState.OPEN -> mapOpen
  MapState.AVAILABLE -> mapAvailable
}

/** Left free beside the boxes for the bars that scroll the map. */
private const val SCROLL_BAR = 10f
/** The map's view at its tallest: a taller map scrolls in it, so its sideways bar stays in sight. */
private const val MAP_VIEW = 600f

/** A lock before a region's name (not reached now), with the room after it: in a box, and in an inner panel. */
private const val NAME_LOCK = 11f

/** Between a heading's count and its mark of the connections besides the tree, and before the count (dp). */
private const val ENDS_GAP = 6f

/** How strong the tree's lines are (one quiet colour), and every connection besides the tree where all are shown. */
private const val TREE_STRENGTH = 0.55f
private const val ALL_STRENGTH = 0.33f

/** A line of the map as a path, at [d] pixels a dp. */
private fun MapLine.path(d: Float) = Path().apply {
  points.forEachIndexed { i, at -> if (i == 0) moveTo(at.x * d, at.y * d) else lineTo(at.x * d, at.y * d) }
}

/** A connection besides the tree as a curve from the panel at [from] to the one at [to], at [d] pixels a dp. */
private fun curve(from: MapRect, to: MapRect, d: Float) = Path().apply {
  val (start, first, second, end) = connectionCurve(from, to)
  moveTo(start.x * d, start.y * d)
  cubicTo(first.x * d, first.y * d, second.x * d, second.y * d, end.x * d, end.y * d)
}

/**
 * A lock (8 by 10 dp: before a blocked region's name, and a lock panel's items), its top left at [left], [top]
 * (pixels): its body, and its shackle above.
 */
private fun DrawScope.drawLock(colour: Color, left: Float, top: Float) {
  val d = density
  drawRoundRect(colour, Offset(left, top + 4f * d), Size(8f * d, 6f * d), CornerRadius(1.5f * d))
  drawArc(colour, 180f, 180f, false, Offset(left + 1.5f * d, top), Size(5f * d, 7f * d), style = Stroke(1.3f * d))
}

/** An outline [out] dp around [rect] (dp), at [d] pixels a dp, rounded at [corner] dp. */
private fun DrawScope.outline(rect: MapRect, colour: Color, width: Float, corner: Float, dashes: PathEffect?, d: Float, out: Float = 1.5f) =
  drawRoundRect(
    colour, Offset((rect.x - out) * d, (rect.y - out) * d), Size((rect.width + 2 * out) * d, (rect.height + 2 * out) * d),
    CornerRadius(corner * d), style = Stroke(width * d, pathEffect = dashes),
  )

/**
 * What the pointer is over: a panel ([node], its index in the layout: the innermost there), and in it a location
 * ([location], its index in the panel) or none (its heading; a lock panel). Only this, so it changes when the pointer
 * moves to another thing, not with every move.
 */
private data class Hovered(val node: Int, val location: Int?)

/**
 * A panel's heading's texts (a box's lock panel: each of its items, one below the other; one inside a box: its items on
 * one line or two), its count and its mark of the connections besides the tree (⇄n), laid out once (drawing them is all
 * a frame does with them).
 */
private class NodeTexts(val names: List<TextLayoutResult>, val count: TextLayoutResult?, val mark: TextLayoutResult?)

/**
 * A slot's map, laid out by `:shared`'s [layoutMap] as a tree of parent panels: its regions as boxes, what leads nowhere
 * further as panels inside the box it is reached from (a big region's name groups too), a tree from its start in one
 * quiet colour, each location a dot (checked, open, available now), its name on hover; filtered by state. Where what
 * opens a blocked region is known, a lock panel stands before it with those items' names (in full on hover), never
 * where they are.
 *
 * The connections besides the tree aren't lines of the map: a panel says how many it has (⇄n); while the pointer is on
 * it they are curves in the accent colour to the panels at their other ends. A click on a panel keeps them shown
 * ([pins], changed by [onPins]: a click on another shows that one's instead, with Ctrl or Command both, a click into
 * empty space none); [all] draws every one of them faintly. The hovered and the pinned panels' own lines of the tree
 * (the way into their box and its trunk with its branches) stand out in the text's colour. Drawn on one canvas (a slot can have a thousand locations),
 * its curves on another over it. A view onto it in the map's frame ([GeneratedView]): in the panel as tall as the map at
 * most, [large] over the window all the room there is; larger than its view, it is scrolled.
 */
@Composable
internal fun WorldMap(
  map: MapView,
  missing: Set<String>,
  available: Set<String>,
  sent: List<SentItemView>,
  filter: LocationFilter,
  large: Boolean,
  pins: Set<String>,
  onPins: (Set<String>) -> Unit,
  all: Boolean,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val fonts = LocalFonts.current
  val layout = remember(map) { layoutMap(map) }
  val keys = remember(layout) { mapKeys(layout) }
  val found = remember(sent) { sent.associateBy { it.location } }
  val currentPins by rememberUpdatedState(pins)
  val currentOnPins by rememberUpdatedState(onPins)
  // A pin whose region is gone (or whose lock opened) goes with it
  LaunchedEffect(keys) {
    val kept = keptPins(currentPins, keys)
    if (kept != currentPins) currentOnPins(kept)
  }
  val pinned = remember(keys, pins) { pinnedNodes(keys, pins) }
  // Each panel's locations' states, worked out once for the checks known (also what the hover says)
  val states = remember(layout, missing, available) {
    layout.nodes.map { node -> node.locations.map { worldState(it, missing, available) } }
  }
  var hovered by remember(map) { mutableStateOf<Hovered?>(null) }
  // The panel under the pointer: only a change of panel (not of the dot in it) draws the curves again
  val hoveredNode by remember(map) { derivedStateOf { hovered?.node } }
  // Where the pointer is (dp): read only where the hover's text is placed
  var pointer by remember(map) { mutableStateOf(Offset.Zero) }
  // Where the map's view and the map in it are on the page, to tell a click from a drag and find what it is on (not
  // drawn, so no state)
  val viewport = remember(map) { arrayOfNulls<LayoutCoordinates>(1) }
  val placed = remember(map) { arrayOfNulls<LayoutCoordinates>(1) }
  fun shown(state: MapState) = when (filter) {
    LocationFilter.ALL -> true
    LocationFilter.OPEN -> state != MapState.CHECKED
    LocationFilter.AVAILABLE -> state == MapState.AVAILABLE
  }
  val stateText = { state: MapState -> t.dialogs.worldStateName(state) }
  val colour = { state: MapState -> p.worldColour(state) }
  // An inner panel's ground: a shade off its box's
  val innerGround = p.text.copy(alpha = if (p.dark) 0.06f else 0.045f).compositeOver(p.panel)
  val accent = p.accent
  // The panels' texts are laid out once below (with its default cache of a few, every label was laid out again each
  // frame): the measurer keeps none of its own
  val measurer = rememberTextMeasurer(cacheSize = 0)
  val nameStyle = TextStyle(color = p.text, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, fontFamily = fonts.text)
  val innerStyle = TextStyle(color = p.text, fontSize = 10.5.sp, fontWeight = FontWeight.SemiBold, fontFamily = fonts.text)
  val countStyle = TextStyle(color = p.muted, fontSize = 10.sp, fontFamily = fonts.text)
  val pixels = LocalDensity.current.density
  val texts = remember(layout, states, nameStyle, innerStyle, countStyle, pixels) {
    layout.nodes.mapIndexed { i, node ->
      val done = states[i].count { it == MapState.CHECKED }
      val count = if (node.locations.isEmpty()) null else measurer.measure("$done/${node.locations.size}", countStyle)
      val mark = if (node.connections == 0) null else measurer.measure("⇄${node.connections}", countStyle)
      val ends = listOfNotNull(count, mark).sumOf { it.size.width + (ENDS_GAP * pixels).toInt() }
      // A lock before the text: a lock panel's, or a region's not reached now
      val lock = when {
        node.lock && node.box -> NAME_LOCK
        node.lock -> LOCK_ICON
        node.blocked -> NAME_LOCK
        else -> 0f
      }
      val width = ceil(max(1f, (node.heading.width - lock) * pixels - ends)).toInt()
      val style = if (node.box) nameStyle else innerStyle
      fun one(text: String) = measurer.measure(
        text, style, TextOverflow.Ellipsis, softWrap = false, maxLines = 1,
        constraints = Constraints(maxWidth = width, maxHeight = ceil(17 * pixels).toInt()),
      )
      val names = when {
        node.lock && node.box -> node.opens.map { one(it) }
        // Inside a box: its items' names on the lines the layout keeps for them
        node.lock -> listOf(
          measurer.measure(
            node.name, style, TextOverflow.Ellipsis, softWrap = true, maxLines = node.headingLines,
            constraints = Constraints(maxWidth = width, maxHeight = ceil(node.headingLines * 15 * pixels).toInt()),
          ),
        )
        else -> listOf(one(node.name))
      }
      NodeTexts(names, count, mark)
    }
  }

  // A view onto the map, as tall as it at most: larger than it, the map is scrolled by the view's bars or by dragging
  // it (room for the bars beside the boxes). Its ground is the frame's.
  // A click anywhere in the view pins the panel there, or clears the pins in empty space (also beside and below the
  // laid-out map, where the view is larger). A press the view's bars take, or one that moves further than a few dp
  // before its release (the map dragged, scrolled, or the page: the distance is taken on the page), is no click
  Box(
    (if (large) Modifier.fillMaxSize() else Modifier.fillMaxWidth().heightIn(max = MAP_VIEW.dp))
      .onGloballyPositioned { viewport[0] = it }
      .pointerInput(layout) {
        awaitPointerEventScope {
          // Where the press began on the page (dp); `null`: none, or none that may be a click
          var press: MapPoint? = null
          while (true) {
            val event = awaitPointerEvent()
            val change = event.changes.firstOrNull() ?: continue
            val window = viewport[0]?.takeIf { it.isAttached }?.localToWindow(change.position) ?: continue
            val onPage = MapPoint(window.x / density, window.y / density)
            when (event.type) {
              PointerEventType.Press -> {
                press = onPage.takeIf { !change.isConsumed && (change.type == PointerType.Touch || event.buttons.isPrimaryPressed) }
                // The map's press, not the page's: a mouse press nobody took begins a text selection in the dialog
                // around it (at the text nearest to it, below the map), which the panel then scrolls into view. Taken
                // here (after the view's own handlers, which saw it first), it begins none; a touch is left alone (the
                // panel's scrolling by touch, a long press)
                if (press != null && change.type != PointerType.Touch) change.consume()
              }
              PointerEventType.Move -> if (press?.let { mapClick(it, onPage) } == false) press = null
              PointerEventType.Release -> {
                val from = press
                press = null
                if (from != null && mapClick(from, onPage)) {
                  // Where on the map (outside the laid-out map: empty space)
                  val local = placed[0]?.takeIf { it.isAttached }?.windowToLocal(window)
                  val at = local?.let { layout.at(it.x / density, it.y / density) }
                  val add = event.keyboardModifiers.isCtrlPressed || event.keyboardModifiers.isMetaPressed
                  val next = clickPins(currentPins, at?.let { keys[it] }, add)
                  if (next != currentPins) currentOnPins(next)
                }
              }
            }
          }
        }
      }
      .scrollingBoth(),
  ) {
    Box(Modifier.size((layout.width + SCROLL_BAR).dp, (layout.height + SCROLL_BAR).dp)) {
      // The map: it reads neither the pointer nor the pins
      Canvas(Modifier.size(layout.width.dp, layout.height.dp)) {
        val d = density
        // The way into a panel the logic doesn't reach now (and on from one): dashed
        val dashes = PathEffect.dashPathEffect(floatArrayOf(4f * d, 4f * d))
        // The tree: one quiet colour, a branch into a lock panel in the lock's
        val quiet = p.muted.copy(alpha = TREE_STRENGTH)
        for (line in layout.lines) {
          val c = if (line.lock) p.warn else quiet
          drawPath(
            line.path(d), if (line.blocked) c.copy(alpha = c.alpha * BLOCKED_LINE) else c,
            style = Stroke(TREE_LINE * d, cap = StrokeCap.Butt, join = StrokeJoin.Round, pathEffect = if (line.blocked) dashes else null),
          )
        }
        // Each box, then what is inside it
        for (n in layout.order) {
          val node = layout.nodes[n]
          val nodeStates = states[n]
          val text = texts[n]
          val h = node.heading
          val topLeft = Offset(node.x * d, node.y * d)
          val size = Size(node.width * d, node.height * d)
          val inner = !node.box
          // At the heading's end its mark of the connections besides the tree, and its count before it
          fun ends(top: Float) {
            var right = h.right * d
            text.mark?.let {
              right -= it.size.width
              drawText(it, topLeft = Offset(right, top * d))
              right -= ENDS_GAP * d
            }
            text.count?.let { drawText(it, topLeft = Offset(right - it.size.width, top * d)) }
          }
          // A lock panel: what opens the regions behind it is open too, at full strength with every filter but
          // *Available now*; a dashed edge, a lock in the warning's colour and its items
          if (node.lock) {
            val strength = if (filter != LocationFilter.AVAILABLE) 1f else 0.35f
            if (node.box) {
              drawRoundRect(p.panel.copy(alpha = strength), topLeft, size, CornerRadius(8 * d))
              drawRoundRect(p.muted.copy(alpha = strength), topLeft, size, CornerRadius(8 * d), style = Stroke(1.2f * d, pathEffect = dashes))
              drawLock(p.warn.copy(alpha = strength), h.x * d, (h.y + 6f) * d)
              text.names.forEachIndexed { i, name ->
                drawText(name, color = p.text.copy(alpha = strength), topLeft = Offset((h.x + NAME_LOCK) * d, (h.y + 3f + i * LOCK_LINE) * d))
              }
              ends(h.y + 4f)
            } else {
              // Inside a box: a frame round the regions it opens, its heading in the lock's colour
              drawRoundRect(p.warn.copy(alpha = 0.8f * strength), topLeft, size, CornerRadius(6 * d), style = Stroke(1.2f * d, pathEffect = dashes))
              drawLock(p.warn.copy(alpha = strength), h.x * d, (h.y + 3f) * d)
              drawText(text.names.first(), color = p.warn.copy(alpha = strength), topLeft = Offset((h.x + LOCK_ICON) * d, (h.y + 2f) * d))
              ends(h.y + 3f)
            }
            continue
          }
          val anyShown = nodeStates.any { shown(it) } || filter == LocationFilter.ALL
          val dim = (if (anyShown) 1f else 0.35f) * if (node.blocked) 0.6f else 1f
          val corner = CornerRadius((if (inner) 6 else 8) * d)
          drawRoundRect((if (inner) innerGround else p.panel).copy(alpha = dim), topLeft, size, corner)
          // Something available in it: its edge says so; not reached by the logic now: a dashed one; an inner panel
          // otherwise without an edge
          val edge = when {
            MapState.AVAILABLE in nodeStates -> p.ok.copy(alpha = if (inner) 0.7f else 1f)
            node.blocked -> p.muted
            inner -> null
            else -> p.border
          }
          if (edge != null) {
            drawRoundRect(
              edge.copy(alpha = edge.alpha * dim), topLeft, size, corner,
              style = Stroke((if (inner) 1f else 1.2f) * d, pathEffect = if (node.blocked) dashes else null),
            )
          }
          // A lock before its name: not reached now (its body, and its shackle above)
          val lock = if (node.blocked) NAME_LOCK else 0f
          if (node.blocked) drawLock(p.muted.copy(alpha = if (anyShown) 0.9f else 0.35f), h.x * d, (h.y + if (inner) 3f else 6f) * d)
          val nameColour = if (inner) p.text.copy(alpha = 0.85f * dim) else p.text.copy(alpha = dim)
          drawText(text.names.first(), color = nameColour, topLeft = Offset((h.x + lock) * d, (h.y + if (inner) 1.5f else 3f) * d))
          ends(h.y + if (inner) 2f else 4f)
          nodeStates.forEachIndexed { i, state ->
            val cx = node.dots.x + (i % DOTS_PER_ROW) * DOT_STEP + DOT / 2
            val cy = node.dots.y + (i / DOTS_PER_ROW) * DOT_STEP + DOT / 2
            val c = colour(state).copy(alpha = if (shown(state)) 1f else 0.15f)
            if (state == MapState.OPEN) drawCircle(c, DOT / 2 * d - 0.7f * d, Offset(cx * d, cy * d), style = Stroke(1.4f * d))
            else drawCircle(c, DOT / 2 * d, Offset(cx * d, cy * d))
          }
        }
      }
      // Over it, the pinned panels' and the hovered one's tree lines again (the way into its box and its box's own
      // trunk with its branches: [MapLayout.treeLinesOf]) in the text's colour at full strength, a branch into a lock
      // panel in the lock's; then the connections besides the tree: all of them faintly where asked for; the pinned
      // panels' and the hovered one's in the accent, the panels at their other ends with a dashed edge, the panels
      // themselves a full one
      Canvas(Modifier.size(layout.width.dp, layout.height.dp)) {
        val d = density
        val hot = (pinned + listOfNotNull(hoveredNode)).distinct()
        val treeDashes = PathEffect.dashPathEffect(floatArrayOf(4f * d, 4f * d))
        for (i in hot.flatMap { layout.treeLinesOf(it) }.distinct()) {
          val tree = layout.lines[i]
          drawPath(
            tree.path(d), if (tree.lock) p.warn else p.text,
            style = Stroke(TREE_LINE * d, cap = StrokeCap.Butt, join = StrokeJoin.Round, pathEffect = if (tree.blocked) treeDashes else null),
          )
        }
        val dashes = PathEffect.dashPathEffect(floatArrayOf(4f * d, 3f * d))
        val line = Stroke(CONNECTION_LINE * d, cap = StrokeCap.Round)
        if (all) {
          val faint = Stroke(CONNECTION_LINE * 0.75f * d, cap = StrokeCap.Round)
          for (c in layout.connections) drawPath(curve(layout.nodes[c.from].rect, layout.nodes[c.to].rect, d), accent.copy(alpha = ALL_STRENGTH), style = faint)
        }
        val drawn = mutableSetOf<Pair<Int, Int>>()
        for (n in hot) for (other in layout.connectionsOf(n)) {
          if (!drawn.add(minOf(n, other) to maxOf(n, other))) continue
          drawPath(curve(layout.nodes[n].rect, layout.nodes[other].rect, d), accent, style = line)
        }
        val ends = hot.flatMap { layout.connectionsOf(it) }.toSet() - hot.toSet()
        for (n in ends) outline(layout.nodes[n].rect, accent, 1.5f, if (layout.nodes[n].box) 9f else 7f, dashes, d)
        for (n in hot) outline(layout.nodes[n].rect, accent, 2f, if (layout.nodes[n].box) 9f else 7f, null, d)
      }
      // Over them, what follows the pointer: the panel or the dot it is on (for the text below)
      Box(
        Modifier.size(layout.width.dp, layout.height.dp).onGloballyPositioned { placed[0] = it }.pointerInput(layout) {
          awaitPointerEventScope {
            while (true) {
              val event = awaitPointerEvent()
              val change = event.changes.firstOrNull() ?: continue
              val x = change.position.x / density
              val y = change.position.y / density
              if (event.type == PointerEventType.Exit) {
                hovered = null
                continue
              }
              pointer = Offset(x, y)
              val next = layout.at(x, y)?.let { Hovered(it, layout.nodes[it].dotAt(x, y)) }
              // Set only when it is something else: the same panel or dot again draws nothing anew
              if (next != hovered) hovered = next
            }
          }
        },
      )
      // The name on hover, beside the pointer (kept inside the map): below it, or above it where it doesn't fit
      // below (by its own height); its states the current ones
      hovered?.let { h ->
        val node = layout.nodes[h.node]
        val location = h.location?.let { node.locations[it] }
        val state = h.location?.let { states[h.node].getOrNull(it) }
        Column(
          Modifier.layout { measurable, constraints ->
            val note = measurable.measure(constraints)
            val x = (pointer.x + 14f).coerceAtMost(layout.width - 260f).coerceAtLeast(4f)
            val height = note.height / density
            val below = pointer.y + 14f
            val above = pointer.y - 14f - height
            val y = when {
              below + height <= layout.height -> below
              above >= 0f -> above
              else -> (layout.height - height).coerceAtLeast(0f)
            }
            this.layout(note.width, note.height) { note.place((x * density).toInt(), (y * density).toInt()) }
          }
            .widthIn(max = 260.dp).clip(RoundedCornerShape(8.dp)).background(p.panel).border(1.dp, p.border, RoundedCornerShape(8.dp))
            .padding(horizontal = 10.dp, vertical = 6.dp),
        ) {
          // A lock panel: what opens what lies behind it, by name only (that it is blocked goes without saying)
          if (node.lock) {
            for (item in node.opens) Txt(item, size = 12.5.sp, weight = FontWeight.SemiBold)
            Txt(t.dialogs.mapOpensWith(node.opens.size > 1), size = 12.sp, color = p.muted)
          } else {
            Txt(location ?: node.name, size = 12.5.sp, weight = FontWeight.SemiBold)
            val detail = when (state) {
              null -> t.dialogs.mapRegion(node.locations.count { it !in missing }, node.locations.size)
              MapState.CHECKED -> location?.let { found[it] }?.let { t.dialogs.mapFound(it.item, it.to) } ?: stateText(MapState.CHECKED)
              else -> stateText(state)
            }
            Txt(detail, size = 12.sp, color = if (state == MapState.AVAILABLE) p.ok else p.muted)
            if (node.blocked) Txt(t.dialogs.mapBlocked, size = 12.sp, color = p.warn)
          }
          // On the panel (not a dot of it): how many connections besides the tree it has, drawn while the pointer is on it
          if (location == null && node.connections > 0) Txt(t.dialogs.mapConnections(node.connections), size = 12.sp, color = accent)
        }
      }
    }
  }
}

/**
 * The *Generated* view of a slot's Map tab in the map's frame ([MapViewFrame]): [map] (`null`: none known, the frame
 * says so) with the button for all the connections besides the tree and the filter in the frame's top strip and what
 * its colours mean in its foot; [views] the views' tabs on the frame (`null`: none, the slot's game has no pack's map);
 * [line] under it; [tail] the size buttons. The pinned panels are the slot's [state]'s, the panel's and the window's.
 */
@Composable
internal fun GeneratedView(
  map: MapView?,
  views: List<SlotMapView>?,
  line: String,
  missing: Set<String>,
  available: Set<String>,
  sent: List<SentItemView>,
  state: SlotMapState,
  large: Boolean,
  tail: @Composable () -> Unit,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val connections: @Composable () -> Unit = { ConnectionsButton() }
  val strip: (@Composable () -> Unit)? = if (map != null) ({
    StripRow(emptyList(), 0, {}, connections) { FilterChoice(state.filter) { state.filter = it } }
  }) else null
  val foot: (@Composable () -> Unit)? = if (map != null) ({ WorldLegend(map, missing, available) }) else null
  MapViewFrame(views, SlotMapView.GENERATED, large, tail, strip, foot, line) {
    if (map == null) Txt(t.dialogs.mapNone, size = 13.sp, color = p.muted, modifier = Modifier.padding(12.dp))
    else WorldMap(map, missing, available, sent, state.filter, large, state.pins, { state.pins = it }, MapSource.links)
  }
}

/** The generated map's button that draws all its connections besides the tree at once: filled while it does. */
@Composable
private fun ConnectionsButton() {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val on = MapSource.links
  Tip(t.dialogs.mapConnectionsToggle) {
    IconButton(
      { MapSource.chooseLinks(!on) }, Icon.LINK, Modifier.size(28.dp),
      tint = if (on) p.onBrand else p.muted, background = if (on) p.accent else null,
    )
  }
}

/**
 * What the generated map's colours mean, with how many of its locations there are in each state; the regions its logic
 * doesn't reach now, if any (a lock and a dashed edge on the map).
 */
@Composable
private fun WorldLegend(map: MapView, missing: Set<String>, available: Set<String>) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val counts = remember(map, missing, available) {
    map.regions.flatMap { it.locations }.groupingBy { worldState(it, missing, available) }.eachCount()
  }
  LegendRow {
    MapState.entries.forEach { state ->
      LegendItem(t.dialogs.worldStateName(state), counts[state] ?: 0) { Dot(p.worldColour(state), 9.dp) }
    }
    if (map.blocked.isNotEmpty()) LegendItem(t.dialogs.mapBlocked, map.blocked.size) { DrawnIcon(Icon.LOCK, p.muted, 11.dp) }
  }
}
