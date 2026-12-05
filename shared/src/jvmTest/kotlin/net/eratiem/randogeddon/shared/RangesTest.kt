package net.eratiem.randogeddon.shared

import kotlin.test.Test
import kotlin.test.assertEquals

class RangesTest {
  private fun event(id: Long, type: EventType, slot: Int? = null, sender: Int? = null, flags: Int = 0, message: String? = null) =
    FeedEvent(id = id, ts = id, type = type, slot = slot, sender = sender, flags = flags, message = message)

  @Test
  fun `a range is kept within the list and the most answered at once`() {
    val all = List(500) { it }
    assertEquals(0 to (0 until 200).toList(), rangeOf(all, null, null))
    assertEquals(490 to (490 until 500).toList(), rangeOf(all, 490, 50))
    assertEquals(500 to emptyList(), rangeOf(all, 9999, 10))
    assertEquals(0 to listOf(0), rangeOf(all, -5, 0))
    assertEquals(200, rangeOf(all, 0, 100_000).second.size)
  }

  @Test
  fun `the feed is filtered as a whole, newest first, by slots, kind and search`() {
    val events = listOf(
      event(1, EventType.ITEM, sender = 1, flags = ItemFlags.PROGRESSION),
      event(2, EventType.CHAT, slot = 2, message = "Hello there"),
      event(3, EventType.ITEM, sender = 2),
    )
    assertEquals(listOf(3L, 2L, 1L), feedOf(events, null, FeedKind.ALL, "").map { it.id })
    assertEquals(listOf(3L, 2L), feedOf(events, setOf(2), FeedKind.ALL, "").map { it.id })
    assertEquals(listOf(1L), feedOf(events, null, FeedKind.PROGRESSION, "").map { it.id })
    assertEquals(listOf(2L), feedOf(events, null, FeedKind.ALL, "hello").map { it.id })
    assertEquals(FeedKind.KEYS, FeedKind.of("keys"))
    assertEquals(FeedKind.ALL, FeedKind.of("nonsense"))
  }
}
