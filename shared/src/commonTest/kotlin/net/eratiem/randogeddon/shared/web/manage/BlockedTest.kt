package net.eratiem.randogeddon.shared.web.manage

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedWorking
import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.CheatPick
import net.eratiem.randogeddon.shared.LogicProgress
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.MAX_CHEAT_PICKS
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.web.PictureCheck

/** The Blocked check's section (0.25.8, the old app's manage/BlockedSection.kt): its slots, lookups and releases. */
class BlockedTest {
  private val t = English.sessionAdmin

  private fun player(slot: Int, name: String, checked: Int, total: Int) =
    """{"slot": $slot, "name": "$name", "game": "Game $slot", "checked": $checked, "total": $total, "percent": 0,
    "status": "idle", "online": false, "itemsReceived": 0, "progressionReceived": 0}"""

  @Test
  fun `the slots with checks left, and whether the logic runs`() {
    val summary = ApiJson.decodeFromString(
      Summary.serializer(),
      """{"title": "Testrun", "connected": true, "startedAt": 0, "version": 1,
      "totals": {"checked": 8, "total": 15, "percent": 53.3, "players": 2, "goals": 0, "online": 0},
      "players": [${player(1, "Alice", 3, 10)}, ${player(2, "Bob", 5, 5)}], "events": [], "hints": [],
      "logic": {"status": "running"}}""",
    )
    assertEquals(listOf(BlockedSlot(1, "Alice", "Game 1", 3)), blockedSlots(summary))
    assertTrue(blockedLogicRunning(summary))
    assertFalse(blockedLogicRunning(summary.copy(logic = LogicProgress(LogicStatus.STOPPED))))
    assertFalse(blockedLogicRunning(summary.copy(logic = null)))
  }

  @Test
  fun `the lookups' paths, a full one's time`() {
    assertEquals(
      "/api/sessions/Testrun/manage/blocked?slot=2&location=Crystal%20Heart%3F&checks=true",
      blockedPath("Testrun", 2, "Crystal Heart?", checks = true, full = false),
    )
    assertEquals(
      "/api/sessions/Testrun/manage/blocked/item?slot=2&item=Mantis%20Claw&checks=false&full=true",
      blockedItemPath("Testrun", 2, "Mantis Claw", checks = false, full = true),
    )
    assertEquals("/api/sessions/Testrun/manage/blocked/items?slot=4", blockedItemsPath("Testrun", 4))
    assertEquals("/api/sessions/Testrun/player/4", blockedDetailPath("Testrun", 4))
    assertEquals("1:20", blockedMinutes(80))
    assertEquals("0:05", blockedMinutes(5))
    assertEquals("0:00", blockedMinutes(-3))
    assertEquals("5:00", blockedMinutes(BLOCKED_FULL_MOST_SECONDS))
  }

  @Test
  fun `an answer is the chain or a full lookup still worked out`() {
    val chain =
      assertNotNull(blockedReply("""{"slot": 1, "slotName": "Alice", "game": "G", "state": "REACHABLE"}""", false))
    assertEquals(BlockedState.REACHABLE, chain.step?.state)
    assertNull(chain.working)
    val working = assertNotNull(blockedReply("""{"seconds": 12, "most": 300}""", false))
    assertEquals(BlockedWorking(12, 300), working.working)
    assertNull(working.step)
    val item = assertNotNull(
      blockedReply(
        """{"slot": 1, "slotName": "Alice", "game": "G", "need": {"item": "Bow", "playerName": "Alice"},""" +
          """ "placed": 1}""",
        true,
      ),
    )
    assertEquals("Bow", item.item?.need?.item)
    assertNull(blockedReply("[]", true))
  }

  @Test
  fun `the kept checks go in one cheat each part, their slots by number`() {
    val checks = listOf(PictureCheck(2, "Bob-Alias", "Cave"), PictureCheck(1, "Alice", "Tower"))
    val requests = releaseRequests(checks)
    assertEquals(1, requests.size)
    val request = requests.single()
    assertEquals(CheatAction.LOCATION, request.action)
    assertEquals("Bob-Alias", request.slot)
    assertEquals(2, request.number)
    assertEquals(
      listOf(CheatPick("Cave", slot = "Bob-Alias", number = 2), CheatPick("Tower", slot = "Alice", number = 1)),
      request.picks,
    )
    val many = (1..MAX_CHEAT_PICKS + 1).map { PictureCheck(1, "Alice", "L$it") }
    assertEquals(listOf(MAX_CHEAT_PICKS, 1), releaseRequests(many).map { it.picks.size })

    assertEquals(
      t.blockedReleaseConfirm(2, "Bob-Alias · Cave, Alice · Tower", false),
      releaseQuestion(t, checks, false),
    )
    val nine = (1..9).map { PictureCheck(1, "Alice", "L$it") }
    assertTrue(releaseQuestion(t, nine, true).contains("Alice · L8 " + t.blockedReleaseMore(1)))
    assertEquals(true to t.blockedReleased(2), releaseOutcome(t, 2, 2, null))
    assertEquals(false to t.blockedReleaseRefused(2, "No."), releaseOutcome(t, 0, 2, "No."))
    assertEquals(
      false to t.blockedReleased(500) + " " + t.blockedReleaseRefused(1, "No."),
      releaseOutcome(t, 500, 501, "No."),
    )
  }
}
