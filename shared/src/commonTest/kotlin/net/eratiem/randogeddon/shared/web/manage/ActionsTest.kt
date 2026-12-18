package net.eratiem.randogeddon.shared.web.manage

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.GameServerState
import net.eratiem.randogeddon.shared.GameServerStatus
import net.eratiem.randogeddon.shared.LogicProgress
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.MinecraftServerView
import net.eratiem.randogeddon.shared.MinecraftStatus
import net.eratiem.randogeddon.shared.SessionInfo
import net.eratiem.randogeddon.shared.SessionPeople
import net.eratiem.randogeddon.shared.SessionPerson
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.SpoilerProgress
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.WorldPlan
import net.eratiem.randogeddon.shared.i18n.English

/** The Session-Management panel's actions (0.25.8): what the old app's manage/ offers, asks and sends. */
class ActionsTest {
  private val t = English
  private val s = English.sessionAdmin

  @Test
  fun `a running session is paused, or ended once complete, and its game server kept running by an Administrator`() {
    val running = SessionInfo("T", "1", checked = 5, total = 10, keepRunning = true)
    val controls = sessionControls(t, running, 0, administrator = true)
    assertFalse(controls.reopen)
    assertFalse(controls.ending)
    assertEquals(s.pauseSession, controls.finish)
    assertEquals(t.tips.pause, controls.finishTip)
    assertEquals(Question(s.confirmPause, s.yesPause, danger = true), controls.finishQuestion)
    assertEquals(Question(s.confirmDeleteRunning, s.yesDelete, danger = true), controls.deleteQuestion)
    assertNull(controls.keep)
    assertEquals(true, controls.keepRunning)
    assertNull(sessionControls(t, running, 0, administrator = false).keepRunning)
    val complete = sessionControls(t, running.copy(checked = 10), 0, administrator = false)
    assertEquals(s.endSession, complete.finish)
    assertEquals(t.tips.end, complete.finishTip)
    assertEquals(s.confirmEnd, complete.finishQuestion.text)
  }

  @Test
  fun `one that ends by itself can be ended now, a finished one reopened while it can be`() {
    val ending = sessionControls(t, SessionInfo("T", "1", finishesAt = 9), 0, administrator = true)
    assertTrue(ending.ending)
    assertNull(ending.finish)
    assertEquals(false, ending.keepRunning)
    val finished = SessionInfo("T", "1", finishedAt = 5, reopenUntil = 100, keep = false)
    val open = sessionControls(t, finished, 50, administrator = true)
    assertTrue(open.reopen)
    assertFalse(open.ending)
    assertNull(open.finish)
    assertNull(open.keepRunning)
    assertEquals(s.confirmDeleteFinished, open.deleteQuestion.text)
    assertEquals(KeepChoice(s.disableAutoDeletion, Question(s.confirmDisable, s.yesDisable, danger = false)), open.keep)
    assertFalse(sessionControls(t, finished, 100, administrator = true).reopen)
    assertFalse(sessionControls(t, finished.copy(reopenUntil = null), 0, administrator = true).reopen)
    assertEquals(s.enableAutoDeletion, keepChoice(t, keep = true).label)
    assertEquals(Question(s.confirmDeleteFinished, s.yesDelete, danger = true), deleteFinishedQuestion(t))
  }

  @Test
  fun `the game server starts while it doesn't run, stops and restarts while it does, asked first`() {
    assertEquals(ServerControls(start = true, stop = false), serverControls(null))
    assertEquals(ServerControls(start = true, stop = false), serverControls(GameServerState(GameServerStatus.IDLE)))
    val running = ServerControls(start = false, stop = true)
    assertEquals(running, serverControls(GameServerState(GameServerStatus.STARTING)))
    assertEquals(running, serverControls(GameServerState(GameServerStatus.RUNNING)))
    val stop = Question(t.panel.confirm(false), t.panel.yes(false), danger = true)
    assertEquals(stop, serverQuestion(t, restart = false))
    assertEquals("""{"line":"/send Alice Moon Pearl"}""", commandBody("/send Alice Moon Pearl"))
  }

  @Test
  fun `the requests' bodies and paths`() {
    assertEquals("""{"keep":true}""", keepBody(true))
    assertEquals("""{"keepRunning":false}""", keepRunningBody(false))
    assertEquals("/api/admin/sessions/T/keep-running", keepRunningPath("T"))
    assertEquals("""{"role":"support"}""", roleBody(SessionRole.SUPPORT))
    assertEquals("""{"email":"bob@example.org"}""", inviteBody(" bob@example.org "))
    assertEquals("""{"direct":true}""", minecraftDirectBody(true))
    assertEquals("""{"userIds":["u1"],"open":false}""", slotPlayersBody(listOf("u1"), open = false, hosted = null))
    assertEquals(
      """{"userIds":[],"open":true,"hosted":true}""", slotPlayersBody(listOf("u1"), open = true, hosted = true),
    )
    assertEquals("/api/sessions/T/people/u-1", personPath("T", "u-1"))
    assertEquals("/api/sessions/T/manage/slots/Alice-2%3F", slotPath("T", "Alice-2?"))
  }

  @Test
  fun `someone is given a part by name or by address, and what it says`() {
    val byName = personAdd(SessionRole.MANAGER, "u4", "", busy = false)
    assertTrue(byName.ready)
    assertFalse(byName.byAddress)
    assertEquals("u4", byName.body.userId)
    assertNull(byName.body.email)
    val byAddress = personAdd(SessionRole.WATCHER, "u4", "Erin@Example.org", busy = false)
    assertTrue(byAddress.byAddress)
    assertNull(byAddress.body.userId)
    assertEquals("Erin@example.org", byAddress.body.email)
    assertFalse(personAdd(SessionRole.WATCHER, null, "not an address", busy = false).ready)
    assertFalse(personAdd(SessionRole.WATCHER, "u4", "", busy = true).ready)
    val choices = listOf(UserRef("u4", "Erin"))
    assertEquals(t.people.isNow("Erin", SessionRole.SUPPORT), personAdded(t, choices, SessionRole.SUPPORT, "u4", ""))
    assertEquals(
      t.people.invited("new@example.org", SessionRole.WATCHER),
      personAdded(t, choices, SessionRole.WATCHER, null, "new@example.org"),
    )
    assertEquals(listOf(SessionRole.WATCHER, SessionRole.SUPPORT, SessionRole.MANAGER), GIVEN_ROLES)
  }

  @Test
  fun `a person's panel offers other parts where they may change, never their last Session-Manager's`() {
    val alice = SessionPerson("u1", "Alice", SessionRole.MANAGER, listOf("Alice"))
    val bob = SessionPerson("u2", "Bob", SessionRole.PLAYER, listOf("Bob"))
    val carol = SessionPerson("u3", "Carol", SessionRole.SUPPORT)
    val dave = SessionPerson("u4", "Dave", SessionRole.MANAGER)
    val alone = SessionPeople(listOf(alice, bob, carol), you = "u1")
    assertEquals(PartChoices(emptyList(), null, t.people.takeAway(SessionRole.MANAGER)), partChoices(t, alice, alone))
    assertEquals(listOf(SessionRole.MANAGER, SessionRole.SUPPORT), partChoices(t, bob, alone).roles)
    assertNull(partChoices(t, bob, alone).remove)
    assertEquals(listOf(SessionRole.MANAGER, SessionRole.WATCHER), partChoices(t, carol, alone).roles)
    assertEquals(t.people.remove, partChoices(t, carol, alone).remove)
    // Two Session-Managers: the other one's part can be changed, one's own only by an Administrator
    val two = SessionPeople(listOf(alice, dave), you = "u1")
    assertEquals(t.people.onlyPlayer, partChoices(t, dave.copy(slots = listOf("Dave")), two).remove)
    assertEquals(listOf(SessionRole.SUPPORT, SessionRole.WATCHER), partChoices(t, dave, two).roles)
    assertEquals(emptyList(), partChoices(t, alice, two).roles)
    assertEquals(listOf(SessionRole.SUPPORT), partChoices(t, alice, two.copy(mayLeave = true)).roles)
  }

  @Test
  fun `a slot's editor says what changed, who loses it, and its players`() {
    val world = WorldPlan("Bob", userIds = listOf("u2", "u9"))
    val people = listOf(UserRef("u2", "Bob"), UserRef("u3", "Carol"), UserRef("u9", email = "erin@example.org"))
    val same = slotEdit(t, world, listOf("u2", "u9"), open = false, people)
    assertFalse(same.changed)
    assertFalse(same.loses)
    assertNull(same.line)
    assertEquals(listOf("Bob", s.invitedName("erin@example.org")), same.chips.map { it.text })
    assertEquals(s.removeItem("Bob"), same.chips[0].remove)
    assertEquals(listOf("u3"), same.choices.map { it.id })
    assertEquals(s.addAnother, same.placeholder)
    assertTrue(same.pathSafe)
    val added = slotEdit(t, world, listOf("u2", "u9", "u3"), open = false, people)
    assertTrue(added.changed)
    assertFalse(added.loses)
    val off = slotEdit(t, world, listOf("u2"), open = false, people)
    assertTrue(off.changed && off.loses)
    // Opened: nobody loses it; no longer open: everyone but the ones named
    val opened = slotEdit(t, world, listOf("u2"), open = true, people)
    assertFalse(opened.loses)
    assertEquals(s.openLine, opened.line)
    val closed = slotEdit(t, WorldPlan("Open", open = true, hosted = true), emptyList(), open = false, people)
    assertTrue(closed.loses)
    assertEquals(s.hostedPlayersLine, closed.line)
    assertEquals(s.addPlayer, closed.placeholder)
    // An unknown account: by its ID, as invited
    assertEquals(s.invitedName("u7"), slotEdit(t, world, listOf("u7"), open = false, people).chips[0].text)
    assertFalse(slotEdit(t, WorldPlan(".."), emptyList(), open = false, people).pathSafe)
    val hosted = hostedQuestions(t, WorldPlan("Mine", hosted = true, direct = true))
    assertEquals(listOf(s.hostedOnQuestion, s.hostedOffQuestion(true), s.hostedOffSure), hosted.map { it.text })
    assertTrue(hosted.all { it.danger })
    assertEquals(Question(s.slotLosesQuestion, s.slotLosesYes, danger = true), slotLosesQuestion(t))
  }

  @Test
  fun `the player picker finds accounts by name, or offers an address's invitation`() {
    val choices = listOf(UserRef("u2", "Bob"), UserRef("u3", "Carol"), UserRef("u9", email = "erin@example.org"))
    assertEquals(choices, playerPicker(choices, " ").rows)
    assertEquals(listOf("u3"), playerPicker(choices, " CAR ").rows.map { it.id })
    assertNull(playerPicker(choices, "car").invite)
    assertEquals(listOf("u9"), playerPicker(choices, "erin@example.org").rows.map { it.id })
    assertEquals("New@example.org", playerPicker(choices, " New@example.org").invite)
    assertNull(playerPicker(choices, "nobody").invite)
    val many = (1..300).map { UserRef("u$it", "Player $it") }
    assertEquals(PICKER_AT_MOST, playerPicker(many, "").rows.size)
  }

  @Test
  fun `the sections' buttons, a stopped run tried again, the logic built again, the Minecraft servers'`() {
    val stopped = SpoilerProgress(level = 2, stopped = "out of memory")
    assertTrue(spoilerRetryOffered(stopped, "manage"))
    assertFalse(spoilerRetryOffered(stopped, "support"))
    assertFalse(spoilerRetryOffered(SpoilerProgress(level = 2, running = 3), "manage"))
    assertFalse(spoilerRetryOffered(null, "manage"))
    assertTrue(logicRebuildOffered(LogicProgress(LogicStatus.FAILED)))
    assertFalse(logicRebuildOffered(LogicProgress(LogicStatus.STARTING)))
    assertFalse(logicRebuildOffered(null))
    val running = MinecraftServerView("Testplayer", MinecraftStatus.RUNNING, direct = true)
    val buttons = minecraftButtons(t, "T", running, hosting = true, administrator = false)
    assertEquals(listOf(MinecraftAction.DONT_HOST, MinecraftAction.STOP), buttons.map { it.action })
    assertEquals("/api/sessions/T/manage/minecraft/Testplayer/stop", buttons[1].path)
    assertFalse(buttons[1].clears)
    assertTrue(buttons[0].clears)
    val asleep = running.copy(status = MinecraftStatus.CRASHED)
    val start = minecraftButtons(t, "T", asleep, hosting = true, administrator = false)
    assertEquals(MinecraftAction.START, start[1].action)
    // Not hosting: no start or stop
    assertEquals(1, minecraftButtons(t, "T", asleep, hosting = false, administrator = false).size)
    val elsewhere = running.copy(direct = false)
    assertEquals(emptyList(), minecraftButtons(t, "T", elsewhere, hosting = true, administrator = false))
    val hostHere = minecraftButtons(t, "T", elsewhere, hosting = true, administrator = true).single()
    assertEquals(MinecraftAction.HOST_HERE, hostHere.action)
    assertEquals("""{"direct":true}""", hostHere.body)
    assertEquals(emptyList(), minecraftButtons(t, "T", running.copy(slot = ".."), hosting = true, administrator = true))
  }
}
