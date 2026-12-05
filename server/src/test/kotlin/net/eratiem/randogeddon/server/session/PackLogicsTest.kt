package net.eratiem.randogeddon.server.session

import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import net.eratiem.randogeddon.shared.ArchivedSession
import net.eratiem.randogeddon.shared.LockInfo
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackLevel
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackTab
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.PlayerSummary
import net.eratiem.randogeddon.shared.PopTrackerReport
import net.eratiem.randogeddon.shared.PopTrackerSection
import net.eratiem.randogeddon.shared.PreparedMap
import net.eratiem.randogeddon.shared.PreparedPack
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.Totals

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
    val logics = PackLogics({ id, slot, _ ->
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
    val logics = PackLogics({ _, _, _ -> error("The gateway can't be reached") })
    assertEquals(PackLogicStatus.GATEWAY_UNAVAILABLE, logics.report("brave-otter", 1).status)
    val hanging = PackLogics({ _, _, _ -> CompletableDeferred<PopTrackerReport>().await() })
    val first = launch { hanging.report("brave-otter", 1) }
    delay(50)
    val second = async { hanging.report("brave-otter", 1) }
    delay(50)
    first.cancel()
    assertEquals(PackLogicStatus.GATEWAY_UNAVAILABLE, withTimeout(2_000) { second.await() }.status)
  }

  @Test
  fun `the background's answers and a viewer's are kept apart, so a viewer's question still reaches the gateway as one`() = runBlocking {
    val calls = mutableListOf<String>()
    val logics = PackLogics({ id, slot, background ->
      calls += if (background) "$id/$slot/background" else "$id/$slot"
      running()
    }, { 10_000L })
    logics.report("brave-otter", 1, background = true)
    // Within the second: the background's answer isn't the viewer's
    logics.report("brave-otter", 1)
    logics.report("brave-otter", 1)
    logics.report("brave-otter", 1, background = true)
    assertEquals(listOf("brave-otter/1/background", "brave-otter/1"), calls)
  }

  @Test
  fun `the pack judges an open check by a section it shows with a known level, available where it reaches it`() {
    val report = running(
      "@Old Well/Bucket" to PopTrackerSection(6, 1),
      // Inspect only and a sequence break: judged, not available
      "@Oak/Chest" to PopTrackerSection(3, 2),
      "@Cliff/Ledge" to PopTrackerSection(5, 1),
      // Hidden: not judged (the session's logic counts it)
      "@Cave/Pool" to PopTrackerSection(6, 1, visible = false),
      // Partial and cleared are reachable
      "@Mill/Flour" to PopTrackerSection(7, 0),
      "@Attic/Rope" to PopTrackerSection(1, 1),
      // A level PopTracker doesn't have: not judged
      "@Attic/Lamp" to PopTrackerSection(4, 1),
    )
    // Elsewhere has no section in the pack; Chest B is checked already (not open)
    val open = setOf("Bucket", "Chest A", "Glitch", "Fish", "Flour", "Rope", "Lamp", "Elsewhere")
    assertEquals(
      PackCount.Live(PackJudged(setOf("Bucket", "Chest A", "Glitch", "Flour", "Rope"), setOf("Bucket", "Flour", "Rope"))),
      packCountOf(report, pack, open),
    )
    // A section PopTracker didn't report: not judged either
    assertEquals(
      PackCount.Live(PackJudged(setOf("Bucket"), setOf("Bucket"))),
      packCountOf(running("@Old Well/Bucket" to PopTrackerSection(6, 1)), pack, setOf("Bucket", "Flour")),
    )
  }

  @Test
  fun `a pack that judged none of the open checks leaves the count to the session's logic`() {
    val report = running("@Cave/Pool" to PopTrackerSection(6, 1, visible = false), "@Attic/Lamp" to PopTrackerSection(4, 1))
    assertEquals(PackCount.Dropped, packCountOf(report, pack, setOf("Fish", "Lamp", "Elsewhere")))
    assertEquals(PackCount.Dropped, packCountOf(running("@Old Well/Bucket" to PopTrackerSection(6, 1)), pack, emptySet()))
  }

  @Test
  fun `starting, a game server not running, no answer and another preparation keep the last count, the rest drop it`() {
    val kept = setOf(PackLogicStatus.STARTING, PackLogicStatus.SERVER_NOT_RUNNING, PackLogicStatus.GATEWAY_UNAVAILABLE)
    for (status in PackLogicStatus.entries - PackLogicStatus.RUNNING) {
      assertEquals(
        if (status in kept) PackCount.Kept else PackCount.Dropped,
        packCountOf(PopTrackerReport(status, pack.id), pack, setOf("Bucket")),
        "$status",
      )
    }
    // Of another preparation (or pack): it is started anew, the last count stays
    val other = running("@Old Well/Bucket" to PopTrackerSection(6, 1)).copy(pack = "meadow_pack-1.3.0")
    assertEquals(PackCount.Kept, packCountOf(other, pack, setOf("Bucket")))
  }

  /** Items' states as PopTracker reports them, by their [codes], each with an image of its own. */
  private fun items(vararg codes: String) = codes.associateWith { PackItemState("images/$it.png", "toggle", active = true) }

  @Test
  fun `with the items asked for, a running PopTracker's are now's, with any other status the last known of this pack`() {
    val report = running().copy(items = items("lamp", "rope"), itemsAt = 2_000)
    val last = PopTrackerReport(PackLogicStatus.RUNNING, pack.id, items = items("lamp"), itemsAt = 1_000)
    // Not asked for: none, the answer as before
    assertNull(packLogicOf(report, pack, setOf("Bucket"), last = last).items)
    packLogicOf(report, pack, setOf("Bucket"), items = true, last = last).let {
      assertEquals(items("lamp", "rope"), it.items)
      assertEquals(2_000L, it.itemsAt)
    }
    // Asked for while no PopTracker reports: the last known and when they were reported; none known, none
    for (status in PackLogicStatus.entries - PackLogicStatus.RUNNING - PackLogicStatus.SLOT_LOCKED) {
      val stopped = PopTrackerReport(status, pack.id)
      assertEquals(
        PackLogic(status, items = items("lamp"), itemsAt = 1_000), packLogicOf(stopped, pack, setOf("Bucket"), true, last), "$status",
      )
      assertEquals(PackLogic(status), packLogicOf(stopped, pack, setOf("Bucket"), items = true), "$status")
    }
    // A slot still locked: none, also none last known
    assertEquals(
      PackLogic(PackLogicStatus.SLOT_LOCKED),
      packLogicOf(PopTrackerReport(PackLogicStatus.SLOT_LOCKED), pack, setOf("Bucket"), true, last),
    )
    // Another preparation running: starting, with the last known
    assertEquals(
      PackLogic(PackLogicStatus.STARTING, items = items("lamp"), itemsAt = 1_000),
      packLogicOf(report.copy(pack = "meadow_pack-1.3.0"), pack, emptySet(), true, last),
    )
    // The last known of another pack than the one in use: none
    val other = last.copy(pack = "meadow_pack-1.1.0")
    assertEquals(PackLogic(PackLogicStatus.SERVER_NOT_RUNNING), PackLogic(PackLogicStatus.SERVER_NOT_RUNNING).withLastItems(other, pack))
  }

  @Test
  fun `the items kept are a running PopTracker's of its pack, at most 4000, their texts cut as the gateway cuts them`() {
    // None reported, not running, no pack named: nothing to keep
    assertNull(lastItemsOf(running()))
    assertNull(lastItemsOf(PopTrackerReport(PackLogicStatus.SERVER_NOT_RUNNING, pack.id, items = items("lamp"))))
    assertNull(lastItemsOf(PopTrackerReport(PackLogicStatus.RUNNING, items = items("lamp"))))
    // Only the pack, the items and when (the report's time where the items have none of their own)
    assertEquals(
      PopTrackerReport(PackLogicStatus.RUNNING, pack.id, items = items("lamp"), itemsAt = 1_234),
      lastItemsOf(running("@Old Well/Bucket" to PopTrackerSection(6, 1), tabs = listOf("World")).copy(items = items("lamp"))),
    )
    assertEquals(5_000L, lastItemsOf(running().copy(items = items("lamp"), itemsAt = 5_000))?.itemsAt)
    val many = (1..4_100).associate { "item$it" to PackItemState("images/item.png") }
    assertEquals(MAX_PACK_ITEMS, lastItemsOf(running().copy(items = many))?.items?.size)
    val long = mapOf(
      "x".repeat(401) to PackItemState("images/x.png"),
      "lamp" to PackItemState("i".repeat(500), "t".repeat(70), badge = "b".repeat(61), badgeColor = "c".repeat(61)),
    )
    val cut = lastItemsOf(running().copy(items = long))?.items.orEmpty()
    assertEquals(setOf("lamp"), cut.keys)
    val lamp = cut.getValue("lamp")
    assertEquals(listOf(400, 60, 60, 60), listOf(lamp.icon.length, lamp.type.length, lamp.badge.length, lamp.badgeColor.length))
    // Nothing to cut: the very same
    val few = items("lamp", "rope")
    assertTrue(cutItems(few) === few)
  }

  @Test
  fun `each answer of the gateway, a viewer's or the background's, is heard once, a kept one or none isn't`() = runBlocking<Unit> {
    var now = 10_000L
    var gone = false
    val heard = mutableListOf<String>()
    val logics = PackLogics(
      { _, _, background ->
        if (gone) error("The gateway can't be reached")
        running(tabs = listOf(if (background) "background" else "viewer"))
      },
      { now },
      onReport = { id, slot, report -> heard += "$id/$slot/${report.tabs.single()}" },
    )
    logics.report("brave-otter", 1)
    logics.report("brave-otter", 1)
    logics.report("brave-otter", 1, background = true)
    assertEquals(listOf("brave-otter/1/viewer", "brave-otter/1/background"), heard)
    // No answer: nothing heard
    now += 1_000
    gone = true
    assertEquals(PackLogicStatus.GATEWAY_UNAVAILABLE, logics.report("brave-otter", 1).status)
    assertEquals(2, heard.size)
    // One that fails to hear it still gets its answer
    val deaf = PackLogics({ _, _, _ -> running() }, onReport = { _, _, _ -> error("The state is gone") })
    assertEquals(PackLogicStatus.RUNNING, deaf.report("brave-otter", 1).status)
  }

  @Test
  fun `a summary or detail kept or archived says its pack counts are the last known`() {
    fun player(slot: Int, pack: Boolean?) = PlayerSummary(
      slot, "Slot $slot", "Meadow Quest", 0, 1, 0.0, PlayerStatus.entries.first(), online = false, itemsReceived = 0,
      progressionReceived = 0, available = 1, availablePack = pack,
    )
    val summary = Summary(
      "t", connected = true, startedAt = 0, version = 1, totals = Totals(0, 3, 0.0, 3, 0, 0),
      players = listOf(player(1, true), player(2, false), player(3, null)), events = emptyList(), hints = emptyList(),
    )
    assertEquals(listOf(false, false, null), summary.withPackNotLive().players.map { it.availablePack })
    val detail = PlayerDetail(1, "Slot 1", "Meadow Quest", emptyList(), emptyList(), 0, 1, availablePack = true)
    assertEquals(false, detail.withPackNotLive().availablePack)
    assertTrue(detail.copy(availablePack = null).withPackNotLive().availablePack == null)
  }

  @Test
  fun `a kept dashboard's pack count of a slot still locked goes, its count is none, the open slots' stay`() {
    fun player(slot: Int, lock: LockInfo?, available: Int, pack: Boolean?) = PlayerSummary(
      slot, "Slot $slot", "Meadow Quest", 0, 2, 0.0, PlayerStatus.entries.first(), online = false, itemsReceived = 0,
      progressionReceived = 0, available = available, availablePack = pack, lock = lock,
    )
    fun detail(slot: Int, available: Int, pack: Boolean?) = PlayerDetail(
      slot, "Slot $slot", "Meadow Quest", emptyList(), listOf("Bucket", "Flour"), 0, 2, available = available,
      availablePack = pack, packAvailableLocations = pack?.let { listOf("Bucket", "Flour") },
    )
    val locked = LockInfo("World Key 1", unlocked = false)
    val kept = ArchivedSession(
      Summary(
        "t", connected = false, startedAt = 0, version = 1, totals = Totals(0, 6, 0.0, 3, 0, 0),
        players = listOf(
          player(1, locked, 2, false),
          player(2, LockInfo("World Key 2", unlocked = true), 2, false),
          player(3, null, 1, null),
        ),
        events = emptyList(), hints = emptyList(),
      ),
      listOf(detail(1, 2, false), detail(2, 2, false), detail(3, 1, null)),
    )
    val shown = kept.withoutLockedPacks()
    assertEquals(listOf(0 to null, 2 to false, 1 to null), shown.summary.players.map { it.available to it.availablePack })
    assertEquals(
      listOf(Triple(0, null, null), Triple(2, false, listOf("Bucket", "Flour")), Triple(1, null, null)),
      shown.details.map { Triple(it.available, it.availablePack, it.packAvailableLocations) },
    )
    // Nothing of the kind: the same
    assertTrue(shown.withoutLockedPacks() === shown)
  }
}
