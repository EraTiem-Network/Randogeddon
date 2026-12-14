package net.eratiem.randogeddon.shared.web

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.PlayerSummary

class FinishableTest {
  private fun world(finishable: Boolean?, status: PlayerStatus = PlayerStatus.ONLINE, mismatch: String? = null) = PlayerSummary(
    slot = 1, name = "Link", game = "Game", checked = 0, total = 10, percent = 0.0, status = status,
    online = false, itemsReceived = 0, progressionReceived = 0, finishable = finishable, logicMismatch = mismatch,
  )

  @Test
  fun `the pill shows while the goal is in reach and the slot is neither done nor locked`() {
    assertTrue(showsFinishable(world(true)))
    assertTrue(showsFinishable(world(true, PlayerStatus.IDLE)))
    assertTrue(showsFinishable(world(true, PlayerStatus.NOT_STARTED)))
    assertFalse(showsFinishable(world(false)))
    assertFalse(showsFinishable(world(null)))
    for (status in listOf(PlayerStatus.GOAL, PlayerStatus.COMPLETE, PlayerStatus.RELEASED, PlayerStatus.LOCKED)) {
      assertFalse(showsFinishable(world(true, status)), status.name)
    }
  }

  @Test
  fun `not where the logic's rebuild doesn't fit the seed, with or without its reason`() {
    assertFalse(showsFinishable(world(true, mismatch = "Chest B: not reachable")))
    assertFalse(showsFinishable(world(true, mismatch = "")))
  }

  @Test
  fun `a person's count is of the slots that show it`() {
    val worlds = listOf(world(true), world(true, PlayerStatus.GOAL), world(false), world(true, mismatch = ""), world(true, PlayerStatus.IDLE))
    assertEquals(2, finishableCount(worlds))
    assertEquals(0, finishableCount(emptyList()))
  }

  @Test
  fun `a summary or detail stored before it was there is read as not known`() {
    val summary = """{"slot":1,"name":"Link","game":"Game","checked":0,"total":10,"percent":0.0,"status":"idle",
      "online":false,"itemsReceived":0,"progressionReceived":0,"available":3}"""
    assertNull(ApiJson.decodeFromString(PlayerSummary.serializer(), summary).finishable)
    val detail = """{"slot":1,"name":"Link","game":"Game","items":[],"missing":[],"checked":0,"total":10,"available":3}"""
    assertNull(ApiJson.decodeFromString(PlayerDetail.serializer(), detail).finishable)
  }
}
