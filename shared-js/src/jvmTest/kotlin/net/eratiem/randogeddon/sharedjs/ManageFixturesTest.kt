package net.eratiem.randogeddon.sharedjs

import java.io.File
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import net.eratiem.randogeddon.shared.AdminOverview
import net.eratiem.randogeddon.shared.AdminSessionView
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.GameServerState
import net.eratiem.randogeddon.shared.GameServerStatus
import net.eratiem.randogeddon.shared.LogLines
import net.eratiem.randogeddon.shared.LogicView
import net.eratiem.randogeddon.shared.MinecraftLogs
import net.eratiem.randogeddon.shared.MinecraftServers
import net.eratiem.randogeddon.shared.SessionEntry
import net.eratiem.randogeddon.shared.SessionPeople
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.Spoiler
import net.eratiem.randogeddon.shared.SpoilerFindings
import net.eratiem.randogeddon.shared.SpoilerLines
import net.eratiem.randogeddon.shared.SpoilerPaths
import net.eratiem.randogeddon.shared.SpoilerPlacements
import net.eratiem.randogeddon.shared.SpoilerRunView
import net.eratiem.randogeddon.shared.SpoilerSettings
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.saveUnreadable
import net.eratiem.randogeddon.shared.web.manage.panelPage
import net.eratiem.randogeddon.shared.web.manage.pastSessions
import net.eratiem.randogeddon.shared.web.manage.supportOnly
import net.eratiem.randogeddon.shared.web.running
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/**
 * The web app's e2e fixtures of the spoiler log's page and the Session-Management panel (web/e2e/fixtures/, 0.25.7;
 * the accounts that can be given a part, 0.25.8) are what the server sends: each decodes with ApiJson, and also with
 * no unknown key allowed, as in [DashboardFixturesTest].
 */
class ManageFixturesTest {
  private val strict = Json(ApiJson) { ignoreUnknownKeys = false }
  private val dir = File("../web/e2e/fixtures")

  private fun <T> decode(name: String, serializer: KSerializer<T>): T {
    val text = File(dir, name).readText()
    ApiJson.decodeFromString(serializer, text)
    return strict.decodeFromString(serializer, text)
  }

  @Test
  fun `the panel's sessions have two running ones to switch, one supported and two finished`() {
    val overview = decode("manage.json", AdminOverview.serializer())
    assertEquals(
      listOf("Testrun", "Morningrun", "Helprun"), overview.sessions.filter { it.status.running }.map { it.id },
    )
    assertEquals("Testrun", panelPage(null, overview))
    assertTrue(supportOnly(overview.sessions.first { it.id == "Helprun" }, administrator = false))
    assertEquals(listOf("Lastweekrun", "Fridayrun"), pastSessions(overview, administrator = false).map { it.id })
    // The sessions' list has the same Testrun
    val listed = decode("sessions.json", ListSerializer(SessionEntry.serializer()))
    assertEquals(listed.first { it.id == "Testrun" }.title, overview.sessions.first { it.id == "Testrun" }.title)
  }

  @Test
  fun `the session's view, its people and its game server`() {
    val view = decode("manage-session.json", AdminSessionView.serializer())
    val summary = decode("summary.json", Summary.serializer())
    // Its slots are the summary's
    assertEquals(summary.players.map { it.name }, view.session?.worlds?.map { it.name })
    assertTrue(view.people.any { it.name == null && it.email != null })
    val people = decode("manage-people.json", SessionPeople.serializer())
    assertEquals(1, people.people.count { it.role == SessionRole.MANAGER })
    assertTrue(people.people.filter { it.slots.isNotEmpty() }.all { p -> summary.people.any { it.name == p.name } })
    assertEquals(GameServerStatus.RUNNING, decode("server-state.json", GameServerState.serializer()).status)
    val failed = decode("server-state-failed.json", GameServerState.serializer())
    assertEquals(GameServerStatus.FAILED, failed.status)
    assertFalse(failed.saveUnreadable)
    val log = decode("server-log.json", LogLines.serializer())
    assertEquals(log.lines.last().n, log.last)
  }

  @Test
  fun `the accounts that can be given a part have none yet, one of them only invited`() {
    val choices = decode("people-choices.json", ListSerializer(UserRef.serializer()))
    val people = decode("manage-people.json", SessionPeople.serializer())
    assertTrue(choices.none { choice -> people.people.any { it.id == choice.id } })
    assertTrue(choices.any { it.name == null && it.email != null })
    assertTrue(choices.any { it.name != null })
  }

  @Test
  fun `the spoiler log's run, the logic and the Minecraft server`() {
    assertNotNull(decode("spoiler-run.json", SpoilerRunView.serializer()).progress?.running)
    assertEquals(2L, decode("spoiler-run-log.json", LogLines.serializer()).last)
    assertNotNull(decode("logic.json", LogicView.serializer()).progress)
    assertEquals(1L, decode("logic-log.json", LogLines.serializer()).last)
    val minecraft = decode("minecraft.json", MinecraftServers.serializer())
    assertTrue(minecraft.hosting && minecraft.servers.single().direct)
    assertEquals(setOf("Testplayer"), decode("minecraft-log.json", MinecraftLogs.serializer()).logs.keys)
  }

  @Test
  fun `the spoiler log, its views and its search fit together`() {
    val spoiler = decode("spoiler.json", Spoiler.serializer())
    val lines = decode("spoiler-lines.json", SpoilerLines.serializer())
    assertEquals(spoiler.lines, lines.total)
    assertEquals(lines.total, lines.lines.size)
    val findings = decode("spoiler-findings.json", SpoilerFindings.serializer())
    assertTrue(findings.lines.all { lines.lines[it].contains("moon", ignoreCase = true) })
    assertEquals(lines.lines.indices.filter { lines.lines[it].contains("moon", ignoreCase = true) }, findings.lines)
    val placements = decode("spoiler-placements.json", SpoilerPlacements.serializer())
    assertEquals(spoiler.placements, placements.total)
    assertTrue(placements.placements.all { it.finder in spoiler.slots && it.receiver in spoiler.slots })
    val paths = decode("spoiler-paths.json", SpoilerPaths.serializer())
    assertEquals(paths.total, paths.paths.size)
    assertTrue(decode("spoiler-settings.json", SpoilerSettings.serializer()).slots.all { it.name in spoiler.slots })
  }
}
