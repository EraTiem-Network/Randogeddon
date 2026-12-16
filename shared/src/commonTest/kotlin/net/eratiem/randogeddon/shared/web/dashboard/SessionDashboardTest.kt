package net.eratiem.randogeddon.shared.web.dashboard

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.BridgeDownload
import net.eratiem.randogeddon.shared.LogicProgress
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.MySlot
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.PlayerSummary
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.Totals
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.web.Route

/** A session's dashboard for the logged-in user (0.25.6): what the old app's TrackerApp and its parts worked out. */
class SessionDashboardTest {
  private val t = English

  private fun world(slot: Int, name: String, online: Boolean = false, last: Long? = null) = PlayerSummary(
    slot = slot, name = name, game = "Game $slot", checked = 0, total = 10, percent = 0.0,
    status = if (online) PlayerStatus.ONLINE else PlayerStatus.IDLE, online = online, lastActivity = last,
    itemsReceived = 0, progressionReceived = 0, person = name,
  )

  private val summary = Summary(
    title = "Testrun", sessionId = "Testrun", connected = true, startedAt = 1_000, version = 1,
    seedName = "12345", serverVersion = "0.6.4",
    totals = Totals(checked = 60, total = 200, percent = 30.0, players = 2, goals = 0, online = 1),
    players = listOf(world(1, "Alice", last = 50), world(2, "Alice-2", last = 90)), events = emptyList(),
    hints = emptyList(),
  )

  @Test
  fun `the layout puts the tiles beside the connection and the feed beside the players only where wide`() {
    // Wide: a player's connection with the bridge open takes 720, the tiles keep at least three columns beside it
    val wide = dashboardLayout(1400.0, 1344.0, mine = true, bridgeOpen = true, feedVisible = true, FeedPosition.RIGHT)
    assertTrue(wide.statsBeside)
    assertEquals(CONNECTION_WIDE, wide.connectionWidth)
    assertTrue(wide.connectionTwoColumns)
    assertTrue(wide.feedSide)
    assertFalse(wide.feedFirst)
    assertEquals(440.0, wide.feedWidth)
    assertFalse(wide.feedAfterPeople || wide.feedAtEnd)
    assertTrue(wide.feedPlaceable)
    // Not playing: the narrow connection, one column; the feed on the left
    val left = dashboardLayout(1400.0, 1344.0, mine = false, bridgeOpen = true, feedVisible = true, FeedPosition.LEFT)
    assertEquals(CONNECTION_NARROW, left.connectionWidth)
    assertFalse(left.connectionTwoColumns)
    assertTrue(left.feedFirst)
    // Too little room beside the wide connection: above the tiles, as wide as the page
    val tight = dashboardLayout(1150.0, 1100.0, mine = true, bridgeOpen = true, feedVisible = true, FeedPosition.BELOW)
    assertFalse(tight.statsBeside)
    assertNull(tight.connectionWidth)
    assertTrue(tight.connectionTwoColumns)
    assertTrue(tight.feedAtEnd)
    assertEquals(520.0, tight.feedMaxHeight)
    // A phone: right after the players, never beside; its place isn't offered; the hints in two lines
    val phone = dashboardLayout(390.0, 358.0, mine = true, bridgeOpen = false, feedVisible = true, FeedPosition.RIGHT)
    assertFalse(phone.feedSide)
    assertTrue(phone.feedAfterPeople)
    assertFalse(phone.feedPlaceable)
    assertTrue(phone.hintsCompact)
    assertEquals(640.0, phone.feedMaxHeight)
    // Hidden: nowhere
    val hidden =
      dashboardLayout(1400.0, 1344.0, mine = true, bridgeOpen = true, feedVisible = false, FeedPosition.RIGHT)
    assertFalse(hidden.feedSide || hidden.feedAfterPeople || hidden.feedAtEnd)
    // A quarter of the column, from 440 to 640
    assertEquals(500.0, feedWidth(2000.0))
    assertEquals(640.0, feedWidth(4000.0))
  }

  @Test
  fun `the top card says the seed, the server and the hint mode, else that it connects`() {
    assertEquals(
      listOf(t.frame.seed("12345"), t.frame.archipelago("0.6.4"), t.frame.hintMode(true, 0, true)),
      heroMeta(t, summary),
    )
    assertEquals(listOf(t.frame.connecting), heroMeta(t, null))
    val progress = heroProgress(t, summary)
    assertEquals("30.0%", progress.percent)
    assertEquals(t.frame.ofChecksDone("60", "200"), progress.checks)
    assertEquals(0.3, progress.fraction)
  }

  @Test
  fun `the top card's pills say the game server's state and the logic's`() {
    val live = heroPills(t, summary.copy(logic = LogicProgress(LogicStatus.RUNNING)), streamOpen = true)
    assertEquals(t.dashboard.statusPill(t.dashboard.gameServer, t.dashboard.pillLive), live[0].text)
    assertEquals("liveDot", live[0].dot)
    assertEquals(t.dashboard.statusPill(t.dashboard.logic, t.dashboard.logicShort(LogicStatus.RUNNING)), live[1].text)
    assertEquals(t.dashboard.logicTip(LogicStatus.RUNNING), live[1].tip)
    assertTrue(logicRunning(summary.copy(logic = LogicProgress(LogicStatus.RUNNING))))
    assertFalse(logicRunning(summary))
    // The stream away: reconnecting, whatever the summary says
    val away = heroPills(t, summary, streamOpen = false).single()
    assertEquals(t.dashboard.statusPill(t.dashboard.gameServer, t.dashboard.pillReconnecting), away.text)
    assertEquals("offlineDot", away.dot)
    assertEquals(
      t.dashboard.statusPill(t.dashboard.gameServer, t.dashboard.pillAsleep),
      heroPills(t, summary.copy(connected = false, serverAsleep = true), streamOpen = true).single().text,
    )
    // The logic being built: an arc going round; its spoiler log being completed first
    val building = heroPills(
      t, summary.copy(logic = LogicProgress(LogicStatus.STARTING), spoilerCompleting = true), streamOpen = true,
    )
    assertEquals(listOf(true, false, true), building.map { it.working })
    assertEquals(t.frame.spoilerCompleting, building[0].text)
    // Finished: none
    assertTrue(heroPills(t, summary.copy(finishedAt = 5), streamOpen = true).isEmpty())
  }

  @Test
  fun `the notices and the finish banner`() {
    assertTrue(dashboardNotices(t, summary).isEmpty())
    assertEquals(listOf(t.dashboard.serverAsleep), dashboardNotices(t, summary.copy(serverAsleep = true)))
    assertEquals(
      listOf(t.problems.trackerError(true, "nope"), t.dashboard.managerUnavailable),
      dashboardNotices(
        t, summary.copy(connected = false, error = "nope", errorRefused = true, managerUnavailable = true),
      ),
    )
    assertTrue(dashboardNotices(t, summary.copy(connected = false, error = "nope", finishedAt = 5)).isEmpty())

    assertNull(finishView(t, summary, 0, admin = true) { "then" })
    val ending = finishView(t, summary.copy(finishesAt = 200_000), 75_000, admin = true) { "then" }!!
    assertFalse(ending.finished)
    assertEquals(t.finish.endsIn("2:05"), ending.line)
    assertEquals("key", ending.color)
    assertTrue(ending.endable)
    assertFalse(finishView(t, summary.copy(finishesAt = 200_000), 300_000, admin = false) { "" }!!.endable)
    assertEquals(t.finish.endsIn("0:00"), finishView(t, summary.copy(finishesAt = 1), 300_000, false) { "" }!!.line)
    // Paused: not every check done; ended: all of them
    val paused = finishView(t, summary.copy(finishedAt = 9), 0, admin = true) { "then" }!!
    assertEquals(t.finish.paused, paused.title)
    assertEquals(t.finish.finishedAt(false, "then"), paused.line)
    assertFalse(paused.endable)
    val done = summary.copy(finishedAt = 9, totals = summary.totals.copy(checked = 200))
    assertEquals(t.finish.ended, finishView(t, done, 0, admin = true) { "then" }!!.title)
  }

  @Test
  fun `the server's address in its parts`() {
    val host = "testrun.example.org"
    assertEquals(ServerParts(host, "443", "wss://$host:443"), serverParts("$host:443"))
    assertEquals(ServerParts(host, "443", "wss://$host"), serverParts(host))
    assertEquals(
      ServerParts("localhost", "38281", "ws://localhost:38281/testrun"), serverParts("ws://localhost:38281/testrun"),
    )
    assertEquals("80", serverParts("ws://localhost/testrun").port)
    assertEquals(
      listOf(t.connection.copyAsShown, t.connection.copyHost, t.connection.copyPort, t.connection.copyWss),
      serverCopies(t, "a:1").map { it.first },
    )
  }

  @Test
  fun `the connection shows the slot picked, else the one played last`() {
    val slots = listOf(MySlot("Alice", "Game 1", "pw1"), MySlot("Alice-2", "Game 2", "pw2"))
    assertEquals("Alice-2", connectionSlot(slots, summary.players, null)?.name)
    assertEquals("Alice", connectionSlot(slots, summary.players, "Alice")?.name)
    val online = summary.players.map { if (it.slot == 1) it.copy(online = true) else it }
    assertEquals("Alice", connectionSlot(slots, online, null)?.name)
    // A hosted slot only if there is nothing else
    val hosted = listOf(MySlot("Hosted", "Game 3", "", hosted = true), slots[0])
    assertEquals("Alice", connectionSlot(hosted, summary.players, null)?.name)
    assertEquals("Hosted", connectionSlot(hosted.take(1), summary.players, null)?.name)
    assertNull(connectionSlot(emptyList(), summary.players, null))
  }

  @Test
  fun `the connection's notes, role and slot parts`() {
    val slot = MySlot("Alice", "Game 1", "pw")
    assertEquals(t.connection.watcherNote, connectionNote(t, false, SessionRole.WATCHER, emptyList(), null))
    assertEquals(t.connection.supportNote, connectionNote(t, false, SessionRole.SUPPORT, emptyList(), null))
    assertEquals(t.connection.notPlaying, connectionNote(t, false, null, emptyList(), null))
    assertEquals(t.connection.slotsAppear, connectionNote(t, true, SessionRole.PLAYER, emptyList(), null))
    assertNull(connectionNote(t, true, SessionRole.PLAYER, listOf(slot), slot))
    assertEquals("accent", connectionRole(t, SessionRole.MANAGER)?.color)
    assertNull(connectionRole(t, SessionRole.PLAYER))

    assertEquals(SlotPart(null, warn = false, fields = true, files = true), slotPart(t, slot, mine = true))
    assertEquals(
      SlotPart(t.connection.lockedNote, warn = true, fields = false, files = false),
      slotPart(t, slot.copy(locked = true, password = ""), mine = true),
    )
    assertEquals(
      SlotPart(t.connection.hostedNote, warn = false, fields = false, files = true),
      slotPart(t, slot.copy(hosted = true, password = ""), mine = false),
    )
    assertEquals(t.connection.hostedManagerNote, slotPart(t, slot.copy(hosted = true), mine = false).note)
    assertFalse(slotPart(t, slot, mine = false).files)

    assertEquals("api/sessions/Testrun/files/AP_1_P1_Alice%2Eapsm", slotFilePath("Testrun", "AP_1_P1_Alice.apsm"))
    assertTrue(dotSegment(".."))
    assertFalse(dotSegment("..a"))
  }

  @Test
  fun `the bridge's downloads by system, x86 first, and what to check them by`() {
    val rows = bridgeRows(
      listOf(
        BridgeDownload("linux", "arm64", "bridge-linux-arm64", 1),
        BridgeDownload("macos", "arm64", "bridge-macos-arm64", 1),
        BridgeDownload("linux", "amd64", "bridge-linux-amd64", 1),
        BridgeDownload("macos", "amd64", "bridge-macos-amd64", 1),
      ),
    )
    assertEquals(listOf("macOS", "Linux"), rows.map { it.system })
    assertEquals(listOf("Intel" to "bridge-macos-amd64", "Apple Silicon" to "bridge-macos-arm64"), rows[0].builds)
    assertEquals(listOf("x86_64", "ARM64"), rows[1].builds.map { it.first })
    assertEquals(listOf("SHA256SUMS"), bridgeChecks(t, signed = false).map { it.second })
    assertEquals(3, bridgeChecks(t, signed = true).size)
    assertEquals(6, bridgeTip(t).size)
  }

  @Test
  fun `the floating feed sits at the bottom right until moved and stays inside the window`() {
    val first = floatingPlace(1280.0, 800.0, folded = false, headHeight = 44.0, at = null)
    assertEquals(FloatingPlace(1280.0 - 440 - 8, 800.0 - 560 - 8, 440.0, 560.0), first)
    // Folded: only its head, still at the bottom
    assertEquals(800.0 - 44 - 8, floatingPlace(1280.0, 800.0, folded = true, headHeight = 44.0, at = null).y)
    // Moved past the edges: kept inside
    val moved = floatingPlace(1280.0, 800.0, folded = false, headHeight = 44.0, at = -50.0 to 5000.0)
    assertEquals(8.0, moved.x)
    assertEquals(800.0 - 560 - 8, moved.y)
    // A small window: smaller than 440 by 560
    val small = floatingPlace(300.0, 400.0, folded = false, headHeight = 44.0, at = 100.0 to 100.0)
    assertEquals(FloatingPlace(8.0, 8.0, 284.0, 384.0), small)
  }

  @Test
  fun `the floating feed's place is kept as whole pixels and read back`() {
    assertEquals("120,48", feedAtSetting(120.7, 48.2))
    assertEquals(120.0 to 48.0, feedAt("120,48"))
    assertEquals(12.5 to 3.0, feedAt(" 12.5 , 3 "))
    assertNull(feedAt(null))
    assertNull(feedAt("left"))
    assertNull(feedAt("1,2,3"))
  }

  @Test
  fun `the pinned feed floats over the panel, the spoiler log, the account and a dashboard showing it`() {
    assertTrue(feedDocked(visible = true, pinned = false))
    assertFalse(feedDocked(visible = true, pinned = true))
    assertFalse(feedDocked(visible = false, pinned = false))
    assertTrue(floatingFeedOn(Route.Dashboard("Testrun"), visible = true, pinned = true))
    assertFalse(floatingFeedOn(Route.Dashboard("Testrun"), visible = false, pinned = true))
    assertFalse(floatingFeedOn(Route.Dashboard("Testrun"), visible = true, pinned = false))
    assertTrue(floatingFeedOn(Route.Admin(null), visible = false, pinned = true))
    assertTrue(floatingFeedOn(Route.Spoiler("Testrun", fromAdmin = false), visible = false, pinned = true))
    assertTrue(floatingFeedOn(Route.Settings, visible = false, pinned = true))
    assertFalse(floatingFeedOn(Route.Home, visible = true, pinned = true))
    assertFalse(floatingFeedOn(Route.Watch("abc"), visible = true, pinned = true))
  }
}
