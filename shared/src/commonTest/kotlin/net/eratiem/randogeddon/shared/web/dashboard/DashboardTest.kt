package net.eratiem.randogeddon.shared.web.dashboard

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.EventType
import net.eratiem.randogeddon.shared.FeedEvent
import net.eratiem.randogeddon.shared.FeedKind
import net.eratiem.randogeddon.shared.HintView
import net.eratiem.randogeddon.shared.ItemFlags
import net.eratiem.randogeddon.shared.PersonSummary
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.PlayerSummary
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.Totals
import net.eratiem.randogeddon.shared.i18n.English

/** The dashboard's logic for the new web app (the share link's page): what the old app's dashboard worked out. */
class DashboardTest {
  private val t = English

  private fun world(slot: Int, name: String, person: String, percent: Double, status: PlayerStatus, last: Long) =
    PlayerSummary(
      slot = slot, name = name, game = "Game $slot", checked = (percent * 10).toInt(), total = 1000,
      percent = percent, status = status, online = status == PlayerStatus.ONLINE, lastActivity = last,
      itemsReceived = 3, progressionReceived = 1, person = person, playTimeMs = 60_000L * slot,
    )

  private fun hint(receiver: String, finder: String, found: Boolean, status: Int = 0) = HintView(
    receivingPlayer = 0, findingPlayer = 0, location = 1, item = 2, found = found, itemFlags = ItemFlags.PROGRESSION,
    status = status, finderName = finder, receiverName = receiver, itemName = "Crystal Heart", locationName = "Room",
  )

  private val summary = Summary(
    title = "Testrun", connected = true, startedAt = 1_000, version = 1,
    totals = Totals(checked = 0, total = 0, percent = 0.0, players = 3, goals = 1, online = 1),
    people = listOf(
      PersonSummary("Bob", listOf(3), 300, 1000, 30.0, 0, false, lastActivity = 50),
      PersonSummary("Alice", listOf(1, 2), 300, 2000, 15.0, 1, true, lastActivity = 20),
    ),
    players = listOf(
      world(1, "Alice", "Alice", 10.0, PlayerStatus.ONLINE, 10),
      world(2, "Alice-2", "Alice", 20.0, PlayerStatus.GOAL, 20),
      world(3, "Bob", "Bob", 30.0, PlayerStatus.IDLE, 50),
    ),
    events = listOf(
      FeedEvent(id = 1, ts = 100, type = EventType.JOIN, slot = 1, playerName = "Alice"),
      FeedEvent(
        id = 2, ts = 200, type = EventType.ITEM, sender = 1, receiver = 3, flags = ItemFlags.PROGRESSION,
        senderName = "Alice", receiverName = "Bob", itemName = "Mothwing Cloak", locationName = "Greenpath Stag",
      ),
      FeedEvent(id = 3, ts = 300, type = EventType.GOAL, slot = 2, playerName = "Alice-2"),
    ),
    hints = listOf(hint("Alice", "Bob", found = false, status = 30), hint("Bob", "Alice-2", found = true)),
  )

  @Test
  fun `a grid takes as many columns as fit, balanced into even rows`() {
    // Five of 160 fit into 1000 (12 apart): six tiles as 3 + 3, not 5 + 1
    assertEquals(5, gridColumns(6, 1000.0, 160.0, 12.0, balanced = false))
    assertEquals(3, gridColumns(6, 1000.0, 160.0, 12.0, balanced = true))
    assertEquals(1, gridColumns(6, 100.0, 160.0, 12.0, balanced = true))
    assertEquals(2, gridColumns(2, 1000.0, 160.0, 12.0, balanced = true))
  }

  @Test
  fun `a masonry puts each cell into the shortest column so far`() {
    assertEquals(2, masonryColumns(700, 330, 16))
    assertEquals(1, masonryColumns(200, 330, 16))
    val (placed, height) = masonry(listOf(100.0, 50.0, 70.0, 10.0), columns = 2, gap = 16.0)
    assertEquals(listOf(0 to 0.0, 1 to 0.0, 1 to 66.0, 0 to 116.0), placed)
    assertEquals(136.0, height)
    assertEquals(0.0, masonry(emptyList(), 3, 16.0).second)
  }

  @Test
  fun `people come sorted by name, progress or activity, their slots alike`() {
    assertEquals(listOf("Alice", "Bob"), sortedPeople(summary, PeopleSort.PLAYER).map { it.first.name })
    assertEquals(listOf("Bob", "Alice"), sortedPeople(summary, PeopleSort.PROGRESS).map { it.first.name })
    val byActivity = sortedPeople(summary, PeopleSort.ACTIVITY)
    assertEquals(listOf("Bob", "Alice"), byActivity.map { it.first.name })
    assertEquals(listOf("Alice-2", "Alice"), byActivity[1].second.map { it.name })
  }

  @Test
  fun `a hue is the same for the same name and one of the palette's`() {
    assertEquals(hue("Alice"), hue("Alice"))
    for (name in listOf("", "Alice", "Bob", "Testplayer", "Hollow Knight")) assertTrue(hue(name) in 0 until HUES)
  }

  @Test
  fun `a slot's name drops its person's in front`() {
    assertEquals("HK", shortSlotName("Alice-HK", "Alice"))
    assertEquals("AliceHK", shortSlotName("AliceHK", "Alice"))
    assertEquals("Alice", shortSlotName("Alice", "Alice"))
    assertEquals("Bob", shortSlotName("Bob", null))
  }

  @Test
  fun `a slot at its goal has the flag on the dashboard, not in a panel`() {
    val goal = summary.players[1]
    assertEquals("FLAG", statusPill(goal, t, flag = true).icon)
    assertNull(statusPill(goal, t, flag = false).icon)
    assertEquals("ok", statusPill(goal, t, flag = true).color)
  }

  @Test
  fun `the bars say what is checked, and nothing of the progression checks until they are known`() {
    val bars = bars(Progress.of(summary.players[0]), t)
    assertEquals(0.1, bars.checks, 1e-9)
    assertEquals("100 / 1,000", bars.checksValue)
    assertNull(bars.progression)
    assertEquals("…", bars.progressionValue)
  }

  @Test
  fun `the hints are filtered by person, slot and state`() {
    assertEquals(1, hintsShown(summary, null, null, HintState.OPEN).size)
    assertEquals(2, hintsShown(summary, null, null, HintState.ALL).size)
    assertEquals(listOf("Alice"), hintsShown(summary, "Alice", null, HintState.PRIORITY).map { it.receiverName })
    assertEquals(listOf("Bob"), hintsShown(summary, null, "Alice-2", HintState.FOUND).map { it.receiverName })
    assertEquals(listOf("Alice", "Alice-2"), hintWorlds(summary, "Alice").map { it.name })
    assertEquals("ok", hintStatus(summary.hints[1], t).color)
  }

  @Test
  fun `an item's line names whom it went to, the item in its kind's colour, and where it was`() {
    val line = feedLine(summary.events[1], t)
    assertEquals("progression", line.color)
    assertNull(line.icon)
    assertEquals("Alice sent Mothwing Cloak to Bob", line.parts.joinToString("") { it.text })
    assertEquals(PartStyle(600, "progression"), line.parts.first { it.text == "Mothwing Cloak" }.style)
    assertEquals("Greenpath Stag", line.location)
    val goal = feedLine(summary.events[2], t)
    assertEquals("FLAG", goal.icon)
    assertTrue(goal.highlight)
  }

  @Test
  fun `the live events are those newer than the list has, under its filters, newest first`() {
    assertEquals(listOf(3L, 2L), liveEvents(summary, 1, null, FeedKind.ALL, "").map { it.id })
    assertEquals(listOf(2L), liveEvents(summary, 1, setOf(3), FeedKind.ALL, "").map { it.id })
    assertEquals(listOf(2L), liveEvents(summary, 0, null, FeedKind.ITEMS, "").map { it.id })
    assertEquals(emptyList(), liveEvents(summary, 3, null, FeedKind.ALL, "").map { it.id })
    assertEquals(3L, newestEvent(summary))
  }

  @Test
  fun `the overview's tiles start with the slots done and end with the session`() {
    val tiles = statTiles(summary, t, now = 10_000) { "date" }
    assertEquals(t.dashboard.finished, tiles.first().label)
    assertEquals(t.dashboard.session, tiles.last().label)
    assertTrue(tiles.any { it.label == t.dashboard.hints })
  }

  @Test
  fun `a template's marks take their parts, the rest its words`() {
    val parts = templateParts("{a} and {b}!", mapOf("a" to ("A" to PartStyle(700)), "b" to ("B" to null)))
    assertEquals(listOf("A", " and ", "B", "!"), parts.map { it.text })
    assertEquals(700, parts[0].style?.weight)
    assertEquals("x and y", fillTemplate("{a} and {b}", "a" to "x", "b" to "y"))
  }
}
