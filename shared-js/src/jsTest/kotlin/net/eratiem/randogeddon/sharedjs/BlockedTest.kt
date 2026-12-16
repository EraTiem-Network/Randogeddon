package net.eratiem.randogeddon.sharedjs

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.CheatRequest
import net.eratiem.randogeddon.shared.i18n.English

/** The Blocked check of the Session-Management panel and support's view from the library (0.25.8). */
class BlockedTest {
  private val en = texts("en")

  /** A check waiting for both of two items: one at a check Bob reaches now, one behind a check of Carol's. */
  private val stepJson = """{"slot": 1, "slotName": "Alice", "game": "Hollow Knight", "location": "Heart",
    "state": "BLOCKED", "by": "ALL", "needs": [
      {"item": "Claw", "flags": 1, "playerName": "Alice", "copies": 1,
       "at": [{"slot": 3, "slotName": "Bob", "game": "Super Metroid", "location": "Cave", "state": "REACHABLE"}]},
      {"item": "Wings", "flags": 1, "playerName": "Alice", "copies": 1,
       "at": [{"slot": 2, "slotName": "Carol", "game": "Other", "location": "Tower", "state": "CHECKED"}]}]}"""

  @Test
  fun `the slots, the paths and an answer still worked out`() {
    val summary = assertNotNull(
      decodeSummary(
        """{"title": "T", "connected": true, "startedAt": 0, "version": 1,
        "totals": {"checked": 1, "total": 2, "percent": 50, "players": 2, "goals": 0, "online": 0},
        "players": [
          {"slot": 1, "name": "Alice", "game": "Hollow Knight", "checked": 1, "total": 2, "percent": 50,
           "status": "idle", "online": false, "itemsReceived": 0, "progressionReceived": 0},
          {"slot": 2, "name": "Bob", "game": "Super Metroid", "checked": 2, "total": 2, "percent": 100,
           "status": "goal", "online": false, "itemsReceived": 0, "progressionReceived": 0}],
        "events": [], "hints": [], "logic": {"status": "running"}}""",
      ),
    )
    val slots = blockedSlots(summary)
    assertContentEquals(arrayOf("Alice"), slots.map { it.name }.toTypedArray())
    assertEquals("HK", slots[0].initials)
    assertTrue(blockedLogicRunning(summary))
    assertEquals(
      "/api/sessions/Testrun/manage/blocked?slot=1&location=Fungal%20Map&checks=false&full=true",
      blockedPath("Testrun", 1, "Fungal Map", checks = false, full = true),
    )
    assertEquals("/api/sessions/Testrun/manage/blocked/items?slot=1", blockedItemsPath("Testrun", 1))
    assertEquals("ap-blocked-what", blockedLimits().whatKey)
    val working = assertNotNull(decodeBlockedReply("""{"seconds": 80, "most": 300}""", false))
    assertTrue(working.working)
    assertNull(working.answer)
    assertEquals("1:20", blockedMinutes(working.seconds))
    assertNull(decodeBlockedReply("[]", false))
    assertContentEquals(arrayOf("A", "B"), decodeBlockedItems("""{"items": ["A", "B"]}"""))
    assertNull(decodeOpenChecks("[]"))
  }

  @Test
  fun `a chain is lines and a picture, its kept checks a release`() {
    val answer = assertNotNull(decodeBlockedReply(stepJson, false)?.answer)
    assertFalse(answer.isItem)
    assertEquals("Heart", answer.location)
    assertTrue(answer.same(decodeBlockedReply(stepJson, false)?.answer))
    val lines = answer.lines(en, all = false, fully = false)
    assertEquals(0, lines[0].depth)
    assertEquals("Heart", lines[0].parts[0].text)
    assertTrue(lines.drop(1).all { it.elbow })
    assertTrue(answer.summary(en).isNotBlank())

    val picture = answer.picture(en, all = false, fully = false)
    assertTrue(picture.boxes.isNotEmpty())
    assertTrue(picture.panels.any { it.slotName == "Bob" })
    // "all of" beside the check waiting for both, where its room allows
    assertTrue(picture.words.all { it.text.text == English.sessionAdmin.blockedAllOf })
    val none = picture.way(arrayOf(), null)
    assertFalse(none.any)
    assertEquals("", picture.paths(none).shown)
    // Bob's box kept: its way stands out, and its check is the one to release
    val cave = picture.boxes.indexOfFirst { box -> box.lines.any { it.text == "Cave" } }
    val box = picture.boxes[cave]
    val pins = picture.clickPins(arrayOf(), box.x + 5, box.y + 5, add = false)
    assertEquals(1, pins.size)
    val way = picture.way(pins, null)
    assertTrue(way.any)
    assertContentEquals(arrayOf(cave), way.hotBoxes)
    assertTrue(picture.paths(way).shown.startsWith("M"))
    val checks = picture.toRelease(pins)
    assertEquals("Bob" to "Cave", checks.single().slotName to checks.single().check)
    val part = releaseParts(checks).single()
    val request = ApiJson.decodeFromString(CheatRequest.serializer(), part.body)
    assertEquals(CheatAction.LOCATION, request.action)
    assertEquals(3, request.number)
    assertEquals(
      English.sessionAdmin.blockedReleaseConfirm(1, "Bob · Cave", true),
      blockedReleaseQuestion(en, checks, true),
    )
    val outcome = blockedReleaseOutcome(en, 1, 1, null)
    assertTrue(outcome.ok)
    assertEquals(English.sessionAdmin.blockedReleased(1), outcome.text)
    // Empty space lets go
    assertEquals(0, picture.clickPins(pins, -50.0, -50.0, add = false).size)
  }

  @Test
  fun `the frame starts at the start and keeps the picture on it`() {
    val picture = assertNotNull(decodeBlockedReply(stepJson, false)?.answer).picture(en, all = true, fully = true)
    val start = picture.start(2000.0, null)
    assertEquals(1.0, start.view.scale)
    assertTrue(start.height in 120.0..520.0)
    val kept = picture.keep(PictureViewJs(1.0, -10_000.0, 0.0), 100.0, 100.0, centred = false)
    assertEquals(100.0 - picture.width, kept.x, 0.01)
    val zoomed = picture.zoomed(start.view, 2.0, 0.0, 0.0, 2000.0, start.height, centred = false)
    assertEquals(2.0, zoomed.scale)
    assertEquals(1.0, picture.fit(10_000.0, 10_000.0))
    assertEquals(0.32, pictureMeasures().dimmed, 0.001)
  }

  @Test
  fun `the texts are the language's, by the same names`() {
    val b = blockedTexts(texts("de"))
    val de = net.eratiem.randogeddon.shared.i18n.German.sessionAdmin
    assertEquals(de.blockedSection, b.blockedSection)
    assertEquals(de.blockedRelease(3), b.blockedRelease(3))
    assertEquals(
      de.blockedState(net.eratiem.randogeddon.shared.BlockedState.REACHABLE),
      b.blockedState("REACHABLE"),
    )
  }
}
