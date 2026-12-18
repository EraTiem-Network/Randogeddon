package net.eratiem.randogeddon.sharedjs

import java.io.File
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedItemNames
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.BlockedWorking
import net.eratiem.randogeddon.shared.CheatNames
import net.eratiem.randogeddon.shared.CheatView
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.web.blockedItemPicture
import net.eratiem.randogeddon.shared.web.blockedPicture
import net.eratiem.randogeddon.shared.web.manage.blockedReply
import net.eratiem.randogeddon.shared.web.manage.blockedSlots
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/**
 * The web app's e2e fixtures of the cheats and the Blocked check (web/e2e/fixtures/, 0.25.8) are what the server
 * sends: each decodes with ApiJson, and also with no unknown key allowed, as in [ManageFixturesTest]; their slots are
 * the session's (summary.json).
 */
class BlockedFixturesTest {
  private val strict = Json(ApiJson) { ignoreUnknownKeys = false }
  private val dir = File("../web/e2e/fixtures")

  private fun <T> decode(name: String, serializer: KSerializer<T>): T {
    val text = File(dir, name).readText()
    ApiJson.decodeFromString(serializer, text)
    return strict.decodeFromString(serializer, text)
  }

  private val summary = decode("summary.json", Summary.serializer())
  private val names = summary.players.map { it.name }

  @Test
  fun `the cheats' view has the session's slots, a locked one and a cheat for several in its log`() {
    val view = decode("cheat-view.json", CheatView.serializer())
    assertTrue(names.containsAll(view.slots))
    assertEquals(listOf("Testplayer"), view.locked.map { it.slot })
    assertTrue(view.log.any { it.count > 3 && it.values.size == it.count })
    assertTrue(view.available && view.cheatHints && !view.done)
  }

  @Test
  fun `a slot's names have copies to count, another world's location and what the logic reaches`() {
    val cheat = decode("cheat-names.json", CheatNames.serializer())
    assertTrue(cheat.placementsKnown)
    assertTrue(cheat.itemCopies.values.any { it > 1 })
    assertTrue(cheat.incoming.all { it.world in names })
    assertTrue(cheat.locations.containsAll(cheat.availableLocations.orEmpty()))
    assertTrue(cheat.hintLocations.all { it in cheat.locations })
  }

  @Test
  fun `the Blocked check's answers are a chain, an item's chain and one still worked out`() {
    val slots = blockedSlots(summary).map { it.slot }
    val step = decode("blocked-step.json", BlockedStep.serializer())
    assertEquals(BlockedBy.ALL, step.by)
    assertTrue(step.slot in slots)
    assertTrue(step.location in decode("cheat-names.json", CheatNames.serializer()).locations)
    assertTrue(blockedPicture(step).boxes.any { it.state == BlockedState.REACHABLE })
    val item = decode("blocked-item.json", BlockedItemStep.serializer())
    assertTrue(item.need.item in decode("blocked-items.json", BlockedItemNames.serializer()).items)
    assertTrue(blockedItemPicture(item).items.any { it.start })
    assertEquals(BlockedWorking(12, 300), decode("blocked-working.json", BlockedWorking.serializer()))
    // Told apart by their shape
    assertNotNull(blockedReply(File(dir, "blocked-working.json").readText(), false)?.working)
    assertNotNull(blockedReply(File(dir, "blocked-step.json").readText(), false)?.step)
    assertNotNull(blockedReply(File(dir, "blocked-item.json").readText(), true)?.item)
  }
}
