package net.eratiem.randogeddon.webapp.dashboard

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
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
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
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
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.shared.web.MapLine
import net.eratiem.randogeddon.shared.web.MapLineKind
import net.eratiem.randogeddon.shared.web.MapMark
import net.eratiem.randogeddon.shared.web.MapMeasures.DOT
import net.eratiem.randogeddon.shared.web.MapMeasures.DOTS_PER_ROW
import net.eratiem.randogeddon.shared.web.MapMeasures.DOT_STEP
import net.eratiem.randogeddon.shared.web.MapMeasures.BLOCKED_LINE
import net.eratiem.randogeddon.shared.web.MapMeasures.HEADER
import net.eratiem.randogeddon.shared.web.MapMeasures.LINE_GROUND
import net.eratiem.randogeddon.shared.web.MapMeasures.LOCK_LINE
import net.eratiem.randogeddon.shared.web.MapMeasures.MARK
import net.eratiem.randogeddon.shared.web.MapMeasures.MARK_BEFORE
import net.eratiem.randogeddon.shared.web.MapMeasures.NODE_WIDTH
import net.eratiem.randogeddon.shared.web.MapMeasures.OTHER_LINE
import net.eratiem.randogeddon.shared.web.MapMeasures.SIDE
import net.eratiem.randogeddon.shared.web.MapMeasures.TREE_LINE
import net.eratiem.randogeddon.shared.web.MAP_COLOURS
import net.eratiem.randogeddon.shared.web.layoutMap
import net.eratiem.randogeddon.shared.web.mapBranchColour
import net.eratiem.randogeddon.shared.web.mapMark
import net.eratiem.randogeddon.webapp.app.LocalFonts
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.ui.Dot
import net.eratiem.randogeddon.webapp.ui.DrawnIcon
import net.eratiem.randogeddon.webapp.ui.Icon
import net.eratiem.randogeddon.webapp.ui.IconButton
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.PageButton
import net.eratiem.randogeddon.webapp.ui.Tip
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.scrollingBoth

/** A location on the map: checked, open, or open and reached by the logic now. */
internal enum class MapState { CHECKED, OPEN, AVAILABLE }

/** How large the map is shown: in its panel, over the whole window, or with the page in full screen. */
internal enum class MapSize { PANEL, WINDOW, FULL_SCREEN }

/** What the map shows: every location, or only the open ones, or only those available now. */
internal enum class MapFilter { ALL, OPEN, AVAILABLE }

/** Left free beside the boxes for the bars that scroll the map. */
private const val SCROLL_BAR = 10f
/** The map's view at its tallest: a taller map scrolls in it, so its sideways bar stays in sight. */
private const val MAP_VIEW = 600f

/** A line of the map as a path, at [d] pixels a dp. */
private fun MapLine.path(d: Float) = Path().apply {
  points.forEachIndexed { i, at -> if (i == 0) moveTo(at.x * d, at.y * d) else lineTo(at.x * d, at.y * d) }
}

/** A branch's [mark] around [centre], [r] its half size, on a round piece of the [ground] (its line ends at it). */
private fun DrawScope.drawMark(mark: MapMark, colour: Color, ground: Color, centre: Offset, r: Float) {
  drawCircle(ground, r + 1.5f * density, centre)
  when (mark) {
    MapMark.CIRCLE -> drawCircle(colour, r, centre)
    MapMark.RING -> drawCircle(colour, r - 0.8f * density, centre, style = Stroke(1.6f * density))
    MapMark.SQUARE -> drawRect(colour, Offset(centre.x - r * 0.88f, centre.y - r * 0.88f), Size(r * 1.76f, r * 1.76f))
    MapMark.BAR -> drawRect(colour, Offset(centre.x - r * 0.45f, centre.y - r * 1.1f), Size(r * 0.9f, r * 2.2f))
    MapMark.DIAMOND -> drawPath(
      Path().apply {
        moveTo(centre.x, centre.y - r * 1.15f)
        lineTo(centre.x + r * 1.15f, centre.y)
        lineTo(centre.x, centre.y + r * 1.15f)
        lineTo(centre.x - r * 1.15f, centre.y)
        close()
      },
      colour,
    )
    MapMark.TRIANGLE -> drawPath(
      Path().apply {
        moveTo(centre.x, centre.y - r * 1.1f)
        lineTo(centre.x + r * 1.1f, centre.y + r * 0.9f)
        lineTo(centre.x - r * 1.1f, centre.y + r * 0.9f)
        close()
      },
      colour,
    )
  }
}

/**
 * A lock (8 by 10 dp: before a blocked box's name, and a lock panel's first item), its top left at [left], [top]
 * (pixels): its body, and its shackle above.
 */
private fun DrawScope.drawLock(colour: Color, left: Float, top: Float) {
  val d = density
  drawRoundRect(colour, Offset(left, top + 4f * d), Size(8f * d, 6f * d), CornerRadius(1.5f * d))
  drawArc(colour, 180f, 180f, false, Offset(left + 1.5f * d, top), Size(5f * d, 7f * d), style = Stroke(1.3f * d))
}

/** How much thicker (dp) the lines of the hovered box are drawn. */
private const val HOVER_LINE_EXTRA = 1.5f

/**
 * What the pointer is over: a box ([node], its index in the layout), and in it a location ([location], its index in the
 * box) or none (the box's name; a lock panel). Only this, so it changes when the pointer moves to another thing, not
 * with every move.
 */
private data class Hovered(val node: Int, val location: Int?)

/**
 * A box's name (a lock panel: each of its items, one below the other) and its count, laid out once (drawing them is
 * all a frame does with them).
 */
private class NodeTexts(val names: List<TextLayoutResult>, val count: TextLayoutResult?)

/**
 * A slot's map: its regions as boxes, a tree from its start (a line from each box branching off to the ones first
 * reached from it, each branch in its colour and with its mark; a box's other connections thinner lines), each
 * location a dot in its box (checked, open, available now), its name on hover; filtered by state. Where what opens a
 * blocked region is known, a lock panel stands before it with those items' names (in full on hover), never where they
 * are; the lines to what they open run through it. Laid out by `:shared`'s [layoutMap]. Drawn on one canvas: a slot
 * can have a thousand locations. The map itself is drawn again only when it or its filter changes; the pointer moves
 * only the hover's text.
 */
@Composable
internal fun WorldMap(
  map: MapView,
  missing: Set<String>,
  available: Set<String>,
  sent: List<SentItemView>,
  /** [onSize]: asked for a size (its buttons); `null`: it has none. Larger than its panel, it takes all the room. */
  size: MapSize = MapSize.PANEL,
  onSize: ((MapSize) -> Unit)? = null,
  /** In its header after the size buttons: the switch to the game's own map, where its game has one. */
  switch: (@Composable () -> Unit)? = null,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val fonts = LocalFonts.current
  val layout = remember(map) { layoutMap(map) }
  val branchColours = remember(p.dark) { List(MAP_COLOURS) { Color(mapBranchColour(it, p.dark).toInt()) } }
  val found = remember(sent) { sent.associateBy { it.location } }
  // Each box's locations' states, worked out once for the checks known (also what the hover says)
  val states = remember(layout, missing, available) {
    layout.nodes.map { node ->
      node.locations.map { location ->
        when {
          location !in missing -> MapState.CHECKED
          location in available -> MapState.AVAILABLE
          else -> MapState.OPEN
        }
      }
    }
  }
  var filter by remember(map) { mutableStateOf(MapFilter.ALL) }
  var hovered by remember(map) { mutableStateOf<Hovered?>(null) }
  // The box under the pointer: only a change of box (not of the dot in it) draws the lines again
  val hoveredNode by remember(map) { derivedStateOf { hovered?.node } }
  // Where the pointer is (dp): read only where the hover's text is placed
  var pointer by remember(map) { mutableStateOf(Offset.Zero) }
  fun shown(state: MapState) = when (filter) {
    MapFilter.ALL -> true
    MapFilter.OPEN -> state != MapState.CHECKED
    MapFilter.AVAILABLE -> state == MapState.AVAILABLE
  }
  val counts = remember(states) { states.flatten().groupingBy { it }.eachCount() }
  val blocked = map.blocked.size
  val stateText = { state: MapState ->
    when (state) {
      MapState.CHECKED -> t.dialogs.mapChecked
      MapState.OPEN -> t.dialogs.mapOpen
      MapState.AVAILABLE -> t.dialogs.mapAvailable
    }
  }
  val colour = { state: MapState ->
    when (state) {
      MapState.CHECKED -> p.muted
      MapState.OPEN -> p.text.copy(alpha = 0.45f)
      MapState.AVAILABLE -> p.ok
    }
  }
  // The boxes' texts are laid out once below (with its default cache of a few, every label was laid out again each
  // frame): the measurer keeps none of its own
  val measurer = rememberTextMeasurer(cacheSize = 0)
  val nameStyle = TextStyle(color = p.text, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, fontFamily = fonts.text)
  val countStyle = TextStyle(color = p.muted, fontSize = 10.5.sp, fontFamily = fonts.text)
  val pixels = LocalDensity.current.density
  val texts = remember(layout, states, nameStyle, countStyle, pixels) {
    layout.nodes.mapIndexed { i, node ->
      val done = states[i].count { it == MapState.CHECKED }
      val count = if (node.locations.isEmpty()) null else measurer.measure("$done/${node.locations.size}", countStyle)
      val countWidth = count?.size?.width?.toFloat() ?: 0f
      // A lock before its name: not reached now (a lock panel's before its first item)
      val lock = if (node.blocked) 11f else 0f
      val width = max(1f, (NODE_WIDTH - 2 * SIDE - lock) * pixels - countWidth - 6 * pixels)
      val names = (if (node.lock) node.opens else listOf(node.name)).map {
        measurer.measure(
          it, nameStyle, TextOverflow.Ellipsis, softWrap = false, maxLines = 1,
          constraints = Constraints(maxWidth = ceil(width).toInt(), maxHeight = ceil(17 * pixels).toInt()),
        )
      }
      NodeTexts(names, count)
    }
  }

  val large = size != MapSize.PANEL
  Column(if (large) Modifier.fillMaxSize() else Modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp), itemVerticalAlignment = Alignment.CenterVertically) {
      // A step larger (its panel, the window, full screen) and a step back
      if (onSize != null) {
        if (size != MapSize.FULL_SCREEN) {
          Tip(if (size == MapSize.PANEL) t.dialogs.mapToWindow else t.dialogs.mapToFullScreen) {
            IconButton({ onSize(MapSize.entries[size.ordinal + 1]) }, Icon.EXPAND, Modifier.size(30.dp))
          }
        }
        if (large) Tip(t.dialogs.mapSmaller) { IconButton({ onSize(MapSize.entries[size.ordinal - 1]) }, Icon.SHRINK, Modifier.size(30.dp)) }
      }
      switch?.invoke()
      MapFilter.entries.forEach { f ->
        val label = when (f) {
          MapFilter.ALL -> t.dialogs.mapAll
          MapFilter.OPEN -> t.dialogs.mapOpen
          MapFilter.AVAILABLE -> t.dialogs.mapAvailable
        }
        PageButton(label, f == filter) { filter = f }
      }
      // What the colours mean, with how many there are
      MapState.entries.forEach { state ->
        Row(Modifier.padding(start = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
          Dot(colour(state), 9.dp)
          Txt("${stateText(state)} (${t.number(counts[state] ?: 0)})", size = 12.sp, color = p.muted)
        }
      }
      // The regions its logic doesn't reach now, if any: a lock and a dashed edge
      if (blocked > 0) {
        Row(Modifier.padding(start = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
          DrawnIcon(Icon.LOCK, p.muted, 11.dp)
          Txt("${t.dialogs.mapBlocked} (${t.number(blocked)})", size = 12.sp, color = p.muted)
        }
      }
    }
    // A view onto the map, as tall as it at most: larger than it, the map is scrolled by the view's bars or by
    // dragging it (room for the bars beside the boxes)
    Box(
      (if (large) Modifier.fillMaxWidth().weight(1f) else Modifier.fillMaxWidth().heightIn(max = MAP_VIEW.dp))
        .clip(RoundedCornerShape(12.dp)).background(p.panelAlt).scrollingBoth(),
    ) {
      Box(Modifier.size((layout.width + SCROLL_BAR).dp, (layout.height + SCROLL_BAR).dp)) {
        // The map: it reads only the hovered box (its lines are stronger), so the pointer doesn't draw it again
        Canvas(Modifier.size(layout.width.dp, layout.height.dp)) {
          val d = density
          val hoverNode = hoveredNode
          fun MapLine.hot() = hoverNode != null && (from == hoverNode || to == hoverNode)
          fun MapLine.extra() = if (hot()) HOVER_LINE_EXTRA else 0f
          // The way into a box the logic doesn't reach now (and on from one): dashed
          val dashes = PathEffect.dashPathEffect(floatArrayOf(4f * d, 4f * d))
          fun lineColour(line: MapLine) = branchColours[line.branch % branchColours.size]
          fun stroke(width: Float, dashed: Boolean = false) =
            Stroke(width * d, cap = StrokeCap.Butt, join = StrokeJoin.Round, pathEffect = if (dashed) dashes else null)
          // Every connection is a line, in its branch's colour. The ones besides the tree first, thinner: each on a
          // strip of the ground, so one that crosses another passes over it and isn't taken for a turn
          for (line in layout.lines) {
            if (line.tree) continue
            val path = line.path(d)
            val x = line.extra()
            drawPath(path, p.panelAlt, style = stroke(OTHER_LINE + x + LINE_GROUND))
            drawPath(path, lineColour(line).copy(alpha = if (line.blocked) BLOCKED_LINE else 1f), style = stroke(OTHER_LINE + x, line.blocked))
          }
          // The tree over them (its ground first for all of it: where a branch leaves its line, the line stays whole),
          // and each branch's mark before the box its line leads into: a shape, for whoever can't tell the colours
          for (line in layout.lines) if (line.tree) drawPath(line.path(d), p.panelAlt, style = stroke(TREE_LINE + line.extra() + LINE_GROUND))
          for (line in layout.lines) {
            if (!line.tree) continue
            val c = lineColour(line).copy(alpha = if (line.blocked) BLOCKED_LINE else 1f)
            drawPath(line.path(d), c, style = stroke(TREE_LINE + line.extra(), line.blocked))
            if (line.kind == MapLineKind.BRANCH) {
              val end = line.points.last()
              drawMark(mapMark(line.branch), c, p.panelAlt, Offset((end.x - MARK_BEFORE) * d, end.y * d), MARK / 2 * d)
            }
          }
          layout.nodes.forEachIndexed { n, node ->
            val nodeStates = states[n]
            val topLeft = Offset(node.x * d, node.y * d)
            val size = Size(NODE_WIDTH * d, node.height * d)
            val text = texts[n]
            // A lock panel: what opens the regions behind it is open too, at full strength with every filter but
            // *Available now*; a dashed edge, a lock in the warning's colour and its items one below the other
            if (node.lock) {
              val strength = if (filter != MapFilter.AVAILABLE) 1f else 0.35f
              drawRoundRect(p.panel.copy(alpha = strength), topLeft, size, CornerRadius(8 * d))
              drawRoundRect(p.muted.copy(alpha = strength), topLeft, size, CornerRadius(8 * d), style = Stroke(1.2f * d, pathEffect = dashes))
              drawLock(p.warn.copy(alpha = strength), (node.x + SIDE) * d, (node.y + 6f) * d)
              text.names.forEachIndexed { i, name ->
                drawText(name, color = p.text.copy(alpha = strength), topLeft = Offset((node.x + SIDE + 11f) * d, (node.y + 3f + i * LOCK_LINE) * d))
              }
              return@forEachIndexed
            }
            val anyShown = nodeStates.any { shown(it) } || filter == MapFilter.ALL
            val dim = (if (anyShown) 1f else 0.35f) * if (node.blocked) 0.6f else 1f
            drawRoundRect(p.panel.copy(alpha = dim), topLeft, size, CornerRadius(8 * d))
            // Something available in it: its edge says so; not reached by the logic now: a dashed one
            val edge = if (MapState.AVAILABLE in nodeStates) p.ok else if (node.blocked) p.muted else p.border
            drawRoundRect(
              edge.copy(alpha = dim), topLeft, size, CornerRadius(8 * d),
              style = Stroke(1.2f * d, pathEffect = if (node.blocked) dashes else null),
            )
            val countWidth = text.count?.size?.width?.toFloat() ?: 0f
            // A lock before its name: not reached now (its body, and its shackle above)
            val lock = if (node.blocked) 11f else 0f
            if (node.blocked) drawLock(p.muted.copy(alpha = if (anyShown) 0.9f else 0.35f), (node.x + SIDE) * d, (node.y + 6f) * d)
            drawText(text.names.first(), color = p.text.copy(alpha = dim), topLeft = Offset((node.x + SIDE + lock) * d, (node.y + 3f) * d))
            text.count?.let { drawText(it, topLeft = Offset((node.x + NODE_WIDTH - SIDE) * d - countWidth, (node.y + 4f) * d)) }
            nodeStates.forEachIndexed { i, state ->
              val cx = node.x + SIDE + (i % DOTS_PER_ROW) * DOT_STEP + DOT / 2
              val cy = node.y + HEADER + (i / DOTS_PER_ROW) * DOT_STEP + DOT / 2
              val c = colour(state).copy(alpha = if (shown(state)) 1f else 0.15f)
              if (state == MapState.OPEN) drawCircle(c, DOT / 2 * d - 0.7f * d, Offset(cx * d, cy * d), style = Stroke(1.4f * d))
              else drawCircle(c, DOT / 2 * d, Offset(cx * d, cy * d))
            }
          }
        }
        // Over it, what follows the pointer: the box or the dot it is on (for the text below)
        Box(
          Modifier.size(layout.width.dp, layout.height.dp).pointerInput(layout) {
            awaitPointerEventScope {
              while (true) {
                val event = awaitPointerEvent()
                if (event.type == PointerEventType.Exit) { hovered = null; continue }
                val at = event.changes.firstOrNull()?.position ?: continue
                val x = at.x / density
                val y = at.y / density
                pointer = Offset(x, y)
                val n = layout.nodes.indexOfFirst { x in it.x..(it.x + NODE_WIDTH) && y in it.y..(it.y + it.height) }
                val next = if (n < 0) null else layout.nodes[n].let { node ->
                  val i = ((y - node.y - HEADER) / DOT_STEP).toInt() * DOTS_PER_ROW + ((x - node.x - SIDE) / DOT_STEP).toInt()
                  val inDots = y >= node.y + HEADER && x >= node.x + SIDE && x < node.x + SIDE + DOTS_PER_ROW * DOT_STEP
                  Hovered(n, i.takeIf { inDots && it in node.locations.indices })
                }
                // Set only when it is something else: the same box or dot again draws nothing anew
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
          }
        }
      }
    }
  }
}
