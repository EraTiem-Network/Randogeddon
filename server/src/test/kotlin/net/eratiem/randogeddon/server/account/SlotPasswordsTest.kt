package net.eratiem.randogeddon.server.account

import kotlinx.coroutines.runBlocking
import net.eratiem.randogeddon.server.session.Room
import net.eratiem.randogeddon.server.session.RoomSlot
import net.eratiem.randogeddon.server.state.LOCKAGEDDON_GAME
import net.eratiem.randogeddon.server.state.WORLD_LOCKS_GAME
import net.eratiem.randogeddon.shared.LockInfo
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.PlayerSummary
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class SlotPasswordsTest {
  /** A room of two worlds and the lock slot [lockSlot] of [lockGame]. */
  private fun room(lockSlot: String, lockGame: String) = Room(
    "1234",
    listOf(
      RoomSlot(1, "Alice-HK", "Hollow Knight", 1), RoomSlot(2, "Bob-Yacht", "Yacht Dice", 1), RoomSlot(3, lockSlot, lockGame, 1),
    ),
  )

  /** A world of the summary; [unlocked]: `null` for one without a lock. */
  private fun world(name: String, unlocked: Boolean?) = PlayerSummary(
    slot = 0, name = name, game = "Hollow Knight", checked = 0, total = 10, percent = 0.0,
    status = if (unlocked == false) PlayerStatus.LOCKED else PlayerStatus.NOT_STARTED, online = false, itemsReceived = 0,
    progressionReceived = 0, lock = unlocked?.let { LockInfo("Key", it) },
  )

  @Test
  fun `the lock slot is a lock game's, of either game`() {
    assertEquals(setOf("Lockageddon"), lockSlotsOf(room("Lockageddon", LOCKAGEDDON_GAME)))
    assertEquals(setOf("Locks"), lockSlotsOf(room("Locks", WORLD_LOCKS_GAME)))
    assertEquals(emptySet(), lockSlotsOf(Room("1234", listOf(RoomSlot(1, "Alice-HK", "Hollow Knight", 1)))))
  }

  @Test
  fun `the lock slot stays locked at the gateway, before and after keys are found, for both games`() = runBlocking<Unit> {
    for ((name, game) in listOf("Lockageddon" to LOCKAGEDDON_GAME, "Locks" to WORLD_LOCKS_GAME)) {
      val lockSlots = lockSlotsOf(room(name, game))
      // Before the summary knows the locks: the session's creation's, and the lock slot
      assertEquals(setOf("Bob-Yacht", name), gatewayLocks(listOf(world("Alice-HK", null), world("Bob-Yacht", null)), lockSlots) { setOf("Bob-Yacht") })
      // Bob's key not found yet
      assertEquals(setOf("Bob-Yacht", name), gatewayLocks(listOf(world("Alice-HK", null), world("Bob-Yacht", false)), lockSlots) { error("not read") })
      // Found: Bob opens, the lock slot doesn't
      assertEquals(setOf(name), gatewayLocks(listOf(world("Alice-HK", null), world("Bob-Yacht", true)), lockSlots) { error("not read") })
    }
  }

  @Test
  fun `a session that ran before gets its World Locks slot locked at its next look`() = runBlocking<Unit> {
    // Its locks known, every key found: only Locks left, which no key opens
    val locked = gatewayLocks(listOf(world("Alice-HK", true), world("Bob-Yacht", true)), lockSlotsOf(room("Locks", WORLD_LOCKS_GAME))) {
      error("not read")
    }
    assertEquals(setOf("Locks"), locked)
  }

  @Test
  fun `a session without locks has nothing to keep in step`() = runBlocking<Unit> {
    assertNull(gatewayLocks(listOf(world("Alice-HK", null)), emptySet()) { error("not read") })
  }

  @Test
  fun `no one is handed the lock slot's password`() {
    // A slot of the name that isn't the room's lock slot (a stray row of before) is no lock slot: its game server has none
    val passwords = mapOf("Alice-HK" to "a", "Bob-Yacht" to "b", "Lockageddon" to "l", "Locks" to "w")
    assertEquals(mapOf("Alice-HK" to "a", "Bob-Yacht" to "b", "Locks" to "w"), withoutLockSlots(passwords, room("Lockageddon", LOCKAGEDDON_GAME)))
    assertEquals(mapOf("Alice-HK" to "a", "Bob-Yacht" to "b", "Lockageddon" to "l"), withoutLockSlots(passwords, room("Locks", WORLD_LOCKS_GAME)))
  }
}
