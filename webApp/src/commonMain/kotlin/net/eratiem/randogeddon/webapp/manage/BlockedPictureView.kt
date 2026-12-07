package net.eratiem.randogeddon.webapp.manage

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.isCtrlPressed
import androidx.compose.ui.input.pointer.isMetaPressed
import androidx.compose.ui.input.pointer.isPrimaryPressed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.web.BlockedPicture
import net.eratiem.randogeddon.shared.web.MapPoint
import net.eratiem.randogeddon.shared.web.MapRect
import net.eratiem.randogeddon.shared.web.PictureMeasures.BOX_LINE
import net.eratiem.randogeddon.shared.web.PictureMeasures.BOX_PADDING
import net.eratiem.randogeddon.shared.web.PictureMeasures.BOX_WIDTH
import net.eratiem.randogeddon.shared.web.PictureMeasures.ITEM_HEIGHT
import net.eratiem.randogeddon.shared.web.PictureMeasures.ITEM_SIDE
import net.eratiem.randogeddon.shared.web.PictureMeasures.LINE
import net.eratiem.randogeddon.shared.web.PictureMeasures.LINE_SHOWN
import net.eratiem.randogeddon.shared.web.PictureMeasures.LINK_ROOM
import net.eratiem.randogeddon.shared.web.PictureMeasures.PANEL_HEADER
import net.eratiem.randogeddon.shared.web.PictureMeasures.PANEL_INSET
import net.eratiem.randogeddon.shared.web.PictureSpot
import net.eratiem.randogeddon.shared.web.PictureWay
import net.eratiem.randogeddon.shared.web.badgeWidth
import net.eratiem.randogeddon.shared.web.clickPins
import net.eratiem.randogeddon.shared.web.leastZoom
import net.eratiem.randogeddon.shared.web.mapClick
import net.eratiem.randogeddon.shared.web.mostZoom
import net.eratiem.randogeddon.shared.web.wheelZoom
import net.eratiem.randogeddon.webapp.app.LocalFonts
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.ui.GameIconImages
import net.eratiem.randogeddon.webapp.ui.Icon
import net.eratiem.randogeddon.webapp.ui.IconButton
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.Palette
import net.eratiem.randogeddon.webapp.ui.Tip

// The Blocked check section's answer as a picture (since 0.24.14): the shared layout ([BlockedPicture]) drawn on one
// canvas in a frame as wide as the card (since 0.24.16 also all the room of a dialog over the whole window or in full
// screen, the map's sizes), moved by dragging and zoomed with the wheel (or a pinch), the way of what is under the
// pointer standing out, kept by a click as on the generated map ([clickPins]).

/** The frame in the card at its tallest and its lowest (dp): a taller picture is moved in it. */
private const val FRAME_MOST = 520f
private const val FRAME_LEAST = 120f

/** The picture shown first no smaller than this, of its own size: a wider one is moved across. */
private const val START_LEAST = 0.7f

/** How strong what isn't on the way shown is drawn, of 1 (while a way is shown). */
private const val DIMMED = 0.32f

/** A panel's heading: the room at its sides, a game's icon in it and the room after the icon. */
private const val HEADING_SIDE = 8f
private const val ICON = 14f
private const val ICON_GAP = 5f

/** Kept free at a box's top right for the check mark of a check that is checked. */
private const val MARK_ROOM = 16f

/** An arrow head at a line's end: its length and half its width (dp). */
private const val ARROW = 6f
private const val ARROW_HALF = 3.5f

/** The start's count of copies: its badge's height and the room beside its number (dp). */
private const val BADGE = 14f
private const val BADGE_SIDE = 4f

/** Where the picture lies in its frame: [scale] (dp of the frame a dp of the picture), its top left [x], [y] in the frame. */
private data class PictureView(val scale: Float, val x: Float, val y: Float)

/**
 * [view] kept on a frame [frameWidth] by [frameHeight] showing a picture [width] by [height] (dp): along each side, a
 * picture no larger than the frame at its start (the chain begins at the left) or, [centred], in its middle (the frame
 * over the window, far larger than a small picture); a larger one covering it (no gap at either edge).
 */
private fun keep(
  view: PictureView, frameWidth: Float, frameHeight: Float, width: Float, height: Float, centred: Boolean = false,
): PictureView {
  fun along(at: Float, frame: Float, shown: Float) = when {
    shown > frame -> at.coerceIn(frame - shown, 0f)
    centred -> (frame - shown) / 2
    else -> 0f
  }
  return view.copy(x = along(view.x, frameWidth, width * view.scale), y = along(view.y, frameHeight, height * view.scale))
}

/** The scale that shows the whole picture in the frame, no larger than its own size. */
private fun fitScale(frameWidth: Float, frameHeight: Float, width: Float, height: Float): Float =
  min(1f, min(frameWidth / width.coerceAtLeast(1f), frameHeight / height.coerceAtLeast(1f)))

/**
 * The view shown first in a frame [frameWidth] wide, and the frame's height: the whole picture where it fits at no less
 * than [START_LEAST] of its size, else at that and moved to the start's height; the frame [given] tall where it is given
 * one (a picture smaller than that frame lies in its middle), else as tall as that needs, within [FRAME_LEAST] and
 * [FRAME_MOST].
 */
private fun startView(picture: BlockedPicture, frameWidth: Float, given: Float? = null): Pair<PictureView, Float> {
  val scale = fitScale(frameWidth, given ?: FRAME_MOST, picture.width, picture.height).coerceAtLeast(START_LEAST)
  val frameHeight = given ?: (picture.height * scale).coerceIn(FRAME_LEAST, FRAME_MOST)
  val start = picture.boxes.firstOrNull { it.start }?.middle ?: picture.items.firstOrNull { it.start }?.middle ?: 0f
  val view = keep(PictureView(scale, 0f, frameHeight / 2 - start * scale), frameWidth, frameHeight, picture.width, picture.height, given != null)
  return view to frameHeight
}

/** [size] values, each made by [make] the first time it is asked for and kept (`null` too). */
private class Lazily<T>(size: Int, private val make: (Int) -> T) {
  private val made = arrayOfNulls<Any>(size)
  private val done = BooleanArray(size)

  @Suppress("UNCHECKED_CAST")
  operator fun get(index: Int): T {
    if (!done[index]) {
      made[index] = make(index)
      done[index] = true
    }
    return made[index] as T
  }
}

/**
 * The texts the picture draws, each laid out the first time a frame draws it and kept for the picture (drawing them is
 * all a frame does with them): of a large picture only what is shown is measured, once.
 */
private class PictureTexts(
  /** Each box's lines: its name (or "a check"), how it stands, and its third line where it has one. */
  val boxes: Lazily<List<TextLayoutResult>>,
  /** Each box's chip ("+ n more"), each item's ("+ n more places"); `null`: none. */
  val boxChips: Lazily<TextLayoutResult?>,
  val itemChips: Lazily<TextLayoutResult?>,
  /** Each panel's slot name and its game after it (`null`: no room left). */
  val headings: Lazily<Pair<TextLayoutResult, TextLayoutResult?>>,
  /** Each item's name and whose it is after it (`null`: its waiting check's own slot), the start's count of copies. */
  val labels: Lazily<Pair<TextLayoutResult, TextLayoutResult?>>,
  val count: TextLayoutResult?,
  /** "one of" and "all of", where a box's lines part. */
  val oneOf: TextLayoutResult,
  val allOf: TextLayoutResult,
)

/** A box's colour of how it stands: reachable now good, blocked a trap's, the rest muted (as the text chain has them). */
private fun Palette.state(state: BlockedState): Color = when (state) {
  BlockedState.REACHABLE -> ok
  BlockedState.BLOCKED -> trap
  BlockedState.CHECKED, BlockedState.UNKNOWN -> muted
}

/** A link's curve as a path, at [d] pixels a dp. */
private fun curve(points: List<MapPoint>, d: Float) = Path().apply {
  val (start, first, second, end) = points
  moveTo(start.x * d, start.y * d)
  cubicTo(first.x * d, first.y * d, second.x * d, second.y * d, end.x * d, end.y * d)
}

/** An arrow head pointing right with its tip at [tip] (dp), at [d] pixels a dp. */
private fun arrow(tip: MapPoint, d: Float) = Path().apply {
  moveTo(tip.x * d, tip.y * d)
  lineTo((tip.x - ARROW) * d, (tip.y - ARROW_HALF) * d)
  lineTo((tip.x - ARROW) * d, (tip.y + ARROW_HALF) * d)
  close()
}

/** A rounded rectangle at [rect] (dp), filled or, with [stroke], its edge; at [d] pixels a dp. */
private fun DrawScope.rounded(rect: MapRect, colour: Color, corner: Float, d: Float, stroke: Stroke? = null) {
  val topLeft = Offset(rect.x * d, rect.y * d)
  val size = Size(rect.width * d, rect.height * d)
  if (stroke == null) drawRoundRect(colour, topLeft, size, CornerRadius(corner * d))
  else drawRoundRect(colour, topLeft, size, CornerRadius(corner * d), style = stroke)
}

/**
 * The picture of a Blocked check answer ([picture]) in a frame as wide as the card and as tall as it needs (up to
 * [FRAME_MOST]), or with [fill] as wide and as tall as the room it is given (the dialog over the window): slots as
 * panels, checks as boxes, items as pills, lines with arrow heads between them. A drag moves it, the wheel (or a pinch)
 * zooms at the pointer, the button in its corner shows it whole. The way of the box or pill under the pointer stands out
 * (back to the start and everything below it); a click keeps it ([pins], changed by [onPins], by [BlockedPicture.keys]),
 * a click on another shows that one instead, with Ctrl (or Command) a click adds or takes out, a click into empty space
 * lets go, as on the generated map. [away]: the picture is shown over the window meanwhile, so its frame keeps its place
 * here empty.
 *
 * A frame whose size changes while it is shown (the window resized, full screen coming or going) keeps a view moved by
 * hand (kept in the new frame); the view shown first is worked out anew.
 *
 * Since 0.24.18 a check is one box however many items lie at it: the lines of all of them end at its box, also where it
 * is laid out under another item far away ([BlockedPicture.links] has each line; the way of what is hovered or kept,
 * [BlockedPicture.wayOf], goes up along every one). An answer resolved fully can have up to a thousand boxes: a frame
 * draws only what meets it (panels, boxes, pills, the words where lines part, lines by their curve's bounds), and each
 * text is laid out the first time it is drawn and kept for the picture ([PictureTexts]).
 */
@Composable
internal fun BlockedPictureView(
  picture: BlockedPicture,
  pins: Set<String>,
  fill: Boolean = false,
  away: Boolean = false,
  onPins: (Set<String>) -> Unit,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current.sessionAdmin
  val fonts = LocalFonts.current
  val pixels = LocalDensity.current.density
  val currentPins by rememberUpdatedState(pins)
  val currentOnPins by rememberUpdatedState(onPins)
  var hovered by remember(picture) { mutableStateOf<PictureSpot?>(null) }
  // Moved or zoomed by hand; `null`: as shown first
  var manual by remember(picture) { mutableStateOf<PictureView?>(null) }
  // Where the frame is on the page, to tell a click from a drag (not drawn, so no state)
  val viewport = remember(picture) { arrayOfNulls<LayoutCoordinates>(1) }
  // On the card's ground a shade apart; a box's ground a shade off its panel's (as the map's inner panels)
  val ground = p.text.copy(alpha = if (p.dark) 0.05f else 0.035f).compositeOver(p.panel)
  val boxGround = p.text.copy(alpha = if (p.dark) 0.06f else 0.045f).compositeOver(p.panel)
  val reachGround = p.ok.copy(alpha = 0.13f).compositeOver(p.panel)

  // The games' icons, drawn in the panels' headings where a game has one (as the section's slot names show them)
  LaunchedEffect(Unit) { GameIconImages.ensure() }
  val paths = GameIconImages.paths
  val icons = remember { mutableStateMapOf<String, ImageBitmap>() }
  val games = remember(picture) { picture.panels.map { it.game }.distinct() }
  LaunchedEffect(paths, games) {
    for (game in games) {
      if (game in icons) continue
      val path = paths?.get(game) ?: continue
      GameIconImages.load(path)?.let { icons[game] = it }
    }
  }

  val measurer = rememberTextMeasurer(cacheSize = 0)
  val texts = remember(picture, p, fonts, t, pixels, paths) {
    fun style(size: Float, colour: Color, weight: FontWeight = FontWeight.Normal) =
      TextStyle(color = colour, fontSize = size.sp, fontWeight = weight, fontFamily = fonts.text)
    fun one(text: String, style: TextStyle, width: Float): TextLayoutResult = measurer.measure(
      text, style, TextOverflow.Ellipsis, softWrap = false, maxLines = 1,
      constraints = Constraints(maxWidth = ceil(max(1f, width) * pixels).toInt()),
    )
    val inBox = BOX_WIDTH - 2 * BOX_PADDING
    PictureTexts(
      boxes = Lazily(picture.boxes.size) { b ->
        val box = picture.boxes[b]
        val checked = box.state == BlockedState.CHECKED
        val name = one(
          box.check ?: t.blockedSomeCheck,
          style(11.5f, if (box.check == null || checked) p.muted else p.text, FontWeight.SemiBold),
          inBox - if (checked) MARK_ROOM else 0f,
        )
        val note = box.note
        val third = when {
          !box.third -> null
          note != null -> one(t.blockedBoxNote(note), style(11f, p.muted), inBox)
          box.by == BlockedBy.UNCLEAR -> one(t.blockedBoxUnclear, style(11f, p.muted), inBox)
          box.by == BlockedBy.NEVER -> one(t.blockedBoxNever, style(11f, p.trap), inBox)
          else -> one(t.blockedBoxMoreBesides, style(11f, p.muted), inBox)
        }
        listOfNotNull(name, one(t.blockedState(box.state), style(11f, p.state(box.state)), inBox), third)
      },
      boxChips = Lazily(picture.boxes.size) { b ->
        val box = picture.boxes[b]
        when {
          box.more > 0 -> one(t.blockedMore(box.more), style(10f, p.muted), BOX_WIDTH)
          box.otherItems > 0 -> one(t.blockedOtherItems(box.otherItems), style(10f, p.muted), BOX_WIDTH)
          else -> null
        }
      },
      itemChips = Lazily(picture.items.size) { i ->
        val item = picture.items[i]
        if (item.chip) one(t.blockedMorePlaces(item.morePlaces), style(10f, p.muted), item.rect.width + LINK_ROOM / 2) else null
      },
      headings = Lazily(picture.panels.size) { k ->
        val panel = picture.panels[k]
        val room = panel.rect.width - 2 * HEADING_SIDE - if (paths?.get(panel.game) != null) ICON + ICON_GAP else 0f
        val name = one(panel.slotName, style(11.5f, p.text, FontWeight.SemiBold), room)
        val left = room - name.size.width / pixels - ICON_GAP
        name to if (left >= 24f) one(panel.game, style(10f, p.muted), left) else null
      },
      labels = Lazily(picture.items.size) { i ->
        val item = picture.items[i]
        // The pill's inner width less the badge's room, as the layout counts them: the name is cut only by the text
        // really measured, where it is longer than what whose it is leaves of that
        val room = item.rect.width - 2 * ITEM_SIDE - if (item.start) badgeWidth(item.copies) else 0f
        val owner = if (item.own) null else one(" · ${item.playerName}", style(10.5f, p.muted), room / 2)
        val name = one(item.item, style(11f, p.item(item.flags), FontWeight.SemiBold), room - (owner?.size?.width ?: 0) / pixels)
        name to owner
      },
      count = picture.items.firstOrNull { it.start }?.let { one(it.copies.toString(), style(10f, p.onBrand, FontWeight.Bold), 40f) },
      oneOf = one(t.blockedOneOf, style(9.5f, p.muted, FontWeight.Medium), PANEL_INSET + LINK_ROOM - 4f),
      allOf = one(t.blockedAllOf, style(9.5f, p.muted, FontWeight.Medium), PANEL_INSET + LINK_ROOM - 4f),
    )
  }
  // The way shown: the pinned boxes' and pills' and the hovered one's, together; `null`: none
  val hot = remember(picture, pins, hovered) { picture.keys.filterValues { it in pins }.keys + listOfNotNull(hovered) }
  val way = remember(picture, hot) {
    if (hot.isEmpty()) null
    else hot.map { picture.wayOf(it) }.let { ways ->
      PictureWay(ways.flatMap { it.boxes }.toSet(), ways.flatMap { it.items }.toSet(), ways.flatMap { it.links }.toSet())
    }
  }

  BoxWithConstraints(if (fill) Modifier.fillMaxSize() else Modifier.fillMaxWidth()) {
    val frameWidth = maxWidth.value
    // To fill: all the height it is given (where it has a bound; else as tall as in the card)
    val given = if (fill && constraints.hasBoundedHeight) maxHeight.value else null
    val (first, frameHeight) = remember(picture, frameWidth, given) { startView(picture, frameWidth, given) }
    // In a frame it is given, a picture smaller than the frame lies in its middle
    val centred = given != null
    val view = manual?.let { keep(it, frameWidth, frameHeight, picture.width, picture.height, centred) } ?: first
    val current by rememberUpdatedState(view)
    val fit = fitScale(frameWidth, frameHeight, picture.width, picture.height)
    val least = leastZoom(fit)
    val most = mostZoom(fit)
    fun zoomed(from: PictureView, scale: Float, atX: Float, atY: Float): PictureView {
      val ratio = scale / from.scale
      return keep(PictureView(scale, atX - (atX - from.x) * ratio, atY - (atY - from.y) * ratio), frameWidth, frameHeight, picture.width, picture.height, centred)
    }
    val shape = RoundedCornerShape(10.dp)
    // A click (a press released within a few dp of it, as on the generated map) keeps the way of what it is on, or lets
    // go in empty space; a drag moves the picture, the wheel or a pinch zooms it. The mouse's press is taken here (after
    // the picture's own handlers saw it), so it begins no text selection in the card around it; a touch is left alone
    Box(
      Modifier.fillMaxWidth().height(frameHeight.dp).clip(shape).background(ground).border(1.dp, p.border.copy(alpha = 0.6f), shape)
        .onGloballyPositioned { viewport[0] = it }
        .pointerInput(picture) {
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
                  if (press != null && change.type != PointerType.Touch) change.consume()
                }
                PointerEventType.Move -> if (press?.let { mapClick(it, onPage) } == false) press = null
                PointerEventType.Release -> {
                  val from = press
                  press = null
                  if (from != null && mapClick(from, onPage)) {
                    val at = current
                    val spot = picture.at((change.position.x / density - at.x) / at.scale, (change.position.y / density - at.y) / at.scale)
                    val add = event.keyboardModifiers.isCtrlPressed || event.keyboardModifiers.isMetaPressed
                    val next = clickPins(currentPins, spot?.let { picture.keys[it] }, add)
                    if (next != currentPins) currentOnPins(next)
                  }
                }
              }
            }
          }
        }
        .pointerInput(picture, frameWidth, frameHeight) {
          detectTransformGestures { centroid, pan, zoom, _ ->
            var next = current
            if (zoom != 1f) {
              val scale = (next.scale * zoom).coerceIn(min(least, next.scale), max(most, next.scale))
              next = zoomed(next, scale, centroid.x / density, centroid.y / density)
            }
            if (pan != Offset.Zero) {
              next = keep(next.copy(x = next.x + pan.x / density, y = next.y + pan.y / density), frameWidth, frameHeight, picture.width, picture.height, centred)
            }
            if (next != current) manual = next
          }
        }
        .pointerInput(picture, frameWidth, frameHeight) {
          awaitPointerEventScope {
            while (true) {
              val event = awaitPointerEvent()
              if (event.type != PointerEventType.Scroll) continue
              val change = event.changes.firstOrNull() ?: continue
              val at = current
              val next = zoomed(at, wheelZoom(at.scale, change.scrollDelta.y, least, most), change.position.x / density, change.position.y / density)
              if (next != at) manual = next
              // The wheel zooms the picture, it doesn't scroll the page
              event.changes.forEach { it.consume() }
            }
          }
        }
        .pointerInput(picture) {
          // What the pointer is on: a box or a pill (only a change of it draws anew); a touch has no pointer that hovers
          awaitPointerEventScope {
            while (true) {
              val event = awaitPointerEvent()
              val change = event.changes.firstOrNull() ?: continue
              if (event.type == PointerEventType.Exit) {
                hovered = null
                continue
              }
              if (change.type == PointerType.Touch) continue
              val at = current
              val next = picture.at((change.position.x / density - at.x) / at.scale, (change.position.y / density - at.y) / at.scale)
              if (next != hovered) hovered = next
            }
          }
        },
    ) {
      // Shown over the window meanwhile: the frame alone, not the picture a second time
      if (!away) {
        Canvas(Modifier.fillMaxSize()) {
          val d = density
          // What of the picture the frame shows (dp of the picture): only what meets it is drawn
          val shown = MapRect(-view.x / view.scale, -view.y / view.scale, size.width / d / view.scale, size.height / d / view.scale)
          withTransform({
            translate(view.x * d, view.y * d)
            scale(view.scale, view.scale, Offset.Zero)
          }) {
            drawPicture(picture, texts, icons, way, hot, p, ground, boxGround, reachGround, d, shown)
          }
        }
        // Shows the whole picture again (faint while it is as shown first)
        Box(Modifier.align(Alignment.BottomEnd).padding(6.dp)) {
          Tip(t.blockedFit) {
            IconButton(
              { manual = PictureView(fit, 0f, 0f) }, Icon.ZOOM_FIT, Modifier.size(28.dp),
              tint = if (manual == null) p.muted else null, background = p.panel,
            )
          }
        }
      }
    }
  }
}

/** Whether [rect] and [other] meet (share a point), [grow] dp added round [rect]. */
private fun meets(rect: MapRect, other: MapRect, grow: Float = 0f): Boolean =
  rect.x - grow <= other.right && rect.right + grow >= other.x && rect.y - grow <= other.bottom && rect.bottom + grow >= other.y

/** The bounds of a line's curve: a cubic stays inside its points' hull, so within their least and most. */
private fun bounds(points: List<MapPoint>): MapRect {
  val left = points.minOf { it.x }
  val top = points.minOf { it.y }
  return MapRect(left, top, points.maxOf { it.x } - left, points.maxOf { it.y } - top)
}

/**
 * [picture] at [d] pixels a dp (the frame's move and zoom applied around it): the panels with their slots, the lines,
 * the words where a box's lines part, the boxes and the pills, each only where it meets [shown] (what the frame shows,
 * dp of the picture). With [way] (what is hovered or kept, [hot]): its lines in the accent and wider, the rest dimmed,
 * an accent edge round each of [hot].
 */
private fun DrawScope.drawPicture(
  picture: BlockedPicture,
  texts: PictureTexts,
  icons: Map<String, ImageBitmap>,
  way: PictureWay?,
  hot: Set<PictureSpot>,
  p: Palette,
  ground: Color,
  boxGround: Color,
  reachGround: Color,
  d: Float,
  shown: MapRect,
) {
  fun strength(on: Boolean) = if (way == null || on) 1f else DIMMED
  val dashes = PathEffect.dashPathEffect(floatArrayOf(4f * d, 3f * d))

  // The panels: a slot's checks in a column, its game's icon and its name above them
  picture.panels.forEachIndexed { k, panel ->
    if (!meets(panel.rect, shown)) return@forEachIndexed
    val a = strength(way != null && panel.boxes.any { it in way.boxes })
    rounded(panel.rect, p.panel.copy(alpha = a), 8f, d)
    rounded(panel.rect, p.border.copy(alpha = a), 8f, d, Stroke(1.2f * d))
    var x = panel.rect.x + HEADING_SIDE
    val (name, game) = texts.headings[k]
    val middle = panel.rect.y + PANEL_HEADER / 2 + 2f
    icons[panel.game]?.let { image ->
      // Fitted into its square, its shape kept
      val fit = min(ICON / image.width, ICON / image.height)
      val w = image.width * fit
      val h = image.height * fit
      drawImage(
        image, IntOffset.Zero, IntSize(image.width, image.height),
        IntOffset(((x + (ICON - w) / 2) * d).roundToInt(), ((middle - h / 2) * d).roundToInt()),
        IntSize((w * d).roundToInt().coerceAtLeast(1), (h * d).roundToInt().coerceAtLeast(1)), alpha = a,
      )
      x += ICON + ICON_GAP
    }
    drawText(name, topLeft = Offset(x * d, middle * d - name.size.height / 2f), alpha = a)
    game?.let { drawText(it, topLeft = Offset(x * d + name.size.width + ICON_GAP * d, middle * d - it.size.height / 2f), alpha = a) }
  }

  // The lines: thin and quiet, the way shown in the accent and wider; an arrow head at each far end. Also the lines to a
  // box laid out under another item, drawn across as the others
  picture.links.forEachIndexed { i, link ->
    if (!meets(bounds(link.points), shown, LINE_SHOWN + ARROW_HALF)) return@forEachIndexed
    val on = way != null && i in way.links
    val colour = if (on) p.accent else p.muted.copy(alpha = 0.75f * strength(false))
    drawPath(curve(link.points, d), colour, style = Stroke((if (on) LINE_SHOWN else LINE) * d, cap = StrokeCap.Round, join = StrokeJoin.Round))
    drawPath(arrow(link.points.last(), d), colour)
  }

  // Where a box's lines part: whether one of its items is enough or all are needed, on the frame's ground
  picture.boxes.indices.forEach { b ->
    val box = picture.boxes[b]
    // The words stand beside the box, in the room where the lines run
    if (!meets(box.rect, shown, LINK_ROOM)) return@forEach
    val by = picture.fork(b) ?: return@forEach
    val words = if (by == BlockedBy.ANY) texts.oneOf else texts.allOf
    val a = strength(way != null && b in way.boxes)
    val left = (box.rect.right + 3f) * d
    val top = box.middle * d - words.size.height - 2f * d
    drawRoundRect(ground.copy(alpha = 0.85f), Offset(left - 2f * d, top), Size(words.size.width + 4f * d, words.size.height.toFloat()), CornerRadius(3f * d))
    drawText(words, topLeft = Offset(left, top), alpha = a)
  }

  // The boxes: how each stands (green: reachable now; checked: muted with a check mark; not followed: dashed; the
  // check asked about with the accent's edge), its words, its chip below it
  picture.boxes.forEachIndexed { b, box ->
    // Its rect holds its chip below it
    if (!meets(box.rect, shown)) return@forEachIndexed
    val a = strength(way != null && b in way.boxes)
    val frame = MapRect(box.rect.x, box.rect.y, box.rect.width, box.frame)
    val reach = box.state == BlockedState.REACHABLE
    rounded(frame, (if (reach) reachGround else boxGround).copy(alpha = a), 6f, d)
    val (edge, width) = when {
      box.start -> p.accent to 2f
      reach -> p.ok to 1.4f
      box.state == BlockedState.CHECKED || box.state == BlockedState.UNKNOWN -> p.muted to 1.2f
      else -> p.border to 1.2f
    }
    rounded(frame, edge.copy(alpha = a), 6f, d, Stroke(width * d, pathEffect = if (box.state == BlockedState.UNKNOWN) dashes else null))
    texts.boxes[b].forEachIndexed { line, text ->
      val top = frame.y + BOX_PADDING + line * BOX_LINE
      drawText(text, topLeft = Offset((frame.x + BOX_PADDING) * d, top * d + (BOX_LINE * d - text.size.height) / 2f), alpha = a)
    }
    if (box.state == BlockedState.CHECKED) {
      // A check mark at its top right (the app's font has none)
      val r = frame.right - BOX_PADDING
      val mark = Path().apply {
        moveTo((r - 10f) * d, (frame.y + 12f) * d)
        lineTo((r - 6.5f) * d, (frame.y + 15.5f) * d)
        lineTo(r * d, (frame.y + 8f) * d)
      }
      drawPath(mark, p.muted.copy(alpha = a), style = Stroke(1.7f * d, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
    texts.boxChips[b]?.let { drawText(it, topLeft = Offset((frame.x + 3f) * d, (frame.bottom + 1.5f) * d), alpha = a) }
  }

  // The items' pills in their classification's colour (the item asked about a bit stronger, with its count of copies
  // still to come), whose it is where that isn't the waiting check's slot, the chip of places not drawn below
  picture.items.forEachIndexed { i, item ->
    // Its rect holds its chip below it, which may reach a little into the room after it
    if (!meets(item.rect, shown, LINK_ROOM / 2)) return@forEachIndexed
    val a = strength(way != null && i in way.items)
    val colour = p.item(item.flags)
    val pill = MapRect(item.rect.x, item.rect.y, item.rect.width, ITEM_HEIGHT)
    rounded(pill, colour.copy(alpha = (if (item.start) 0.28f else 0.14f) * a).compositeOver(ground.copy(alpha = a)), ITEM_HEIGHT / 2, d)
    rounded(pill, colour.copy(alpha = a), ITEM_HEIGHT / 2, d, Stroke((if (item.start) 2f else 1.2f) * d))
    val (name, owner) = texts.labels[i]
    val middle = pill.y + ITEM_HEIGHT / 2
    drawText(name, topLeft = Offset((pill.x + ITEM_SIDE) * d, middle * d - name.size.height / 2f), alpha = a)
    owner?.let { drawText(it, topLeft = Offset((pill.x + ITEM_SIDE) * d + name.size.width, middle * d - it.size.height / 2f), alpha = a) }
    if (item.start) texts.count?.let { count ->
      val w = count.size.width / d + 2 * BADGE_SIDE
      val badge = MapRect(pill.right - ITEM_SIDE / 2 - w, middle - BADGE / 2, w, BADGE)
      rounded(badge, colour.copy(alpha = a), BADGE / 2, d)
      drawText(count, topLeft = Offset((badge.x + BADGE_SIDE) * d, middle * d - count.size.height / 2f), alpha = a)
    }
    texts.itemChips[i]?.let { drawText(it, topLeft = Offset((pill.x + 4f) * d, (pill.bottom + 1.5f) * d), alpha = a) }
  }

  // What is hovered or kept: an edge in the accent round it
  for (spot in hot) {
    val rect = if (spot.item) picture.items.getOrNull(spot.index)?.let { MapRect(it.rect.x, it.rect.y, it.rect.width, ITEM_HEIGHT) }
    else picture.boxes.getOrNull(spot.index)?.let { MapRect(it.rect.x, it.rect.y, it.rect.width, it.frame) }
    if (rect == null) continue
    val out = MapRect(rect.x - 2f, rect.y - 2f, rect.width + 4f, rect.height + 4f)
    rounded(out, p.accent, if (spot.item) ITEM_HEIGHT / 2 + 2f else 8f, d, Stroke(1.6f * d))
  }
}
