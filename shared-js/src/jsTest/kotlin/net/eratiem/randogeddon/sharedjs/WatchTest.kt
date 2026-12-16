package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.German
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** What the share link's page takes from the library: its texts, the decoded summary and detail, and their views. */
class WatchTest {
  private val en = texts("en")

  /** A summary as the server sends it, its defaults left out (ApiJson fills them in) and a key it doesn't know. */
  private val summaryJson = """
    {
      "title": "Testrun", "sessionId": "Testrun", "connected": true, "startedAt": 1000, "version": 7,
      "somethingNew": {"the server": "may add it"},
      "totals": {"checked": 30, "total": 100, "percent": 30.0, "players": 2, "goals": 1, "online": 1},
      "people": [
        {"name": "Alice", "slots": [1], "checked": 20, "total": 50, "percent": 40.0, "goals": 1, "online": true},
        {"name": "Bob", "slots": [2], "checked": 10, "total": 50, "percent": 20.0, "goals": 0, "online": false}
      ],
      "players": [
        {"slot": 1, "name": "Alice", "game": "Hollow Knight", "checked": 20, "total": 50, "percent": 40.0,
         "status": "goal", "online": true, "itemsReceived": 4, "progressionReceived": 2, "person": "Alice"},
        {"slot": 2, "name": "Bob", "game": "Super Metroid", "checked": 10, "total": 50, "percent": 20.0,
         "status": "locked", "online": false, "itemsReceived": 0, "progressionReceived": 0, "person": "Bob",
         "lock": {"key": "Key to Bob", "unlocked": false}}
      ],
      "events": [
        {"id": 1, "ts": 100, "type": "item", "sender": 1, "receiver": 2, "flags": 1, "senderName": "Alice",
         "receiverName": "Bob", "itemName": "Morph Ball", "locationName": "Crossroads"},
        {"id": 2, "ts": 200, "type": "goal", "slot": 1, "playerName": "Alice"}
      ],
      "hints": [
        {"receivingPlayer": 2, "findingPlayer": 1, "location": 5, "item": 6, "found": false, "finderName": "Alice",
         "receiverName": "Bob", "itemName": "Key to Bob", "locationName": "King's Pass"}
      ]
    }
  """.trimIndent()

  private val detailJson = """
    {
      "slot": 1, "name": "Alice", "game": "Hollow Knight", "checked": 20, "total": 50,
      "items": [{"item": "Mantis Claw", "from": "Bob", "location": "Norfair", "flags": 1}],
      "missing": ["Greenpath", "Crystal Peak", "Fungal Wastes"],
      "available": 1, "availableLocations": ["Greenpath"],
      "sessions": [{"start": 1000, "end": 61000}, {"start": 100000}],
      "sentItems": [{"item": "Morph Ball", "to": "Bob", "location": "Crossroads", "flags": 1}]
    }
  """.trimIndent()

  private val summary = assertNotNull(decodeSummary(summaryJson))

  @Test
  fun `the texts have the page's groups and the language's numbers`() {
    assertEquals(English.watch.linkGone, en.watch.linkGone)
    assertEquals(German.frame.live, texts("de").frame.live)
    assertEquals(English.dashboard.players, en.dashboard.players)
    assertEquals(English.feed.title, en.feed.title)
    assertEquals(English.dialogs.tab("map"), en.dialogs.tab("map"))
    assertEquals("12,345", en.number(12_345))
    assertEquals("12.345", texts("de").number(12_345))
    assertEquals("30.5", en.decimal(30.49))
    assertEquals("30,5", texts("de").decimal(30.49))
  }

  @Test
  fun `a summary decodes with its defaults, past what the library doesn't know`() {
    assertEquals("Testrun", summary.name)
    assertEquals(7.0, summary.version)
    assertEquals(100, summary.total)
    assertTrue(summary.pointHints)
    assertTrue(summary.showHints)
    assertEquals(1, summary.hintsOpen)
    assertEquals(listOf("Alice", "Bob"), summary.people.toList())
    assertEquals(2.0, summary.newestEvent)
    assertNull(decodeSummary("{\"title\": \"no more\"}"))
    assertNull(decodeSummary("not json"))
  }

  @Test
  fun `a summary replaces an older one only from another run`() {
    val older = assertNotNull(decodeSummary(summaryJson.replace("\"version\": 7", "\"version\": 3")))
    assertTrue(summary.replaces(null))
    assertTrue(summary.replaces(older))
    assertFalse(older.replaces(summary))
    val restarted = assertNotNull(decodeSummary(summaryJson.replace("\"startedAt\": 1000", "\"startedAt\": 2000")))
    assertTrue(restarted.replaces(summary))
    assertTrue(summary.sameSlot(older, 1))
    assertFalse(summary.sameSlot(null, 1))
  }

  @Test
  fun `the people come as cards, their slots as rows`() {
    val cards = peopleCards(summary, en, 300.0, "PROGRESS", logicRunning = true)
    assertEquals(listOf("Alice", "Bob"), cards.map { it.name })
    val alice = cards[0]
    assertEquals("40.0%", alice.percent)
    assertEquals("var(--c-hue-${net.eratiem.randogeddon.shared.web.dashboard.hue("Alice")})", alice.hue)
    assertEquals("FLAG", alice.worlds[0].status?.icon)
    assertEquals("var(--c-ok)", alice.worlds[0].status?.color)
    val bob = cards[1].worlds[0]
    assertTrue(bob.locked)
    assertNull(bob.status)
    assertEquals("var(--c-locked)", bob.hue)
    assertFalse(assertNotNull(bob.lock).unlocked)
    assertEquals("SM", bob.initials)
  }

  @Test
  fun `the overview, the hints and the feed come worked out`() {
    val tiles = statTiles(summary, en, 300.0)
    assertEquals(English.dashboard.finished, tiles[0].label)
    assertEquals("1 / 2", tiles[0].value)
    val hints = hintRows(summary, en, null, null, "OPEN")
    assertEquals(1, hints.size)
    assertTrue(hints[0].key)
    assertEquals("var(--c-key)", hints[0].itemColor)
    assertEquals(listOf("OPEN", "ALL"), hintStates(en).take(2).map { it.value })
    val line = feedLine(summary.newEvents(0.0)[1], en)
    assertEquals("Alice sent Morph Ball to Bob", line.parts.joinToString("") { it.text })
    assertEquals("Crossroads", line.location)
    assertEquals(listOf("all", "progression"), feedKinds(en).take(2).map { it.value })
    assertEquals(listOf(2.0), liveEvents(summary, 1.0, null, "all", "").map { it.id })
    assertEquals(emptyList(), liveEvents(summary, 1.0, arrayOf(2), "all", "").map { it.id })
  }

  private fun SummaryJs.newEvents(after: Double) = liveEvents(this, after, null, "all", "")

  @Test
  fun `a slot's detail decodes, its panel read-only`() {
    val detail = assertNotNull(decodePlayerDetail(detailJson))
    assertEquals("HK", detail.initials)
    assertEquals(1, detail.availableTotal)
    assertEquals(2, detail.restTotal)
    assertEquals(1, detail.sentTotal)
    assertEquals(1, detail.receivedTotal)
    assertFalse(detail.byPack)
    assertFalse(detail.availableUnknown)
    val connections = detail.connections(en, 160_000.0)
    assertEquals(listOf(100_000.0, 1_000.0), connections.map { it.start })
    assertTrue(connections[0].open)
    assertEquals("1m", connections[0].time)
    val panel = playerPanel(detail, summary, en, 160_000.0, logicRunning = true)
    assertEquals(English.dialogs.slotHeading("Hollow Knight", 20, 50, "40.0"), panel.heading)
    assertTrue(panel.facts.isNotEmpty())
    assertNull(decodePlayerDetail("{}"))
  }

  @Test
  fun `a person's panel has their slots and open hints`() {
    val panel = assertNotNull(personPanel(summary, "Bob", en, 300.0, logicRunning = true))
    assertEquals(listOf(2), panel.slots.toList())
    assertEquals(1, panel.openHints.size)
    assertNull(personPanel(summary, "Nobody", en, 300.0, logicRunning = true))
  }

  @Test
  fun `the ranges decode into rows`() {
    val events = assertNotNull(
      decodeEventRange("""{"total": 9, "from": 3, "events": [{"id": 4, "ts": 5, "type": "join"}]}"""),
    )
    assertEquals(9, events.total)
    assertEquals(4.0, events.rows[0].id)
    val checks = assertNotNull(decodeCheckRange("""{"total": 2, "from": 0, "checks": ["A", "B"]}"""))
    assertEquals(listOf("A", "B"), checks.rows.toList())
    val sent = assertNotNull(
      decodeSentItemRange(
        """{"total": 1, "from": 0, "items": [{"item": "I", "to": "Bob", "location": "L", "flags": 4}]}""",
      ),
    )
    assertEquals("Bob", sent.rows[0].who)
    assertEquals("var(--c-trap)", sent.rows[0].color)
    val received = assertNotNull(
      decodeReceivedItemRange(
        """{"total": 1, "from": 0, "items": [{"item": "I", "from": "Alice", "location": "", "flags": 0}]}""",
      ),
    )
    assertEquals("Alice", received.rows[0].who)
    assertEquals("var(--c-muted)", received.rows[0].color)
  }

  @Test
  fun `the requests' paths and waits`() {
    assertEquals("Test%20token", pathSegment("Test token"))
    assertEquals("/a/events?kind=all&from=50&count=50&q=Cloak", rangePath("/a/events?kind=all", 50, 50, " Cloak "))
    assertEquals("/a/x?from=0&count=10", rangePath("/a/x", 0, 10, "  "))
    for (failures in 1..8) {
      val wait = retryDelay(failures)
      val least = minOf(30_000.0, 2_000.0 * (1 shl (failures - 1).coerceAtMost(4)))
      assertTrue(wait >= least && wait < least + 1_000, "$failures: $wait")
    }
    assertEquals("Testtoken-0123456789", watchToken("#/watch/Testtoken-0123456789"))
    assertNull(watchToken("#/watch/short"))
    assertNull(watchToken("#/kit"))
  }

  @Test
  fun `a windowed list keeps the rows it is given, and those that come in on top`() {
    val list = WindowedListJs(10)
    assertNull(list.total)
    val first = assertNotNull(list.next(0, 9, true))
    assertEquals(0, first.from)
    assertEquals(10, first.count)
    assertTrue(list.received(first, 25, 0, Array(10) { "row $it" }))
    assertEquals(25, list.total)
    assertEquals("row 3", list.row(3))
    assertNull(list.row(12))
    list.inserted(arrayOf("new"))
    assertEquals(26, list.total)
    assertEquals("new", list.row(0))
    assertEquals("row 0", list.row(1))
    list.measured(0, 40.0)
    assertEquals(40.0, list.height(0))
    assertEquals(40.0, list.estimate)
    list.reset()
    assertNull(list.total)
  }
}
