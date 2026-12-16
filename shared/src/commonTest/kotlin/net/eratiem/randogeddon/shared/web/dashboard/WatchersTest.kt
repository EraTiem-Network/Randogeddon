package net.eratiem.randogeddon.shared.web.dashboard

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.SessionPerson
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.ShareLinkView
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.WatcherRequest
import net.eratiem.randogeddon.shared.i18n.English

/** The players' Watchers card on a session's dashboard (0.25.6): what the old app's WatchersSection worked out. */
class WatchersTest {
  private val t = English

  @Test
  fun `the subtitle waits, says nobody, or counts`() {
    assertEquals("…", watchersSubtitle(t, null))
    assertEquals(t.people.nobodyWatches, watchersSubtitle(t, emptyList()))
    assertEquals("2 watching", watchersSubtitle(t, listOf(person("u1", "Bob"), person("u2", "Carol"))))
  }

  @Test
  fun `a watcher's row has the name, the account, the role and the slots`() {
    val row = watcherRow(t, person("u1", "Bob"))
    assertEquals("Bob", row.name)
    assertEquals("Account u1", row.account)
    assertEquals("Watcher", row.role)
    assertEquals("muted", row.roleColor)
    assertNull(row.slots)
    assertEquals("Remove the role Watcher?", row.takeAway)
    val carol = SessionPerson("u2", "Carol", SessionRole.WATCHER, listOf("Carol", "Carol-2"), deleted = true)
    val gone = watcherRow(t, carol)
    assertEquals("Carol (deleted)", gone.name)
    assertTrue(gone.deleted)
    assertEquals("Carol, Carol-2", gone.slots)
  }

  @Test
  fun `an address typed wins over the account picked and must be valid`() {
    val byName = watcherAdd("u1", "", busy = false)
    assertFalse(byName.byAddress)
    assertTrue(byName.ready)
    assertEquals(WatcherRequest(userId = "u1"), byName.body)
    assertFalse(watcherAdd(null, "", busy = false).ready)
    assertFalse(watcherAdd("u1", "", busy = true).ready)
    val byAddress = watcherAdd("u1", "  dave@EXAMPLE.org ", busy = false)
    assertTrue(byAddress.byAddress)
    assertTrue(byAddress.ready)
    assertEquals(WatcherRequest(email = "dave@example.org"), byAddress.body)
    assertFalse(watcherAdd(null, "dave@", busy = false).ready)
  }

  @Test
  fun `the button and the answer say what was added`() {
    assertEquals("Add", watcherAddLabel(t, busy = false, byAddress = false))
    assertEquals("Invite", watcherAddLabel(t, busy = false, byAddress = true))
    assertEquals("Adding…", watcherAddLabel(t, busy = true, byAddress = true))
    val choices = listOf(UserRef("u1", "Bob"), UserRef("u2", email = "erin@example.org"))
    assertEquals("Bob is watcher now.", watcherAdded(t, choices, "u1", ""))
    assertEquals("erin@example.org is watcher now.", watcherAdded(t, choices, "u2", ""))
    assertEquals(
      "Invited dave@example.org as watcher: the link works for 7 days.",
      watcherAdded(t, choices, null, "dave@Example.org"),
    )
  }

  @Test
  fun `the share link says whether it is on, since when and by whom`() {
    val date = { at: Long -> "day $at" }
    assertEquals("…", shareLinkLine(t, null, date))
    assertEquals("off", shareLinkLine(t, ShareLinkView(), date))
    assertEquals("on since day 5, created by Bob", shareLinkLine(t, ShareLinkView(true, "Bob", 5), date))
    assertEquals("on since …", shareLinkLine(t, ShareLinkView(on = true), date))
    assertEquals("https://example.org/#/watch/abc", shareLinkUrl("https://example.org/", "abc"))
  }

  private fun person(id: String, name: String) = SessionPerson(id, name, SessionRole.WATCHER)
}
