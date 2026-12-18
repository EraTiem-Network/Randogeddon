@file:JsExport

package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.web.RangeRequest
import net.eratiem.randogeddon.shared.web.WindowedList

/*
 * A long list's rows as far as they are loaded, for the web app's windowed lists (shared's `WindowedList`, which the
 * old web app's lists keep too): the rows near what is shown loaded a batch at a time, those far away dropped, each
 * row's height kept once measured and the others estimated from them. Its rows are whatever the page keeps there.
 */

/** A range of rows asked for: [count] from [from]. */
class RangeRequestJs internal constructor(internal val request: RangeRequest) {
  val from: Int = request.from
  val count: Int = request.count
}

/** See shared's `WindowedList`: [batch] rows a request. Heights in pixels. */
class WindowedListJs(batch: Int) {
  private val list = WindowedList<Any?>(batch)

  val batch: Int get() = list.batch

  /** How many rows the list has; `null` before the first answer. */
  val total: Int? get() = list.total

  /** Grows with every change of the rows or the total. */
  val version: Int get() = list.version

  /** The average of the measured heights, else the default. */
  val estimate: Double get() = list.estimate.toDouble()

  /** The row at [index], `null` (or `undefined`) while it isn't loaded. */
  fun row(index: Int): Any? = list[index]

  /** Whether the row at [index] is loaded. */
  fun has(index: Int): Boolean = list[index] != null

  /** [index]'s height: as measured, else [estimate]. */
  fun height(index: Int): Double = list.height(index).toDouble()

  /** [index] was drawn [height] high. */
  fun measured(index: Int, height: Double) = list.measured(index, height.toFloat())

  /** The next range to ask for while rows [first] to [last] are shown (scrolling down: [forward]); `null`: none. */
  fun next(first: Int, last: Int, forward: Boolean): RangeRequestJs? =
    list.next(first, last, forward)?.let(::RangeRequestJs)

  /** The answer to [request]: [rows] from [from] of [total]; false where it is of an older start (dropped). */
  fun received(request: RangeRequestJs, total: Int, from: Int, rows: Array<Any?>): Boolean =
    list.received(request.request, total, from, rows.toList())

  /** [request] failed: it may be asked for again. */
  fun failed(request: RangeRequestJs) = list.failed(request.request)

  /** Drops the rows far from [first] to [last]; how many. */
  fun drop(first: Int, last: Int): Int = list.drop(first, last)

  /** [rows] came in live on top of the list (the first of them on top). */
  fun inserted(rows: Array<Any?>) = list.inserted(rows.toList())

  /** The list changed on the server: its rows are asked for again where they are shown. */
  fun refresh() = list.refresh()

  /** Starts afresh: nothing loaded, the total not known. */
  fun reset() = list.reset()
}
