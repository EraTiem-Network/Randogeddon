package net.eratiem.randogeddon.webapp.ui

import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import net.eratiem.randogeddon.shared.web.RangeRequest
import net.eratiem.randogeddon.shared.web.WindowedList
import net.eratiem.randogeddon.shared.web.rowAt
import net.eratiem.randogeddon.shared.web.scrollFraction
import net.eratiem.randogeddon.webapp.app.LocalTexts

/** A range route's answer: [rows] from [from] of [total] in all. */
class RangeAnswer<T>(val total: Int, val from: Int, val rows: List<T>)

/** How long a failed range waits before it is asked for again. */
private const val RETRY_MS = 3_000L

/**
 * A long list's rows from a range route ([load]: the rows from `from`, at most `count`; `null`: it failed), kept by a
 * [WindowedList]: loaded around what is shown, dropped far from it. Made anew for each filter (`remember(filter)`).
 * The rows are asked for by the [WindowedColumn] that shows them; where that column is shown only once [total] is known
 * (a *Loading…* or *nothing found* in its place before), [first] asks for the first range without it.
 */
@Stable
class WindowedRows<T>(batch: Int = 50, val load: suspend (from: Int, count: Int) -> RangeAnswer<T>?) {
  internal val list = WindowedList<T>(batch)
  internal var version by mutableIntStateOf(0)

  /** Grows with every failed range, after its [RETRY_MS] wait: a column shown asks again then (the list is unchanged). */
  internal var failures by mutableIntStateOf(0)
  internal var state: LazyListState? = null
  internal var scope: CoroutineScope? = null

  /** How many rows there are; `null` until the first answer. */
  val total: Int? get() = version.let { list.total }

  /** The row at [index] if it is loaded (the first: the newest of a feed). */
  operator fun get(index: Int): T? = version.let { list[index] }

  /** [rows] came in live on top (the first of them on top): the list stays where it is shown, unless it is on top. */
  fun insert(rows: List<T>) {
    if (rows.isEmpty() || list.total == null) return
    list.inserted(rows)
    version = list.version
    val s = state ?: return
    val first = s.firstVisibleItemIndex
    if (first > 0 || s.firstVisibleItemScrollOffset > 0) {
      val offset = s.firstVisibleItemScrollOffset
      // Moved down by as many rows (also when only part of the top row is scrolled past)
      scope?.launch { s.scrollToItem(first + rows.size, offset) }
    }
  }

  /** What the server has changed: the rows shown are asked for again, the list stays where it is. */
  fun refresh() {
    list.refresh()
    version = list.version
  }

  /**
   * Asks for the first range until it is answered, while nothing is known ([total] `null`): again [RETRY_MS] after
   * each failure, until the caller's coroutine ends. Does nothing once the total is known, or while a column has asked
   * for a range already (its answer brings the total).
   */
  suspend fun first() {
    while (list.total == null) {
      val request = list.next(0, list.batch - 1) ?: return
      fetch(request)
    }
  }

  /**
   * Asks for [request] and keeps its answer. A failure waits [RETRY_MS], then frees the range and raises [failures]:
   * a column shown asks again by itself, every [RETRY_MS] at most while it fails (one range at a time).
   */
  internal suspend fun fetch(request: RangeRequest) {
    try {
      val answer = load(request.from, request.count)
      if (answer == null) {
        delay(RETRY_MS)
        list.failed(request)
        failures++
      } else list.received(request, answer.total, answer.from, answer.rows)
      version = list.version
    } catch (e: CancellationException) {
      // Left unanswered (its column or effect gone, e.g. another tab shown): asked for again once it is shown again
      list.failed(request)
      throw e
    }
  }
}

/**
 * The rows of [rows] as a windowed list at most [maxHeight] high (`null`: as high as its [modifier] makes it): only
 * those shown are drawn, the scroll bar knows the whole list, the keys Page up and down, Home and End move it. A row not
 * loaded yet shows *Loading…* as high as the rows are on average. [empty]: shown instead of a list without rows.
 */
@Composable
fun <T> WindowedColumn(
  rows: WindowedRows<T>,
  modifier: Modifier = Modifier,
  maxHeight: Dp? = 420.dp,
  state: LazyListState = rememberLazyListState(),
  empty: (@Composable () -> Unit)? = null,
  row: @Composable (T) -> Unit,
) = WindowedColumnIndexed(rows, modifier, maxHeight, state, empty) { _, item -> row(item) }

/** As [WindowedColumn], each row with its place in the list (e.g. for stripes). */
@Composable
fun <T> WindowedColumnIndexed(
  rows: WindowedRows<T>,
  modifier: Modifier = Modifier,
  maxHeight: Dp? = 420.dp,
  state: LazyListState = rememberLazyListState(),
  empty: (@Composable () -> Unit)? = null,
  row: @Composable (Int, T) -> Unit,
) {
  val scope = rememberCoroutineScope()
  rows.state = state
  rows.scope = scope
  // Asks for what is shown and a batch ahead, drops what is far away: after each scroll, resize, answer and change, and
  // after each failed range (its wait over), so that a failure is asked again without a scroll
  LaunchedEffect(rows, state) {
    var lastFirst = 0
    snapshotFlow {
      val info = state.layoutInfo.visibleItemsInfo
      Triple(info.firstOrNull()?.index ?: 0, info.lastOrNull()?.index ?: 0, rows.version to rows.failures)
    }.collect { (first, last, _) ->
      val forward = first >= lastFirst
      lastFirst = first
      if (rows.list.drop(first, last) > 0) rows.version = rows.list.version
      // Before the first layout of rows: as many as a batch could show
      val request = rows.list.next(first, if (last == 0) rows.list.batch - 1 else last, forward) ?: return@collect
      rows.fetch(request)
    }
  }
  val total = rows.total
  if (total == 0 && empty != null) {
    empty()
    return
  }
  val density = LocalDensity.current
  val texts = LocalTexts.current
  val p = LocalPalette.current
  val placeholder = with(density) { rows.list.estimate.toDp() }
  LazyColumn(
    (if (maxHeight != null) modifier.heightIn(max = maxHeight) else modifier).listKeys(state, scope) { total ?: 0 }
      .listScrollBar(state) { total ?: 0 },
    state = state,
  ) {
    items(total ?: 0) { index ->
      val item = rows[index]
      if (item == null) {
        Box(Modifier.fillMaxWidth().height(placeholder)) { Txt(texts.dialogs.loading, size = 12.sp, color = p.muted) }
      } else {
        Column(Modifier.fillMaxWidth().onSizeChanged { rows.list.measured(index, it.height.toFloat()) }) { row(index, item) }
      }
    }
  }
}

/**
 * Every row of [items] as a windowed list at most [maxHeight] high: as [WindowedColumn] for rows the web app has
 * whole (only those shown are drawn). [key]: a row's own key, so that it keeps its place when rows come in.
 */
@Composable
fun <T> WindowedColumn(
  items: List<T>,
  modifier: Modifier = Modifier,
  maxHeight: Dp? = 420.dp,
  state: LazyListState = rememberLazyListState(),
  key: ((T) -> Any)? = null,
  row: @Composable (T) -> Unit,
) {
  val scope = rememberCoroutineScope()
  LazyColumn(
    (if (maxHeight != null) modifier.heightIn(max = maxHeight) else modifier).listKeys(state, scope) { items.size }
      .listScrollBar(state) { items.size },
    state = state,
  ) {
    itemsIndexed(items, key = key?.let { k -> { _: Int, item: T -> k(item) } }) { _, item -> Column(Modifier.fillMaxWidth()) { row(item) } }
  }
}

/** Page up and down, Home and End move a list that has the focus (a click or Tab gives it). */
private fun Modifier.listKeys(state: LazyListState, scope: CoroutineScope, total: () -> Int): Modifier =
  onKeyEvent { event ->
    if (event.type != KeyEventType.KeyDown) return@onKeyEvent false
    val shown = state.layoutInfo.visibleItemsInfo.size.coerceAtLeast(1)
    val target = when (event.key) {
      Key.PageDown -> state.firstVisibleItemIndex + shown
      Key.PageUp -> state.firstVisibleItemIndex - shown
      Key.MoveHome -> 0
      Key.MoveEnd -> total() - 1
      Key.DirectionDown -> state.firstVisibleItemIndex + 1
      Key.DirectionUp -> state.firstVisibleItemIndex - 1
      else -> return@onKeyEvent false
    }
    scope.launch { state.scrollToItem(target.coerceIn(0, (total() - 1).coerceAtLeast(0))) }
    true
  }.focusable()

/** The thumb's width, its distance from the edge, the strip along the edge that takes the mouse, its least height. */
private val THUMB = 6.dp
private val INSET = 3.dp
private val GRIP = 14.dp
private val MIN_THUMB = 28.dp

/**
 * A windowed list's scroll bar: as long as the whole list of [total] rows (those not loaded counted as high as the
 * others), so that it doesn't jump while rows load. The mouse drags the thumb, or a click beside it jumps there.
 */
private fun Modifier.listScrollBar(state: LazyListState, total: () -> Int): Modifier = composedScrollBar(state, total)

@Composable
private fun scrollBarColour(dragging: Boolean, state: LazyListState) =
  LocalPalette.current.muted.copy(alpha = if (dragging || state.isScrollInProgress) 0.75f else 0.4f)

private fun Modifier.composedScrollBar(state: LazyListState, total: () -> Int): Modifier = composed {
  val scope = rememberCoroutineScope()
  var dragging by remember { mutableStateOf(false) }
  val colour = scrollBarColour(dragging, state)
  fun visible() = state.layoutInfo.visibleItemsInfo.size.coerceAtLeast(1)
  fun thumbOf(viewport: Float, minThumb: Float): Float = maxOf(minThumb, viewport * visible() / total().coerceAtLeast(1))
  this
    .pointerInput(state) {
      awaitEachGesture {
        val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
        val n = total()
        if (down.type == PointerType.Touch || n <= visible()) return@awaitEachGesture
        if (down.position.x < size.width - GRIP.toPx()) return@awaitEachGesture
        val viewport = size.height.toFloat()
        val thumb = thumbOf(viewport, MIN_THUMB.toPx())
        val track = (viewport - thumb).coerceAtLeast(1f)
        fun jump(y: Float) {
          val row = rowAt(((y - thumb / 2) / track), visible(), n)
          scope.launch { state.scrollToItem(row) }
        }
        jump(down.position.y)
        down.consume()
        dragging = true
        while (true) {
          val event = awaitPointerEvent(PointerEventPass.Initial)
          val change = event.changes.firstOrNull { it.id == down.id } ?: break
          if (!change.pressed) break
          if (change.position.y != change.previousPosition.y) jump(change.position.y)
          change.consume()
        }
        dragging = false
      }
    }
    .drawWithContent {
      drawContent()
      val n = total()
      val info = state.layoutInfo.visibleItemsInfo
      if (n <= info.size || info.isEmpty()) return@drawWithContent
      val viewport = size.height
      val thumb = thumbOf(viewport, MIN_THUMB.toPx())
      val firstHeight = info.first().size.toFloat()
      val fraction = scrollFraction(state.firstVisibleItemIndex, state.firstVisibleItemScrollOffset.toFloat(), firstHeight, info.size, n)
      val width = THUMB.toPx()
      drawRoundRect(
        color = colour,
        topLeft = Offset(size.width - width - INSET.toPx(), (viewport - thumb) * fraction),
        size = Size(width, thumb),
        cornerRadius = CornerRadius(width / 2, width / 2),
      )
    }
}
