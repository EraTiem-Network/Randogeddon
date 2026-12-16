package net.eratiem.randogeddon.shared.web.spoiler

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.Spoiler
import net.eratiem.randogeddon.shared.SpoilerFindings
import net.eratiem.randogeddon.shared.Sphere
import net.eratiem.randogeddon.shared.i18n.English

/**
 * The spoiler log's page (0.25.7): what the old app's SpoilerView, SpoilerViews, SpoilerLog and Playthrough worked
 * out.
 */
class SpoilerViewsTest {
  private val t = English

  @Test
  fun `a finding is every place of the query in any case, none below two characters`() {
    assertEquals(listOf(0, 11), spoilerFindings("Moon Pearl Moon", "moon"))
    assertEquals(listOf(0, 11), spoilerFindings("Moon Pearl moon", "MOON"))
    assertEquals(emptyList(), spoilerFindings("Moon", "m"))
  }

  @Test
  fun `the tabs follow what the log has`() {
    assertEquals(listOf(SpoilerTab.EVERYTHING, SpoilerTab.TEXT), spoilerTabs(Spoiler("1")))
    val full = Spoiler("1", spheres = listOf(Sphere(0, listOf("Sword (Alice)"))), pathsFrom = 40)
    assertEquals(SpoilerTab.entries.toList(), spoilerTabs(full))
    assertEquals("Playthrough", SpoilerTab.PLAYTHROUGH.label(t))
  }

  @Test
  fun `the subtitle has the session, then the seed and the spheres once known`() {
    assertEquals("Testrun", spoilerSubtitle(t, "Testrun", null))
    val spoiler = Spoiler("123", spheres = listOf(Sphere(0, emptyList()), Sphere(1, emptyList())))
    assertEquals("Testrun · Seed 123 · 2 spheres", spoilerSubtitle(t, "Testrun", spoiler))
  }

  @Test
  fun `a running session's log waits for its warning, an unknown one for the list`() {
    assertTrue(spoilerOpen(running = false, confirmed = false))
    assertFalse(spoilerOpen(running = true, confirmed = false))
    assertTrue(spoilerOpen(running = true, confirmed = true))
    assertFalse(spoilerOpen(running = null, confirmed = false))
  }

  @Test
  fun `the paths are the origin's with every part encoded`() {
    assertEquals("/api/sessions/Test-run/spoiler", spoilerPath("Test-run"))
    assertEquals("/api/sessions/T/spoiler/settings", spoilerSettingsPath("T"))
    assertEquals("/api/sessions/T/spoiler/log?from=300&count=300", spoilerLinesPath("T", 300, SPOILER_LOG_PAGE))
    assertEquals("/api/sessions/T/spoiler/search?q=Moon%20Pearl", spoilerSearchPath("T", " Moon Pearl "))
    assertEquals(
      "/api/sessions/T/spoiler/placements?from=0&count=100&slot=Alice%202&q=sw%26ord",
      spoilerListPath("T", "placements", 0, SPOILER_PLACEMENTS, "Alice 2", " sw&ord "),
    )
    assertEquals(
      "/api/sessions/T/spoiler/paths?from=50&count=50", spoilerListPath("T", "paths", 50, SPOILER_PATHS, null, " "),
    )
    assertEquals("#/manage/T", spoilerBack("T", fromAdmin = true))
    assertEquals("#/T", spoilerBack("T", fromAdmin = false))
    assertEquals("#/manage/T/spoiler", panelSpoilerHash("T"))
  }

  @Test
  fun `the search's count waits, fails, says none, or counts with more`() {
    assertNull(searchCount(t, "m", null, 0, searching = false, problem = null))
    assertEquals(SearchCount("…", false), searchCount(t, "moon", null, 0, searching = true, problem = null))
    assertEquals(
      SearchCount("Too many", true), searchCount(t, "moon", null, 0, searching = false, problem = "Too many"),
    )
    assertEquals(SearchCount("none", true), searchCount(t, "moon", SpoilerFindings(emptyList()), 0, false, null))
    assertEquals(
      SearchCount("2 / 3+", false),
      searchCount(t, "moon", SpoilerFindings(listOf(1, 5, 9), more = true), 1, false, null),
    )
  }

  @Test
  fun `a search starts at the page shown and steps round`() {
    assertEquals(1, firstFindingFrom(listOf(3, 40, 90), 10))
    assertEquals(0, firstFindingFrom(listOf(3, 40, 90), 100))
    assertEquals(0, stepFinding(2, 1, 3))
    assertEquals(2, stepFinding(0, -1, 3))
    assertEquals(0, stepFinding(0, 1, 0))
  }

  @Test
  fun `a step is read from its line, the slot in its last parenthesis`() {
    assertEquals(Step("Sword", "Alice", null, null), step("Sword (Alice)"))
    assertEquals(
      Step("Moon Pearl", "Bob", "Cave (Upper): Chest", "Alice"),
      step("Cave (Upper): Chest (Alice): Moon Pearl (Bob)"),
    )
    assertEquals(Step("Plain", null, null, null), step("Plain"))
  }

  @Test
  fun `the playthrough narrows to a slot and a search, counting what is checked`() {
    val playthrough = Playthrough(
      listOf(
        Sphere(0, listOf("Sword (Alice)", "Shield (Bob)")),
        Sphere(
          1, listOf("Cave: Chest (Alice): Moon Pearl (Bob)", "Tower: Top (Bob): Hookshot (Alice)"), listOf(true, false),
        ),
        Sphere(2, listOf("Lake: Shore (Bob): Flippers (Bob)"), listOf(true)),
      )
    )
    assertEquals(listOf("Alice", "Bob"), playthrough.slots)
    val all = playthrough.shown(t, null, "")
    assertEquals(listOf(0, 1, 2), all.map { it.number })
    assertEquals("Sphere 0 · what everyone starts with", all[0].title)
    assertEquals(listOf(SpherePill("2 steps", "muted")), all[0].pills)
    assertEquals(listOf(SpherePill("1 / 2 checked", "useful"), SpherePill("2 steps", "muted")), all[1].pills)
    assertEquals(SpherePill("1 / 1 checked", "ok"), all[2].pills.first())
    assertTrue(all[1].steps[0].checked)
    // A slot: its items and what lies in its world
    assertEquals(listOf(0, 1), playthrough.shown(t, "Alice", "").map { it.number })
    assertEquals(2, playthrough.shown(t, "Alice", "")[1].steps.size)
    // The search: the item, the check or a slot, any case
    assertEquals(listOf(1), playthrough.shown(t, null, " PEARL ").map { it.number })
    assertEquals(emptyList(), playthrough.shown(t, "Alice", "flippers"))
    assertEquals("No step matches “flippers”.", playthrough.nothing(t, "Alice", " flippers"))
    assertEquals("Nothing for Carol.", playthrough.nothing(t, "Carol", ""))
  }

  @Test
  fun `the slot filter has every slot first`() {
    assertEquals(listOf(null to "All slots", "Alice" to "Alice"), slotFilters(listOf("Alice"), t.spoiler.everySlot))
  }
}
