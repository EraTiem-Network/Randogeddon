package net.eratiem.randogeddon.shared.web

import net.eratiem.randogeddon.shared.KeyRange
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class LockFormTest {
  @Test
  fun `the bar starts at 1 or at the slots set open, and stops short of all of them`() {
    assertNull(LockForm.openBar(0, 2, 1))
    // Nothing is locked for sure: all open would leave nothing to lock
    assertEquals(1..2, LockForm.openBar(3, 0, 0))
    // One set open: 1 stays the start, all but one of the random ones open on top of it at most
    assertEquals(1..3, LockForm.openBar(3, 1, 0))
    // Two set open: the bar starts at 2
    assertEquals(2..4, LockForm.openBar(3, 2, 0))
    // Something is locked for sure: all the random ones may start open
    assertEquals(1..3, LockForm.openBar(3, 0, 1))
    assertEquals(2..5, LockForm.openBar(3, 2, 2))
    // A lone random slot with nothing else open or locked: no way to lock anything
    assertTrue(LockForm.openBar(1, 0, 0)!!.isEmpty())
  }

  @Test
  fun `the bar shows its slider's value kept within the range, half the slots when not moved`() {
    assertEquals(2, LockForm.openShown(null, 5, 1..4))
    assertEquals(1, LockForm.openShown(null, 1, 1..1))
    assertEquals(4, LockForm.openShown(9, 5, 1..4))
    assertEquals(1, LockForm.openShown(0, 5, 1..4))
  }

  @Test
  fun `a SyncLock is offered to everyone first, the next one once the highest has two slots`() {
    val none = mapOf<String, Int?>("A" to null, "B" to null, "C" to null)
    assertEquals(listOf(1), SyncLocks.offered(none, "A"))
    // One slot in SyncLock 1: no SyncLock 2 yet (a SyncLock with a single slot is no use)
    val one = none + ("A" to 1)
    assertEquals(listOf(1), SyncLocks.offered(one, "B"))
    // Two: SyncLock 2 is offered to the other slots only, not to the two that make up SyncLock 1
    val two = one + ("B" to 1)
    assertEquals(listOf(1, 2), SyncLocks.offered(two, "C"))
    assertEquals(listOf(1), SyncLocks.offered(two, "A"))
    assertEquals(listOf(1), SyncLocks.offered(two, "B"))
    // A third slot in it: every slot of it is offered the next one (leaving two behind)
    val three = two + ("C" to 1)
    assertEquals(listOf(1, 2), SyncLocks.offered(three, "A"))
    assertEquals(listOf(1, 2), SyncLocks.offered(three, "C"))
  }

  @Test
  fun `a slot of a group of two is offered no other number, one of three is offered every other`() {
    val groups = mapOf<String, Int?>("A" to 1, "B" to 1, "C" to 2, "D" to 2, "E" to null)
    assertEquals(listOf(1), SyncLocks.offered(groups, "A"))
    assertEquals(listOf(2), SyncLocks.offered(groups, "D"))
    // A slot in none: every number, and the next one (the highest has two)
    assertEquals(listOf(1, 2, 3), SyncLocks.offered(groups, "E"))
    // A third slot in SyncLock 1: its slots may go to SyncLock 2 (two stay) or the next one
    val three = groups + ("E" to 1)
    assertEquals(listOf(1, 2, 3), SyncLocks.offered(three, "A"))
    assertEquals(listOf(2), SyncLocks.offered(three, "C"))
  }

  @Test
  fun `taking a slot out of a SyncLock closes the numbers up, and a single slot is named`() {
    val assignments = mapOf<String, Int?>("A" to 1, "B" to 1, "C" to 2, "D" to 2, "E" to null)
    assertEquals(emptyList(), SyncLocks.lonely(assignments))
    // SyncLock 1 loses its slots: SyncLock 2 becomes SyncLock 1
    val gone = assignments + ("A" to null) + ("B" to null)
    assertEquals(mapOf<String, Int?>("A" to null, "B" to null, "C" to 1, "D" to 1, "E" to null), SyncLocks.compact(gone))
    // One of the last two taken out: the other is alone, Generate waits
    val lonely = assignments + ("C" to null)
    assertEquals(listOf(2), SyncLocks.lonely(lonely))
    assertEquals(mapOf(1 to listOf("A", "B"), 2 to listOf("D")), SyncLocks.groups(lonely))
    // Numbers with a gap (3 without 2) are closed up in their order
    assertEquals(mapOf<String, Int?>("A" to 1, "B" to 2, "C" to 2), SyncLocks.compact(mapOf("A" to 1, "B" to 3, "C" to 3)))
    assertEquals(emptyMap(), SyncLocks.compact(emptyMap()))
  }

  @Test
  fun `a number of keys is valid between 1 and 16, the least not above the most`() {
    assertTrue(KeyRange(1).isValid)
    assertTrue(KeyRange(2, 16).isValid)
    assertFalse(KeyRange(0, 3).isValid)
    assertFalse(KeyRange(3, 2).isValid)
    assertFalse(KeyRange(1, 17).isValid)
    assertEquals("3", KeyRange(3).toString())
    assertEquals("1-3", KeyRange(1, 3).toString())
    assertTrue(LockForm.KEY_CHOICES.filterNotNull().all { it.isValid })
  }
}
