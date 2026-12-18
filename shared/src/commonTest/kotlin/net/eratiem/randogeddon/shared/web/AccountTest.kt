package net.eratiem.randogeddon.shared.web

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.AutoDelete
import net.eratiem.randogeddon.shared.FontChoice
import net.eratiem.randogeddon.shared.Me
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.SessionEntry
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.SessionStatus
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.German

/** The logged-in frame's, the sessions' page's and *Your account*'s logic, as the old web app had it. */
class AccountTest {
  private val t = English

  private fun entry(
    id: String,
    role: SessionRole? = SessionRole.PLAYER,
    slots: List<String> = emptyList(),
    status: SessionStatus = SessionStatus.LIVE,
    online: Int = 0,
  ) = SessionEntry(
    id = id, seedName = "seed", title = id, status = status, mySlots = slots, myRole = role, slots = 4,
    percent = 42.3, online = online, createdAt = 1_000, finishedAt = if (status.running) null else 2_000,
  )

  private val date: (Long) -> String = { "day $it" }

  @Test
  fun `the top card switches between the user's own sessions and the one shown`() {
    val sessions = listOf(entry("a"), entry("b", role = SessionRole.WATCHER), entry("c", role = null))
    assertEquals(listOf("a", "b"), ownSessions(sessions).map { it.id })
    assertEquals(listOf("a", "b"), switchableSessions(sessions, null).map { it.id })
    // An Administrator watching one without a role there
    assertEquals(listOf("a", "b", "c"), switchableSessions(sessions, "c").map { it.id })
    assertTrue(sessionSwitch(sessions))
    assertFalse(sessionSwitch(listOf(entry("a"), entry("c", role = null))))
    assertEquals(t.common.allYourSessions, toSessions(t, sessions))
    assertEquals(t.common.yourSession, toSessions(t, listOf(entry("a"), entry("c", role = null))))
  }

  @Test
  fun `the top card's heading and line say what there is without a summary`() {
    val sessions = listOf(entry("a"), entry("b"))
    assertEquals("a", heroHeading(t, sessions, "a"))
    assertEquals(t.frame.pickASession, heroHeading(t, sessions, null))
    assertEquals(t.frame.noSession, heroHeading(t, emptyList(), null))
    assertEquals(t.frame.pickOneOfYourSessions, heroLine(t, sessions, null))
    assertNull(heroLine(t, sessions, "a"))
    assertNull(heroLine(t, emptyList(), null))
  }

  @Test
  fun `a session's lines, its state, its progress, the user's slots`() {
    assertEquals("live · 42.3% · Alice, Bob", sessionLine(t, entry("a", slots = listOf("Alice", "Bob"))))
    assertEquals("ended · 42.3%", sessionLine(t, entry("a", status = SessionStatus.ENDED)))
    assertEquals("a · since day 1000", sessionPlace(t, entry("a"), date))
    assertEquals("a · finished day 2000", sessionPlace(t, entry("a", status = SessionStatus.PAUSED), date))
    assertEquals("Your slots: Alice · 2 online", sessionPeople(t, entry("a", slots = listOf("Alice"), online = 2)))
    // Who is online only while it runs; without slots of the user's: how many it has
    assertEquals("4 slots", sessionPeople(t, entry("a", status = SessionStatus.ENDED, online = 2)))
    assertEquals("ok", statusColor(SessionStatus.LIVE))
    assertEquals("key", statusColor(SessionStatus.FINISHING))
    assertEquals("warn", statusColor(SessionStatus.PAUSED))
    assertEquals("muted", statusColor(SessionStatus.ENDED))
  }

  @Test
  fun `the session cards stand one to three in a row`() {
    assertEquals(1, pickerColumns(300.0))
    assertEquals(1, pickerColumns(735.0))
    assertEquals(2, pickerColumns(736.0))
    assertEquals(3, pickerColumns(1112.0))
    assertEquals(3, pickerColumns(4000.0))
  }

  @Test
  fun `the panel opens the session shown where the user may see it there`() {
    val sessions = listOf(entry("a"), entry("s", role = SessionRole.SUPPORT), entry("m", role = SessionRole.MANAGER))
    val player = Me(name = "Alice", manages = listOf("m"))
    assertNull(panelTarget(player, sessions, "a"))
    assertEquals("s", panelTarget(player, sessions, "s"))
    assertEquals("m", panelTarget(player, sessions, "m"))
    assertNull(panelTarget(player, sessions, null))
    assertEquals("a", panelTarget(Me(name = "Bob", administrator = true), sessions, "a"))
    assertTrue(newSessionHint(Me(name = "Alice", createsSessions = true), emptyList()))
    assertFalse(newSessionHint(Me(name = "Alice", createsSessions = true), null))
    assertFalse(newSessionHint(Me(name = "Alice", createsSessions = true), sessions))
    assertFalse(newSessionHint(Me(name = "Alice"), emptyList()))
  }

  @Test
  fun `the browser's time zone is told only where it is a new one`() {
    assertEquals("Europe/Berlin", timeZoneToTell("Europe/Berlin", null))
    assertEquals("Europe/Berlin", timeZoneToTell("Europe/Berlin", "UTC"))
    assertNull(timeZoneToTell("Europe/Berlin", "Europe/Berlin"))
    assertNull(timeZoneToTell(null, "UTC"))
    assertNull(timeZoneToTell(" ", null))
    assertNull(timeZoneToTell("x".repeat(65), null))
  }

  @Test
  fun `the account's name, address and secret`() {
    assertNull(nameProblem(t, "Alice", "Alice"))
    assertFalse(nameReady("Alice", "Alice"))
    assertTrue(nameReady("Alice_2", "Alice"))
    assertEquals(t.problems.text(Problem.NAME_TOO_SHORT, emptyMap()), nameProblem(t, "Al", "Alice"))
    assertFalse(nameReady("Al", "Alice"))
    assertFalse(nameReady("admin", "Alice"))
    assertTrue(emailReady(" alice@example.org "))
    assertFalse(emailReady("alice@example"))
    assertEquals("ABCD EFGH IJ", secretGroups("ABCDEFGHIJ"))
  }

  @Test
  fun `the deletion's line`() {
    assertEquals(t.account.staysUntilChanged, deletionLine(t, AutoDelete.NEVER, 5, date))
    assertEquals(t.account.notWhileRunning, deletionLine(t, AutoDelete.MONTHS_3, null, date))
    assertEquals(t.account.deletesOn("day 5"), deletionLine(t, AutoDelete.MONTHS_3, 5, date))
  }

  @Test
  fun `the font's choices, and where it shows only where one does`() {
    val choices = fontChoices(German, Theme.OCEAN)
    assertEquals(listOf(null, FontChoice.ORIGINAL) + FontChoice.themes.map { it.code }, choices.map { it.first })
    assertTrue("Mulish" in choices.first().second)
    assertTrue(fontScopeOffered(Theme.OCEAN, null))
    assertFalse(fontScopeOffered(Theme.RANDOGEDDON, null))
    assertFalse(fontScopeOffered(Theme.OCEAN, FontChoice.ORIGINAL))
    assertTrue(fontScopeOffered(Theme.RANDOGEDDON, "nes"))
  }

  @Test
  fun `the login form's link back from the provider without a login`() {
    val token = "AbCdEfGh_ij-KLmn0123"
    assertTrue(loginProblemLink("#/login-problem"))
    assertFalse(loginProblemLink("#/login/$token"))
    assertFalse(loginProblemLink("#/"))
  }

  @Test
  fun `a logout forgets the person's settings in this browser`() {
    assertTrue("ap-feed-visible" in FORGOTTEN_SETTINGS)
    assertTrue("ap-hint-pick" in FORGOTTEN_SETTINGS)
    // The theme, the font and the language: set back to the defaults, not just forgotten
    assertTrue(FORGOTTEN_SETTINGS.none { it in setOf("ap-theme", "ap-font", "ap-language") })
    assertEquals(FORGOTTEN_SETTINGS.size, FORGOTTEN_SETTINGS.toSet().size)
  }
}
