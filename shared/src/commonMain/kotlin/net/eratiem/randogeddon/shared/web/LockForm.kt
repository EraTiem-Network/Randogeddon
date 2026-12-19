package net.eratiem.randogeddon.shared.web

import net.eratiem.randogeddon.shared.KeyRange

/**
 * The new session form's locks, the parts that need a test (the old web app's tests needed a browser): the bar of the
 * slots left to chance, and the SyncLocks' numbering.
 */
object LockForm {
  /**
   * The bar of how many slots start open at least, in all: from 1, or from the slots set open for sure
   * ([openForSure]) if there are more, to the most, [openForSure] and all of the [randomSlots] (left to chance) but one
   * (all of them open would make random pointless), unless a slot is locked for sure ([lockedForSure], a SyncLock's
   * too): then all of them may start open. The generation picks a number from the bar's value up to the most. `null`:
   * nothing is left to chance; an empty range: there is no way to lock anything.
   */
  fun openBar(randomSlots: Int, openForSure: Int, lockedForSure: Int): IntRange? {
    if (randomSlots <= 0) return null
    val least = maxOf(1, openForSure)
    val most = openForSure + randomSlots - if (lockedForSure == 0) 1 else 0
    return least..most
  }

  /** The number the bar shows: [chosen] (`null`: about half of the [slots]), kept within [bar]. */
  fun openShown(chosen: Int?, slots: Int, bar: IntRange): Int = (chosen ?: (slots / 2)).coerceIn(bar)

  /** The keys' range of a slot, as the form's drop-down offers them: the session's own, then these. */
  val KEY_CHOICES: List<KeyRange?> = listOf(
    null, KeyRange(1), KeyRange(2), KeyRange(3), KeyRange(4), KeyRange(1, 2), KeyRange(1, 3), KeyRange(2, 4),
  )
}

/**
 * SyncLocks: slots numbered 1, 2, … that open together ([assignments]: slot name to its number, `null` or absent: in
 * none). The drop-down of a slot grows by itself: a new number is offered once the highest has two slots, and not to
 * a slot that would leave a group of two (it would be left with one). No gaps: a group that is gone is closed up.
 */
object SyncLocks {
  /** Slot names by SyncLock number, in the numbers' order. */
  fun groups(assignments: Map<String, Int?>): Map<Int, List<String>> =
    assignments.entries.mapNotNull { (slot, n) -> n?.let { it to slot } }.groupBy({ it.first }, { it.second })
      .entries.sortedBy { it.key }.associate { it.key to it.value }

  /**
   * The numbers [slot]'s drop-down offers (besides none): a slot in a group of exactly two is offered only its own (any
   * other would leave that group with one); else every number there is, and the next one if the highest has two slots.
   */
  fun offered(assignments: Map<String, Int?>, slot: String): List<Int> {
    val groups = groups(assignments)
    val highest = groups.keys.maxOrNull() ?: 0
    val own = assignments[slot]
    val leavesLonely = own != null && (groups[own]?.size ?: 0) <= 2
    if (leavesLonely) return listOf(own!!)
    val next = highest == 0 || (groups[highest]?.size ?: 0) >= 2
    return (1..highest).toList() + if (next) listOf(highest + 1) else emptyList()
  }

  /** The same with the numbers closed up: 1, 2, 3 … in their order, a number no slot has gone. */
  fun compact(assignments: Map<String, Int?>): Map<String, Int?> {
    val renumber = assignments.values.filterNotNull().distinct().sorted().withIndex().associate { (i, n) -> n to i + 1 }
    return assignments.mapValues { (_, n) -> n?.let(renumber::getValue) }
  }

  /** The numbers with a single slot: *Generate* waits until each has a second one or none. */
  fun lonely(assignments: Map<String, Int?>): List<Int> = groups(assignments).filterValues { it.size == 1 }.keys.toList()
}
