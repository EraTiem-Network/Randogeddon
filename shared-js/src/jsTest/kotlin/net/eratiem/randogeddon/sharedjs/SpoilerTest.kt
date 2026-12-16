package net.eratiem.randogeddon.sharedjs

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The spoiler log page's parts from the library (0.25.7). */
class SpoilerTest {
  private val en = texts("en")

  private val spoilerJson = """{"seedName": "123", "lines": 40, "pathsFrom": 30, "slots": ["Alice", "Bob"],
    "placements": 3, "spheres": [{"number": 0, "entries": ["Sword (Alice)"]},
    {"number": 1, "entries": ["Cave: Chest (Alice): Moon Pearl (Bob)"], "checked": [true]}]}"""

  @Test
  fun `the log decodes with its tabs, its subtitle and its playthrough`() {
    val spoiler = assertNotNull(decodeSpoiler(spoilerJson))
    assertNull(decodeSpoiler("{}"))
    assertEquals(listOf("everything", "playthrough", "paths", "text"), spoiler.tabs(en).map { it.value })
    assertEquals("Playthrough", spoiler.tabs(en)[1].label)
    assertEquals("Testrun · Seed 123 · 2 spheres", spoilerSubtitleLine(en, "Testrun", spoiler))
    assertEquals("Testrun", spoilerSubtitleLine(en, "Testrun", null))
    val playthrough = spoiler.playthrough()
    assertContentEquals(arrayOf("Alice", "Bob"), playthrough.slots)
    val shown = playthrough.shown(en, null, "")
    assertEquals(2, shown.size)
    assertEquals("var(--c-ok)", shown[1].pills[0].color)
    val step = shown[1].steps[0]
    assertEquals("Moon Pearl", step.item)
    assertEquals("Cave: Chest", step.location)
    assertTrue(step.checked)
    assertTrue(step.itemHue!!.startsWith("var(--c-hue-"))
    assertEquals(0, playthrough.shown(en, null, "nothing like it").size)
  }

  @Test
  fun `the views' answers decode into rows`() {
    val settings = assertNotNull(
      decodeSpoilerSettings(
        """{"general": [{"name": "Race", "value": ""}],
          "slots": [{"number": 1, "name": "Alice", "game": "Hollow Knight",
          "options": [{"name": "Goal", "value": "Any"}]}], "sections": [{"title": "Shop", "lines": ["a", "b"]}]}""",
      ),
    )
    assertEquals("–", settings.general[0].value)
    assertEquals("Hollow Knight", settings.slots[0].game)
    assertEquals("a\nb", settings.sections[0].text)
    assertFalse(settings.empty)
    assertTrue(decodeSpoilerSettings("{}")!!.empty)
    val lines = assertNotNull(decodeSpoilerLines("""{"from": 300, "total": 1000, "lines": ["x"]}"""))
    assertEquals(300, lines.from)
    val placements = assertNotNull(
      decodeSpoilerPlacements(
        """{"total": 1, "from": 0, "placements": [{"location": "Cave", "finder": "Alice", "item": "Sword",
          "receiver": "Bob", "checked": true}]}""",
      ),
    )
    assertEquals("Bob", placements.rows[0].itemSlot)
    assertEquals("Alice", placements.rows[0].locationSlot)
    val paths = assertNotNull(
      decodeSpoilerPaths(
        """{"total": 1, "from": 0, "paths": [{"location": "Top", "slot": "Bob", "regions": ["Menu"]}]}""",
      ),
    )
    assertContentEquals(arrayOf("Menu"), paths.rows[0].regions)
  }

  @Test
  fun `the search counts, steps and marks`() {
    val findings = assertNotNull(decodeSpoilerFindings("""{"lines": [3, 13, 23], "more": true}"""))
    assertEquals("2 / 3+", spoilerSearchCount(en, "moon", findings, 1, searching = false, problem = null)?.text)
    assertNull(spoilerSearchCount(en, "m", findings, 0, searching = false, problem = null))
    assertTrue(spoilerSearchCount(en, "moon", null, 0, searching = false, problem = "Too many")!!.failed)
    assertEquals(1, firstFindingFrom(findings.lines, 10))
    assertEquals(2, stepFinding(0, -1, 3))
    assertContentEquals(arrayOf(0, 11), spoilerFindings("Moon Pearl moon", "MOON"))
    assertEquals(SpoilerLimitsJs().logPage, spoilerLimits().logPage)
    assertEquals(500, spoilerLimits().searchDelay)
  }

  @Test
  fun `the paths, the way back and the warning`() {
    assertEquals("/api/sessions/T/spoiler", spoilerPath("T"))
    assertEquals("/api/sessions/T/spoiler/search?q=Moon%20Pearl", spoilerSearchPath("T", "Moon Pearl"))
    assertEquals(
      "/api/sessions/T/spoiler/paths?from=0&count=50&slot=Bob", spoilerListPath("T", "paths", 0, 50, "Bob", ""),
    )
    assertEquals("#/manage/T", spoilerBack("T", true))
    assertEquals("#/T", spoilerBack("T", false))
    assertEquals("#/manage/T/spoiler", panelSpoilerHash("T"))
    assertFalse(spoilerOpen(null, false))
    assertTrue(spoilerOpen(true, true))
    val filters = spoilerSlotFilters(en, arrayOf("Alice"))
    assertEquals("", filters[0].value)
    assertEquals("Alice", filters[1].value)
  }
}
