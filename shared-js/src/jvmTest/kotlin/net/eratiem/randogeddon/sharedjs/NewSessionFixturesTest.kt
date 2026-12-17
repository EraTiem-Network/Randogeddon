package net.eratiem.randogeddon.sharedjs

import java.io.File
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import net.eratiem.randogeddon.shared.AdminOverview
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.Creation
import net.eratiem.randogeddon.shared.CreationState
import net.eratiem.randogeddon.shared.GenerationStage
import net.eratiem.randogeddon.shared.LogLines
import net.eratiem.randogeddon.shared.SeedInfo
import net.eratiem.randogeddon.shared.SessionIds
import net.eratiem.randogeddon.shared.web.manage.newsession.generationAccent
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The web app's e2e fixtures of a new session (web/e2e/fixtures/new-*.json, 0.25.9) are what the server sends: each
 * decodes with ApiJson, and also with no unknown key allowed, as in [ManageFixturesTest]; made-up people only.
 */
class NewSessionFixturesTest {
  private val strict = Json(ApiJson) { ignoreUnknownKeys = false }
  private val dir = File("../web/e2e/fixtures")

  private fun <T> decode(name: String, serializer: KSerializer<T>): T {
    val text = File(dir, name).readText()
    ApiJson.decodeFromString(serializer, text)
    return strict.decodeFromString(serializer, text)
  }

  @Test
  fun `the overview has releases, people, a free ID and a running session`() {
    val overview = decode("new-overview.json", AdminOverview.serializer())
    assertEquals(listOf("0.6.4", "0.6.3"), overview.apVersions)
    assertEquals(listOf("Alice", "Bob", "Testplayer"), overview.people.map { it.label })
    assertNull(SessionIds.problem(overview.suggestedId))
    assertTrue(overview.suggestedId !in overview.taken && overview.sessions.none { it.id == overview.suggestedId })
    assertTrue(overview.sessions.single().status.name == "LIVE")
    assertEquals(2, overview.left)
  }

  @Test
  fun `the seed has two slots and no spoiler log`() {
    val seed = decode("new-seed.json", SeedInfo.serializer())
    assertEquals(listOf("Alice", "Bob"), seed.slots.map { it.name })
    assertTrue(!seed.spoiler)
  }

  @Test
  fun `the creation runs, is done with a locked slot, or fails with Generate's output`() {
    val running = decode("new-creation.json", Creation.serializer())
    assertEquals(CreationState.RUNNING, running.state)
    assertEquals(GenerationStage.FILLING, running.progress?.stage)
    val done = decode("new-created.json", Creation.serializer())
    assertEquals(CreationState.DONE, done.state)
    assertEquals(running.id, assertNotNull(done.created).id)
    assertEquals(listOf("Bob"), done.created?.locked)
    val failed = decode("new-failed.json", Creation.serializer())
    assertEquals(CreationState.FAILED, failed.state)
    assertNotNull(failed.error?.detail)
  }

  @Test
  fun `the generation's log has what ran and the gateway's note standing out`() {
    val log = decode("new-log.json", LogLines.serializer())
    assertEquals(log.lines.size.toLong(), log.last)
    assertEquals(listOf(true, false, true), log.lines.map { generationAccent(it.text) })
  }
}
