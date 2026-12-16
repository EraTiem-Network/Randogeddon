package net.eratiem.randogeddon.shared.web

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sign
import net.eratiem.randogeddon.shared.web.PictureMeasures.LINK_CORNER

// The Blocked check's picture as its frame shows it (the old app's manage/BlockedPictureView.kt, 0.24.14 to 0.24.19):
// where the picture lies in its frame (the view shown first, kept on the frame when moved or zoomed), and the shape
// of its lines (level and upright pieces with rounded corners, the room of the words where a box's lines part) as
// SVG paths. Copied in 0.25.8 for the new web app, which draws it in the page instead of on a canvas; the old app
// keeps its own copy until it goes. Sizes are dp, which are CSS pixels.

/** The frame's measures and how it shows a picture first. */
object PictureFrame {
  /** The frame in the card at its tallest and its lowest: a taller picture is moved in it. */
  const val FRAME_MOST = 520f
  const val FRAME_LEAST = 120f

  /** The picture shown first no smaller than this, of its own size: a wider one is moved across. */
  const val START_LEAST = 0.7f

  /** How strong what isn't on the way shown is drawn, of 1 (while a way is shown). */
  const val DIMMED = 0.32f

  /** A panel's heading: the room at its sides, a game's icon in it and the room after the icon. */
  const val HEADING_SIDE = 8f
  const val ICON = 14f
  const val ICON_GAP = 5f

  /** Kept free at a box's top right for the check mark of a check that is checked. */
  const val MARK_ROOM = 16f

  /** An arrow head at a line's end: its length and half its width. */
  const val ARROW = 6f
  const val ARROW_HALF = 3.5f

  /**
   * The words where a box's lines part ("one of", "all of"): where they begin after the box's edge, their room at
   * most, the ground under them beyond them on each side, how far above the line's middle that ground ends, how tall
   * the band above the line is that they may fill, how far an upright line stays from their ground, and the least
   * room they are drawn in.
   */
  const val WORDS_AT = 3f
  const val WORDS_MOST = 52f
  const val WORDS_PAD = 2f
  const val WORDS_ABOVE = 2f
  const val WORDS_BAND = 18f
  const val WORDS_CLEAR = 2.5f
  const val WORDS_LEAST = 14f

  /** The start's count of copies: its badge's height and the room beside its number. */
  const val BADGE = 14f
  const val BADGE_SIDE = 4f
}

/**
 * Where the picture lies in its frame: [scale] (px of the frame a dp of the picture), its top left [x], [y] in the
 * frame.
 */
data class PictureView(val scale: Float, val x: Float, val y: Float)

/**
 * [view] kept on a frame [frameWidth] by [frameHeight] showing a picture [width] by [height]: along each side, a
 * picture no larger than the frame at its start (the chain begins at the left) or, [centred], in its middle (the frame
 * over the window, far larger than a small picture); a larger one covering it (no gap at either edge).
 */
fun keepPicture(
  view: PictureView,
  frameWidth: Float,
  frameHeight: Float,
  width: Float,
  height: Float,
  centred: Boolean = false,
): PictureView {
  fun along(at: Float, frame: Float, shown: Float) = when {
    shown > frame -> at.coerceIn(frame - shown, 0f)
    centred -> (frame - shown) / 2
    else -> 0f
  }
  return view.copy(
    x = along(view.x, frameWidth, width * view.scale),
    y = along(view.y, frameHeight, height * view.scale),
  )
}

/** The scale that shows the whole picture in the frame, no larger than its own size. */
fun pictureFitScale(frameWidth: Float, frameHeight: Float, width: Float, height: Float): Float =
  min(1f, min(frameWidth / width.coerceAtLeast(1f), frameHeight / height.coerceAtLeast(1f)))

/** The view shown first ([view]) and the frame's height ([height]). */
data class PictureStart(val view: PictureView, val height: Float)

/**
 * The view shown first in a frame [frameWidth] wide, and the frame's height: the whole picture where it fits at no less
 * than [PictureFrame.START_LEAST] of its size, else at that and moved to the start's height; the frame [given] tall
 * where it is given one (a picture smaller than that frame lies in its middle), else as tall as that needs, within
 * [PictureFrame.FRAME_LEAST] and [PictureFrame.FRAME_MOST].
 */
fun pictureStart(picture: BlockedPicture, frameWidth: Float, given: Float? = null): PictureStart {
  val scale = pictureFitScale(frameWidth, given ?: PictureFrame.FRAME_MOST, picture.width, picture.height)
    .coerceAtLeast(PictureFrame.START_LEAST)
  val frameHeight = given ?: (picture.height * scale).coerceIn(PictureFrame.FRAME_LEAST, PictureFrame.FRAME_MOST)
  val start = picture.boxes.firstOrNull { it.start }?.middle ?: picture.items.firstOrNull { it.start }?.middle ?: 0f
  val view = keepPicture(
    PictureView(scale, 0f, frameHeight / 2 - start * scale), frameWidth, frameHeight, picture.width, picture.height,
    given != null,
  )
  return PictureStart(view, frameHeight)
}

/** [from] zoomed to [scale] at ([atX], [atY]) of the frame, kept on it. */
fun pictureZoomed(
  from: PictureView,
  scale: Float,
  atX: Float,
  atY: Float,
  frameWidth: Float,
  frameHeight: Float,
  width: Float,
  height: Float,
  centred: Boolean,
): PictureView {
  val ratio = scale / from.scale
  return keepPicture(
    PictureView(scale, atX - (atX - from.x) * ratio, atY - (atY - from.y) * ratio), frameWidth, frameHeight, width,
    height, centred,
  )
}

/** A corner of a line: its point, the way the line comes in and the way it goes on ([direction]). */
private data class Corner(val at: MapPoint, val inward: Int, val outward: Int)

/** Which way a piece from [from] to [to] runs: 0 right, 1 left, 2 down, 3 up (level: below 2). */
private fun direction(from: MapPoint, to: MapPoint): Int = when {
  to.x > from.x -> 0
  to.x < from.x -> 1
  to.y > from.y -> 2
  else -> 3
}

/** A level or upright piece's length. */
private fun length(from: MapPoint, to: MapPoint): Float = abs(to.x - from.x) + abs(to.y - from.y)

/**
 * The shape of [picture]'s lines, worked out once for the picture (its links being polylines of level and upright
 * pieces).
 *
 * [radii]: each link's radius at each of its points (0 at its ends and where it doesn't turn). A corner is rounded by
 * [LINK_CORNER], at most half the shorter of its two pieces; lines that run together turn at the same point the same
 * way, and they take the least radius any of them may have there, so that their rounded corners lie on each other too.
 *
 * [bounds]: each link's least and most of its points (its rounded corners stay inside them).
 *
 * [words]: each box's room for its words where its lines part (0: none, or too little to be drawn):
 * [PictureFrame.WORDS_MOST], less where an upright line passes beside the box at the words' height, so that the words'
 * ground never hides a line.
 */
class PictureLineView(picture: BlockedPicture) {
  val radii: List<FloatArray>
  val bounds: List<MapRect>
  val words: FloatArray

  init {
    val links = picture.links
    // The least radius a line may have at each corner, over every line turning there the same way
    val corners = HashMap<Corner, Float>()
    fun corner(points: List<MapPoint>, i: Int) =
      Corner(points[i], direction(points[i - 1], points[i]), direction(points[i], points[i + 1]))
    for (link in links) {
      val points = link.points
      for (i in 1 until points.size - 1) {
        val key = corner(points, i)
        // Both pieces level or both upright: no corner
        val own = if (key.inward / 2 == key.outward / 2) 0f
        else minOf(LINK_CORNER, length(points[i - 1], points[i]) / 2, length(points[i], points[i + 1]) / 2)
        corners[key] = corners[key]?.let { min(it, own) } ?: own
      }
    }
    radii = links.map { link ->
      val points = link.points
      FloatArray(points.size) { i -> if (i == 0 || i == points.size - 1) 0f else corners.getValue(corner(points, i)) }
    }
    bounds = links.map { link ->
      val points = link.points.ifEmpty { listOf(MapPoint(0f, 0f)) }
      val left = points.minOf { it.x }
      val top = points.minOf { it.y }
      MapRect(left, top, points.maxOf { it.x } - left, points.maxOf { it.y } - top)
    }

    // Every upright piece (its x, its top and its bottom), by x
    val upright = links.flatMap { link ->
      link.points.zipWithNext().filter { (a, b) -> a.x == b.x && a.y != b.y }
        .map { (a, b) -> Triple(a.x, min(a.y, b.y), max(a.y, b.y)) }
    }.sortedBy { it.first }
    val f = PictureFrame
    val far = f.WORDS_AT + f.WORDS_MOST + f.WORDS_PAD + f.WORDS_CLEAR
    words = FloatArray(picture.boxes.size) { b ->
      if (picture.fork(b) == null) return@FloatArray 0f
      val box = picture.boxes[b]
      val edge = box.rect.right
      // The band the words stand in: above the line leaving the box at its middle
      val bottom = box.middle - f.WORDS_ABOVE
      val top = bottom - f.WORDS_BAND
      // The first upright piece right of the box's edge (pieces sorted by x)
      var from = 0
      var to = upright.size
      while (from < to) {
        val mid = (from + to) / 2
        if (upright[mid].first <= edge) from = mid + 1 else to = mid
      }
      var room = f.WORDS_MOST
      var k = from
      while (k < upright.size && upright[k].first < edge + far) {
        val (x, high, low) = upright[k]
        if (high < bottom && low > top) {
          room = min(room, x - f.WORDS_CLEAR - f.WORDS_PAD - (edge + f.WORDS_AT))
          break
        }
        k++
      }
      if (room < f.WORDS_LEAST) 0f else room
    }
  }
}

/** A number as an SVG path's: at most two decimals, no trailing zeros. */
private fun svg(value: Float): String {
  val hundredths = kotlin.math.round(value * 100).toLong()
  val sign = if (hundredths < 0) "-" else ""
  val whole = abs(hundredths) / 100
  val rest = abs(hundredths) % 100
  return when {
    rest == 0L -> "$sign$whole"
    rest % 10 == 0L -> "$sign$whole.${rest / 10}"
    else -> "$sign$whole.${rest.toString().padStart(2, '0')}"
  }.let { if (it == "-0") "0" else it }
}

/**
 * A link's line as an SVG path: its level and upright pieces, each corner rounded by its radius in [radii] (a
 * quadratic around the corner's point). Where it enters its target level, it stops half an arrow head short: the head
 * drawn over its end covers the rest, so a translucent line isn't doubled under it.
 */
fun linkPath(points: List<MapPoint>, radii: FloatArray): String {
  if (points.size < 2) return ""
  val out = StringBuilder()
  val first = points.first()
  out.append("M").append(svg(first.x)).append(' ').append(svg(first.y))
  for (i in 1 until points.size - 1) {
    val at = points[i]
    val r = radii[i]
    if (r <= 0f) {
      out.append("L").append(svg(at.x)).append(' ').append(svg(at.y))
      continue
    }
    val before = points[i - 1]
    val after = points[i + 1]
    out.append("L").append(svg(at.x - (at.x - before.x).sign * r)).append(' ')
      .append(svg(at.y - (at.y - before.y).sign * r))
    out.append("Q").append(svg(at.x)).append(' ').append(svg(at.y)).append(' ')
      .append(svg(at.x + (after.x - at.x).sign * r)).append(' ').append(svg(at.y + (after.y - at.y).sign * r))
  }
  val end = points.last()
  val before = points[points.size - 2]
  val short = if (end.y != before.y || end.x <= before.x) 0f
  else min(PictureFrame.ARROW / 2, end.x - before.x - radii[points.size - 2]).coerceAtLeast(0f)
  out.append("L").append(svg(end.x - short)).append(' ').append(svg(end.y))
  return out.toString()
}

/** An arrow head pointing right with its tip at [tip], as an SVG path. */
fun arrowPath(tip: MapPoint): String {
  val f = PictureFrame
  return "M${svg(tip.x)} ${svg(tip.y)}L${svg(tip.x - f.ARROW)} ${svg(tip.y - f.ARROW_HALF)}" +
    "L${svg(tip.x - f.ARROW)} ${svg(tip.y + f.ARROW_HALF)}Z"
}

/** Whether [rect] and [other] meet (share a point), [grow] added round [rect]. */
fun pictureMeets(rect: MapRect, other: MapRect, grow: Float = 0f): Boolean =
  rect.x - grow <= other.right && rect.right + grow >= other.x &&
    rect.y - grow <= other.bottom && rect.bottom + grow >= other.y
