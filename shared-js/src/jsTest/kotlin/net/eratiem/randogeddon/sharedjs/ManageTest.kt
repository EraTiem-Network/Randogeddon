package net.eratiem.randogeddon.sharedjs

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The Session-Management panel's read-only parts from the library (0.25.7). */
class ManageTest {
  private val en = texts("en")

  private val overviewJson = """{"sessions": [
    {"id": "Testrun", "seedName": "1", "title": "Thursday Testrun", "status": "live", "myRole": "manager",
     "percent": 30.0, "slots": 4, "server": {"status": "running"}},
    {"id": "Helprun", "seedName": "2", "title": "Help Run", "status": "live", "myRole": "support", "slots": 2},
    {"id": "Fridayrun", "seedName": "3", "title": "Friday Run", "status": "ended", "myRole": "manager",
     "createdAt": 500, "finishedAt": 1000, "players": ["Alice"], "slots": 2, "goals": 2, "percent": 100.0}
  ], "capacity": 4, "inUse": 1}"""

  @Test
  fun `the overview picks the page, switches and lists the finished ones`() {
    val overview = assertNotNull(decodeAdminOverview(overviewJson))
    assertNull(decodeAdminOverview("[]"))
    assertEquals("Testrun", managePage(null, overview))
    assertEquals("Helprun", managePage("Helprun", overview))
    assertEquals("Testrun", managePage("+new", overview))
    assertNull(managePage(null, null))
    assertFalse(overview.noneRunning)
    assertContentEquals(arrayOf("Testrun", "Helprun"), overview.running)
    val options = overview.options(en)
    assertEquals("live · 30.0% · server running", options[0].detail)
    assertTrue(overview.stateLines(en, "Testrun")[1].startsWith("2 sessions running"))
    val help = assertNotNull(overview.entry(en, "Helprun", administrator = false))
    assertTrue(help.supportOnly)
    assertEquals("Helprun · 0.0% · 2 slots", help.supportLine)
    val past = overview.past(en, administrator = false)
    assertEquals(listOf("Fridayrun"), past.map { it.id })
    assertEquals("var(--c-muted)", past[0].statusColor)
    assertEquals("A", past[0].players[0].initial)
    assertEquals(4, past[0].rows(en, 0.0).size)
    assertEquals("var(--c-ok)", past[0].facts[1].color)
  }

  @Test
  fun `the stream's state and log make the game server's block`() {
    val overview = assertNotNull(decodeAdminOverview(overviewJson))
    val state = assertNotNull(decodeGameServerState("""{"status": "failed", "lastExitCode": 1}"""))
    assertEquals("failed", state.status)
    assertEquals("failed", overviewServer(overview.withServer("Testrun", state), "Testrun")?.status)
    assertEquals("running", overviewServer(overview, "Testrun")?.status)
    val log = emptyLog().withStream("""{"lines": [{"n": 1, "ts": 0, "text": "Traceback"},
      {"n": 2, "ts": 0, "text": "[gateway] gave up"}], "last": 2}""")
    assertEquals(2, log.size)
    assertEquals("[gateway] gave up", log.newestFirst()[0].text)
    assertTrue(log.newestFirst()[0].gateway)
    val view = serverView(en, state, null, 0.0, log)
    assertEquals("var(--c-trap)", view.pillColor)
    assertTrue(view.failedBecause!!.endsWith("Traceback"))
    assertContentEquals(arrayOf(1), log.findings("TRACE"))
    assertContentEquals(arrayOf(0), logMarks("Traceback", "trace"))
    assertEquals(log, log.withStream("not json"))
  }

  @Test
  fun `polled logs go on and the Minecraft servers keep their own`() {
    val log = emptyLog().withPolled("""{"lines": [{"n": 1, "ts": 0, "text": "a"}], "last": 1}""")
    assertEquals(1.0, log.last)
    assertEquals(0.0, log.withPolled("""{"lines": [], "last": 0}""").last)
    val minecraft = emptyMinecraftLogs()
      .with("""{"logs": {"Testplayer": {"lines": [{"n": 1, "ts": 0, "text": "Done"}], "last": 1}}}""")
    assertEquals(1, minecraft.log("Testplayer")?.size)
    assertEquals(0.0, minecraft.since(arrayOf("Testplayer", "Bob")))
    assertNull(minecraft.log("Bob"))
  }

  @Test
  fun `the people, a person's panel and the slots`() {
    val people = assertNotNull(
      decodeManagePeople(
        """{"people": [{"id": "u1", "name": "Alice", "role": "manager", "slots": ["Alice"]},
          {"id": "u2", "name": "Bob", "role": "player", "slots": ["Bob"]}], "you": "u1"}""",
      ),
    )
    assertEquals("1 player · 1 Session-Manager", managePeopleSubtitle(en, people))
    assertEquals("…", managePeopleSubtitle(en, null))
    val pills = people.pills(en)
    assertEquals("var(--c-accent)", pills[0].roleColor)
    val panel = assertNotNull(people.panel(en, "u1", null, 0.0))
    assertNotNull(panel.lastManager)
    assertNull(panel.percent)
    assertEquals("Alice", panel.slots[0].name)
    assertNull(people.panel(en, "u9", null, 0.0))
    val session = assertNotNull(
      decodeAdminSession(
        """{"session": {"id": "T", "seedName": "1", "worlds": [{"name": "Bob", "userIds": ["u2", "u9"]},
          {"name": "Open", "open": true}]},
          "people": [{"id": "u2", "name": "Bob"}, {"id": "u9", "email": "e@example.org"}]}""",
      ),
    )
    val slots = session.slots(en)
    assertEquals(listOf("Bob", "e@example.org (invited)"), slots[0].players.map { it.text })
    assertTrue(slots[1].open)
    assertEquals("deployed with the CLI", session.details(en))
    assertEquals("…", adminSessionDetails(en, null))
    assertNull(session.sentence(en, 0.0))
  }

  @Test
  fun `the sections' states, the files and the old panel's address`() {
    val run = assertNotNull(decodeSpoilerRun("""{"progress": {"level": 2, "running": 3}}"""))
    assertTrue(run.known)
    assertTrue(run.line(en)!!.working)
    assertFalse(decodeSpoilerRun("{}")!!.known)
    val logic = assertNotNull(decodeLogicState("""{"progress": {"status": "failed", "problem": "x"}}"""))
    assertEquals("var(--c-trap)", logic.line(en)?.dot)
    val minecraft =
      assertNotNull(decodeMinecraft("""{"servers": [{"slot": "Testplayer", "status": "asleep", "direct": true}]}"""))
    assertContentEquals(arrayOf("Testplayer"), minecraft.logSlots(true))
    assertEquals(0, minecraft.logSlots(false).size)
    assertEquals("var(--c-muted)", minecraft.rows(en)[0].dot)
    val files = assertNotNull(
      decodeSlotFiles("""{"files": [{"name": "AP_1.apsm", "slot": 1, "size": 2048, "slotName": "Alice"}]}"""),
    )
    assertEquals("Alice", patchFiles(en, "T", files)[0].slot)
    assertEquals("1 file from the seed", patchFilesSubtitle(en, files))
    assertEquals("https://example.org/#/manage/T", oldPanelUrl("https://example.org/next/", "T"))
    assertEquals("https://example.org/#/manage", oldPanelUrl("https://example.org/", null))
    assertEquals("/api/sessions/T/manage/stream", managePath("T", "manage/stream"))
    assertEquals(15_000, panelLimits().pollMs)
    val order = panelLimits().run { listOf(orderGameServer, orderSpoiler, orderLogic, orderMinecraft) }
    assertEquals(listOf(0, 1, 2, 10), order)
    assertNull(logicMismatchWarning(en, null))
  }
}
