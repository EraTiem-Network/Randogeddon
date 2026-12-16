package net.eratiem.randogeddon.shared.web.dashboard

import net.eratiem.randogeddon.shared.BridgeDownload
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.MySlot
import net.eratiem.randogeddon.shared.PlayerSummary
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.i18n.FeedTexts
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.shared.web.Route
import net.eratiem.randogeddon.shared.web.pathSegment

/*
 * A session's dashboard for the logged-in user, around what the share link's page shows too (see Overview.kt): the
 * top card's summary, the notices under it, the finish banner, *Your connection* with Randogeddon Bridge, where the
 * feed stands, and the dashboard's layout by the page's width. Copied in 0.25.6 for the new web app from the old web
 * app's app/App.kt, dashboard/Header.kt, Connection.kt, Feed.kt, PastSessions.kt and Format.kt, which keep their own
 * copy until the old app goes. Widths in pixels (the old app's dp).
 */

// The layout

/** From this page width on, the tiles may stand beside *Your connection* and the feed beside the players. */
const val WIDE = 1100.0

/** Between the dashboard's parts. */
const val GAP = 16.0

/** *Your connection* beside the tiles: with the bridge open beside the rest, or one column (folded, or not playing). */
const val CONNECTION_WIDE = 720.0
const val CONNECTION_NARROW = 420.0

/** From this width on, *Your connection* puts the bridge beside the server and the slot. */
const val CONNECTION_TWO_COLUMNS = 640.0

/** The tiles' room beside *Your connection*: three of them (at least 160 each) in a row; with less, it goes above. */
const val STATS_BESIDE = 160.0 * 3 + 12.0 * 2

/** The side feed is never shorter than this, even next to a single small person card. */
const val MIN_SIDE_HEIGHT = 420.0

/** Narrower than this, a hint takes two lines. */
const val HINTS_COMPACT = 700.0

/** Where the live feed stands: beside the players (right or left), or below everything. */
enum class FeedPosition { RIGHT, LEFT, BELOW }

fun FeedPosition.label(f: FeedTexts): String = when (this) {
  FeedPosition.RIGHT -> f.placeRight
  FeedPosition.LEFT -> f.placeLeft
  FeedPosition.BELOW -> f.placeBelow
}

/** The feed beside the players: a quarter of the page's column, from 440 to 640. */
fun feedWidth(contentWidth: Double): Double = (contentWidth * 0.25).coerceIn(440.0, 640.0)

/**
 * Where the dashboard's parts stand (the old app's `TrackerApp` for a dashboard): [statsBeside], the Overview's tiles
 * and *Your connection* share a row, the connection [connectionWidth] wide (`null`: the whole width) and in
 * [connectionTwoColumns]; the feed [feedSide] beside the players and hints ([feedFirst]: on their left) in [feedWidth],
 * else right after the players ([feedAfterPeople]) or at the very end ([feedAtEnd]), at most [feedMaxHeight] high
 * there; [feedPlaceable]: its place can be picked (only where it can stand beside them); [hintsCompact]: a hint in
 * two lines.
 */
data class DashboardLayout(
  val statsBeside: Boolean,
  val connectionWidth: Double?,
  val connectionTwoColumns: Boolean,
  val feedSide: Boolean,
  val feedFirst: Boolean,
  val feedWidth: Double,
  val feedAfterPeople: Boolean,
  val feedAtEnd: Boolean,
  val feedMaxHeight: Double,
  val feedPlaceable: Boolean,
  val hintsCompact: Boolean,
)

/**
 * The dashboard's layout in a page [pageWidth] wide whose column is [contentWidth]: [mine], the user plays in the
 * session ([bridgeOpen]: with the bridge open, *Your connection* takes more room); the feed [feedVisible] at
 * [position].
 */
fun dashboardLayout(
  pageWidth: Double,
  contentWidth: Double,
  mine: Boolean,
  bridgeOpen: Boolean,
  feedVisible: Boolean,
  position: FeedPosition,
): DashboardLayout {
  val wide = pageWidth >= WIDE
  val besideWidth = if (mine && bridgeOpen) CONNECTION_WIDE else CONNECTION_NARROW
  val statsBeside = wide && contentWidth - besideWidth - GAP >= STATS_BESIDE
  val side = wide && feedVisible && position != FeedPosition.BELOW
  return DashboardLayout(
    statsBeside = statsBeside,
    connectionWidth = besideWidth.takeIf { statsBeside },
    connectionTwoColumns = (if (statsBeside) besideWidth else contentWidth) >= CONNECTION_TWO_COLUMNS,
    feedSide = side,
    feedFirst = side && position == FeedPosition.LEFT,
    feedWidth = feedWidth(contentWidth),
    // Narrow screens: left or right means right after the players, below at the very end
    feedAfterPeople = !side && feedVisible && position != FeedPosition.BELOW,
    feedAtEnd = !side && feedVisible && position == FeedPosition.BELOW,
    feedMaxHeight = if (position == FeedPosition.BELOW) 520.0 else 640.0,
    feedPlaceable = wide,
    hintsCompact = !side && contentWidth < HINTS_COMPACT,
  )
}

// The pinned, floating feed

/** The floating feed at most this wide and high, kept this far inside the window (px). */
const val FLOAT_WIDTH = 440.0
const val FLOAT_HEIGHT = 560.0
const val FLOAT_EDGE = 8.0

/**
 * The feed shows in the dashboard's layout ([dashboardLayout]'s `feedVisible`): shown ([visible]) and not pinned (a
 * pinned feed is a window over the page instead).
 */
fun feedDocked(visible: Boolean, pinned: Boolean): Boolean = visible && !pinned

/** Where the floating feed is (px): its top left corner and its size. */
data class FloatingPlace(val x: Double, val y: Double, val width: Double, val height: Double)

/**
 * Where the floating feed is in a window [windowWidth] by [windowHeight] (the old app's FloatingFeed): at most
 * [FLOAT_WIDTH] by [FLOAT_HEIGHT], only its head ([headHeight]) while [folded]; until it is moved ([at] `null`) at the
 * bottom right; kept inside the window, [FLOAT_EDGE] from its edges.
 */
fun floatingPlace(
  windowWidth: Double,
  windowHeight: Double,
  folded: Boolean,
  headHeight: Double,
  at: Pair<Double, Double>?,
): FloatingPlace {
  val width = minOf(FLOAT_WIDTH, windowWidth - FLOAT_EDGE * 2)
  val height = minOf(FLOAT_HEIGHT, windowHeight - FLOAT_EDGE * 2)
  val shown = if (folded) headHeight else height
  val farX = windowWidth - width - FLOAT_EDGE
  val farY = windowHeight - shown - FLOAT_EDGE
  val (x, y) = at ?: (farX to farY)
  return FloatingPlace(
    x.coerceIn(FLOAT_EDGE, maxOf(FLOAT_EDGE, farX)), y.coerceIn(FLOAT_EDGE, maxOf(FLOAT_EDGE, farY)), width, shown,
  )
}

/** Where the floating feed was moved to, as this browser keeps it (`ap-feed-at`: `x,y`); `null`: not moved. */
fun feedAt(setting: String?): Pair<Double, Double>? =
  setting?.split(',')?.mapNotNull { it.trim().toDoubleOrNull() }?.takeIf { it.size == 2 }?.let { it[0] to it[1] }

/** [x], [y] as `ap-feed-at` keeps them: whole pixels. */
fun feedAtSetting(x: Double, y: Double): String = "${x.toInt()},${y.toInt()}"

/**
 * The pinned feed floats over [route]: the panel, a spoiler log, *Your account*, and the dashboard unless the feed is
 * hidden there ([visible]); only while it is [pinned].
 */
fun floatingFeedOn(route: Route, visible: Boolean, pinned: Boolean): Boolean = pinned && when (route) {
  is Route.Admin, is Route.Spoiler, Route.Settings -> true
  is Route.Dashboard -> visible
  else -> false
}

// The top card

/** The session's logic runs: its available checks are current (else the last known, greyed). */
fun logicRunning(s: Summary?): Boolean = s?.logic?.status == LogicStatus.RUNNING

/**
 * The top card's lines under its heading while a session is shown: its seed, Archipelago's version and its hint mode;
 * "Connecting…" until its summary is there.
 */
fun heroMeta(t: Texts, s: Summary?): List<String> = s?.let {
  listOfNotNull(
    it.seedName?.let(t.frame::seed),
    it.serverVersion?.let(t.frame::archipelago),
    t.frame.hintMode(it.hintSettings.pointHints, it.hintSettings.costPercent, it.hintSettings.autoHints),
  )
}.orEmpty().ifEmpty { listOf(t.frame.connecting) }

/**
 * A pill of the top card, as tall as its buttons: [text], what it means as its [tip] (`null`: none), after a dot in
 * [dot] (a colour's name) or, [working], an arc going round.
 */
data class HeroPill(val text: String, val tip: String? = null, val dot: String? = null, val working: Boolean = false)

/**
 * The top card's pills for [s] (not finished): its spoiler log still being completed, the game server's state (the
 * stream [streamOpen] or reconnecting, live, asleep, offline), and its logic's.
 */
fun heroPills(t: Texts, s: Summary, streamOpen: Boolean): List<HeroPill> {
  if (s.finishedAt != null) return emptyList()
  val d = t.dashboard
  val live = streamOpen && s.connected
  val state = when {
    !streamOpen -> d.pillReconnecting
    s.connected -> d.pillLive
    s.serverAsleep -> d.pillAsleep
    else -> d.pillOffline
  }
  return listOfNotNull(
    HeroPill(t.frame.spoilerCompleting, t.frame.spoilerCompletingTip, working = true).takeIf { s.spoilerCompleting },
    HeroPill(d.statusPill(d.gameServer, state), dot = if (live) "liveDot" else "offlineDot"),
    s.logic?.let { logic ->
      HeroPill(
        d.statusPill(d.logic, d.logicShort(logic.status)), d.logicTip(logic.status),
        dot = when (logic.status) {
          LogicStatus.STARTING -> null
          LogicStatus.RUNNING -> "liveDot"
          LogicStatus.STOPPED -> "offlineDot"
          LogicStatus.FAILED -> "trap"
        },
        working = logic.status == LogicStatus.STARTING,
      )
    },
  )
}

/** The top card's progress: `30.0%` and what it is of (`of 200 checks done`), the bar's [fraction]. */
data class HeroProgress(val percent: String, val checks: String, val fraction: Double)

fun heroProgress(t: Texts, s: Summary): HeroProgress = HeroProgress(
  "${t.decimal(s.totals.percent)}%",
  t.frame.ofChecksDone(t.number(s.totals.checked), t.number(s.totals.total)),
  (s.totals.percent / 100).coerceIn(0.0, 1.0),
)

// Under the top card

/**
 * The notices under the top card while the session runs: its game server sleeps, else why the tracker can't follow
 * it; a Session-Manager of it can't act for now.
 */
fun dashboardNotices(t: Texts, s: Summary): List<String> = listOfNotNull(
  when {
    s.finishedAt != null -> null
    s.serverAsleep -> t.dashboard.serverAsleep
    !s.connected && s.error != null -> t.problems.trackerError(s.errorRefused, s.error)
    else -> null
  },
  t.dashboard.managerUnavailable.takeIf { s.managerUnavailable },
)

/**
 * The finish banner (the old app's `FinishBanner`): [finished] (its spoiler log can be read), or ending by itself soon,
 * [title] and [line] (the countdown in `m:ss` at [now]), in [color] (a colour's name); [endable]: who may end it now
 * or cancel that ([admin]: an Administrator, or a Session-Manager of it).
 */
data class FinishView(
  val finished: Boolean,
  val title: String,
  val line: String,
  val color: String,
  val endable: Boolean,
)

/** [s]'s finish banner at [now]; `null`: it neither finishes nor is finished. */
fun finishView(t: Texts, s: Summary, now: Long, admin: Boolean, date: (Long) -> String): FinishView? {
  val f = t.finish
  val finishedAt = s.finishedAt
  if (finishedAt != null) {
    val ended = allChecked(s.totals.checked, s.totals.total)
    return FinishView(true, if (ended) f.ended else f.paused, f.finishedAt(ended, date(finishedAt)), "ok", false)
  }
  val finishesAt = s.finishesAt ?: return null
  val left = ((finishesAt - now) / 1000).coerceAtLeast(0)
  return FinishView(
    false, f.everySlotDone, f.endsIn("${left / 60}:${(left % 60).toString().padStart(2, '0')}"), "key", admin,
  )
}

/** Every one of [total] is checked: a session, a slot or a person is complete (by the counts, not a percentage). */
fun allChecked(checked: Int, total: Int): Boolean = total > 0 && checked >= total

// Your connection

/** A server's address in its parts: its host, its port (443 for `wss`), as a `wss://` (or its own `ws://`) address. */
data class ServerParts(val host: String, val port: String, val wss: String)

/**
 * [server] (`host:port`, or a local address with its scheme and path: `ws://localhost:38281/<id>`) in its parts, as
 * the server's copy menu offers them.
 */
fun serverParts(server: String): ServerParts {
  val scheme = server.substringBefore("://", "").takeIf { "://" in server }
  val rest = server.substringAfter("://")
  val hostPort = rest.substringBefore('/')
  val host = hostPort.substringBefore(':')
  val port = hostPort.substringAfter(':', "").ifEmpty { if (scheme == "ws") "80" else "443" }
  return ServerParts(host, port, if (scheme != null) server else "wss://$server")
}

/** What the server's copy menu offers: as shown, its host, its port, as a `wss://` address; each its label and text. */
fun serverCopies(t: Texts, server: String): List<Pair<String, String>> {
  val c = t.connection
  val parts = serverParts(server)
  return listOf(c.copyAsShown to server, c.copyHost to parts.host, c.copyPort to parts.port, c.copyWss to parts.wss)
}

/**
 * The slot *Your connection* shows of [slots]: the one [picked], else the one played last (online now first), a hosted
 * one only if there is nothing else; `null`: none.
 */
fun connectionSlot(slots: List<MySlot>, players: List<PlayerSummary>, picked: String?): MySlot? {
  slots.firstOrNull { it.name == picked }?.let { return it }
  val worlds = players.associateBy { it.name }
  return slots.filter { !it.hosted }.ifEmpty { slots }.maxByOrNull { slot ->
    val world = worlds[slot.name]
    when {
      world == null -> -1
      world.online -> Long.MAX_VALUE
      else -> world.lastActivity ?: 0
    }
  }
}

/** *Your connection*'s role pill: a watcher's, support's, a Session-Manager's; `null`: none (a player). */
fun connectionRole(t: Texts, role: SessionRole?): PillView? = when (role) {
  SessionRole.WATCHER -> PillView(t.connection.watching, "muted")
  SessionRole.SUPPORT -> PillView(t.connection.support, "useful")
  SessionRole.MANAGER -> PillView(t.connection.sessionManager, "accent")
  else -> null
}

/**
 * What *Your connection* says in place of a slot ([mine]: the user plays in the session; [slot] the one shown): to
 * someone who doesn't play (without a hosted slot, which a Session-Manager still gets), or before the slots are known;
 * `null`: a slot shows.
 */
fun connectionNote(t: Texts, mine: Boolean, role: SessionRole?, slots: List<MySlot>, slot: MySlot?): String? {
  val c = t.connection
  return when {
    !mine && slots.none { it.hosted } -> when (role) {
      SessionRole.WATCHER -> c.watcherNote
      SessionRole.SUPPORT -> c.supportNote
      else -> c.notPlaying
    }
    slot == null -> c.slotsAppear
    else -> null
  }
}

/**
 * How a slot shows in *Your connection*: its [note] (still locked: in the warning's colour, [warn]; hosted: for its
 * players or its Session-Managers), its name and password ([fields]), and its files ([files]: their part shows).
 */
data class SlotPart(val note: String?, val warn: Boolean, val fields: Boolean, val files: Boolean)

fun slotPart(t: Texts, slot: MySlot, mine: Boolean): SlotPart {
  val c = t.connection
  val note = when {
    slot.locked -> c.lockedNote
    slot.hosted -> if (slot.password.isEmpty()) c.hostedNote else c.hostedManagerNote
    else -> null
  }
  return SlotPart(
    note, warn = slot.locked,
    fields = !slot.locked && (!slot.hosted || slot.password.isNotEmpty()),
    // The slot's files belong to it; a locked slot's wait for its key, like its password
    files = (mine || slot.hosted) && !slot.locked,
  )
}

/** [name] is `.` or `..`: as a path's segment the browser resolves it (encoded too), so it can't be asked for. */
fun dotSegment(name: String): Boolean = name == "." || name == ".."

/** The API path to download one of session [id]'s slot files; a name that is a [dotSegment] can't be asked for so. */
fun slotFilePath(id: String, name: String): String = "api/sessions/${id.pathSegment()}/files/${name.pathSegment()}"

/** A row of the bridge's downloads: its system's name and its builds (each its name and file), x86 first. */
data class BridgeRow(val system: String, val builds: List<Pair<String, String>>)

/** The bridge's downloads by system (Windows, macOS, Linux), each with its architectures; systems without none. */
fun bridgeRows(downloads: List<BridgeDownload>): List<BridgeRow> = BRIDGE_SYSTEMS.mapNotNull { os ->
  downloads.filter { it.os == os }.sortedBy { it.arch != "amd64" }.takeIf { it.isNotEmpty() }?.let { builds ->
    BridgeRow(systemName(os), builds.map { archName(it.os, it.arch) to it.file })
  }
}

/** What to check a download by: its checksums, and (if this build was signed) their signature and its key. */
fun bridgeChecks(t: Texts, signed: Boolean): List<Pair<String, String>> = listOfNotNull(
  t.connection.checksums to "SHA256SUMS",
  (t.connection.signature to "SHA256SUMS.sig").takeIf { signed },
  (t.connection.signingKey to "signing-key.pub").takeIf { signed },
)

/** The bridge's ⓘ: what it is, what it does, how to use it, then starting it on each system; each title and text. */
fun bridgeTip(t: Texts): List<Pair<String, String>> {
  val c = t.connection
  return listOf(
    c.bridgeWhatTitle to c.bridgeWhat,
    c.bridgeDoesTitle to c.bridgeDoes,
    c.bridgeHowTitle to c.bridgeHow,
    "Windows" to c.bridgeWindows,
    "macOS" to c.bridgeMacos,
    "Linux" to c.bridgeLinux,
  )
}

/** A download's system, the same in every language. */
private val BRIDGE_SYSTEMS = listOf("windows", "macos", "linux")

private fun systemName(os: String) = when (os) {
  "windows" -> "Windows"
  "macos" -> "macOS"
  else -> "Linux"
}

/** macOS by what Apple calls its processors; the others by their architecture. */
private fun archName(os: String, arch: String) = when {
  os == "macos" -> if (arch == "arm64") "Apple Silicon" else "Intel"
  arch == "arm64" -> "ARM64"
  else -> "x86_64"
}
