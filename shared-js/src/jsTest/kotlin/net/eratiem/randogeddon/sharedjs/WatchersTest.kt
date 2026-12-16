package net.eratiem.randogeddon.sharedjs

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The players' Watchers card's parts from the library (0.25.6). */
class WatchersTest {
  private val en = texts("en")

  @Test
  fun `the watchers decode into rows`() {
    val watchers = assertNotNull(
      decodeWatchers(
        """{"people": [{"id": "user-bob", "name": "Bob", "role": "watcher"},
          {"id": "user-carol", "name": "Carol", "role": "watcher", "deleted": true}]}""",
      ),
    )
    assertEquals("2 watching", watchersSubtitle(en, watchers))
    assertEquals("…", watchersSubtitle(en, null))
    val rows = watchers.rows(en)
    assertEquals(listOf("Bob", "Carol (deleted)"), rows.map { it.name })
    assertEquals("B", rows[0].initial)
    assertEquals("var(--c-muted)", rows[0].roleColor)
    assertEquals("Watcher", rows[0].role)
    assertNull(rows[0].slots)
    assertTrue(rows[1].deleted)
    assertNull(decodeWatchers("[]"))
  }

  @Test
  fun `adding by name or by address`() {
    val choices = assertNotNull(decodeWatcherChoices("""[{"id": "user-dave", "name": "Dave"}]"""))
    assertEquals("Dave", choices.options.single().label)
    val byName = watcherAdd(en, "user-dave", "", busy = false)
    assertTrue(byName.ready)
    assertEquals("Add", byName.label)
    assertEquals("""{"userId":"user-dave"}""", byName.body)
    val byAddress = watcherAdd(en, "user-dave", "erin@Example.org", busy = false)
    assertEquals("Invite", byAddress.label)
    assertEquals("""{"email":"erin@example.org"}""", byAddress.body)
    assertFalse(watcherAdd(en, null, "erin@", busy = false).ready)
    assertEquals("Dave is watcher now.", watcherAdded(en, choices, "user-dave", ""))
    assertEquals("/api/sessions/Test%20run/watchers/choices", watchersPath("Test run", "watchers/choices"))
    assertEquals("/api/sessions/Testrun/watchers/user-dave", watcherPath("Testrun", "user-dave"))
  }

  @Test
  fun `the share link is off, on, or new with its address`() {
    assertEquals("off", assertNotNull(decodeShareLink("""{"on": false}""")).line(en))
    val made = assertNotNull(decodeShareLink("""{"on": true, "createdBy": "Alice", "token": "abc"}"""))
    assertTrue(made.on)
    assertEquals("abc", made.token)
    assertTrue(made.line(en).endsWith("created by Alice"))
    assertEquals("https://example.org/next/#/watch/abc", shareLinkUrl("https://example.org/next/", "abc"))
    assertEquals("…", shareLinkUnknown(en))
  }
}
