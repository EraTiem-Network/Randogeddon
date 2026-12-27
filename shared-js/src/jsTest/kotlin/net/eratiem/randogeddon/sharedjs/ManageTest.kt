package net.eratiem.randogeddon.sharedjs

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.i18n.English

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
    // The new session's page once asked for, whatever runs (the switch then shows none picked)
    assertEquals(newPage(), managePage("+new", overview))
    assertEquals("+new", managePage(newPage(), null))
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
  fun `the sections' states and the files`() {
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
    assertEquals("/api/sessions/T/manage/stream", managePath("T", "manage/stream"))
    assertEquals(15_000, panelLimits().pollMs)
    val order = panelLimits().run { listOf(orderGameServer, orderSpoiler, orderLogic, orderMinecraft) }
    assertEquals(listOf(0, 1, 2, 10), order)
    assertNull(logicMismatchWarning(en, null))
  }

  @Test
  fun `a session's actions, its game server's and their questions`() {
    val running = assertNotNull(
      decodeAdminSession(
        """{"session": {"id": "T", "seedName": "1", "checked": 5, "total": 10, "keepRunning": true}}""",
      ),
    )
    val controls = assertNotNull(running.controls(en, 0.0, administrator = true))
    assertEquals("Pause session", controls.finish)
    assertTrue(controls.finishQuestion.danger)
    assertNull(controls.keep)
    assertEquals(true, controls.keepRunning)
    assertNull(running.controls(en, 0.0, administrator = false)?.keepRunning)
    val finished = assertNotNull(
      decodeAdminSession(
        """{"session": {"id": "T", "seedName": "1", "finishedAt": 5, "reopenUntil": 100, "keep": true}}""",
      ),
    )
    val after = assertNotNull(finished.controls(en, 50.0, administrator = true))
    assertTrue(after.reopen)
    assertNull(after.finish)
    assertNull(after.keepRunning)
    assertEquals("Enable auto-deletion", after.keep?.label)
    assertFalse(after.keep!!.question.danger)
    assertFalse(assertNotNull(finished.controls(en, 150.0, administrator = false)).reopen)
    assertNull(decodeAdminSession("{}")!!.controls(en, 0.0, administrator = false))
    assertEquals("""{"keep":false}""", keepBody(false))
    assertEquals("""{"keepRunning":true}""", keepRunningBody(true))
    assertEquals("/api/admin/sessions/T/keep-running", keepRunningPath("T"))
    assertEquals("""{"line":"/players"}""", commandBody("/players"))
    val state = assertNotNull(decodeGameServerState("""{"status": "starting"}"""))
    assertFalse(serverControls(state).start)
    assertTrue(serverControls(state).stop)
    assertTrue(serverControls(null).start)
    assertEquals("Yes, restart", serverQuestion(en, true).yes)
    assertEquals(English.sessionAdmin.showIt, spoilerQuestion(en).yes)
  }

  @Test
  fun `the people's parts are given and taken as the old panel does`() {
    val people = assertNotNull(
      decodeManagePeople(
        """{"people": [{"id": "u1", "name": "Alice", "role": "manager", "slots": ["Alice"]},
          {"id": "u2", "name": "Bob", "role": "player", "slots": ["Bob"]},
          {"id": "u3", "name": "Carol", "role": "support"}], "you": "u1"}""",
      ),
    )
    // The only Session-Manager: nothing to change
    val alice = assertNotNull(people.choices(en, "u1"))
    assertEquals(0, alice.roles.size)
    assertNull(alice.remove)
    // A player: Session-Manager or support, not watcher; nothing to take
    val bob = assertNotNull(people.choices(en, "u2"))
    assertEquals(listOf("manager", "support"), bob.roles.map { it.code })
    assertNull(bob.remove)
    val carol = assertNotNull(people.choices(en, "u3"))
    assertEquals(listOf("manager", "watcher"), carol.roles.map { it.code })
    assertEquals(English.people.remove, carol.remove)
    assertNull(people.choices(en, "u9"))
    assertEquals(listOf("watcher", "support", "manager"), givenRoles(en).map { it.code })
    val byName = personAdd(en, "support", "u4", "", busy = false)
    assertTrue(byName.ready)
    assertEquals("""{"role":"support","userId":"u4"}""", byName.body)
    val byAddress = personAdd(en, "watcher", "u4", " New@Example.org ", busy = false)
    assertTrue(byAddress.byAddress)
    assertEquals("""{"role":"watcher","email":"New@example.org"}""", byAddress.body)
    assertFalse(personAdd(en, "watcher", null, "", busy = false).ready)
    assertFalse(personAdd(en, "watcher", "u4", "", busy = true).ready)
    val choices = decodeWatcherChoices("""[{"id": "u4", "name": "Erin"}]""")
    assertEquals(English.people.isNow("Erin", SessionRole.SUPPORT), personAdded(en, choices, "support", "u4", ""))
    assertEquals("/api/sessions/T/people/u%2F1", personPath("T", "u/1"))
    assertEquals("""{"role":"manager"}""", roleBody("manager"))
  }

  @Test
  fun `a slot is edited, saved and picked for as the old panel does`() {
    val session = assertNotNull(
      decodeAdminSession(
        """{"session": {"id": "T", "seedName": "1", "worlds": [{"name": "Bob", "userIds": ["u2"]},
          {"name": "Open", "open": true, "hosted": true, "direct": true}]},
          "people": [{"id": "u2", "name": "Bob"}, {"id": "u3", "name": "Carol"}]}""",
      ),
    )
    val slots = session.slots(en)
    assertContentEquals(arrayOf("u2"), slots[0].userIds)
    assertTrue(slots[1].direct)
    assertTrue(slots[0].key != slots[1].key)
    val same = assertNotNull(session.editor(en, "Bob", arrayOf("u2"), false, emptyArray()))
    assertFalse(same.changed)
    assertEquals(listOf("u3"), same.choices.map { it.id })
    assertEquals(English.sessionAdmin.addAnother, same.placeholder)
    // Bob taken off: someone loses it
    val off = assertNotNull(session.editor(en, "Bob", arrayOf(), false, emptyArray()))
    assertTrue(off.changed && off.loses)
    assertEquals(English.sessionAdmin.addPlayer, off.placeholder)
    // Someone invited from here: their address, so marked
    val invited = assertNotNull(decodeUserRef("""{"id": "u9", "email": "e@example.org"}"""))
    assertTrue(invited.invited)
    val added = assertNotNull(session.editor(en, "Bob", arrayOf("u2", "u9"), false, arrayOf(invited)))
    assertTrue(added.changed)
    assertFalse(added.loses)
    assertEquals(listOf("Bob", "e@example.org (invited)"), added.chips.map { it.text })
    // No longer open: asked first
    assertTrue(assertNotNull(session.editor(en, "Open", arrayOf(), false, emptyArray())).loses)
    assertNull(session.editor(en, "Gone", arrayOf(), false, emptyArray()))
    assertEquals(3, session.hostedQuestions(en, "Open").size)
    assertEquals("""{"userIds":[],"open":true}""", slotBody(arrayOf("u2"), true, null))
    assertEquals("""{"userIds":["u2"],"open":false,"hosted":false}""", slotBody(arrayOf("u2"), false, false))
    assertEquals("/api/sessions/T/manage/slots/Alice%202", slotPath("T", "Alice 2"))
    assertEquals("""{"email":"e@example.org"}""", inviteBody(" e@example.org "))
    assertTrue(slotLosesQuestion(en).danger)
    val all = decodeUserRefs("""[{"id": "u2", "name": "Bob"}, {"id": "u3", "name": "Carol"}]""")!!
    assertEquals(listOf("u3"), playerPicker(all, "car").rows.map { it.id })
    assertEquals("new@example.org", playerPicker(all, "new@example.org").invite)
    assertNull(playerPicker(all, "nobody").invite)
  }

  @Test
  fun `the sections' buttons, retry, build again, the Minecraft servers'`() {
    val stopped = assertNotNull(decodeSpoilerRun("""{"progress": {"level": 2, "stopped": "out of memory"}}"""))
    assertTrue(stopped.retry("manage"))
    assertFalse(stopped.retry("support"))
    assertFalse(assertNotNull(decodeSpoilerRun("""{"progress": {"level": 2, "running": 3}}""")).retry("manage"))
    assertFalse(assertNotNull(decodeLogicState("""{"progress": {"status": "starting"}}""")).rebuild)
    assertTrue(assertNotNull(decodeLogicState("""{"progress": {"status": "running"}}""")).rebuild)
    val minecraft = assertNotNull(
      decodeMinecraft(
        """{"servers": [{"slot": "Testplayer", "status": "running", "direct": true},
          {"slot": "Bob", "status": "asleep"}, {"slot": "..", "status": "asleep", "direct": true}], "hosting": true}""",
      ),
    )
    val testplayer = minecraft.buttons(en, "T", "Testplayer", administrator = false)
    assertEquals(listOf("dont_host", "stop"), testplayer.map { it.action })
    assertEquals("/api/sessions/T/manage/minecraft/Testplayer/direct", testplayer[0].path)
    assertEquals("""{"direct":false}""", testplayer[0].body)
    assertFalse(testplayer[1].clears)
    assertEquals(0, minecraft.buttons(en, "T", "Bob", administrator = false).size)
    assertEquals(listOf("host_here"), minecraft.buttons(en, "T", "Bob", administrator = true).map { it.action })
    assertEquals(0, minecraft.buttons(en, "T", "..", administrator = true).size)
  }

  @Test
  fun `a finished session's buttons in the list`() {
    val overview = assertNotNull(decodeAdminOverview(overviewJson))
    val past = overview.past(en, administrator = false)[0]
    assertFalse(past.keep)
    assertEquals(English.sessionAdmin.disableAutoDeletion, past.keepChoice(en).label)
    assertTrue(past.deleteQuestion(en).danger)
  }
}
