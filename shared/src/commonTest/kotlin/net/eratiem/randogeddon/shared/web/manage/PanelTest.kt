package net.eratiem.randogeddon.shared.web.manage

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.AdminOverview
import net.eratiem.randogeddon.shared.GameServerState
import net.eratiem.randogeddon.shared.GameServerStatus
import net.eratiem.randogeddon.shared.LogLine
import net.eratiem.randogeddon.shared.LogLines
import net.eratiem.randogeddon.shared.LogicProgress
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.MinecraftServerView
import net.eratiem.randogeddon.shared.MinecraftServers
import net.eratiem.randogeddon.shared.MinecraftStatus
import net.eratiem.randogeddon.shared.SAVE_UNREADABLE_EXIT
import net.eratiem.randogeddon.shared.SessionEntry
import net.eratiem.randogeddon.shared.SessionInfo
import net.eratiem.randogeddon.shared.SessionOptions
import net.eratiem.randogeddon.shared.SessionPerson
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.SessionStatus
import net.eratiem.randogeddon.shared.SlotFile
import net.eratiem.randogeddon.shared.SpoilerProgress
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.WorldPlan
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.web.NEW_PAGE

/** The Session-Management panel's read-only parts (0.25.7): what the old app's manage/ worked out. */
class PanelTest {
  private val t = English
  private val date: (Long) -> String = { "day $it" }
  private val clock: (Long) -> String = { "at $it" }

  private fun entry(id: String, status: SessionStatus = SessionStatus.LIVE, role: SessionRole? = SessionRole.MANAGER) =
    SessionEntry(id, "seed", title = id, status = status, myRole = role, percent = 42.5, slots = 3)

  private val overview = AdminOverview(
    sessions = listOf(
      entry("Testrun"), entry("Nightrun", SessionStatus.FINISHING), entry("Fridayrun", SessionStatus.ENDED),
    ),
    capacity = 4,
    inUse = 1,
  )

  @Test
  fun `the page is the session picked while it runs, else the newest running one`() {
    assertNull(panelPage(null, null))
    assertEquals(NEW_PAGE, panelPage(NEW_PAGE, null))
    assertEquals("Testrun", panelPage(null, overview))
    assertEquals("Nightrun", panelPage("Nightrun", overview))
    assertEquals("Testrun", panelPage("Fridayrun", overview))
    assertEquals("Testrun", panelPage("Gone", overview))
    assertNull(panelPage(null, AdminOverview(sessions = listOf(entry("Fridayrun", SessionStatus.ENDED)))))
  }

  @Test
  fun `support sees its own view, the finished list leaves out what it only supports`() {
    assertTrue(supportOnly(entry("A", role = SessionRole.SUPPORT), administrator = false))
    assertFalse(supportOnly(entry("A", role = SessionRole.SUPPORT), administrator = true))
    assertFalse(supportOnly(entry("A"), administrator = false))
    val mixed = AdminOverview(sessions = overview.sessions + entry("Helped", SessionStatus.PAUSED, SessionRole.SUPPORT))
    assertEquals(listOf("Fridayrun"), pastSessions(mixed, administrator = false).map { it.id })
    assertEquals(listOf("Fridayrun", "Helped"), pastSessions(mixed, administrator = true).map { it.id })
    assertEquals(listOf("Testrun", "Nightrun"), runningSessions(mixed).map { it.id })
  }

  @Test
  fun `the switch's line and the state's lines`() {
    val server = GameServerState(GameServerStatus.RUNNING)
    val running = entry("Testrun").copy(server = server, online = 2)
    assertEquals("live · 42.5% · server running · 2 online", switchDetails(t, running, date))
    val lines = stateLines(t, running, overview, date)
    assertEquals("Live · 42.5% · server running · 2 online", lines[0])
    assertTrue(lines[1].startsWith("2 sessions running · 1 of 4 game servers in use"))
    val unreadable = GameServerState(GameServerStatus.FAILED, lastExitCode = SAVE_UNREADABLE_EXIT)
    assertTrue(switchDetails(t, entry("A").copy(server = unreadable), date).contains("save can't be read"))
    // The stream's state above as below
    assertEquals(server, withServer(overview, "Nightrun", server)?.sessions?.get(1)?.server)
    assertEquals(overview, withServer(overview, "Nightrun", null))
  }

  @Test
  fun `the session's details and how it stands`() {
    assertEquals("…", sessionDetails(t, null, date))
    val info = SessionInfo("T", "seed", apVersion = "0.6.4", createdAt = 5, options = SessionOptions())
    assertTrue(sessionDetails(t, info, date).startsWith("Archipelago 0.6.4 · created day 5 · "))
    assertEquals("deployed with the CLI", sessionDetails(t, SessionInfo("T", "seed"), date))
    assertNull(sessionSentence(t, info, 0, date, clock))
    assertEquals(
      "Every slot is done: it ends by itself at at 9.", sessionSentence(t, info.copy(finishesAt = 9), 0, date, clock),
    )
    val ended = info.copy(finishedAt = 10, checked = 5, total = 5, deletesAt = 99)
    assertEquals(
      "Ended day 10. It was completed, so it can't be reopened. " +
        "Once a newer session exists: deleted automatically on day 99.",
      sessionSentence(t, ended, 20, date, clock),
    )
    val paused = info.copy(finishedAt = 10, checked = 4, total = 5, reopenUntil = 50, keep = true)
    assertEquals(
      "Paused day 10. It can be reopened until day 50. Once a newer session exists: auto-deletion disabled.",
      sessionSentence(t, paused, 20, date, clock),
    )
    assertTrue(sessionSentence(t, paused, 60, date, clock)!!.contains("can no longer be reopened"))
    assertTrue(reopenable(50, 49))
    assertFalse(reopenable(50, 50))
    assertFalse(reopenable(null, 0))
  }

  @Test
  fun `the game server's block says its state, uptime, details and why it failed`() {
    val unknown = serverView(t, null, null, 0, emptyList())
    assertEquals("…", unknown.pill)
    assertEquals("muted", unknown.pillColor)
    assertEquals("MultiServer, run by the gateway", unknown.details)
    assertEquals("trap", serverView(t, null, "down", 0, emptyList()).pillColor)
    assertEquals("gateway unreachable", serverView(t, null, "down", 0, emptyList()).pill)
    val state = GameServerState(GameServerStatus.RUNNING, seed = "AP_1.zip", since = 0, restarts = 2)
    val running = serverView(t, state, null, 120_000, emptyList())
    assertEquals("running", running.pill)
    assertEquals("ok", running.pillColor)
    assertEquals("up 2m", running.uptime)
    assertEquals("seed file AP_1.zip · 2 restarts after crashes", running.details)
    val log = listOf(LogLine(1, 0, "Traceback"), LogLine(2, 0, "[gateway] gave up"))
    val failed = serverView(t, GameServerState(GameServerStatus.FAILED, lastExitCode = 1), null, 0, log)
    assertEquals("trap", failed.pillColor)
    assertTrue(failed.failedBecause!!.endsWith(": Traceback"))
    assertTrue(failed.details.contains("last exit code 1"))
  }

  @Test
  fun `the stream's lines start over after a gateway restart, the oldest dropped`() {
    val log = listOf(LogLine(1, 0, "a"), LogLine(2, 0, "b"))
    assertEquals(listOf(1L, 2L, 3L), withStreamLines(log, listOf(LogLine(3, 0, "c"))).map { it.n })
    assertEquals(listOf(1L), withStreamLines(log, listOf(LogLine(1, 0, "again"))).map { it.n })
    assertEquals(listOf(2L, 3L), withStreamLines(log, listOf(LogLine(3, 0, "c")), max = 2).map { it.n })
  }

  @Test
  fun `a polled log goes on, starts over with a new run, and asks again when behind`() {
    val had = PolledLog(listOf(LogLine(1, 0, "a")), 1)
    assertEquals(
      PolledLog(listOf(LogLine(1, 0, "a"), LogLine(2, 0, "b")), 2),
      withPolledLines(had, LogLines(listOf(LogLine(2, 0, "b")), 2)),
    )
    assertEquals(
      PolledLog(listOf(LogLine(1, 0, "new")), 1),
      withPolledLines(had, LogLines(listOf(LogLine(1, 0, "new")), 1)),
    )
    assertEquals(
      PolledLog(emptyList(), 0),
      withPolledLines(PolledLog(listOf(LogLine(5, 0, "a")), 5), LogLines(emptyList(), 2)),
    )
    // Minecraft: each server its own numbers
    assertNull(withMinecraftLines(PolledLog(emptyList(), 9), LogLines(emptyList(), 3)))
    assertEquals(
      listOf(4L),
      withMinecraftLines(
        PolledLog(listOf(LogLine(3, 0, "a")), 3), LogLines(listOf(LogLine(3, 0, "a"), LogLine(4, 0, "b")), 4),
      )
        ?.lines?.drop(1)?.map { it.n },
    )
  }

  @Test
  fun `a log's search finds the lines newest first and marks every place`() {
    val lines = listOf(LogLine(1, 0, "Alice joined"), LogLine(2, 0, "Bob joined"), LogLine(3, 0, "alice left"))
    assertEquals(listOf(2, 0), logFindings(lines, " ALICE "))
    assertEquals(emptyList(), logFindings(lines, "a"))
    assertEquals(listOf(0, 7), logMarks("join a join", "JOIN"))
  }

  @Test
  fun `the people's subtitle and a person's pill`() {
    assertEquals("…", peopleSubtitle(t, null))
    val people = listOf(
      SessionPerson("u1", "Alice", SessionRole.MANAGER),
      SessionPerson("u2", "Bob", SessionRole.PLAYER, listOf("Bob")),
      SessionPerson("u3", "Testplayer", SessionRole.PLAYER, listOf("Testplayer")),
    )
    assertEquals("2 players · 1 Session-Manager", peopleSubtitle(t, people))
    val pill = personPill(t, people[0])
    assertEquals("Session-Manager", pill.role)
    assertEquals("accent", pill.roleColor)
    val panel = partPanel(t, people[0], people, null, 0, date, clock)
    assertTrue(panel.lastManager)
    assertNull(panel.percent)
    assertEquals(emptyList(), panel.slots)
  }

  @Test
  fun `a slot shows its players by name, an invited one so marked, or that it is open`() {
    val people = listOf(UserRef("u1", "Alice"), UserRef("u9", email = "erin@example.org"))
    val plan = slotPlan(t, WorldPlan("Alice", userIds = listOf("u1", "u9")), people)
    assertEquals(listOf("Alice", "erin@example.org (invited)"), plan.players.map { it.text })
    assertEquals("erin@example.org", plan.players[1].name)
    assertNull(plan.line)
    val open = slotPlan(t, WorldPlan("Bob", userIds = listOf("u1"), open = true, hosted = true), people)
    assertEquals(emptyList(), open.players)
    assertEquals(t.sessionAdmin.openHostedLine, open.line)
  }

  @Test
  fun `the spoiler log's run, the logic and the Minecraft servers say how they stand`() {
    assertEquals("trap", spoilerRunLine(t, SpoilerProgress(2, stopped = "no room")).color)
    assertEquals("Stays at level 2: no room", spoilerRunLine(t, SpoilerProgress(2, stopped = "no room")).text)
    val working = spoilerRunLine(t, SpoilerProgress(2, running = 3, cpu = 80))
    assertTrue(working.working)
    assertEquals("working · 80 % CPU", working.pill)
    assertEquals(t.sessionAdmin.spoilerWaiting, spoilerRunLine(t, SpoilerProgress(2)).text)
    assertEquals(t.sessionAdmin.spoilerPaused, spoilerRunLine(t, SpoilerProgress(2, paused = true)).text)
    assertTrue(logicLine(t, LogicProgress(LogicStatus.STARTING)).working)
    assertEquals("trap", logicLine(t, LogicProgress(LogicStatus.FAILED, problem = "x")).color)
    assertEquals("muted", logicLine(t, LogicProgress(LogicStatus.STOPPED)).dot)
    val server = MinecraftServerView("Testplayer", MinecraftStatus.CRASHED, direct = true)
    assertEquals("trap", minecraftRow(t, server).lineColor)
    assertEquals(t.sessionAdmin.minecraftNotDirect, minecraftRow(t, server.copy(direct = false)).line)
    val servers = MinecraftServers(listOf(server, MinecraftServerView("Bob", MinecraftStatus.ASLEEP)))
    assertEquals(listOf("Testplayer"), minecraftLogSlots(servers, administrator = true))
    assertEquals(emptyList(), minecraftLogSlots(servers, administrator = false))
  }

  @Test
  fun `the files, support's line, the finished sessions and the old panel's address`() {
    val row = patchFileRow(t, "Test run", SlotFile("AP_1_P1_Alice.apsm", 1, 2048, "Alice"))
    assertEquals("Alice", row.slot)
    assertEquals("/api/sessions/Test%20run/files/AP_1_P1_Alice%2Eapsm", row.path)
    assertNull(patchFileRow(t, "T", SlotFile("..", 2)).path)
    assertEquals("slot 2", patchFileRow(t, "T", SlotFile("..", 2)).slot)
    assertEquals("…", patchFilesSubtitle(t, null))
    assertEquals("Testrun · 42.5% · 3 slots", supportLine(t, entry("Testrun")))
    assertEquals(StatusPillView("ended", "muted"), statusPill(t, entry("F", SessionStatus.ENDED)))
    val past = entry("F", SessionStatus.ENDED).copy(finishedAt = 7, finishedBy = "Alice", keep = true)
    assertEquals("finished day 7 by Alice · 42.5% · auto-deletion disabled", pastLine(t, past, date))
    val rows = pastRows(t, past, 0, date)
    assertEquals(
      listOf(t.sessionAdmin.finishedLabel, t.sessionAdmin.reopenLabel, t.sessionAdmin.deletionLabel),
      rows.map { it.first },
    )
    assertEquals(t.sessionAdmin.reopenNotPossible, rows.first { it.first == t.sessionAdmin.reopenLabel }.second)
    assertEquals("https://example.org/#/manage/Testrun", oldPanelUrl("https://example.org/", "Testrun"))
    assertEquals("https://example.org/#/manage", oldPanelUrl("https://example.org/", null))
    assertEquals("/api/sessions/T/manage/stream", managePath("T", "manage/stream"))
  }
}
