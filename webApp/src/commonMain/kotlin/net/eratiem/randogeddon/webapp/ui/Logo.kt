package net.eratiem.randogeddon.webapp.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** The side of the box the mark is drawn in (its SVG files' `viewBox`), in its own units. */
private const val BOX = 128f

/** From this size up the full form is drawn ([MarkForm.FULL]), below it the small one ([MarkForm.SMALL]). */
private val FULL_FROM = 28.dp

/**
 * Randogeddon's mark: a die falling like a meteor, a dark die showing its six (each pip in its own colour) in an orange
 * and yellow fire. Drawn here (no picture file loaded), so it is there with the first frame and sharp at every [size];
 * from 28 dp up the full form (`logo/mark.svg`), below it the small one (`logo/mark-small.svg`: a larger die, a
 * shorter fire). The same in every theme, on a light or a dark ground. Decoration beside the name: it has no
 * semantics of its own (the name is what is read).
 */
@Composable
fun Logo(size: Dp, modifier: Modifier = Modifier) {
  val form = if (size >= FULL_FROM) MarkForm.FULL else MarkForm.SMALL
  Canvas(modifier.size(size)) {
    scale(this.size.minDimension / BOX, pivot = Offset.Zero) { form.draw(this) }
  }
}

/** The die's six pips: its left column from the top, then its right one. */
private val PIP_COLORS = listOf(
  Color(0xFFC97682), Color(0xFFD9A07D), Color(0xFFEEE391),
  Color(0xFF75C275), Color(0xFF767EBD), Color(0xFFCA94C2),
)
private val DIE = Color(0xFF24232E)
private val DIE_EDGE = Color(0xFF07070C)
private val FIRE_RED = Color(0xFFFF5A2A)
private val FIRE_ORANGE = Color(0xFFFF9433)
private val FIRE_YELLOW = Color(0xFFFFD451)

/**
 * One form of the mark, in the 128 units of its SVG file, built once (its fire's path isn't made again for each frame)
 * and scaled by [Logo] to its size. Its [fire] is one path, its tip up, around the die's middle at ([center],
 * [center]); each of its [layers] is that path scaled by its factor, the whole fire turned 45° to the left. The die on
 * top is a square of [die] units with corners of [corner] and an edge of [edge], turned 14° to the right, its pips of
 * radius [pip] at [pipX] from the middle to each side and [pipY] up and down.
 */
private class MarkForm(
  val center: Float,
  val fire: Path,
  val layers: List<Pair<Float, Color>>,
  val die: Float,
  val corner: Float,
  val edge: Float,
  val pip: Float,
  val pipX: Float,
  val pipY: Float,
) {
  fun draw(scope: DrawScope) = with(scope) {
    // The form's own middle: inside the scope, a bare `center` is the drawing area's
    val middle = this@MarkForm.center
    translate(middle, middle) {
      rotate(-45f, pivot = Offset.Zero) {
        for ((factor, color) in layers) scale(factor, pivot = Offset.Zero) { drawPath(fire, color) }
      }
      rotate(14f, pivot = Offset.Zero) {
        val topLeft = Offset(-die / 2, -die / 2)
        val square = Size(die, die)
        val round = CornerRadius(corner)
        // Filled first, its edge on top (centred on the square's border, as an SVG stroke is)
        drawRoundRect(DIE, topLeft, square, round)
        drawRoundRect(DIE_EDGE, topLeft, square, round, style = Stroke(edge))
        PIP_COLORS.forEachIndexed { i, color ->
          drawCircle(color, pip, Offset(if (i < 3) -pipX else pipX, (i % 3 - 1) * pipY))
        }
      }
    }
  }

  // Each made when it is first drawn, not when the program starts
  companion object {
    /** `logo/mark.svg`: a fire of three layers, the die a square of 42. */
    val FULL by lazy {
      MarkForm(
        center = 80f,
        fire = Path().apply {
          moveTo(-40f, 0f)
          cubicTo(-40f, -30f, -31f, -52f, -23f, -80f)
          cubicTo(-21f, -62f, -15f, -52f, -11f, -45f)
          cubicTo(-9f, -66f, -4f, -86f, 0f, -104f)
          cubicTo(4f, -86f, 9f, -66f, 11f, -45f)
          cubicTo(15f, -52f, 20f, -60f, 23f, -72f)
          cubicTo(31f, -50f, 40f, -30f, 40f, 0f)
          // The SVG's arc (radius 40, clockwise, through the bottom) back to the start
          arcTo(Rect(-40f, -40f, 40f, 40f), 0f, 180f, false)
          close()
        },
        layers = listOf(0.9f to FIRE_RED, 0.74f to FIRE_ORANGE, 0.58f to FIRE_YELLOW),
        die = 42f, corner = 9f, edge = 4f, pip = 4.3f, pipX = 8.5f, pipY = 11.5f,
      )
    }

    /** `logo/mark-small.svg`, for 24 px and below: a shorter fire of two layers, a larger die (a square of 58). */
    val SMALL by lazy {
      MarkForm(
        center = 75f,
        fire = Path().apply {
          moveTo(-40f, 0f)
          cubicTo(-40f, -24f, -30f, -40f, -22f, -60f)
          cubicTo(-20f, -49f, -14f, -43f, -10f, -40f)
          cubicTo(-8f, -52f, -3f, -63f, 0f, -74f)
          cubicTo(3f, -63f, 8f, -52f, 10f, -40f)
          cubicTo(14f, -44f, 19f, -48f, 22f, -55f)
          cubicTo(30f, -40f, 40f, -24f, 40f, 0f)
          arcTo(Rect(-40f, -40f, 40f, 40f), 0f, 180f, false)
          close()
        },
        layers = listOf(1.2f to FIRE_RED, 0.9f to FIRE_YELLOW),
        die = 58f, corner = 13f, edge = 6f, pip = 6.4f, pipX = 11.5f, pipY = 16f,
      )
    }
  }
}
