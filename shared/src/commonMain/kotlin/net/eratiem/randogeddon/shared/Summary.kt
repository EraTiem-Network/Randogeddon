package net.eratiem.randogeddon.shared

import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonNames

/** How far a session is: running (maybe about to end by itself), or finished, paused or ended (completed). */
@Serializable
enum class SessionStatus {
  @SerialName("live") LIVE,
  /** Every slot is done: it ends by itself soon. */
  @SerialName("finishing") FINISHING,
  /** Finished before it was complete; it can be reopened for a while. */
  @SerialName("paused") PAUSED,
  /** Finished complete (100 %). */
  @SerialName("ended") ENDED,
}

/** Everything the dashboard shows at once; sent by `GET /api/sessions/{id}/state` and on every change by `.../stream`. */
@Serializable
data class Summary(
  val title: String,
  /** The session's ID (see [SessionIds]). */
  val sessionId: String? = null,
  val connected: Boolean,
  /** Why the tracker can't follow the game server: what the connection said, as it is. */
  val error: String? = null,
  /** [error] came from the game server turning the tracker away (not from a broken connection). */
  val errorRefused: Boolean = false,
  /** Its game server sleeps (nobody played for a while): it starts when a player connects; no connection problem. */
  val serverAsleep: Boolean = false,
  /** Its spoiler log is still being completed after the seed (the playthrough, the paths): the top panel says so. */
  val spoilerCompleting: Boolean = false,
  /** Its spoiler log has its playthrough (the page's own tab, the hint's *next* copy); the log is there without. */
  val spoilerReady: Boolean = true,
  /**
   * Its logic, which counts the slots' available checks; `null`: it has none. While it isn't running, the counts are
   * the last known ones.
   */
  val logic: LogicProgress? = null,
  val seedName: String? = null,
  val serverVersion: String? = null,
  val generatorVersion: String? = null,
  val hintCost: Int? = null,
  /** Which hint systems are in play; the dashboard hides hints when neither is. */
  val hintSettings: HintSettings = HintSettings(),
  /**
   * When the tracker started following the session, epoch milliseconds: a new value with every start of the tracker.
   * [version] counts from it (from 0 again after a restart), so two summaries are ordered by their versions only when
   * their [startedAt] is the same; another [startedAt] is a new count, whatever its version.
   */
  val startedAt: Long,
  /**
   * How long the game server has run for this seed since its first start, without the times it was stopped. Counted
   * up to [sessionRunningSince]; while it runs, add `now - sessionRunningSince`.
   */
  val sessionTimeMs: Long = 0,
  /** Epoch milliseconds the count runs from while the game server runs; `null` while it is stopped. */
  val sessionRunningSince: Long? = null,
  /** Every slot is done: the session finishes by itself at this time (epoch ms), unless an admin cancels it. */
  val finishesAt: Long? = null,
  /** The session is finished (read-only from then on); epoch ms. */
  val finishedAt: Long? = null,
  /**
   * A Session-Manager of it can't log in for now (timed out or suspended by an Administrator) or is gone: its people
   * are told to turn to an Administrator for what a Session-Manager does.
   */
  val managerUnavailable: Boolean = false,
  /** When the session was made (epoch ms): the Overview shows its age. */
  val createdAt: Long? = null,
  /** Its release mode (`auto`, `goal`, …): with `auto`, a slot at its goal is released, so complete. */
  val releaseMode: String? = null,
  /** Increases with every change of the session state, from 0 at [startedAt]. */
  val version: Long,
  val totals: Totals,
  /** The people of `session.yaml` with their worlds; without that file, every world is its own person. */
  val people: List<PersonSummary> = emptyList(),
  /** Every world (slot) of the room, except the World Locks slot. */
  val players: List<PlayerSummary>,
  /** The most recent events, oldest first. */
  val events: List<FeedEvent>,
  val hints: List<HintView>,
)

@Serializable
data class Totals(
  val checked: Int,
  val total: Int,
  val percent: Double,
  /** Worlds (slots). */
  val players: Int,
  /** Worlds that are done: complete, at their goal or released ([PlayerStatus]). */
  val goals: Int,
  val online: Int,
  /** Worlds whose key has not been found yet. */
  val locked: Int = 0,
  /** Worlds that start locked (World Locks). */
  val lockable: Int = 0,
  /** Items sent so far (found at a location; no starting inventory), of them progression and traps. */
  val itemsSent: Int = 0,
  val progressionSent: Int = 0,
  val trapsSent: Int = 0,
  /** Deaths passed on by DeathLink, traps by TrapLink, over the whole session. */
  val deaths: Int = 0,
  val trapLinks: Int = 0,
)

/**
 * A stretch of time a game client was connected to a world. [implicit]: the tracker didn't see it join (it was
 * restarted meanwhile) but saw it play, so the real start may be earlier. [cut]: ended because the tracker stopped or
 * lost the server, not because the client left; if the world plays on soon after, the session simply continues.
 */
@Serializable
data class ConnectionSession(
  val start: Long,
  val end: Long? = null,
  val implicit: Boolean = false,
  val cut: Boolean = false,
)

@Serializable
data class HintSettings(
  /** Players buy hints with points from checking locations (`!hint`). */
  val pointHints: Boolean = true,
  /** Games create hints on their own (e.g. shops). */
  val autoHints: Boolean = true,
  /** A hint costs this % of a world's locations in points; 0 = free. */
  val costPercent: Int = 0,
  /** Points per checked location. */
  val checkPoints: Int = 1,
) {
  val enabled: Boolean get() = pointHints || autoHints
}

/** One person and their worlds. */
@Serializable
data class PersonSummary(
  /** The name the person has in this session (the one of then, once it is finished). */
  val name: String,
  /** Slots of [PlayerSummary.slot], by their names: always in the same order. */
  val slots: List<Int>,
  val checked: Int,
  val total: Int,
  val percent: Double,
  val goals: Int,
  val online: Boolean,
  val lastActivity: Long? = null,
  /** Sum of the worlds' finished sessions; add `now - onlineSince` of the online worlds. */
  val playTimeMs: Long = 0,
  /** Their account's UUID (tells two people of the same name apart); `null` for a session from before accounts. */
  val userId: String? = null,
  /** Their account is deleted; the session keeps the name. */
  val deleted: Boolean = false,
)

/**
 * A world's state, the first that applies: released (given up before its goal, or by hand after it), complete (every
 * location checked, also by the automatic release at the goal), goal (locations left), locked, online (a game client
 * connected now), idle (connected before and has checks), not started.
 */
@OptIn(ExperimentalSerializationApi::class)
@Serializable
enum class PlayerStatus {
  @SerialName("not_started") NOT_STARTED,
  @SerialName("idle") IDLE,
  /** Starts locked (World Locks) and its key has not been found yet. */
  @SerialName("locked") LOCKED,
  /** Was `playing` until 0.19.11 (an archive of before says so). */
  @SerialName("online") @JsonNames("playing") ONLINE,
  @SerialName("complete") COMPLETE,
  @SerialName("goal") GOAL,
  @SerialName("released") RELEASED;

  /** Done: complete, at its goal, or released. */
  val done: Boolean get() = this == COMPLETE || this == GOAL || this == RELEASED
}

@Serializable
data class PlayerSummary(
  val slot: Int,
  val name: String,
  val game: String,
  val checked: Int,
  val total: Int,
  val percent: Double,
  val status: PlayerStatus,
  /** A game client (not a tracker or text client) is connected to this slot. */
  val online: Boolean,
  /** How many game clients are connected to it now (several can be: a slot played together, a second device). */
  val connections: Int = 0,
  /** Epoch milliseconds of the last check, goal or join; `null` if nothing happened yet. */
  val lastActivity: Long? = null,
  val itemsReceived: Int,
  /** The items its checked locations held so far, for anyone (itself too): what its panel lists as sent. */
  val itemsSent: Int = 0,
  /**
   * Progression items it received from a location (its own world's too; not the starting inventory). How many are
   * meant for it in all isn't said: that would tell its players how much is still missing.
   */
  val progressionReceived: Int,
  /** Its own locations that hold a progression item (for anyone), and how many of them it checked. */
  val progressionChecks: Int? = null,
  val progressionChecked: Int = 0,
  /** Progression items found in its world for other slots so far (once it is scouted); no total, as above. */
  val sent: Int? = null,
  /**
   * Its unchecked locations its logic reaches with the items it has: the checks it can make now (the session's logic
   * counts them, see [Summary.logic]; where its game has a tracker pack in use, the pack's own logic, see
   * [availablePack], unless the slot's choice is the session's, see [PlayerDetail.availableBy]); `null`: not known.
   */
  val available: Int? = null,
  /**
   * Where [available] comes from (since 0.24.9). `null`: the session's logic alone (also where the slot's choice is
   * the session's logic, [PlayerDetail.availableBy], since 0.24.12). Otherwise the pack's own logic
   * (PopTracker, run for every slot whose game has a tracker pack in use while the game server is awake): a check
   * counts where the pack's level of its section is reachable (sequence break and inspect only don't), and a check the
   * pack has no section for, hides, or has no level for is counted by the session's logic. `true`: its PopTracker
   * reports now; `false`: the pack's last count (its PopTracker doesn't run now: the game server sleeps, it is starting
   * again, or the gateway didn't answer).
   */
  val availablePack: Boolean? = null,
  /**
   * Its goal is in reach with the items it has now (not with what it could still find in its own world), as its logic
   * said when last asked (the last known while it doesn't run); `null`: not known.
   */
  val finishable: Boolean? = null,
  /** The deaths it passed on by DeathLink, and the traps by TrapLink (what it sent, not what it got). */
  val deaths: Int = 0,
  val trapLinks: Int = 0,
  val hintPoints: Int? = null,
  /** Points one hint costs in this world (0 = free); `hintPoints / hintCost` hints can be bought now. */
  val hintCost: Int? = null,
  /** The person this world belongs to (`session.yaml`). */
  val person: String? = null,
  /** Time a game client was connected, in finished sessions; add `now - onlineSince` while online. */
  val playTimeMs: Long = 0,
  /** Start of the current session, while online. */
  val onlineSince: Long? = null,
  val firstCheckAt: Long? = null,
  val goalAt: Long? = null,
  /** When it was released (by hand, or automatically at its goal). */
  val releasedAt: Long? = null,
  /** Its newest check (a location it found an item at). */
  val lastCheckAt: Long? = null,
  /** When its last location was checked, while it is complete. */
  val completedAt: Long? = null,
  /** For worlds that start locked: the key and what is known about it. */
  val lock: LockInfo? = null,
  /**
   * Why its logic's rebuild doesn't fit the seed (the logic's own words, one line): its [available] checks and its map
   * may be wrong; `null`: it fits (or isn't known to differ). Only its Session-Managers, its support and Administrators
   * get the words: for everyone else (players, watchers, a share link) it is empty, a warning without its reason.
   */
  val logicMismatch: String? = null,
)

@Serializable
data class LockInfo(
  val key: String,
  val unlocked: Boolean,
  /** Who found the key. */
  val foundBy: String? = null,
  val foundAt: Long? = null,
  /** Where the key is, if someone hinted it: "Location (in Slot)" (for clients before 0.9.3). */
  val hintedAt: String? = null,
  /** The same in its parts: the location, and the slot it is in. */
  val hintLocation: String? = null,
  val hintSlot: String? = null,
  /** Its key's location was checked by the server (a cheat), not found by a player. */
  val byServer: Boolean = false,
)

@Serializable
enum class EventType {
  @SerialName("item") ITEM,
  @SerialName("hint") HINT,
  @SerialName("goal") GOAL,
  @SerialName("release") RELEASE,
  @SerialName("collect") COLLECT,
  @SerialName("join") JOIN,
  @SerialName("part") PART,
  @SerialName("chat") CHAT,
  @SerialName("countdown") COUNTDOWN,
  /** A world's key was found; [FeedEvent.slot] is the unlocked world, [FeedEvent.sender] who found it. */
  @SerialName("unlock") UNLOCK,
  /**
   * What a key hands out: the item at the Lockageddon slot's location that the game server checked once the key was
   * found. [FeedEvent.sender] is the Lockageddon slot (it is its location), [FeedEvent.receiver] who gets the item,
   * [FeedEvent.slot] and [FeedEvent.playerName] the world(s) of the key.
   */
  @SerialName("handout") HANDOUT,
  /** An admin cheated from the admin panel; [FeedEvent.message] says who and what. */
  @SerialName("cheat") CHEAT,
  /**
   * A link between games: a death or a trap passed on to every game linked ([FeedEvent.link]: `DeathLink` or
   * `TrapLink`). [FeedEvent.linkSource] is who it came from as their client says it, [FeedEvent.slot] their slot if
   * that is a slot's name, [FeedEvent.message] the death's cause or the trap's name, if said.
   */
  @SerialName("link") LINK,
}

/**
 * One entry of the live feed. Stored by the server with ids only; the `*Name` fields are filled in when it is sent, so
 * names that become known later (data package, aliases) are used for old events too.
 */
@Serializable
data class FeedEvent(
  val id: Long,
  /** Epoch milliseconds. */
  val ts: Long,
  val type: EventType,
  /** The player of goal, release, collect, join, part and chat events; 0 is the server. */
  val slot: Int? = null,
  /** The player in whose world an item was found. */
  val sender: Int? = null,
  val receiver: Int? = null,
  /** The player in whose world a hinted item is. */
  val finder: Int? = null,
  val item: Long? = null,
  val location: Long? = null,
  val flags: Int = 0,
  val found: Boolean = false,
  val cheat: Boolean = false,
  /** A chat line, a countdown; for a cheat the English sentence (for clients before 0.9.3, and events before it). */
  val message: String? = null,
  /** A cheat, in its parts: what was done, by whom (and in which role), to which slot, with what. */
  val cheatAction: CheatAction? = null,
  val cheatBy: String? = null,
  /** `administrator`, `manager` or `support`. */
  val cheatRole: String? = null,
  val cheatSlot: String? = null,
  val cheatValue: String? = null,
  /** A cheat for several items or locations (since 0.24.18): how many in all ([cheatValue] names the first few); else `null`. */
  val cheatCount: Int? = null,
  /** A link's tag (`DeathLink`, `TrapLink`) and who it came from, in their client's words. */
  val link: String? = null,
  val linkSource: String? = null,
  val playerName: String? = null,
  val senderName: String? = null,
  val receiverName: String? = null,
  val finderName: String? = null,
  val itemName: String? = null,
  val locationName: String? = null,
)

/**
 * One hint. [slotOnly]: a hint of the admin panel that names only the world the item is in ([HintDetail.SLOT]): no
 * [location] (0), [locationName] or [entrance] (empty); [found] once that copy's location is checked. A hint of
 * Archipelago's for the same copy later makes it an ordinary one.
 */
@Serializable
data class HintView(
  val receivingPlayer: Int,
  val findingPlayer: Int,
  val location: Long,
  val item: Long,
  val found: Boolean,
  val entrance: String = "",
  val itemFlags: Int = 0,
  val status: Int = 0,
  val finderName: String,
  val receiverName: String,
  val itemName: String,
  val locationName: String,
  val slotOnly: Boolean = false,
)

/** `GET /api/player/{slot}`: what one player received and what is left in their world. */
@Serializable
data class PlayerDetail(
  val slot: Int,
  val name: String,
  val game: String,
  val items: List<ReceivedItemView>,
  val missing: List<String>,
  val checked: Int,
  val total: Int,
  /** As [PlayerSummary.progressionReceived], the progression checks, sent, available, deaths and traps. */
  val progressionReceived: Int = 0,
  val progressionChecks: Int? = null,
  val progressionChecked: Int = 0,
  val sent: Int? = null,
  /**
   * The count shown: the pack's (with its own logic's where the pack doesn't judge) where [availablePack] isn't `null`,
   * else the session's logic's (also where the slot's choice is ours, [availableBy]).
   */
  val available: Int? = null,
  /**
   * Of its remaining locations, the ones the session's logic reaches now (the last known while it doesn't run): always
   * that logic's, also where [available] is the pack's (the maps' *Our logic*).
   */
  val availableLocations: List<String> = emptyList(),
  /** As [PlayerSummary.availablePack] (since 0.24.9): `null` where the session's logic counts, also by [availableBy]. */
  val availablePack: Boolean? = null,
  /**
   * The checks the pack's logic counts wherever the pack counts for the slot, whatever its choice ([availableBy]): of
   * its remaining locations, the ones the pack's logic reaches, and those it doesn't judge that the session's logic
   * reaches; sorted (live or the last known, as [availablePack] where it is the count). `null`: the pack doesn't count
   * for it (no pack, a lock game's slot, one still locked): the count is the session's logic's alone
   * ([availableLocations]).
   */
  val packAvailableLocations: List<String>? = null,
  /**
   * Which logic counts its available checks, where both know them (since 0.24.12): the pack counts for it
   * ([packAvailableLocations] not `null`) and the session's logic knows its count. The slot's own setting, kept on the
   * server, the same for everyone who sees it; [AvailableBy.PACK] unless changed. `null`: it hasn't both, there is
   * nothing to choose.
   */
  val availableBy: AvailableBy? = null,
  /**
   * This viewer may change [availableBy]: one who plays the slot, a Session-Manager of the session or an Administrator,
   * while the session runs (`PUT …/player/{slot}/available-by`). Never on a share link or in a finished session.
   */
  val availableByChangeable: Boolean = false,
  /** As [PlayerSummary.finishable]. */
  val finishable: Boolean? = null,
  val deaths: Int = 0,
  val trapLinks: Int = 0,
  /** Connection log, oldest first. */
  val sessions: List<ConnectionSession> = emptyList(),
  val hintPoints: Int? = null,
  /** What its checked locations held, and whom it went to (itself too); by location. */
  val sentItems: List<SentItemView> = emptyList(),
  /** Its map from the session's logic (the last known while it doesn't run); `null`: none known. */
  val map: MapView? = null,
  /** As [PlayerSummary.logicMismatch]: its available checks and its map may be wrong, and why. */
  val logicMismatch: String? = null,
)

/**
 * Which logic counts a slot's available checks where both know them ([PlayerDetail.availableBy]): its tracker pack's own
 * (PopTracker's, [PACK]) or the session's ([OURS]).
 */
@Serializable
enum class AvailableBy { PACK, OURS }

/** `PUT /api/sessions/{id}/player/{slot}/available-by`: the logic that counts the slot's available checks from now on. */
@Serializable
data class AvailableByChoice(val by: AvailableBy)

/**
 * A slot's map: its regions with their locations' names (its start first), and which connect (pairs of indices).
 * [blocked]: the regions its logic can't reach now (their indices; the last known while it doesn't run), e.g. one
 * that opens with an item still to come; empty: none, or not known.
 */
@Serializable
data class MapView(
  val regions: List<MapRegionView> = emptyList(),
  val links: List<List<Int>> = emptyList(),
  val blocked: List<Int> = emptyList(),
  /** What opens the [blocked] regions: see [MapNeedView]. */
  val needs: List<MapNeedView> = emptyList(),
)

/**
 * An item still to come that alone opens the blocked region [region] (its index in [MapView.regions]); a region with
 * several: one of them is enough. The map shows them on a lock panel before the region. Its name only: where it is
 * (its slot, its check) the map never says, hinted or not.
 */
@Serializable
data class MapNeedView(val region: Int, val item: String)

@Serializable
data class MapRegionView(val name: String, val locations: List<String> = emptyList())

@Serializable
data class SentItemView(
  val item: String,
  val to: String,
  val location: String,
  val flags: Int,
)

@Serializable
data class ReceivedItemView(
  val item: String,
  val from: String,
  /** Empty for items from the server (starting inventory, `/send`). */
  val location: String,
  val flags: Int,
)

/** Archipelago's `ItemClassification` bits, as sent in `NetworkItem.flags`. */
object ItemFlags {
  const val PROGRESSION = 0b001
  const val USEFUL = 0b010
  const val TRAP = 0b100
}

enum class ItemKind { PROGRESSION, USEFUL, TRAP, FILLER }

/** Progression wins over trap and useful, as in Archipelago's own clients. */
fun itemKind(flags: Int): ItemKind = when {
  flags and ItemFlags.PROGRESSION != 0 -> ItemKind.PROGRESSION
  flags and ItemFlags.TRAP != 0 -> ItemKind.TRAP
  flags and ItemFlags.USEFUL != 0 -> ItemKind.USEFUL
  else -> ItemKind.FILLER
}
