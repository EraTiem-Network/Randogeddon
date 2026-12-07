package net.eratiem.randogeddon.webapp.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.relocation.BringIntoViewModifierNode
// The ancestor's request, named apart from the node's own bringIntoView it is called from
import androidx.compose.ui.relocation.bringIntoView as askAncestorToBringIntoView
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import net.eratiem.randogeddon.webapp.app.Platform

/** The page's margin at each side: 2 % of the window, at least this. */
private val MIN_MARGIN = 16.dp

/** The page's width ([PageFrame]'s), for a part deep in it that lays itself out tighter below [NARROW]; outside a frame: wide. */
val LocalPageWidth = compositionLocalOf { Dp.Infinity }

/**
 * The frame of the dashboard and of a share link's page: the page colour with the brand's tint on top, one scrolling
 * column as wide as the window less its margins (2 % each side; a 1440p or 2160p screen is used, not left empty at the
 * sides), whose text can be selected (and copied) anywhere ([Selectable]: within the panel it was begun in), its parts
 * [spacing] apart. [content] gets the page's width
 * ([maxWidth]) and the column's ([contentWidth]).
 */
@Composable
fun PageFrame(spacing: Dp, content: @Composable ColumnScope.(maxWidth: Dp, contentWidth: Dp) -> Unit) {
  val p = LocalPalette.current
  BoxWithConstraints(
    // The page colour first: the tint on top of it is translucent
    Modifier.fillMaxSize().background(p.background).background(
      Brush.verticalGradient(listOf(p.brandEnd.copy(alpha = if (p.dark) 0.06f else 0.07f), p.background, p.background))
    )
  ) {
    val pageWidth = maxWidth
    val margin = maxOf(MIN_MARGIN, maxWidth * 0.02f)
    val contentWidth = (maxWidth - margin * 2).coerceAtLeast(0.dp)
    Column(Modifier.fillMaxSize().scrolling().padding(horizontal = margin, vertical = 16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
      // What is outside the panels; each [Section], [Panel] and dialog part has a selection of its own
      Selectable {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(spacing)) {
          CompositionLocalProvider(LocalPageWidth provides pageWidth) { content(pageWidth, contentWidth) }
        }
      }
    }
  }
}

/** A selection this soon after a press takes the focus (for Ctrl+C); later, Tab passes the selection by. */
private const val SELECTION_FOCUS_MS = 2_000L

/**
 * Whether a selection has the focus, when the pointer last pressed in it, whether a pointer is pressed in it now and
 * when the last one was let go; not states: nothing is drawn from them.
 */
private class SelectionFocus {
  var focused = false
  var pressedAt = 0L
  var pressed = false
  var releasedAt = 0L
}

/**
 * Text in [content] can be selected (and copied), and a selection begun here stays here: it doesn't run on into the
 * panels around it (a [Selectable] inside another has its own selection, which the outer one passes by). [Section],
 * [Panel], [DialogCard], [TwoColumns], [Mono] and [LogView] bring their own; wrap what stands outside them (a header
 * card, a banner) in one. Unlike a plain [SelectionContainer], it isn't a stop of its own for Tab: it takes the focus
 * only when a selection begins in it, so Ctrl+C copies it. Pressing and marking text in it doesn't scroll the page
 * ([KeepPageStillNode]).
 */
@Composable
fun Selectable(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
  val state = remember { SelectionFocus() }
  // The same modifier on every composition: a new one would ask again whether it may keep the focus
  val pointerOnly = remember {
    Modifier
      .pointerInput(Unit) {
        awaitEachGesture {
          awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
          state.pressedAt = Platform.now()
          state.pressed = true
          try {
            // Until every pointer is up; only looked at, nothing consumed
            do {
              val event = awaitPointerEvent(PointerEventPass.Initial)
            } while (event.changes.any { it.pressed })
          } finally {
            // Also when the gesture is cancelled: a press never stays on
            state.pressed = false
            state.releasedAt = Platform.now()
          }
        }
      }
      .onFocusChanged { state.focused = it.isFocused }
      .focusProperties { canFocus = state.focused || Platform.now() - state.pressedAt < SELECTION_FOCUS_MS }
      .then(KeepPageStill(state))
  }
  SelectionContainer(modifier.then(pointerOnly), content = content)
}

/**
 * How long (ms) after the last pointer is let go a [Selectable] still keeps the page still: the selection's own
 * requests to be shown come on the press, while dragging and on the release, and the focus it takes on a press asks
 * too; some of them arrive a moment after the release.
 */
private const val PRESS_QUIET_MS = 500L

/** Puts a [KeepPageStillNode] reading [state] around a [Selectable]'s [SelectionContainer]; equal for one [state]. */
private class KeepPageStill(private val state: SelectionFocus) : ModifierNodeElement<KeepPageStillNode>() {
  override fun create() = KeepPageStillNode(state)

  override fun update(node: KeepPageStillNode) {
    node.state = state
  }

  override fun equals(other: Any?) = other is KeepPageStill && other.state === state

  override fun hashCode() = state.hashCode()
}

/**
 * Drops every request to bring something into view that reaches it while a pointer is pressed in its [Selectable] or
 * within [PRESS_QUIET_MS] after the last one is let go, and passes every other request on to the parts around it,
 * mapped to this node's coordinates. Pressing text makes the selection (and the focus the [SelectionContainer] takes)
 * ask to be shown, for an area that starts at the pressed point and may reach far below; in a part taller than the
 * window (a section, a panel, a log, the page's own outer selection), the page's column then scrolls that area's top
 * edge to the window's top, so the page jumps and the text under the pointer moves away while it is being marked.
 * Requests without a press still pass: a button or text field that Tab focuses, a lazy list's items, code that asks for
 * a row. An outer [Selectable] sees the same press, so it drops what an inner one passes up during it. The cost: a
 * selection dragged past the window's edge doesn't scroll the page by itself (the wheel still scrolls while dragging).
 */
private class KeepPageStillNode(var state: SelectionFocus) : Modifier.Node(), BringIntoViewModifierNode {
  override suspend fun bringIntoView(childCoordinates: LayoutCoordinates, boundsProvider: () -> Rect?) {
    if (state.pressed || Platform.now() - state.releasedAt < PRESS_QUIET_MS) return
    // Mapped again on every call: the parent may ask later, after the child moved
    askAncestorToBringIntoView { rectHere(childCoordinates, boundsProvider) }
  }

  /** The child's requested area (all of the child if it names none) in this node's coordinates; null once detached. */
  private fun rectHere(child: LayoutCoordinates, boundsProvider: () -> Rect?): Rect? {
    if (!isAttached || !child.isAttached) return null
    val here = requireLayoutCoordinates()
    if (!here.isAttached) return null
    val rect = boundsProvider() ?: Rect(0f, 0f, child.size.width.toFloat(), child.size.height.toFloat())
    return rect.translate(here.localBoundingBoxOf(child, clipBounds = false).topLeft)
  }
}

/**
 * The time now, moved on every 30 s and whenever [key] changes (new data): relative times ("5m ago") and durations
 * move on without new data.
 */
@Composable
fun rememberNow(key: Any?): Long {
  var now by remember { mutableLongStateOf(Platform.now()) }
  LaunchedEffect(Unit) {
    while (true) {
      delay(30_000)
      now = Platform.now()
    }
  }
  LaunchedEffect(key) { now = Platform.now() }
  return now
}
