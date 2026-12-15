package net.eratiem.randogeddon.sharedjs

import java.io.File
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.CheckRange
import net.eratiem.randogeddon.shared.EventRange
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.ReceivedItemRange
import net.eratiem.randogeddon.shared.SentItemRange
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.web.replaces
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * The web app's e2e fixtures (web/e2e/fixtures/: the made-up server of the share link's page) are what the server
 * sends: each decodes with ApiJson, and also with no unknown key allowed, so a misspelt field (which ApiJson would pass
 * by, leaving its default) fails here instead of testing nothing.
 */
class WatchFixturesTest {
  private val strict = Json(ApiJson) { ignoreUnknownKeys = false }
  private val dir = File("../web/e2e/fixtures")

  private fun <T> decode(name: String, serializer: KSerializer<T>): T {
    val text = File(dir, name).readText()
    ApiJson.decodeFromString(serializer, text)
    return strict.decodeFromString(serializer, text)
  }

  @Test
  fun `the summaries decode, and the update replaces the first`() {
    val first = decode("summary.json", Summary.serializer())
    val updated = decode("summary-updated.json", Summary.serializer())
    assertEquals("Testrun", first.sessionId)
    assertEquals(listOf("Alice", "Bob", "Testplayer"), first.people.map { it.name })
    assertEquals(first.players.map { it.slot }, first.people.flatMap { it.slots }.sorted())
    assertTrue(updated.replaces(first))
    assertTrue(updated.events.last().id > first.events.last().id)
  }

  @Test
  fun `a slot's detail and the ranges decode`() {
    val detail = decode("player-1.json", PlayerDetail.serializer())
    assertEquals("Alice", detail.name)
    assertTrue(detail.availableLocations.all { it in detail.missing })
    assertEquals(detail.availableLocations, decode("checks-available.json", CheckRange.serializer()).checks)
    val missing = decode("checks-missing.json", CheckRange.serializer())
    assertEquals(detail.missing.filter { it !in detail.availableLocations }, missing.checks)
    assertEquals(detail.sentItems, decode("items-sent.json", SentItemRange.serializer()).items)
    assertEquals(detail.items.asReversed(), decode("items-received.json", ReceivedItemRange.serializer()).items)
    val events = decode("events.json", EventRange.serializer())
    assertEquals(events.total, events.events.size)
    assertEquals(events.events.map { it.id }.sortedDescending(), events.events.map { it.id })
  }
}
