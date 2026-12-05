package net.eratiem.randogeddon.shared.web

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class WindowedListTest {
  /** A server's list of [n] rows "r0", "r1", …: answers [request] as a range route does. */
  private fun WindowedList<String>.answer(request: RangeRequest, n: Int, rows: List<String> = List(n) { "r$it" }) {
    val from = request.from.coerceIn(0, rows.size)
    received(request, rows.size, from, rows.subList(from, minOf(rows.size, from + request.count)))
  }

  /** Asks and answers until what [first] to [last] shows is loaded; how many ranges it took. */
  private fun WindowedList<String>.fill(first: Int, last: Int, n: Int, forward: Boolean = true): Int {
    var asked = 0
    while (true) {
      val request = next(first, last, forward) ?: return asked
      answer(request, n)
      asked++
      check(asked < 100) { "endless loading" }
    }
  }

  @Test
  fun `the first batch is asked for before the total is known, and only once`() {
    val list = WindowedList<String>(batch = 10)
    val first = assertNotNull(list.next(0, 0))
    assertEquals(RangeRequest(0, 10, 0, 0), first)
    assertNull(list.next(0, 0), "one range at a time")
    list.answer(first, 1000)
    assertEquals(1000, list.total)
    assertEquals("r0", list[0])
    assertEquals(10, list.loaded)
  }

  @Test
  fun `the total comes with the first answer, so the whole list's length is known at once`() {
    val list = WindowedList<String>(batch = 10)
    list.answer(list.next(0, 5)!!, 12_345)
    assertEquals(12_345, list.total)
  }

  @Test
  fun `rows load in batches in the direction of scrolling`() {
    val list = WindowedList<String>(batch = 10)
    list.fill(0, 5, 1000)
    // The rows shown and a batch below them
    assertEquals(20, list.loaded)
    // Scrolling down: the rows shown, then a batch below them
    val down = list.next(30, 35, forward = true)!!
    assertEquals(30, down.from)
    list.answer(down, 1000)
    assertEquals(40, list.next(30, 35, forward = true)!!.from)
    // Scrolling up from far below: the batch ends at the row shown, and the next one above it
    val far = WindowedList<String>(batch = 10)
    far.fill(0, 0, 1000)
    far.drop(500, 505)
    val up = far.next(500, 505, forward = false)!!
    assertEquals(496, up.from)
    assertEquals(10, up.count)
    far.answer(up, 1000)
    val above = far.next(500, 505, forward = false)!!
    assertTrue(above.from + above.count <= 496, "above what is loaded: $above")
  }

  @Test
  fun `the visible area is filled, a batch smaller than what is shown asks for the next at once`() {
    val list = WindowedList<String>(batch = 5)
    // 23 rows shown, batches of 5: several answers in a row, and every shown row loaded at the end
    val asked = list.fill(0, 22, 1000)
    assertTrue(asked >= 5)
    assertTrue((0..22).all { list[it] != null })
    // After a resize (more rows shown) it goes on
    assertNotNull(list.next(0, 40))
  }

  @Test
  fun `a short list ends without endless loading`() {
    val list = WindowedList<String>(batch = 10)
    assertEquals(1, list.fill(0, 30, 3))
    assertEquals(3, list.total)
    assertNull(list.next(0, 30))
    val empty = WindowedList<String>(batch = 10)
    empty.fill(0, 30, 0)
    assertEquals(0, empty.total)
    assertNull(empty.next(0, 30))
  }

  @Test
  fun `an empty answer before the end ends the list there`() {
    val list = WindowedList<String>(batch = 10)
    list.fill(0, 5, 100)
    val request = list.next(50, 55)!!
    // The list got shorter on the server, but its old total was answered
    list.received(request, 100, request.from, emptyList())
    assertEquals(request.from, list.total)
    // What is left before the end, never past it
    generateSequence { list.next(50, 55)?.also { assertTrue(it.from + it.count <= 50, "$it"); list.answer(it, 50) } }.take(10).toList()
    assertNull(list.next(50, 55))
  }

  @Test
  fun `rows far away are dropped and loaded again when scrolled back, with their heights kept`() {
    val list = WindowedList<String>(batch = 10, keep = 2)
    list.fill(0, 9, 1000)
    list.measured(3, 50f)
    list.fill(500, 509, 1000)
    assertEquals(20, list.drop(500, 509))
    assertNull(list[3])
    assertEquals("r500", list[500])
    // The scroll bar keeps the dropped row's height
    assertEquals(50f, list.height(3))
    list.fill(0, 9, 1000, forward = false)
    assertEquals("r3", list[3])
  }

  @Test
  fun `heights not measured are estimated from those that are`() {
    val list = WindowedList<String>(defaultHeight = 30f)
    assertEquals(30f, list.height(7))
    list.measured(0, 40f)
    list.measured(1, 60f)
    assertEquals(50f, list.height(7))
    list.measured(1, 40f)
    assertEquals(40f, list.estimate)
  }

  @Test
  fun `live rows on top move the others down and keep where the list is shown`() {
    val list = WindowedList<String>(batch = 10)
    list.fill(0, 9, 100)
    list.measured(0, 77f)
    list.inserted(listOf("new1", "new0"))
    assertEquals(102, list.total)
    assertEquals("new1", list[0])
    assertEquals("r0", list[2])
    assertEquals(77f, list.height(2))
    // Further down it stays at the same row; on top it follows the newest
    assertEquals(42, WindowedList.keptFirst(40, 2))
    assertEquals(0, WindowedList.keptFirst(0, 2))
  }

  @Test
  fun `an answer asked for before live rows came lands where its rows are now`() {
    val list = WindowedList<String>(batch = 10)
    list.fill(0, 9, 100)
    val request = list.next(30, 35)!!
    assertEquals(30, request.from)
    list.inserted(listOf("new"))
    // The server answered before the new row: its rows 30.. are ours 31..
    list.received(request, 100, 30, List(10) { "r${30 + it}" })
    assertEquals("r30", list[31])
    assertEquals(101, list.total)
  }

  @Test
  fun `a new filter starts afresh and drops answers asked for before it`() {
    val list = WindowedList<String>(batch = 10)
    list.fill(0, 9, 100)
    val old = list.next(20, 25)!!
    list.reset()
    assertNull(list.total)
    assertEquals(0, list.loaded)
    assertFalse(list.received(old, 100, old.from, listOf("x")))
    assertEquals(0, list.loaded)
    val fresh = list.next(0, 5)!!
    assertEquals(1, fresh.generation)
    list.answer(fresh, 4)
    assertEquals(4, list.total)
  }

  @Test
  fun `a refresh asks again for the rows shown, keeping the length and the heights`() {
    val list = WindowedList<String>(batch = 10)
    list.fill(0, 30, 1000)
    list.measured(25, 90f)
    val old = list.next(0, 60)!!
    list.refresh()
    assertEquals(1000, list.total)
    assertEquals(0, list.loaded)
    assertEquals(90f, list.height(25))
    assertFalse(list.received(old, 1000, old.from, listOf("x")))
    assertEquals(20, list.next(20, 30)!!.from)
  }

  @Test
  fun `a failed range may be asked for again`() {
    val list = WindowedList<String>(batch = 10)
    val request = list.next(0, 5)!!
    list.failed(request)
    assertEquals(request, list.next(0, 5))
  }

  @Test
  fun `the scroll bar's place and the row a thumb shows`() {
    assertEquals(0f, scrollFraction(0, 0f, 30f, 10, 5))
    assertEquals(0.5f, scrollFraction(45, 0f, 30f, 10, 100))
    assertEquals(1f, scrollFraction(90, 0f, 30f, 10, 100))
    assertEquals(45, rowAt(0.5f, 10, 100))
    assertEquals(0, rowAt(-1f, 10, 100))
    assertEquals(0, rowAt(0.5f, 10, 0))
  }
}
