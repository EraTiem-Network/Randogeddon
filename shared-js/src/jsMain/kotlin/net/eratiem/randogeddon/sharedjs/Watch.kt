@file:JsExport

package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.KSerializer
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.CheckRange
import net.eratiem.randogeddon.shared.ConnectionSession
import net.eratiem.randogeddon.shared.EventRange
import net.eratiem.randogeddon.shared.FeedEvent
import net.eratiem.randogeddon.shared.FeedKind
import net.eratiem.randogeddon.shared.HintView
import net.eratiem.randogeddon.shared.KeyNames
import net.eratiem.randogeddon.shared.PersonSummary
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.PlayerSummary
import net.eratiem.randogeddon.shared.ReceivedItemRange
import net.eratiem.randogeddon.shared.ReceivedItemView
import net.eratiem.randogeddon.shared.SentItemRange
import net.eratiem.randogeddon.shared.SentItemView
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.i18n.duration
import net.eratiem.randogeddon.shared.web.Route
import net.eratiem.randogeddon.shared.web.countsByPack
import net.eratiem.randogeddon.shared.web.feedSlot
import net.eratiem.randogeddon.shared.web.gameInitials
import net.eratiem.randogeddon.shared.web.pathSegment
import net.eratiem.randogeddon.shared.web.replaces
import net.eratiem.randogeddon.shared.web.shownAvailable
import net.eratiem.randogeddon.shared.web.dashboard.BarsView
import net.eratiem.randogeddon.shared.web.dashboard.FactView
import net.eratiem.randogeddon.shared.web.dashboard.FeedLineView
import net.eratiem.randogeddon.shared.web.dashboard.HintState
import net.eratiem.randogeddon.shared.web.dashboard.PeopleSort
import net.eratiem.randogeddon.shared.web.dashboard.PillView
import net.eratiem.randogeddon.shared.web.dashboard.Progress
import net.eratiem.randogeddon.shared.web.dashboard.StatTile
import net.eratiem.randogeddon.shared.web.dashboard.TextPart
import net.eratiem.randogeddon.shared.web.dashboard.connectionLine
import net.eratiem.randogeddon.shared.web.dashboard.connectionTime
import net.eratiem.randogeddon.shared.web.dashboard.finishablePill
import net.eratiem.randogeddon.shared.web.dashboard.hintItemColor
import net.eratiem.randogeddon.shared.web.dashboard.hintItemLine
import net.eratiem.randogeddon.shared.web.dashboard.hintSomewhere
import net.eratiem.randogeddon.shared.web.dashboard.hintStatus
import net.eratiem.randogeddon.shared.web.dashboard.hintWhere
import net.eratiem.randogeddon.shared.web.dashboard.hintWhereFor
import net.eratiem.randogeddon.shared.web.dashboard.itemColor
import net.eratiem.randogeddon.shared.web.dashboard.label
import net.eratiem.randogeddon.shared.web.dashboard.lockText
import net.eratiem.randogeddon.shared.web.dashboard.openHintsOf
import net.eratiem.randogeddon.shared.web.dashboard.percentOf
import net.eratiem.randogeddon.shared.web.dashboard.personFacts
import net.eratiem.randogeddon.shared.web.dashboard.personPills
import net.eratiem.randogeddon.shared.web.dashboard.personWorlds
import net.eratiem.randogeddon.shared.web.dashboard.playTime
import net.eratiem.randogeddon.shared.web.dashboard.playerFacts
import net.eratiem.randogeddon.shared.web.dashboard.progressPills
import net.eratiem.randogeddon.shared.web.dashboard.shortSlotName
import net.eratiem.randogeddon.shared.web.dashboard.slotChanges
import net.eratiem.randogeddon.shared.web.dashboard.sortedPeople
import net.eratiem.randogeddon.shared.web.dashboard.statusPill
import net.eratiem.randogeddon.shared.web.dashboard.worldPills
import net.eratiem.randogeddon.shared.web.dashboard.bars as barsOf
import net.eratiem.randogeddon.shared.web.dashboard.feedLine as feedLineOf
import net.eratiem.randogeddon.shared.web.dashboard.gridColumns as gridColumnsOf
import net.eratiem.randogeddon.shared.web.dashboard.hintBubble as hintBubbleOf
import net.eratiem.randogeddon.shared.web.dashboard.hintWorlds as hintWorldsOf
import net.eratiem.randogeddon.shared.web.dashboard.hintsShown as hintsShownOf
import net.eratiem.randogeddon.shared.web.dashboard.hue as hueOf
import net.eratiem.randogeddon.shared.web.dashboard.liveEvents as liveEventsOf
import net.eratiem.randogeddon.shared.web.dashboard.logicRunning as logicRunningOf
import net.eratiem.randogeddon.shared.web.dashboard.masonry as masonryOf
import net.eratiem.randogeddon.shared.web.dashboard.masonryColumns as masonryColumnsOf
import net.eratiem.randogeddon.shared.web.dashboard.newestEvent as newestEventOf
import net.eratiem.randogeddon.shared.web.dashboard.showHints as showHintsOf
import net.eratiem.randogeddon.shared.web.dashboard.stateTime as stateTimeOf
import net.eratiem.randogeddon.shared.web.dashboard.statTiles as statTilesOf
import net.eratiem.randogeddon.shared.web.rangePath as rangePathOf
import net.eratiem.randogeddon.shared.web.retryDelay as retryDelayOf

/*
 * The share link's page (`#/watch/<token>`): the session's summary and a slot's detail decoded here, by ApiJson as
 * the old web app does (its defaults where the JSON leaves a value out, unknown keys passed by), and what the page
 * shows worked out here from them (shared's web/dashboard/), so the web app only draws it. Times are epoch
 * milliseconds as numbers; colours CSS values of themes.css' (`var(--c-ok)`), icons by their names in the web app's
 * icon set (`FLAG`).
 */

/** A colour of the palette by its name in ThemeColors (`brandStart`), as CSS. */
private fun css(color: String): String = "var(${cssVariable(color)})"

/** A name's hue as CSS (`var(--c-hue-3)`). */
private fun hueCss(name: String): String = "var(--c-hue-${hueOf(name)})"

/** [json] decoded with ApiJson; `null`: it isn't one. */
private fun <T> decode(serializer: KSerializer<T>, json: String): T? =
  runCatching { ApiJson.decodeFromString(serializer, json) }.getOrNull()

// The plain views

/** A choice of a dropdown: its value and what it says. */
class OptionJs internal constructor(val value: String, val label: String)

/** A pill; see shared's `PillView`. [color] as CSS. */
class PillJs internal constructor(p: PillView) {
  val text: String = p.text
  val color: String = css(p.color)
  val icon: String? = p.icon
  val tip: String? = p.tip
  val mark: String? = p.mark
  /** The logic's warning: framed, its sign first, its tip wide. */
  val warning: Boolean = p.warning
}

private fun pillsOf(list: List<PillView>): Array<PillJs> = list.map(::PillJs).toTypedArray()

/** The two bars of a slot (or several): the checks, and the progression checks (`null`: not known, no bar). */
class BarsJs internal constructor(b: BarsView) {
  val checks: Double = b.checks
  val checksValue: String = b.checksValue
  val progression: Double? = b.progression
  val progressionValue: String = b.progressionValue
}

/** A fact of a panel: its label above its value (in [color], CSS). */
class FactJs internal constructor(f: FactView) {
  val label: String = f.label
  val value: String = f.value
  val color: String = css(f.color)
}

/** A part of a line: [text] in [weight] (400, 600, 700), [color] (CSS; `null`: the line's), maybe in italics. */
class PartJs internal constructor(p: TextPart) {
  val text: String = p.text
  val weight: Int = p.style?.weight ?: 400
  val color: String? = p.style?.color?.let(::css)
  val italic: Boolean = p.style?.italic ?: false
}

private fun partsOf(list: List<TextPart>): Array<PartJs> = list.map(::PartJs).toTypedArray()

// The summary

/** A slot by its number and name (the filters' choices). */
class SlotJs internal constructor(val slot: Int, val name: String, val game: String)

/** A session's summary (`…/state`, the stream's `state`). */
class SummaryJs internal constructor(internal val s: Summary) {
  /** What the page calls it: its ID, else its title. */
  val name: String = s.sessionId ?: s.title
  val sessionId: String? = s.sessionId
  /** The tracker follows the game server. */
  val connected: Boolean = s.connected
  val finished: Boolean = s.finishedAt != null
  /** When the session ends by itself, every slot done (ms); `null`: it doesn't (yet). */
  val finishesAt: Double? = s.finishesAt?.toDouble()
  /** Grows with every change (from 0 at each start of the tracker). */
  val version: Double = s.version.toDouble()
  val percent: Double = s.totals.percent
  val total: Int = s.totals.total
  /** Point hints are (or were) in play: the slot panel shows hint points then. */
  val pointHints: Boolean = s.hintSettings.pointHints
  /** The hints are shown (a hint system is in play, or there are some). */
  val showHints: Boolean = showHintsOf(s)
  val hintsOpen: Int = s.hints.count { !it.found }
  val hintsTotal: Int = s.hints.size
  /** The people, by name, as the summary has them. */
  val people: Array<String> = s.people.map { it.name }.toTypedArray()
  /** The slots, as the summary has them. */
  val players: Array<SlotJs> = s.players.map { SlotJs(it.slot, it.name, it.game) }.toTypedArray()

  /** Its logic runs: the available counts are current (else greyed, the last known). */
  val logicRunning: Boolean = logicRunningOf(s)

  /** Whether this summary is shown instead of [previous] (shared's `Summary.replaces`). */
  fun replaces(previous: SummaryJs?): Boolean = s.replaces(previous?.s)

  /**
   * Whether *Your connection* is loaded again for this summary after [previous]: the seed got its slots, or the session
   * finished (the slots' passwords and files change with it). Not for the first one: it is loaded beside it.
   */
  fun reloadsConnection(previous: SummaryJs?): Boolean = previous != null &&
    (s.players.size != previous.s.players.size || s.finishedAt != previous.s.finishedAt)

  /** Whether [slot]'s own numbers are the same in [other] as here: its detail needn't be loaded anew. */
  fun sameSlot(other: SummaryJs?, slot: Int): Boolean =
    other != null && other.s.slotChanges(slot) == s.slotChanges(slot)

  /** The newest event's ID; `null`: none yet. */
  val newestEvent: Double? = newestEventOf(s)?.toDouble()
}

/** [json] as a summary; `null`: it isn't one. */
fun decodeSummary(json: String): SummaryJs? = decode(Summary.serializer(), json)?.let(::SummaryJs)

/**
 * How long (ms) the share link's page waits before its [failures]th attempt in a row to follow the stream again: 2 s,
 * 4 s, 8 s … up to 30 s, and up to 1 s more by chance.
 */
fun retryDelay(failures: Int): Double = retryDelayOf(failures).toDouble()

/** [text] as one segment of a request's path: everything but ASCII letters, digits, `-`, `_` and `~` encoded. */
fun pathSegment(text: String): String = text.pathSegment()

/** The request of a range of a long list ([path], a range route), from [from], at most [count], [q] searched. */
fun rangePath(path: String, from: Int, count: Int, q: String): String = rangePathOf(path, from, count, q)

/** The share link's token of the page's [hash] (`#/watch/<token>`); `null`: no share link, or not a token. */
fun watchToken(hash: String): String? = (Route.parse(hash) as? Route.Watch)?.token

/** A name's hue as CSS (an avatar's, a game chip's): the same for the same name, for everyone. */
fun hue(name: String): String = hueCss(name)

/** A game's initials, as its chip shows them without an icon ("HK"). */
fun initials(game: String): String = gameInitials(game)

// The overview

/** A tile of the Overview; see shared's `StatTile`. */
class TileJs internal constructor(tile: StatTile) {
  val label: String = tile.label
  val value: String = tile.value
  val sub: String = tile.sub
  val color: String = css(tile.color)
  val icon: String = tile.icon
  val tip: String? = tile.tip
  val pills: Array<PillJs> = pillsOf(tile.pills)
}

/** The Overview's tiles of [s] at [now]. */
fun statTiles(s: SummaryJs, t: TextsJs, now: Double): Array<TileJs> =
  statTilesOf(s.s, t.texts, now.toLong()) { t.date(it.toDouble()) }.map(::TileJs).toTypedArray()

/** How many columns a grid of [count] cells has in [width] (cells at least [minWidth], [gap] apart). */
fun gridColumns(count: Int, width: Double, minWidth: Double, gap: Double, balanced: Boolean): Int =
  gridColumnsOf(count, width, minWidth, gap, balanced)

/** Where the cells of a masonry go: each one's column and top, and the height of the whole. */
class MasonryJs internal constructor(val columns: Array<Int>, val tops: Array<Double>, val height: Double)

/** How many columns a masonry of cells at least [minWidth] wide has in [width] ([gap] apart). */
fun masonryColumns(width: Int, minWidth: Int, gap: Int): Int = masonryColumnsOf(width, minWidth, gap)

/** The cells of [heights] in a masonry of [columns]: each into the shortest column so far. */
fun masonry(heights: Array<Double>, columns: Int, gap: Double): MasonryJs {
  val (placed, height) = masonryOf(heights.toList(), columns, gap)
  return MasonryJs(placed.map { it.first }.toTypedArray(), placed.map { it.second }.toTypedArray(), height)
}

// The people

/** A locked slot's badge: a key once its key was found (else a lock), and what it means. */
class LockJs internal constructor(val unlocked: Boolean, val text: String)

/** A slot's row in a person's card on the dashboard. */
class WorldRowJs internal constructor(
  w: PlayerSummary,
  t: TextsJs,
  now: Long,
  hintsByPoints: Boolean,
  logicRunning: Boolean,
) {
  val slot: Int = w.slot
  val game: String = w.game
  val initials: String = gameInitials(w.game)
  /** Its chip's colour: the game's hue, the locked colour while locked. */
  val hue: String = if (w.status == PlayerStatus.LOCKED) css("locked") else hueCss(w.game)
  val locked: Boolean = w.status == PlayerStatus.LOCKED
  val lock: LockJs? = w.lock?.let { LockJs(it.unlocked, lockText(t.texts, it, now)) }
  /** The hints it can buy with its points; `null`: none. */
  val hintBubble: String? = hintBubbleOf(t.texts, w, hintsByPoints)
  val finishable: PillJs? = finishablePill(w, t.texts, logicRunning)?.let(::PillJs)
  /** Its state; `null` while locked (the badge says it). */
  val status: PillJs? = if (w.status == PlayerStatus.LOCKED) null else PillJs(statusPill(w, t.texts, flag = true))
  val slotName: String = t.texts.dashboard.slot(shortSlotName(w.name, w.person))
  val stateTime: String? = stateTimeOf(t.texts, w, now)
  /** More than one game client on it (played together, or a second device). */
  val connections: String? = w.connections.takeIf { it > 1 }?.let { t.texts.dashboard.connections(it) }
  val pills: Array<PillJs> = pillsOf(worldPills(w, t.texts, now, logicRunning))
  val bars: BarsJs = BarsJs(barsOf(Progress.of(w), t.texts))
}

/** A person's card on the dashboard: their name, state and numbers, then their slots. */
class PersonCardJs internal constructor(
  person: PersonSummary,
  worlds: List<PlayerSummary>,
  t: TextsJs,
  now: Long,
  hintsByPoints: Boolean,
  logicRunning: Boolean,
) {
  val name: String = person.name
  /** Their name as shown: marked where their account is deleted. */
  val shownName: String = if (person.deleted) t.texts.dashboard.deleted(person.name) else person.name
  /** Their account's ID as the name's tip; `null`: a session from before accounts. */
  val accountTip: String? = person.userId?.let { t.texts.dashboard.account(it, person.deleted) }
  val deleted: Boolean = person.deleted
  val online: Boolean = person.online
  val hue: String = hueCss(person.name)
  val initial: String = person.name.take(1).uppercase()
  val percent: String = "${t.texts.decimal(person.percent)}%"
  val pills: Array<PillJs> = pillsOf(personPills(person, worlds, t.texts, now, logicRunning))
  val bars: BarsJs = BarsJs(barsOf(Progress.sum(worlds), t.texts))
  val worlds: Array<WorldRowJs> = worlds.map { WorldRowJs(it, t, now, hintsByPoints, logicRunning) }.toTypedArray()
}

/**
 * The people of [s] in [sort]'s order (`PLAYER`, `PROGRESS`, `ACTIVITY`), each with their slots. [logicRunning]:
 * whether the available counts are current (else greyed, the last known).
 */
fun peopleCards(s: SummaryJs, t: TextsJs, now: Double, sort: String, logicRunning: Boolean): Array<PersonCardJs> {
  val order = PeopleSort.entries.firstOrNull { it.name == sort } ?: PeopleSort.PLAYER
  return sortedPeople(s.s, order).map { (person, worlds) ->
    PersonCardJs(person, worlds, t, now.toLong(), s.s.hintSettings.pointHints, logicRunning)
  }.toTypedArray()
}

// The hints

/** The hints' states to filter by, the open ones first. */
fun hintStates(t: TextsJs): Array<OptionJs> =
  HintState.entries.map { OptionJs(it.name, it.label(t.texts.dashboard)) }.toTypedArray()

/** The slots the hints' slot filter offers: [person]'s (`null`: everyone's), by name. */
fun hintWorlds(s: SummaryJs, person: String?): Array<String> = hintWorldsOf(s.s, person).map { it.name }.toTypedArray()

/** A hint as the dashboard lists it. */
class HintRowJs internal constructor(h: HintView, t: TextsJs) {
  val receiver: String = h.receiverName
  val item: String = h.itemName
  /** A key's name (with the key's icon) in the key's colour, else in its kind's (CSS). */
  val key: Boolean = KeyNames.isKey(h.itemName)
  val itemColor: String = css(hintItemColor(h))
  /** Only the slot is named, no location: [somewhere] stands in its place. */
  val slotOnly: Boolean = h.slotOnly
  val location: String = h.locationName
  val somewhere: String = hintSomewhere(h, t.texts)
  /** The location's entrance (shown below it); empty: none. */
  val entrance: String = if (h.slotOnly) "" else h.entrance
  val finder: String = h.finderName
  val status: PillJs = PillJs(hintStatus(h, t.texts))
  /** In one line (a narrow page): whose item, then where it is. */
  val line: Array<PartJs> = partsOf(hintItemLine(h, t.texts))
  val where: String = hintWhere(h, t.texts)
}

/** The hints of [s] under the filters: [person], [world] (`null`: all) and the [state] (`OPEN`, …). */
fun hintRows(s: SummaryJs, t: TextsJs, person: String?, world: String?, state: String): Array<HintRowJs> {
  val shown = HintState.entries.firstOrNull { it.name == state } ?: HintState.OPEN
  return hintsShownOf(s.s, person, world, shown).map { HintRowJs(it, t) }.toTypedArray()
}

// The feed

/** An event of the feed. */
class FeedEventJs internal constructor(internal val e: FeedEvent) {
  val id: Double = e.id.toDouble()
  /** When, epoch milliseconds. */
  val ts: Double = e.ts.toDouble()
  /** The slot the line is about (its game's icon beside it); `null`: none. */
  val slot: Int? = feedSlot(e)
}

/** A line of the feed; see shared's `FeedLineView`. */
class FeedLineJs internal constructor(v: FeedLineView) {
  val color: String = css(v.color)
  /** Its mark's icon; `null`: a dot. */
  val icon: String? = v.icon
  /** On its colour's tint (a key found, a goal). */
  val highlight: Boolean = v.highlight
  val parts: Array<PartJs> = partsOf(v.parts)
  val cause: String? = v.cause
  val location: String? = v.location
}

/** The feed's line of [e]. */
fun feedLine(e: FeedEventJs, t: TextsJs): FeedLineJs = FeedLineJs(feedLineOf(e.e, t.texts))

/** The feed's filters of kinds: the route's `kind` and what it says. */
fun feedKinds(t: TextsJs): Array<OptionJs> =
  FeedKind.entries.map { OptionJs(it.key, it.label(t.texts.feed)) }.toTypedArray()

/**
 * The events of [s] newer than the event [after] that the feed's filters show ([slots]: `null` anyone's; [kind] the
 * route's key; [q] searched for), newest first: what comes in live on top of the list loaded by ranges.
 */
fun liveEvents(s: SummaryJs, after: Double, slots: Array<Int>?, kind: String, q: String): Array<FeedEventJs> =
  liveEventsOf(s.s, after.toLong(), slots?.toSet(), FeedKind.of(kind), q.trim()).map(::FeedEventJs).toTypedArray()

/** A range of the feed's events (`…/events`): [rows] from [from] of [total]. */
class EventRangeJs internal constructor(val total: Int, val from: Int, val rows: Array<FeedEventJs>)

fun decodeEventRange(json: String): EventRangeJs? = decode(EventRange.serializer(), json)?.let { r ->
  EventRangeJs(r.total, r.from, r.events.map(::FeedEventJs).toTypedArray())
}

// A person's panel

/** A slot in a person's panel. */
class PersonWorldJs internal constructor(w: PlayerSummary, t: TextsJs, now: Long, logicRunning: Boolean) {
  val slot: Int = w.slot
  val game: String = w.game
  val initials: String = gameInitials(w.game)
  val hue: String = if (w.status == PlayerStatus.LOCKED) css("locked") else hueCss(w.game)
  val locked: Boolean = w.status == PlayerStatus.LOCKED
  val finishable: PillJs? = finishablePill(w, t.texts, logicRunning)?.let(::PillJs)
  val status: PillJs = PillJs(statusPill(w, t.texts, flag = false))
  /** `12 / 340 · 2h 5m played · done 20:15`. */
  val line: String = t.texts.dialogs.slotLine(
    w.checked, w.total, t.texts.duration(playTime(w, now)), w.goalAt?.let { t.clock(it.toDouble()) },
  )
  val bars: BarsJs = BarsJs(barsOf(Progress.of(w), t.texts))
}

/** An open hint in a person's panel. */
class OpenHintJs internal constructor(h: HintView, t: TextsJs) {
  val item: String = h.itemName
  val key: Boolean = KeyNames.isKey(h.itemName)
  val itemColor: String = css(hintItemColor(h))
  val status: PillJs = PillJs(hintStatus(h, t.texts))
  val where: String = hintWhereFor(h, t.texts)
}

/** A person's panel: their numbers, their slots, their open hints. */
class PersonPanelJs internal constructor(
  s: Summary,
  person: PersonSummary,
  t: TextsJs,
  now: Long,
  logicRunning: Boolean,
) {
  private val worldList = personWorlds(s, person)
  val name: String = person.name
  val hue: String = hueCss(person.name)
  val initial: String = person.name.take(1).uppercase()
  val online: Boolean = person.online
  val line: String = t.texts.dialogs.personLine(worldList.size, person.checked, person.total, person.online)
  val percent: String = "${t.texts.decimal(person.percent)}%"
  val bars: BarsJs = BarsJs(barsOf(Progress.sum(worldList), t.texts))
  val pills: Array<PillJs> = pillsOf(progressPills(Progress.sum(worldList), t.texts, logicRunning))
  val facts: Array<FactJs> = personFacts(s, person, worldList, t.texts, now).map(::FactJs).toTypedArray()
  val worlds: Array<PersonWorldJs> = worldList.map { PersonWorldJs(it, t, now, logicRunning) }.toTypedArray()
  /** Their slots' numbers (the activity's range) and names (the connections' lines). */
  val slots: Array<Int> = worldList.map { it.slot }.toTypedArray()
  val slotNames: Array<String> = worldList.map { it.name }.toTypedArray()
  private val open = openHintsOf(s, worldList.map { it.name }.toSet())
  /** The open hints are listed: a hint system is in play, or there are some. */
  val showOpenHints: Boolean = s.hintSettings.enabled || open.isNotEmpty()
  val openHintsTitle: String = t.texts.dialogs.openHints(person.name, open.size)
  val openHints: Array<OpenHintJs> = open.map { OpenHintJs(it, t) }.toTypedArray()
}

/**
 * [name]'s panel in [s]; `null`: no such person (any more). [logicRunning]: whether the available counts are current
 * (the share link's page never learns otherwise: there it counts as running).
 */
fun personPanel(s: SummaryJs, name: String, t: TextsJs, now: Double, logicRunning: Boolean): PersonPanelJs? =
  s.s.people.firstOrNull { it.name == name }?.let { PersonPanelJs(s.s, it, t, now.toLong(), logicRunning) }

// A slot's panel

/** A connection of a game client: [world] (whose, in a person's log), when it [start]ed, [open] still, its line. */
class ConnectionJs internal constructor(c: ConnectionSession, val world: String, t: TextsJs, now: Long) {
  val start: Double = c.start.toDouble()
  val open: Boolean = c.end == null
  val line: String = connectionLine(c, t.texts) { t.clock(it.toDouble()) }
  val time: String = connectionTime(c, t.texts, now)
}

/** A slot's detail (`…/player/{slot}`). */
class PlayerDetailJs internal constructor(internal val d: PlayerDetail) {
  val slot: Int = d.slot
  val name: String = d.name
  val game: String = d.game
  val initials: String = gameInitials(d.game)
  val hue: String = hueCss(d.game)
  /** Its available checks are the pack's (by the slot's choice where both logics know them). */
  val byPack: Boolean = countsByPack(d)
  /** The pack's count is current (its PopTracker reports now). */
  val packLive: Boolean = d.availablePack == true
  /** Its available checks aren't known (and not the pack's). */
  val availableUnknown: Boolean = d.available == null && !countsByPack(d)
  /** Every location is checked. */
  val allDone: Boolean = d.missing.isEmpty()
  /** The banner's reason where its logic's rebuild doesn't fit the seed (empty: without why); `null`: it fits. */
  val logicMismatch: String? = d.logicMismatch
  private val listed = shownAvailable(d).toSet()
  /**
   * How many rows its lists have unfiltered (a filter's count is the server's, its range's total): its checks
   * available now (the pack's where its count is the pack's), the rest of its remaining checks, its items sent and
   * received.
   */
  val availableTotal: Int = listed.size
  val restTotal: Int = d.missing.count { it !in listed }
  val sentTotal: Int = d.sentItems.size
  val receivedTotal: Int = d.items.size
  /** Its connections so far. */
  val connectionCount: Int = d.sessions.size
  /** Which logic counts its available checks where both know them: `PACK` or `OURS`; `null`: nothing to choose. */
  val availableBy: String? = d.availableBy?.name
  /** This viewer may change [availableBy] (one who plays it, a Session-Manager, an Administrator; while it runs). */
  val availableByChangeable: Boolean = d.availableByChangeable

  /** Its connections, newest first. */
  fun connections(t: TextsJs, now: Double): Array<ConnectionJs> =
    d.sessions.asReversed().map { ConnectionJs(it, d.name, t, now.toLong()) }.toTypedArray()
}

fun decodePlayerDetail(json: String): PlayerDetailJs? = decode(PlayerDetail.serializer(), json)?.let(::PlayerDetailJs)

/** A slot's panel's head and numbers. */
class PlayerPanelJs internal constructor(
  d: PlayerDetail,
  world: PlayerSummary?,
  t: TextsJs,
  now: Long,
  pointHints: Boolean,
  logicRunning: Boolean,
) {
  val heading: String =
    t.texts.dialogs.slotHeading(d.game, d.checked, d.total, t.texts.decimal(percentOf(d.checked, d.total)))
  val bars: BarsJs = BarsJs(barsOf(Progress.of(d), t.texts))
  /** Its finishable pill (from its summary, where at hand), then its numbers. */
  val pills: Array<PillJs> = pillsOf(
    listOfNotNull(world?.let { finishablePill(it, t.texts, logicRunning) }) +
      progressPills(Progress.of(d), t.texts, logicRunning)
  )
  val facts: Array<FactJs> = playerFacts(d, t.texts, now, pointHints).map(::FactJs).toTypedArray()
}

/**
 * The panel of [detail]; [s]: the session's summary, for what the detail doesn't say (finishable, point hints);
 * [logicRunning] as for [personPanel].
 */
fun playerPanel(detail: PlayerDetailJs, s: SummaryJs?, t: TextsJs, now: Double, logicRunning: Boolean): PlayerPanelJs =
  PlayerPanelJs(
    detail.d, s?.s?.slotChanges(detail.slot), t, now.toLong(), s?.s?.hintSettings?.pointHints != false, logicRunning,
  )

/** A range of a slot's checks (`…/checks`). */
class CheckRangeJs internal constructor(val total: Int, val from: Int, val rows: Array<String>)

fun decodeCheckRange(json: String): CheckRangeJs? =
  decode(CheckRange.serializer(), json)?.let { CheckRangeJs(it.total, it.from, it.checks.toTypedArray()) }

/** An item a slot's location held or it received: the item in its kind's colour (CSS), whom to or from, where. */
class ItemJs internal constructor(val item: String, flags: Int, val who: String, val location: String) {
  val color: String = css(itemColor(flags))
}

/** A range of a slot's items (`…/items`, sent or received). */
class ItemRangeJs internal constructor(val total: Int, val from: Int, val rows: Array<ItemJs>)

/** A range of what a slot's locations held: each item, whom it went to, and where it was. */
fun decodeSentItemRange(json: String): ItemRangeJs? = decode(SentItemRange.serializer(), json)?.let { r ->
  ItemRangeJs(
    r.total, r.from, r.items.map { i: SentItemView -> ItemJs(i.item, i.flags, i.to, i.location) }.toTypedArray(),
  )
}

/** A range of what a slot received, newest first: each item, whom it came from, and where (empty: the server). */
fun decodeReceivedItemRange(json: String): ItemRangeJs? = decode(ReceivedItemRange.serializer(), json)?.let { r ->
  ItemRangeJs(
    r.total, r.from, r.items.map { i: ReceivedItemView -> ItemJs(i.item, i.flags, i.from, i.location) }.toTypedArray(),
  )
}
