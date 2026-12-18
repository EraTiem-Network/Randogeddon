@file:JsExport

package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.KSerializer
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AvailableBy
import net.eratiem.randogeddon.shared.AvailableByChoice
import net.eratiem.randogeddon.shared.BRIDGE_SIGNING_KEY_FINGERPRINT
import net.eratiem.randogeddon.shared.BridgeDownloads
import net.eratiem.randogeddon.shared.BridgeKey
import net.eratiem.randogeddon.shared.Connection
import net.eratiem.randogeddon.shared.MySlot
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.SlotFile
import net.eratiem.randogeddon.shared.SlotFiles
import net.eratiem.randogeddon.shared.i18n.fileSize
import net.eratiem.randogeddon.shared.web.Route
import net.eratiem.randogeddon.shared.web.hash
import net.eratiem.randogeddon.shared.web.dashboard.FeedPosition
import net.eratiem.randogeddon.shared.web.dashboard.HeroPill
import net.eratiem.randogeddon.shared.web.dashboard.MIN_SIDE_HEIGHT
import net.eratiem.randogeddon.shared.web.dashboard.bridgeChecks
import net.eratiem.randogeddon.shared.web.dashboard.bridgeRows
import net.eratiem.randogeddon.shared.web.dashboard.connectionNote
import net.eratiem.randogeddon.shared.web.dashboard.connectionRole
import net.eratiem.randogeddon.shared.web.dashboard.connectionSlot
import net.eratiem.randogeddon.shared.web.dashboard.dotSegment
import net.eratiem.randogeddon.shared.web.dashboard.label
import net.eratiem.randogeddon.shared.web.dashboard.serverCopies
import net.eratiem.randogeddon.shared.web.dashboard.shortSlotName
import net.eratiem.randogeddon.shared.web.dashboard.slotFilePath
import net.eratiem.randogeddon.shared.web.dashboard.slotPart
import net.eratiem.randogeddon.shared.web.dashboard.dashboardLayout as dashboardLayoutOf
import net.eratiem.randogeddon.shared.web.dashboard.dashboardNotices as dashboardNoticesOf
import net.eratiem.randogeddon.shared.web.dashboard.finishView as finishViewOf
import net.eratiem.randogeddon.shared.web.dashboard.heroMeta as heroMetaOf
import net.eratiem.randogeddon.shared.web.dashboard.heroPills as heroPillsOf
import net.eratiem.randogeddon.shared.web.dashboard.heroProgress as heroProgressOf
import net.eratiem.randogeddon.shared.web.gameInitials
import net.eratiem.randogeddon.shared.web.pathSegment
import kotlinx.serialization.builtins.ListSerializer
import net.eratiem.randogeddon.shared.GameIconRef
import net.eratiem.randogeddon.shared.web.gameIcons
import net.eratiem.randogeddon.shared.web.dashboard.feedAt
import net.eratiem.randogeddon.shared.web.dashboard.feedAtSetting as feedAtSettingOf
import net.eratiem.randogeddon.shared.web.dashboard.feedDocked as feedDockedOf
import net.eratiem.randogeddon.shared.web.dashboard.floatingFeedOn as floatingFeedOnOf
import net.eratiem.randogeddon.shared.web.dashboard.floatingPlace as floatingPlaceOf

/*
 * A session's dashboard for the logged-in user (`#/<id>`), around what the share link's page has (`Watch.kt`): the
 * top card's summary, the notices and the finish banner under it, *Your connection* with its slot, files and
 * Randogeddon Bridge, the feed's place and the dashboard's layout, and the slot's choice of the logic that counts its
 * available checks. The server's answers decoded and the requests' bodies encoded here by ApiJson, what the page shows
 * worked out here (shared's web/dashboard/Session.kt). Paths are the origin's (`/api/…`, `/downloads/…`).
 */

/** [json] decoded with ApiJson; `null`: it isn't one. */
private fun <T> decodeAnswer(serializer: KSerializer<T>, json: String): T? =
  runCatching { ApiJson.decodeFromString(serializer, json) }.getOrNull()

/** A colour of the palette by its name in ThemeColors, as CSS. */
private fun colour(name: String): String = "var(${cssVariable(name)})"

/** A link of a menu or a row of buttons: what it says and where it goes (or what it copies). */
class LinkJs internal constructor(val label: String, val target: String)

// The layout

/** The feed's places by their codes (`RIGHT`, `LEFT`, `BELOW`) and their names. */
fun feedPositions(t: TextsJs): Array<OptionJs> =
  FeedPosition.entries.map { OptionJs(it.name, it.label(t.texts.feed)) }.toTypedArray()

/** The feed's place of [code] (what this browser keeps in `ap-feed-position`); unknown: on the right. */
fun feedPosition(code: String?): String =
  (FeedPosition.entries.firstOrNull { it.name == code } ?: FeedPosition.RIGHT).name

/** See shared's `DashboardLayout`; widths in pixels, `connectionWidth` `null`: the whole width. */
class DashboardLayoutJs internal constructor(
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
) {
  /** The side feed is never shorter than this. */
  val minSideHeight: Double = MIN_SIDE_HEIGHT
}

/**
 * Where the dashboard's parts stand in a page [pageWidth] wide whose column is [contentWidth]: [mine], the user plays
 * in the session ([bridgeOpen]: the bridge is open in *Your connection*); the feed [feedVisible] at [position].
 */
fun dashboardLayout(
  pageWidth: Double,
  contentWidth: Double,
  mine: Boolean,
  bridgeOpen: Boolean,
  feedVisible: Boolean,
  position: String,
): DashboardLayoutJs {
  val l = dashboardLayoutOf(
    pageWidth, contentWidth, mine, bridgeOpen, feedVisible,
    FeedPosition.entries.firstOrNull { it.name == position } ?: FeedPosition.RIGHT,
  )
  return DashboardLayoutJs(
    l.statsBeside, l.connectionWidth, l.connectionTwoColumns, l.feedSide, l.feedFirst, l.feedWidth,
    l.feedAfterPeople, l.feedAtEnd, l.feedMaxHeight, l.feedPlaceable, l.hintsCompact,
  )
}

// The top card

/** A pill of the top card: its text and tip, after a dot in [dot] (CSS; `null`: none) or an arc going round. */
class HeroPillJs internal constructor(p: HeroPill) {
  val text: String = p.text
  val tip: String? = p.tip
  val dot: String? = p.dot?.let(::colour)
  val working: Boolean = p.working
}

/** The top card's session summary: the lines under its heading, its pills, its progress (number, words, bar). */
class HeroSummaryJs internal constructor(s: SummaryJs, t: TextsJs, streamOpen: Boolean) {
  val meta: Array<String> = heroMetaOf(t.texts, s.s).toTypedArray()
  val pills: Array<HeroPillJs> = heroPillsOf(t.texts, s.s, streamOpen).map(::HeroPillJs).toTypedArray()
  private val progress = heroProgressOf(t.texts, s.s)
  val percent: String = progress.percent
  val checks: String = progress.checks
  val fraction: Double = progress.fraction
}

/** The top card's summary of [s] (the stream [streamOpen] or reconnecting). */
fun heroSummary(s: SummaryJs, t: TextsJs, streamOpen: Boolean): HeroSummaryJs = HeroSummaryJs(s, t, streamOpen)

/** The top card's lines while a session is shown whose summary isn't there yet. */
fun heroConnecting(t: TextsJs): Array<String> = heroMetaOf(t.texts, null).toTypedArray()

// Under the top card

/** The notices under the top card: its game server sleeps, or the tracker can't follow it; a Session-Manager away. */
fun dashboardNotices(s: SummaryJs, t: TextsJs): Array<String> = dashboardNoticesOf(t.texts, s.s).toTypedArray()

/** The finish banner; see shared's `FinishView`. [color] as CSS. */
class FinishBannerJs internal constructor(
  val finished: Boolean,
  val title: String,
  val line: String,
  val color: String,
  val endable: Boolean,
)

/** [s]'s finish banner at [now] ([admin]: an Administrator or its Session-Manager); `null`: none. */
fun finishBanner(s: SummaryJs, t: TextsJs, now: Double, admin: Boolean): FinishBannerJs? =
  finishViewOf(t.texts, s.s, now.toLong(), admin) { t.date(it.toDouble()) }?.let {
    FinishBannerJs(it.finished, it.title, it.line, colour(it.color), it.endable)
  }

/** Where the finish banner's *Spoiler log* goes: session [id]'s spoiler log (from its dashboard). */
fun spoilerHash(id: String): String = Route.Spoiler(id, fromAdmin = false).hash

/** The request that ends session [id] now (`end`), or cancels its end (`cancel`). */
fun finishPath(id: String, action: String): String =
  "/api/sessions/${id.pathSegment()}/manage/finish" + if (action == "cancel") "/cancel" else ""

// Your connection

/** `GET /api/sessions/{id}/connection`: where game clients connect, the user's slots with their passwords. */
class SessionConnectionJs internal constructor(internal val c: Connection) {
  val server: String = c.server
  /** The slots' names (a choice is kept by its name). */
  val slots: Array<String> = c.slots.map { it.name }.toTypedArray()
}

fun decodeConnection(json: String): SessionConnectionJs? =
  decodeAnswer(Connection.serializer(), json)?.let(::SessionConnectionJs)

/** `GET /api/sessions/{id}/files`: the seed's files the user may download. */
class SlotFilesJs internal constructor(internal val files: List<SlotFile>) {
  val count: Int = files.size
}

fun decodeSlotFiles(json: String): SlotFilesJs? =
  decodeAnswer(SlotFiles.serializer(), json)?.let { SlotFilesJs(it.files) }

/** One of the slot's files: its name, its size, where it is downloaded (`null`: it can't be asked for by its name). */
class SlotFileJs internal constructor(val name: String, val size: String, val path: String?)

/**
 * The slot *Your connection* shows: its [name] (to copy), game, [password] (empty: none), its [note] (in the warning's
 * colour where [warn]), whether its name and password show ([fields]), and its files (`null`: no files' part).
 */
class ConnectionSlotJs internal constructor(slot: MySlot, t: TextsJs, mine: Boolean, all: List<SlotFile>, id: String) {
  private val part = slotPart(t.texts, slot, mine)
  val name: String = slot.name
  val game: String = slot.game
  val initials: String = gameInitials(slot.game)
  val hue: String = "var(--c-hue-${net.eratiem.randogeddon.shared.web.dashboard.hue(slot.game)})"
  val password: String = slot.password
  val note: String? = part.note
  val warn: Boolean = part.warn
  val fields: Boolean = part.fields
  val files: Array<SlotFileJs>? = if (!part.files) null else all.filter { it.slotName == slot.name }.map {
    SlotFileJs(it.name, t.texts.fileSize(it.size), if (dotSegment(it.name)) null else "/" + slotFilePath(id, it.name))
  }.toTypedArray()
}

/**
 * *Your connection* (the old app's `ConnectionSection`): its heading's line and role pill, the server and its copy
 * menu, then the note where no slot shows, the slots' choice (more than one: by their short names, their games below)
 * or the only one's game, and the slot shown; the bridge's part for who plays ([bridge]).
 */
class ConnectionCardJs internal constructor(
  t: TextsJs,
  name: String,
  connection: Connection?,
  files: List<SlotFile>,
  s: SummaryJs,
  mine: Boolean,
  role: SessionRole?,
  picked: String?,
  id: String,
) {
  private val slotList = connection?.slots.orEmpty()
  private val shown = connectionSlot(slotList, s.s.players, picked)
  val subtitle: String = t.texts.connection.loggedInAs(name)
  val role: PillJs? = connectionRole(t.texts, role)?.let(::PillJs)
  val server: String = connection?.server ?: "…"
  /** The server's copy menu: as shown, its host, its port, as a `wss://` address. */
  val copies: Array<LinkJs> =
    connection?.server?.let { serverCopies(t.texts, it) }.orEmpty().map { LinkJs(it.first, it.second) }.toTypedArray()
  val note: String? = connectionNote(t.texts, mine, role, slotList, shown)
  /** More than one slot: the choice of them (value: its name; label: its short name; detail: its game). */
  val choices: Array<SlotChoiceJs>? = if (note != null || slotList.size <= 1) null else
    slotList.map { SlotChoiceJs(it.name, shortSlotName(it.name, name), it.game) }.toTypedArray()
  val slot: ConnectionSlotJs? = shown?.takeIf { note == null }?.let { ConnectionSlotJs(it, t, mine, files, id) }
  val bridge: Boolean = mine
}

/** A slot in *Your connection*'s choice: [value] its name, [label] its short name, [detail] its game with its chip. */
class SlotChoiceJs internal constructor(val value: String, val label: String, val detail: String) {
  val initials: String = gameInitials(detail)
  val hue: String = "var(--c-hue-${net.eratiem.randogeddon.shared.web.dashboard.hue(detail)})"
}

/**
 * *Your connection* for [name] in session [id]: its [connection] and [files] (`null`: not had yet), [mine] (the user
 * plays in it), their [role] (`player`, `manager`, `support`, `watcher`; `null`: an Administrator without one), the
 * slot [picked] (`null`: the one played last).
 */
fun connectionCard(
  t: TextsJs,
  name: String,
  id: String,
  connection: SessionConnectionJs?,
  files: SlotFilesJs?,
  s: SummaryJs,
  mine: Boolean,
  role: String?,
  picked: String?,
): ConnectionCardJs = ConnectionCardJs(
  t, name, connection?.c, files?.files.orEmpty(), s, mine,
  SessionRole.entries.firstOrNull { it.code == role }, picked, id,
)

// Randogeddon Bridge

/** `GET /downloads/bridge`: what the dashboard offers of the bridge. */
class BridgeDownloadsJs internal constructor(internal val d: BridgeDownloads)

fun decodeBridgeDownloads(json: String): BridgeDownloadsJs? =
  decodeAnswer(BridgeDownloads.serializer(), json)?.let(::BridgeDownloadsJs)

/** A system's row of the bridge's downloads: its name and its builds (each its name and path). */
class BridgeRowJs internal constructor(val system: String, val builds: Array<LinkJs>)

/**
 * The bridge's downloads as *Your connection* shows them: their heading, a row per system, what to check them by,
 * the signing key's fingerprint from this build; [shown]: there are some.
 */
class BridgeViewJs internal constructor(d: BridgeDownloads, t: TextsJs) {
  val shown: Boolean = d.downloads.isNotEmpty()
  val heading: String = t.texts.connection.downloads(d.version.orEmpty())
  val rows: Array<BridgeRowJs> = bridgeRows(d.downloads).map { row ->
    BridgeRowJs(row.system, row.builds.map { LinkJs(it.first, BRIDGE_PATH + it.second) }.toTypedArray())
  }.toTypedArray()
  val checks: Array<LinkJs> = bridgeChecks(t.texts, d.signed).map { LinkJs(it.first, BRIDGE_PATH + it.second) }
    .toTypedArray()
  val fingerprint: String = BRIDGE_SIGNING_KEY_FINGERPRINT
}

private const val BRIDGE_PATH = "/downloads/bridge/"

fun bridgeView(d: BridgeDownloadsJs, t: TextsJs): BridgeViewJs = BridgeViewJs(d.d, t)

/** The bridge's ⓘ: what it is, does, how it is used, starting it on each system (name: its title; meaning: text). */
class TipPartJs internal constructor(val name: String, val meaning: String)

fun bridgeTip(t: TextsJs): Array<TipPartJs> =
  net.eratiem.randogeddon.shared.web.dashboard.bridgeTip(t.texts).map { TipPartJs(it.first, it.second) }.toTypedArray()

/** A new bridge key (`POST /api/account/bridge-keys`), shown once: the key, and until when it works. */
class NewBridgeKeyJs internal constructor(val key: String, private val expiresAt: Long) {
  fun line(t: TextsJs): String = t.texts.connection.keyMade(t.date(expiresAt.toDouble()))
}

fun decodeBridgeKey(json: String): NewBridgeKeyJs? =
  decodeAnswer(BridgeKey.serializer(), json)?.let { NewBridgeKeyJs(it.key, it.expiresAt) }

// A slot's panel

/** The body of `PUT …/player/{slot}/available-by`: [by] `PACK` or `OURS`. */
fun availableByBody(by: String): String = ApiJson.encodeToString(
  AvailableByChoice.serializer(),
  AvailableByChoice(AvailableBy.entries.firstOrNull { it.name == by } ?: AvailableBy.PACK),
)

// The pinned, floating feed

/** Where the floating feed is (px): its top left corner and its size; see shared's `floatingPlace`. */
class FloatingPlaceJs internal constructor(val x: Double, val y: Double, val width: Double, val height: Double)

/**
 * The floating feed in a window [windowWidth] by [windowHeight], [folded] to its head ([headHeight] high), moved to
 * [at] (`ap-feed-at` as kept, `null`: not moved: the bottom right).
 */
fun floatingPlace(
  windowWidth: Double,
  windowHeight: Double,
  folded: Boolean,
  headHeight: Double,
  at: String?,
): FloatingPlaceJs = floatingPlaceOf(windowWidth, windowHeight, folded, headHeight, feedAt(at)).let {
  FloatingPlaceJs(it.x, it.y, it.width, it.height)
}

/** [x], [y] as this browser keeps where the floating feed was moved to (`ap-feed-at`). */
fun feedAtSetting(x: Double, y: Double): String = feedAtSettingOf(x, y)

/** The feed shows in the dashboard's layout: shown and not pinned. */
fun feedDocked(visible: Boolean, pinned: Boolean): Boolean = feedDockedOf(visible, pinned)

/** The pinned feed floats over the page at [route] (the dashboard: unless the feed is hidden there). */
fun floatingFeedOn(route: RouteJs, visible: Boolean, pinned: Boolean): Boolean =
  floatingFeedOnOf(route.route, visible, pinned)

// The games' icons

/**
 * `GET /api/gameicons`: which games have an uploaded icon, and where (for those logged in; a share link's page keeps
 * the initials). The paths are the origin's: an icon's own is relative to the old app's page (`api/gameicons/…`).
 */
class GameIconsJs internal constructor(refs: List<GameIconRef>) {
  private val paths = gameIcons(refs)
  /** [game]'s icon; `null`: it has none. */
  fun path(game: String): String? = paths[game]?.let { if (it.startsWith("/") || "://" in it) it else "/$it" }
  val count: Int = paths.size
}

fun decodeGameIcons(json: String): GameIconsJs? =
  decodeAnswer(ListSerializer(GameIconRef.serializer()), json)?.let(::GameIconsJs)
