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

class AvailablePackTest {
  private fun world(pack: Boolean?) = PlayerSummary(
    slot = 1, name = "Link", game = "Game", checked = 0, total = 10, percent = 0.0, status = PlayerStatus.ONLINE,
    online = false, itemsReceived = 0, progressionReceived = 0, available = 3, availablePack = pack,
  )

  private fun detail(ours: List<String>, pack: List<String>?) = PlayerDetail(
    slot = 1, name = "Link", game = "Game", items = emptyList(), missing = listOf("Chest A", "Chest B", "Chest C"),
    checked = 0, total = 3, available = (pack ?: ours).size, availableLocations = ours,
    availablePack = pack?.let { true }, packAvailableLocations = pack,
  )

  @Test
  fun `several slots' count is the pack's live one where any is, else its last known one where any is`() {
    assertEquals(true, availablePack(listOf(world(null), world(false), world(true))))
    assertEquals(true, availablePack(listOf(world(true), world(true))))
    assertEquals(false, availablePack(listOf(world(null), world(false))))
    assertEquals(false, availablePack(listOf(world(false))))
  }

  @Test
  fun `several slots all counted by the session's logic have no pack count`() {
    assertNull(availablePack(listOf(world(null), world(null))))
    assertNull(availablePack(emptyList()))
  }

  @Test
  fun `the pack's count is current by the pack alone, not by the session's logic`() {
    assertTrue(availableLive(true, logicRunning = false))
    assertTrue(availableLive(true, logicRunning = true))
    assertFalse(availableLive(false, logicRunning = true))
    assertFalse(availableLive(false, logicRunning = false))
    // Without a pack, as before
    assertTrue(availableLive(null, logicRunning = true))
    assertFalse(availableLive(null, logicRunning = false))
  }

  @Test
  fun `the panel lists the pack's checks where the count is the pack's, else the session's logic's`() {
    assertEquals(listOf("Chest A", "Chest C"), shownAvailable(detail(listOf("Chest B"), listOf("Chest A", "Chest C"))))
    assertEquals(listOf("Chest B"), shownAvailable(detail(listOf("Chest B"), null)))
    // The pack reaches none: an empty list, not the session's logic's
    assertEquals(emptyList<String>(),shownAvailable(detail(listOf("Chest B"), emptyList())))
  }

  @Test
  fun `a summary or detail from before 0_24_9 is read as counted by the session's logic`() {
    val summary = """{"slot":1,"name":"Link","game":"Game","checked":0,"total":10,"percent":0.0,"status":"idle",
      "online":false,"itemsReceived":0,"progressionReceived":0,"available":3}"""
    assertNull(ApiJson.decodeFromString(PlayerSummary.serializer(), summary).availablePack)
    val json = """{"slot":1,"name":"Link","game":"Game","items":[],"missing":["Chest A"],"checked":0,"total":1,
      "available":1,"availableLocations":["Chest A"]}"""
    val read = ApiJson.decodeFromString(PlayerDetail.serializer(), json)
    assertNull(read.availablePack)
    assertNull(read.packAvailableLocations)
    assertEquals(listOf("Chest A"), shownAvailable(read))
  }
}
