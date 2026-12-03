package net.eratiem.randogeddon.server.session

import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import net.eratiem.randogeddon.shared.PackLevel
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackTab
import net.eratiem.randogeddon.shared.PopTrackerReport
import net.eratiem.randogeddon.shared.PopTrackerSection
import net.eratiem.randogeddon.shared.PreparedMap
import net.eratiem.randogeddon.shared.PreparedPack

/** The pack's own logic as the web app gets it: made-up packs and made-up reports of the gateway. */
class PackLogicsTest {
  private val pack = PreparedPack(
    "meadow_pack-1.2.0", "Meadow Map Pack", game = "Meadow Quest", inUse = true,
    maps = listOf(PreparedMap("Overworld", size = 16), PreparedMap("Cave", size = 16), PreparedMap("Attic", size = 16)),
    tabs = listOf(
      PackTab("World", listOf("Overworld", "Cave")),
      PackTab("Underground", listOf("Cave")),
      PackTab("House", listOf("Attic")),
      PackTab("Gone", listOf("Nowhere")),
    ),
    checkSections = mapOf(
      "Bucket" to "@Old Well/Bucket", "Chest A" to "@Oak/Chest", "Chest B" to "@Oak/Chest", "Fish" to "@Cave/Pool",
      "Flour" to "@Mill/Flour", "Rope" to "@Attic/Rope", "Lamp" to "@Attic/Lamp", "Glitch" to "@Cliff/Ledge",
    ),
  )

  private fun running(vararg sections: Pair<String, PopTrackerSection>, tabs: List<String> = emptyList()) =
    PopTrackerReport(PackLogicStatus.RUNNING, pack.id, sections.toMap(), tabs, reportedAt = 1_234)

  @Test
  fun `each check gets its section's level, the hidden ones listed, PopTracker's own extras as reachable`() {
    val report = running(
      "@Old Well/Bucket" to PopTrackerSection(6, 1),
      "@Oak/Chest" to PopTrackerSection(3, 2),
      "@Cave/Pool" to PopTrackerSection(0, 1, visible = false),
      "@Mill/Flour" to PopTrackerSection(7, 0),
      "@Attic/Rope" to PopTrackerSection(1, 1),
      "@Cliff/Ledge" to PopTrackerSection(5, 1),
      // A level PopTracker doesn't have: none
      "@Attic/Lamp" to PopTrackerSection(4, 1),
    )
    // The slot's checks: not Glitch; Elsewhere has no section
    val logic = packLogicOf(report, pack, setOf("Bucket", "Chest A", "Chest B", "Fish", "Flour", "Rope", "Lamp", "Elsewhere"))
    assertEquals(
      mapOf(
        "Bucket" to PackLevel.REACHABLE, "Chest A" to PackLevel.INSPECT, "Chest B" to PackLevel.INSPECT, "Fish" to PackLevel.NOT_REACHABLE,
        "Flour" to PackLevel.REACHABLE, "Rope" to PackLevel.REACHABLE,
      ),
      logic.levels,
    )
    assertEquals(listOf("Fish"), logic.hidden)
    assertEquals(PackLogicStatus.RUNNING, logic.status)
    assertEquals(1_234, logic.reportedAt)
    assertEquals(PackLevel.SEQUENCE_BREAK, packLogicOf(report, pack, setOf("Glitch")).levels["Glitch"])
  }

  @Test
  fun `anything but a running PopTracker of this pack is its status alone`() {
    for (status in PackLogicStatus.entries - PackLogicStatus.RUNNING) {
      assertEquals(PackLogic(status), packLogicOf(PopTrackerReport(status, pack.id), pack, setOf("Bucket")))
    }
    // Of another preparation (or pack): starting, it is started anew
    assertEquals(PackLogic(PackLogicStatus.STARTING), packLogicOf(running().copy(pack = "meadow_pack-1.3.0"), pack, setOf("Bucket")))
  }

  @Test
  fun `the map is the last tab of the burst that shows one, else the first of the last that shows several`() {
    val maps = pack.maps.map { it.name }
    // Nested: the outer tab with several, the inner with one
    assertEquals("Cave", packMapOf(listOf("World", "Underground"), pack.tabs, maps))
    assertEquals("Attic", packMapOf(listOf("House", "World"), pack.tabs, maps))
    // Only one with several: its first
    assertEquals("Overworld", packMapOf(listOf("World"), pack.tabs, maps))
    // None, or none of this pack (a tab of another, one whose maps the slot's map doesn't have)
    assertNull(packMapOf(emptyList(), pack.tabs, maps))
    assertNull(packMapOf(listOf("Settings", "Gone"), pack.tabs, maps))
    // A tab of the burst with a map this slot's pack map hasn't: only those it has count
    assertEquals("Overworld", packMapOf(listOf("World"), pack.tabs, listOf("Overworld")))
    assertEquals("Cave", running(tabs = listOf("Items", "Underground", "Settings")).let { packLogicOf(it, pack, emptySet()).map })
  }

  @Test
  fun `an answer is kept a second, and viewers of one slot cost one call`() = runBlocking {
    var now = 10_000L
    val calls = AtomicInteger()
    val gate = CompletableDeferred<Unit>()
    val logics = PackLogics({ id, slot ->
      calls.incrementAndGet()
      gate.await()
      running(tabs = listOf("$id/$slot"))
    }, { now })
    // Five at once for one slot, one for another: two calls
    val asked = (1..5).map { async { logics.report("brave-otter", 1) } } + async { logics.report("brave-otter", 2) }
    delay(100)
    gate.complete(Unit)
    val answers = asked.awaitAll()
    assertEquals(2, calls.get())
    assertEquals(listOf("brave-otter/1"), answers.first().tabs)
    assertEquals(listOf("brave-otter/2"), answers.last().tabs)
    // Within the second: kept; after it: asked again
    now += 999
    logics.report("brave-otter", 1)
    assertEquals(2, calls.get())
    now += 1
    logics.report("brave-otter", 1)
    assertEquals(3, calls.get())
  }

  @Test
  fun `a gateway that doesn't answer is said so, and a request that ends leaves nobody waiting`() = runBlocking {
    val logics = PackLogics({ _, _ -> error("The gateway can't be reached") })
    assertEquals(PackLogicStatus.GATEWAY_UNAVAILABLE, logics.report("brave-otter", 1).status)
    val hanging = PackLogics({ _, _ -> CompletableDeferred<PopTrackerReport>().await() })
    val first = launch { hanging.report("brave-otter", 1) }
    delay(50)
    val second = async { hanging.report("brave-otter", 1) }
    delay(50)
    first.cancel()
    assertEquals(PackLogicStatus.GATEWAY_UNAVAILABLE, withTimeout(2_000) { second.await() }.status)
  }
}
