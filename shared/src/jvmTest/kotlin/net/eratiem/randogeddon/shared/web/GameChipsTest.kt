package net.eratiem.randogeddon.shared.web

import kotlin.test.Test
import kotlin.test.assertEquals
import net.eratiem.randogeddon.shared.GameIconRef
import net.eratiem.randogeddon.shared.gameIconPath

class GameChipsTest {
  @Test
  fun `initials are the first letters of two words, else the first two`() {
    assertEquals("HK", gameInitials("Hollow Knight"))
    assertEquals("AL", gameInitials("A Link to the Past"))
    assertEquals("SM", gameInitials("Super Metroid"))
    assertEquals("OK", gameInitials("Ocarina-Kid"))
    assertEquals("TE", gameInitials("Terraria"))
    assertEquals("X", gameInitials("x"))
  }

  @Test
  fun `a game's icon is found by its exact name, else it has none`() {
    val icons = gameIcons(listOf(GameIconRef("Hollow Knight", gameIconPath("abc"))))
    assertEquals("api/gameicons/abc", icons["Hollow Knight"])
    assertEquals(null, icons["hollow knight"])
  }

  @Test
  fun `an icon is compacted to the standard edge, keeping its proportion, a small one stays`() {
    assertEquals(128 to 128, compactSize(2048, 2048))
    assertEquals(128 to 64, compactSize(1000, 500))
    assertEquals(32 to 128, compactSize(256, 1024))
    assertEquals(1 to 128, compactSize(10, 2048))
    assertEquals(100 to 40, compactSize(100, 40))
    assertEquals(64 to 32, compactSize(128, 64, edge = 64))
  }
}

class FeedSlotTest {
  @Test
  fun `a feed line's game is its own slot's, else the finder's`() {
    val e = net.eratiem.randogeddon.shared.FeedEvent(1, 0, net.eratiem.randogeddon.shared.EventType.ITEM, sender = 2, receiver = 3)
    assertEquals(2, feedSlot(e))
    assertEquals(4, feedSlot(e.copy(slot = 4)))
    assertEquals(5, feedSlot(e.copy(sender = null, finder = 5)))
    assertEquals(null, feedSlot(e.copy(slot = 0)))
    assertEquals(null, feedSlot(e.copy(sender = null)))
  }
}
