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

/** The cheats of the Session-Management panel and support's help from the library (0.25.8). */
class CheatsTest {
  private val en = texts("en")

  private val viewJson = """{"slots": ["Alice", "Bob"], "cheatHints": true, "available": true,
    "log": [{"ts": 0, "admin": "Bob", "action": "location", "slot": "Alice", "count": 4,
      "values": ["A", "B", "C", "D"]}],
    "locked": [{"slot": "Testplayer", "key": "Key", "keyLocation": "Cave", "keyWorld": "Bob"}]}"""

  private val namesJson = """{"items": ["Bow", "Small Key"], "locations": ["Cave", "Tower"],
    "itemCopies": {"Bow": 1, "Small Key": 3}, "placementsKnown": true, "hintItems": ["Bow"], "slotHintItems": [],
    "availableLocations": ["Cave"]}"""

  @Test
  fun `the view and a slot's names decode, the paths are the viewer's`() {
    val view = assertNotNull(decodeCheatView(viewJson))
    assertFalse(view.done)
    assertTrue(view.available)
    assertNull(decodeCheatView("[]"))
    assertContentEquals(arrayOf("Cave", "Tower"), assertNotNull(decodeCheatNames(namesJson)).locations)
    assertEquals("/api/sessions/Testrun/manage/cheat", cheatPath("Testrun", false))
    assertEquals("/api/sessions/Testrun/support/names?slot=Alice%20HK", cheatNamesPath("Testrun", true, "Alice HK"))
    assertEquals(10_000, cheatLimits().askMs)
    assertEquals("ap-hint-pick", cheatLimits().hintPickKey)
    assertEquals("", cheatServerKey(null))
    val running = assertNotNull(decodeGameServerState("""{"status": "running", "seed": "AP_1"}"""))
    assertEquals("RUNNING\u0000AP_1", cheatServerKey(running))
  }

  @Test
  fun `a cheat for several is ticked, counted, asked about and sent as one request`() {
    val view = assertNotNull(decodeCheatView(viewJson))
    val names = assertNotNull(decodeCheatNames(namesJson))
    var form = cheatForm(null, null).withView(view).withSlot("Alice").withNames(names, en)
    var shown = cheatFormView(en, form, view, names, support = false, playthrough = true, busy = false)
    assertEquals("form", shown.stage)
    assertEquals("item", form.action)
    assertTrue(shown.several)
    assertContentEquals(arrayOf("Bow", "Small Key"), shown.rows.map { it.key }.toTypedArray())
    assertTrue(shown.rows[1].countable)
    assertFalse(shown.ready)
    form = form.withAllShown(shown).withCount("Small Key", 1)
    assertEquals(2, form.count("Small Key"))
    shown = cheatFormView(en, form, view, names, support = false, playthrough = true, busy = false)
    assertTrue(shown.ready)
    assertTrue(shown.asks)
    assertEquals(English.cheats.sendSeveral(CheatAction.ITEM, 3), shown.button)
    form = form.asking(true)
    shown = cheatFormView(en, form, view, names, support = false, playthrough = true, busy = false)
    assertNotNull(shown.question)
    assertFalse(shown.ready)
    val sent = assertNotNull(cheatSend(en, form, view, names, playthrough = true))
    val request = ApiJson.decodeFromString(CheatRequest.serializer(), sent.body)
    assertEquals(listOf("Bow" to 1, "Small Key" to 2), request.picks.map { it.value to it.count })
    assertEquals("Done: gave 3 items to Alice", sent.done)
    assertEquals(0, form.sent().pickCount)
    assertTrue(form.same(form.withValue(null)))
  }

  @Test
  fun `available narrows the locations, a lock cheat names its key`() {
    val view = assertNotNull(decodeCheatView(viewJson))
    val names = assertNotNull(decodeCheatNames(namesJson))
    var form = cheatForm(null, null).withSlot("Alice").withAction("location").withNames(names, en)
    var shown = cheatFormView(en, form, view, names, support = true, playthrough = true, busy = false)
    assertTrue(shown.switchable)
    assertTrue(shown.availableKnown)
    form = form.withOnlyAvailable(true)
    shown = cheatFormView(en, form, view, names, support = true, playthrough = true, busy = false)
    assertTrue(shown.narrowed)
    assertContentEquals(arrayOf("Cave"), shown.rows.map { it.key }.toTypedArray())
    assertEquals(English.cheats.send, shown.button)
    form = form.withAction("unlock")
    assertNull(form.slot)
    form = form.withSlot("Testplayer")
    shown = cheatFormView(en, form, view, null, support = true, playthrough = true, busy = false)
    assertEquals(English.cheats.keyAt("Cave", "Bob"), shown.keyLine)
    assertTrue(shown.ready)
    val sent = assertNotNull(cheatSend(en, form, view, null, playthrough = true))
    assertEquals(CheatAction.UNLOCK, ApiJson.decodeFromString(CheatRequest.serializer(), sent.body).action)
    assertTrue(shown.actions.none { it.value == "key_location" })
  }

  @Test
  fun `an item hint's copy and detail come from the browser, by their names`() {
    val form = cheatForm("NEXT", "LOCATION")
    assertEquals("NEXT", form.hintPick)
    assertEquals("LOCATION", form.hintDetail)
    val fallback = cheatForm("sideways", null)
    assertEquals("RANDOM", fallback.hintPick)
    assertEquals("SLOT", fallback.hintDetail)
    assertEquals("NEXT", fallback.withHintPick("NEXT").hintPick)
  }

  @Test
  fun `the log names the first ones of a cheat for several, the texts are the language's`() {
    val view = assertNotNull(decodeCheatView(viewJson))
    val line = cheatLog(en, view).single()
    assertTrue(line.several)
    assertTrue(line.more)
    assertContentEquals(arrayOf("A", "B", "C", "D"), line.values)
    val c = cheatTexts(texts("de"))
    assertEquals(net.eratiem.randogeddon.shared.i18n.German.cheats.allShown, c.allShown)
    assertEquals(
      net.eratiem.randogeddon.shared.i18n.German.cheats.action(CheatAction.HINT_LOCATION),
      c.action("hint_location"),
    )
    assertEquals(English.cheats.availableUnknown(null), cheatTexts(en).availableUnknown(null))
  }
}
