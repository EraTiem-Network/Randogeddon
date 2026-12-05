package net.eratiem.randogeddon.shared.web

/**
 * A range of rows asked for: [count] rows from [from], asked in [generation] (a new filter starts the next one) when
 * [shift] rows had come in on top of the list (live): an answer lands where those rows are now.
 */
data class RangeRequest(val from: Int, val count: Int, val generation: Int, val shift: Int)

/**
 * A long list's rows as far as they are loaded (Phase 24): the web app's windowed lists. The list has [total] rows
 * (from the server's first answer on); those near what is shown are loaded [batch] at a time in the direction of
 * scrolling ([next]), those far away are dropped ([drop]) and loaded again when scrolled back. Each row's height is kept
 * once measured, and the others are estimated from them ([height]), so that the scroll bar knows the whole list and
 * doesn't jump. Rows that come in live on top ([inserted]) move the others down, and where the list is shown with them
 * ([keptFirst]). One range is asked at a time; an answer that doesn't fill what is shown asks for the next at once.
 */
class WindowedList<T>(
  val batch: Int = 50,
  /** How many batches beyond what is shown are kept each way before they are dropped. */
  private val keep: Int = 3,
  /** A row's height until any is measured (the unit is the caller's: pixels). */
  private val defaultHeight: Float = 32f,
) {
  init {
    require(batch > 0 && keep >= 1)
  }

  /** How many rows the list has; `null` before the first answer. */
  var total: Int? = null
    private set

  /** Grows with every change of the rows or the total: what is shown follows it. */
  var version: Int = 0
    private set

  /** Grows with every new start ([reset]): an older answer is dropped. */
  var generation: Int = 0
    private set

  private val rows = HashMap<Int, T>()
  private val heights = HashMap<Int, Float>()
  private var measuredSum = 0f
  private var measuredCount = 0
  private var pending: RangeRequest? = null
  private var shift = 0

  /** The row at [index], `null` while it isn't loaded. */
  operator fun get(index: Int): T? = rows[index]

  /** How many rows are loaded now. */
  val loaded: Int get() = rows.size

  /** Whether a range is asked for and not answered yet. */
  val waiting: Boolean get() = pending != null

  /** The average of the measured heights, else the default. */
  val estimate: Float get() = if (measuredCount == 0) defaultHeight else measuredSum / measuredCount

  /** [index]'s height: as measured, else [estimate]. */
  fun height(index: Int): Float = heights[index] ?: estimate

  /** [index] was drawn [height] high. */
  fun measured(index: Int, height: Float) {
    if (height <= 0f) return
    val before = heights.put(index, height)
    if (before == null) {
      measuredSum += height
      measuredCount++
    } else measuredSum += height - before
  }

  /**
   * The next range to ask for while rows [first] to [last] are shown (scrolling down: [forward]), or `null`: all of
   * them are loaded (and a batch ahead), or a range is asked for already. Before the total is known: the first batch.
   */
  fun next(first: Int, last: Int, forward: Boolean = true): RangeRequest? {
    if (pending != null) return null
    val t = total ?: return ask(0, batch)
    if (t == 0) return null
    val lo = first.coerceIn(0, t - 1)
    val hi = last.coerceIn(lo, t - 1)
    // What is shown, then a batch ahead in the direction of scrolling, then half a batch behind
    val shown = (lo..hi).let { if (forward) it else it.reversed() }
    val ahead = if (forward) (hi + 1..minOf(t - 1, hi + batch)) else (lo - 1 downTo maxOf(0, lo - batch))
    val behind = if (forward) (lo - 1 downTo maxOf(0, lo - batch / 2)) else (hi + 1..minOf(t - 1, hi + batch / 2))
    for (way in listOf(shown, ahead, behind)) {
      val missing = way.firstOrNull { it !in rows } ?: continue
      val down = if (way === behind) !forward else forward
      return if (down) {
        // From it on, up to the next loaded row
        var end = missing
        while (end + 1 < minOf(t, missing + batch) && (end + 1) !in rows) end++
        ask(missing, end - missing + 1)
      } else {
        var start = missing
        while (start - 1 > maxOf(-1, missing - batch) && (start - 1) !in rows) start--
        ask(start, missing - start + 1)
      }
    }
    return null
  }

  private fun ask(from: Int, count: Int): RangeRequest = RangeRequest(from, count, generation, shift).also { pending = it }

  /**
   * The answer to [request]: [rows] from [from] of [total] in all. Ignored when it is of an older generation
   * (returns false). An empty answer before the end ends the list there: it is never asked for again.
   */
  fun received(request: RangeRequest, total: Int, from: Int, rows: List<T>): Boolean {
    if (request.generation != generation) return false
    if (pending == request) pending = null
    // Rows that came in on top since it was asked for move it down; the total counts them already
    val moved = shift - request.shift
    this.total = if (moved == 0) total else maxOf(this.total ?: 0, total + moved)
    rows.forEachIndexed { i, row -> this.rows[from + moved + i] = row }
    if (rows.isEmpty() && from + moved < (this.total ?: 0)) this.total = from + moved
    val end = this.total ?: 0
    this.rows.keys.removeAll { it >= end }
    version++
    return true
  }

  /** [request] failed: it may be asked for again (by the caller, a moment later). */
  fun failed(request: RangeRequest) {
    if (pending == request) pending = null
  }

  /** Drops the rows more than [keep] batches away from [first] to [last]; how many. Their heights stay known. */
  fun drop(first: Int, last: Int): Int {
    val lo = first - keep * batch
    val hi = last + keep * batch
    val before = rows.size
    rows.keys.removeAll { it < lo || it > hi }
    val dropped = before - rows.size
    if (dropped > 0) version++
    return dropped
  }

  /**
   * [newRows] came in live on top of the list (the first of them on top): the others move down by as many. Nothing
   * before the total is known (the first answer has them).
   */
  fun inserted(newRows: List<T>) {
    if (newRows.isEmpty() || total == null) return
    val n = newRows.size
    val moved = rows.mapKeys { it.key + n }
    rows.clear()
    rows.putAll(moved)
    val movedHeights = heights.mapKeys { it.key + n }
    heights.clear()
    heights.putAll(movedHeights)
    newRows.forEachIndexed { i, row -> rows[i] = row }
    total = (total ?: 0) + n
    shift += n
    version++
  }

  /**
   * The list changed on the server (a slot's new state): the rows are asked for again where they are shown, while its
   * length and heights stay, so that it doesn't move; answers asked for before are dropped.
   */
  fun refresh() {
    rows.clear()
    pending = null
    shift = 0
    generation++
    version++
  }

  /** Starts afresh (a new filter or search): nothing loaded, the total not known, answers asked for before dropped. */
  fun reset() {
    rows.clear()
    heights.clear()
    pending = null
    total = null
    shift = 0
    generation++
    version++
  }

  companion object {
    /**
     * Where a list shown from [first] is to be shown after [inserted] rows came in on top: on top it stays on top (it
     * follows the newest), else at the same row as before (it moved down).
     */
    fun keptFirst(first: Int, inserted: Int): Int = if (first == 0) 0 else first + inserted
  }
}

/**
 * How far down a windowed list is shown, 0 to 1, for its scroll bar: [first] the top row shown, [offset] how far it
 * is scrolled past (as high as [firstHeight]), [visible] the rows that fit, of [total].
 */
fun scrollFraction(first: Int, offset: Float, firstHeight: Float, visible: Int, total: Int): Float {
  val room = total - visible
  if (room <= 0) return 0f
  val at = first + if (firstHeight > 0f) (offset / firstHeight).coerceIn(0f, 1f) else 0f
  return (at / room).coerceIn(0f, 1f)
}

/** The row a scroll bar's thumb at [fraction] shows on top (the reverse of [scrollFraction]). */
fun rowAt(fraction: Float, visible: Int, total: Int): Int =
  ((total - visible).coerceAtLeast(0) * fraction.coerceIn(0f, 1f)).toInt().coerceIn(0, (total - 1).coerceAtLeast(0))
