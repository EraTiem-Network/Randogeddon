package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.German
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** What a session's dashboard takes from the library besides the share link's parts (0.25.6). */
class SessionTest {
  private val en = texts("en")

  private val summaryJson = """
    {
      "title": "Testrun", "sessionId": "Testrun", "connected": true, "startedAt": 1000, "version": 7,
      "seedName": "12345", "serverVersion": "0.6.4", "logic": {"status": "running"},
      "totals": {"checked": 30, "total": 100, "percent": 30.0, "players": 2, "goals": 0, "online": 1},
      "people": [{"name": "Alice", "slots": [1, 2], "checked": 30, "total": 100, "percent": 30.0, "goals": 0,
        "online": true}],
      "players": [
        {"slot": 1, "name": "Alice", "game": "Hollow Knight", "checked": 20, "total": 50, "percent": 40.0,
         "status": "online", "online": true, "itemsReceived": 4, "progressionReceived": 2, "person": "Alice",
         "available": 3},
        {"slot": 2, "name": "Alice-2", "game": "Super Metroid", "checked": 10, "total": 50, "percent": 20.0,
         "status": "idle", "online": false, "itemsReceived": 0, "progressionReceived": 0, "person": "Alice"}
      ],
      "events": [], "hints": []
    }
  """.trimIndent()

  private val summary = assertNotNull(decodeSummary(summaryJson))

  private val connection = assertNotNull(
    decodeConnection(
      """{"server": "testrun.example.org:443", "slots": [
        {"name": "Alice", "game": "Hollow Knight", "password": "pw1"},
        {"name": "Alice-2", "game": "Super Metroid", "password": "pw2"}]}""",
    ),
  )

  private val files = assertNotNull(
    decodeSlotFiles(
      """{"files": [{"name": "AP_1_P2_Alice-2.sfc", "slot": 2, "size": 2048, "slotName": "Alice-2"},
        {"name": "..", "slot": 2, "size": 1, "slotName": "Alice-2"}]}""",
    ),
  )

  @Test
  fun `the dashboard's texts are there`() {
    assertEquals(English.connection.title, en.connection.title)
    assertEquals(English.connection.keyMade("then"), en.connection.keyMade("then"))
    assertEquals(German.finish.endsIn("1:00"), texts("de").finish.endsIn("1:00"))
    assertEquals(English.feed.hide, en.feed.hide)
    assertEquals(English.dashboard.availableByPack, en.dashboard.availableByPack)
  }

  @Test
  fun `the summary says whether its logic runs and when the connection is loaded again`() {
    assertTrue(summary.logicRunning)
    val stopped = assertNotNull(decodeSummary(summaryJson.replace("\"running\"", "\"stopped\"")))
    assertFalse(stopped.logicRunning)
    assertFalse(summary.reloadsConnection(null))
    assertFalse(summary.reloadsConnection(stopped))
    val finishedJson = summaryJson.replace("\"version\": 7", "\"version\": 8, \"finishedAt\": 9")
    val finished = assertNotNull(decodeSummary(finishedJson))
    assertTrue(finished.reloadsConnection(summary))
  }

  @Test
  fun `the top card's summary`() {
    val hero = heroSummary(summary, en, streamOpen = true)
    assertEquals(English.frame.seed("12345"), hero.meta[0])
    assertEquals("30.0%", hero.percent)
    assertEquals(0.3, hero.fraction)
    assertEquals(2, hero.pills.size)
    assertEquals("var(--c-live-dot)", hero.pills[0].dot)
    assertFalse(hero.pills[1].working)
    assertContentEquals(arrayOf(English.frame.connecting), heroConnecting(en))
  }

  @Test
  fun `the notices and the finish banner`() {
    assertEquals(0, dashboardNotices(summary, en).size)
    assertNull(finishBanner(summary, en, 0.0, admin = true))
    val endingJson = summaryJson.replace("\"version\": 7", "\"version\": 7, \"finishesAt\": 61000")
    val ending = assertNotNull(decodeSummary(endingJson))
    val banner = assertNotNull(finishBanner(ending, en, 1_000.0, admin = true))
    assertEquals(English.finish.endsIn("1:00"), banner.line)
    assertEquals("var(--c-key)", banner.color)
    assertTrue(banner.endable)
    assertEquals("/api/sessions/Testrun/manage/finish", finishPath("Testrun", "end"))
    assertEquals("/api/sessions/Testrun/manage/finish/cancel", finishPath("Testrun", "cancel"))
    assertEquals("#/Testrun/spoiler", spoilerHash("Testrun"))
    assertEquals(61_000.0, ending.finishesAt)
  }

  @Test
  fun `your connection with the slot played now, its password and files`() {
    assertEquals("testrun.example.org:443", connection.server)
    val card = connectionCard(en, "Alice", "Testrun", connection, files, summary, true, "manager", null)
    assertEquals(English.connection.loggedInAs("Alice"), card.subtitle)
    assertEquals(English.connection.sessionManager, card.role?.text)
    assertEquals("var(--c-accent)", card.role?.color)
    val copied = card.copies.take(3).map { it.target }
    assertEquals(listOf("testrun.example.org:443", "testrun.example.org", "443"), copied)
    assertNull(card.note)
    // Alice plays now: her slot first; the choice by short names (the other's game below)
    assertEquals(listOf("Alice", "2"), card.choices?.map { it.label })
    val slot = assertNotNull(card.slot)
    assertEquals("Alice", slot.name)
    assertEquals("pw1", slot.password)
    assertTrue(slot.fields)
    assertEquals(0, slot.files?.size)
    // The other picked: its file to download; a name the browser would resolve can't be asked for
    val other = assertNotNull(
      connectionCard(en, "Alice", "Testrun", connection, files, summary, true, null, "Alice-2").slot,
    )
    val shown = assertNotNull(other.files)
    assertEquals("/api/sessions/Testrun/files/AP_1_P2_Alice-2%2Esfc", shown[0].path)
    assertEquals("2.0 KB", shown[0].size)
    assertNull(shown[1].path)
    assertTrue(card.bridge)
    // Not loaded yet: the server as "…"; a watcher's note in place of a slot
    val watcher = connectionCard(en, "Bob", "Testrun", null, null, summary, false, "watcher", null)
    assertEquals("…", watcher.server)
    assertEquals(English.connection.watcherNote, watcher.note)
    assertNull(watcher.slot)
    assertFalse(watcher.bridge)
  }

  @Test
  fun `the bridge's downloads, its tip and a new key`() {
    val offered = assertNotNull(
      decodeBridgeDownloads(
        """{"version": "0.25.6", "signed": true, "downloads": [
          {"os": "windows", "arch": "amd64", "file": "bridge.exe", "bytes": 5}]}""",
      ),
    )
    val view = bridgeView(offered, en)
    assertTrue(view.shown)
    assertEquals(English.connection.downloads("0.25.6"), view.heading)
    assertEquals("Windows", view.rows[0].system)
    assertEquals("/downloads/bridge/bridge.exe", view.rows[0].builds[0].target)
    assertEquals(3, view.checks.size)
    assertEquals(6, bridgeTip(en).size)
    val key = assertNotNull(decodeBridgeKey("""{"key": "Testkey", "expiresAt": 1000}"""))
    assertEquals("Testkey", key.key)
    assertEquals(English.connection.keyMade(en.date(1000.0)), key.line(en))
    assertNull(decodeBridgeKey("{}"))
  }

  @Test
  fun `the layout, the feed's places and the available-by choice`() {
    val layout = dashboardLayout(1400.0, 1344.0, true, true, true, "LEFT")
    assertTrue(layout.statsBeside)
    assertEquals(720.0, layout.connectionWidth)
    assertTrue(layout.feedFirst)
    assertEquals(420.0, layout.minSideHeight)
    assertEquals(listOf("RIGHT", "LEFT", "BELOW"), feedPositions(en).map { it.value })
    assertEquals("BELOW", feedPosition("BELOW"))
    assertEquals("RIGHT", feedPosition(null))
    assertEquals("""{"by":"OURS"}""", availableByBody("OURS"))
    val detail = assertNotNull(
      decodePlayerDetail(
        """{"slot": 1, "name": "Alice", "game": "Hollow Knight", "checked": 1, "total": 2, "items": [],
          "missing": ["A"], "availableBy": "PACK", "availableByChangeable": true,
          "packAvailableLocations": ["A"], "availablePack": true}""",
      ),
    )
    assertEquals("PACK", detail.availableBy)
    assertTrue(detail.availableByChangeable)
    val panel = assertNotNull(personPanel(summary, "Alice", en, 0.0, logicRunning = false))
    assertEquals("var(--c-muted)", panel.pills.last().color)
  }

  @Test
  fun `the floating feed is placed from what the browser keeps`() {
    val first = floatingPlace(1280.0, 800.0, folded = false, headHeight = 44.0, at = null)
    assertEquals(832.0, first.x)
    assertEquals(232.0, first.y)
    assertEquals(440.0, first.width)
    val moved = floatingPlace(1280.0, 800.0, folded = true, headHeight = 40.0, at = "100,700")
    assertEquals(100.0, moved.x)
    assertEquals(700.0, moved.y)
    assertEquals(40.0, moved.height)
    assertEquals(752.0, floatingPlace(1280.0, 800.0, folded = true, headHeight = 40.0, at = "100,9000").y)
    assertEquals("100,700", feedAtSetting(100.4, 700.9))
    assertTrue(feedDocked(visible = true, pinned = false))
    assertFalse(feedDocked(visible = true, pinned = true))
    assertTrue(floatingFeedOn(parseRoute("#/settings"), visible = false, pinned = true))
    assertFalse(floatingFeedOn(parseRoute("#/Testrun"), visible = false, pinned = true))
  }

  @Test
  fun `a game's icon is found under the API, the others have none`() {
    val icons = assertNotNull(decodeGameIcons("""[{"game": "Hollow Knight", "image": "api/gameicons/1a2b"}]"""))
    assertEquals("/api/gameicons/1a2b", icons.path("Hollow Knight"))
    assertNull(icons.path("Super Metroid"))
    assertEquals(1, icons.count)
    assertNull(decodeGameIcons("{}"))
    // The filters' slots carry their game, for the feed's icons
    assertEquals("Hollow Knight", summary.players.first { it.slot == 1 }.game)
  }
}
