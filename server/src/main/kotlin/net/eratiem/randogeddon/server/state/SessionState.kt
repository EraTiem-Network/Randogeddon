package net.eratiem.randogeddon.server.state

import kotlin.math.round
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import net.eratiem.randogeddon.database.SessionEventStore
import net.eratiem.randogeddon.server.session.PackCount
import net.eratiem.randogeddon.server.session.Room
import net.eratiem.randogeddon.server.session.lastItemsOf
import net.eratiem.randogeddon.server.util.array
import net.eratiem.randogeddon.server.util.bool
import net.eratiem.randogeddon.server.util.int
import net.eratiem.randogeddon.server.util.logger
import net.eratiem.randogeddon.server.util.long
import net.eratiem.randogeddon.server.util.longs
import net.eratiem.randogeddon.server.util.obj
import net.eratiem.randogeddon.server.util.playerText
import net.eratiem.randogeddon.server.util.string
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AvailableAnswer
import net.eratiem.randogeddon.shared.AvailableBy
import net.eratiem.randogeddon.shared.AvailableSlot
import net.eratiem.randogeddon.shared.BlockedCheck
import net.eratiem.randogeddon.shared.BlockedItem
import net.eratiem.randogeddon.shared.BlockedItemFound
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedNeed
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.CheatNames
import net.eratiem.randogeddon.shared.ConnectionSession
import net.eratiem.randogeddon.shared.EventType
import net.eratiem.randogeddon.shared.FeedEvent
import net.eratiem.randogeddon.shared.HintSettings
import net.eratiem.randogeddon.shared.HintView
import net.eratiem.randogeddon.shared.ItemFlags
import net.eratiem.randogeddon.shared.KeyNames
import net.eratiem.randogeddon.shared.LockInfo
import net.eratiem.randogeddon.shared.LocksFound
import net.eratiem.randogeddon.shared.MapRegionView
import net.eratiem.randogeddon.shared.MapNeedView
import net.eratiem.randogeddon.shared.MapView
import net.eratiem.randogeddon.shared.PersonSummary
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.PlayerSummary
import net.eratiem.randogeddon.shared.PopTrackerReport
import net.eratiem.randogeddon.shared.ReceivedItemView
import net.eratiem.randogeddon.shared.SentItemView
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.Totals
import java.lang.invoke.MethodHandles

private val logger = logger(MethodHandles.lookup().lookupClass())

/** Tags of clients that don't play: trackers (including this one), text clients and hint games. */
private val NON_GAME_TAGS = setOf("Tracker", "TextOnly", "HintGame")

/**
 * A `Part` message of a client that doesn't play: MultiServer's text for it ends with the client's tags
 * (`… has stopped tracking the game. Client(0.6.8), ['Tracker'].`). One without a text counts as a game's.
 */
private fun nonGameLeft(packet: JsonObject): Boolean {
  val text = (packet["data"] as? JsonArray).orEmpty()
    .joinToString("") { ((it as? JsonObject)?.get("text") as? JsonPrimitive)?.content.orEmpty() }
  val tags = text.substringAfterLast("Client(", "")
  return NON_GAME_TAGS.any { "'$it'" in tags }
}
const val MAX_EVENTS = 500

/** The longest chat line and alias the feed shows ([playerText]); a longer one is cut. */
const val MAX_CHAT = 500
const val MAX_ALIAS = 32

/** A slot's alias (`!alias`) as the feed and the dashboard show it ([playerText]); its name if none is left. */
private fun aliasOf(alias: String?, name: String): String = alias?.let { playerText(it, MAX_ALIAS) } ?: name

/** The links between games the feed shows: the tracker listens for their `Bounced` packets by these tags. */
val LINK_TAGS = listOf("DeathLink", "TrapLink")

/** The feed's lines that name an item with its flags. */
private val ITEM_EVENTS = setOf(EventType.ITEM, EventType.HANDOUT, EventType.UNLOCK, EventType.HINT)

private data class Group(val name: String, val game: String)

private data class HintKey(val findingPlayer: Int, val location: Long)

private data class Hint(
  val receivingPlayer: Int,
  val findingPlayer: Int,
  val location: Long,
  val item: Long,
  val found: Boolean,
  val entrance: String,
  val itemFlags: Int,
  val status: Int,
)

/**
 * What the tracker kept of a seed in its history file until 0.19.10 (the feed, the last activity, the connection
 * logs), and since 0.23.4 with a running session's live snapshot (everything its events make, up to [serverCursor]):
 * the baseline its events after that are replayed onto.
 */
@Serializable
private data class SavedState(
  val seedName: String?,
  val eventSeq: Long,
  val events: List<FeedEvent>,
  val lastActivity: Map<Int, Long>,
  val sessions: Map<Int, List<ConnectionSession>> = emptyMap(),
  val firstCheckAt: Map<Int, Long> = emptyMap(),
  val goalAt: Map<Int, Long> = emptyMap(),
  /** Open sessions end here at the latest: the tracker can't know how long they went on after it stopped. */
  val savedAt: Long? = null,
  /** Up to which of the gateway's events of the game server (by their IDs) this was heard. */
  val serverCursor: Long = 0,
  /**
   * The game clients connected to each slot when it was kept, from the events up to [serverCursor] (the events after
   * it say who left since); `null` in a history file of before, whose open sessions were cut.
   */
  val online: Map<Int, Int>? = null,
  val lastCheckAt: Map<Int, Long> = emptyMap(),
  val releasedAt: Map<Int, Long> = emptyMap(),
  /** The deaths and traps each slot passed on, and of every slot (a link's source isn't always a slot). */
  val deaths: Map<Int, Int> = emptyMap(),
  val trapLinks: Map<Int, Int> = emptyMap(),
  val totalDeaths: Int = 0,
  val totalTrapLinks: Int = 0,
  val unlockedByServer: Set<String> = emptySet(),
  /** The key locations handed out (`/send_location` sent) and the ones the feed has a line for (see [SessionState.handoutsDue]). */
  val handoutsSent: Set<Long> = emptySet(),
  val handoutsShown: Set<Long> = emptySet(),
  /** The copies hinted by their slot alone (in the tracker's own baseline only, never shown). */
  val slotHints: List<SlotHint> = emptyList(),
  /**
   * Each slot's last known pack items, as its PopTracker last reported them (`SessionState.onPackItems`): there after a
   * restart while no PopTracker runs (since 0.24.11).
   */
  val packItems: Map<Int, PopTrackerReport> = emptyMap(),
  /** Each slot's choice of the logic that counts its available checks, where one was made (since 0.24.12). */
  val availableBy: Map<Int, AvailableBy> = emptyMap(),
  /** A cheat's checks whose sends haven't come yet, by world ([SessionState.cheatSends], since 0.24.21). */
  val cheatSends: Map<Int, Set<Long>> = emptyMap(),
)

/**
 * A cheat's feed line as it is kept among the game server's events (written by the tracker, kind `cheat`). [slotHint]:
 * the copy an item hint of only the slot named (since 0.23.10). [count]: a cheat for several items or locations (since
 * 0.24.18), how many it took in all ([value] names the first few); `null` for any other. [checks] (since 0.24.21): the
 * locations a location cheat is about to check, those whose IDs the tracker knows; their sends are no sign of life
 * ([SessionState.onCheat]). A line with [checks] and an empty [message] is no feed line: it is kept before the cheat's
 * commands go to the game server, so it comes before their sends among the events; the cheat's own line comes after
 * the commands, as before.
 */
@Serializable
data class CheatLine(
  val message: String,
  val action: CheatAction? = null,
  val by: String? = null,
  val role: String? = null,
  val slot: String? = null,
  val value: String? = null,
  val slotHint: SlotHint? = null,
  val count: Int? = null,
  val checks: List<CheckedLocation>? = null,
)

/** A location a cheat checks: [location] (its ID) of the world [slot] (its number), the sender of its `ItemSend`. */
@Serializable
data class CheckedLocation(val slot: Int, val location: Long)

/** A key location the tracker had the game server check, as it is kept among the session's events (kind `handout`). */
@Serializable
data class HandoutLine(val location: Long)

/**
 * A copy of an item hinted by its slot alone (the admin panel's [net.eratiem.randogeddon.shared.HintDetail.SLOT]):
 * [item] of [receiver] at [location] of [finder] (slots and IDs). Its location is the tracker's alone: kept among the
 * session's events and in its baseline, never in what is shown (see [SessionState.renderHints]).
 */
@Serializable
data class SlotHint(val receiver: Int, val finder: Int, val item: Long, val location: Long)

/**
 * A slot's unchecked locations available now, by their names, as each of the two logics last said
 * ([SessionState.availableNow]): [pack], its pack's logic's where that is its count of available checks (the pack's
 * where it judged a check, the session's logic's elsewhere; `null`: the session's logic counts); [ours], the session's
 * logic's (`null`: it has no count for the slot); [asked]: the session's logic was asked about it since it was built
 * (asked, without a count: it has no answer for the slot's game).
 */
data class AvailableNow(val pack: List<String>?, val ours: List<String>?, val asked: Boolean)

/**
 * The server message of an item hint of only the slot, for every client's chat: MultiServer's console says a line
 * that is no command to everyone (`[Server]: …`, a `ServerChat`). It starts with fixed text, so it is never a command
 * whatever the names are, and is one line (without control characters).
 */
fun slotHintLine(receiver: String, item: String, finder: String): String {
  fun text(name: String) = name.filterNot { it.isISOControl() }
  return "Hint: ${text(receiver)}'s ${text(item)} is somewhere in ${text(finder)}'s world."
}

/**
 * The server message of a key hint of only the slot ([slotHintLine]'s kind): [worlds], every world the key opens (a
 * SyncLock's several), [finder] the world that holds it. Never the location.
 */
fun keyHintLine(worlds: List<String>, finder: String): String {
  fun text(name: String) = name.filterNot { it.isISOControl() }
  return "Hint: the key to ${KeyNames.list(worlds.map(::text))} is somewhere in ${text(finder)}'s world."
}

/**
 * The aggregated session, fed with the packets of the Archipelago network protocol.
 *
 * Pure logic apart from the JSON persistence, so it can be tested with recorded packets. Not thread-safe: the caller
 * serializes access (see [net.eratiem.randogeddon.server.ap.TrackerService]).
 */
class SessionState(private val clock: () -> Long = System::currentTimeMillis) {
  /** Increases with every change; the web layer pushes a new summary when it changes. */
  var version: Long = 0
    private set
  var connected: Boolean = false
    set(value) {
      field = value
      touch()
    }
  val startedAt: Long = clock()

  var seedName: String? = null
    private set
  private var serverVersion: String? = null
  private var generatorVersion: String? = null
  private var hintCost: Int? = null
  private var checkPoints: Int = 1

  val players: MutableMap<Int, Player> = sortedMapOf()
  private val groups = mutableMapOf<Int, Group>()
  val events: ArrayDeque<FeedEvent> = ArrayDeque()
  private val hints = linkedMapOf<HintKey, Hint>()
  /**
   * The copies hinted by their slot alone, by where they are; one of [hints] for the same place is the same hint with
   * its location (it took the row over).
   */
  private val slotHints = linkedMapOf<HintKey, SlotHint>()
  private val itemNames = mutableMapOf<String, Map<Long, String>>()
  private val locationNames = mutableMapOf<String, Map<Long, String>>()
  private var eventSeq = 0L

  /**
   * The progression items at every slot's own locations, from scouting them (`LocationScouts`): the slot -> (its
   * location -> the slot the item is meant for). Only counted, never shown; [scouted]: the slots done.
   */
  private val progressionPlacements = mutableMapOf<Int, MutableMap<Long, Int>>()
  private val scouted = mutableSetOf<Int>()

  /** The slots of the lock games ([lockSlots]), kept with [players] (they are added only by [player]). */
  private var lockSlotSet: Set<Int> = emptySet()

  /** Deaths passed on by DeathLink and traps by TrapLink, over every event of the session. */
  private var deaths = 0
  private var trapLinks = 0

  /** Up to which of the gateway's events of the game server (their IDs in the database) this state has heard. */
  var serverCursor = 0L
    private set
  private var saved: SavedState? = null

  /**
   * Key item name -> the slot names of the worlds it opens, from the lock slot's data (in the slot data's order). World
   * Locks: one world a key, one key a world. Lockageddon: a SyncLock's key opens several worlds, and a world can have
   * several keys, any one of which opens it.
   */
  private val locks = mutableMapOf<String, List<String>>()
  /** Key location (of the Lockageddon slot, by its ID) -> the key item that hands it out, from the slot data's `location_id`. */
  private val keyLocations = mutableMapOf<Long, String>()
  /** What lies at the lock slots' locations (from scouting them): the item (its receiver in `player`) each key hands out. */
  private val lockScouted = mutableMapOf<Long, NetworkItem>()
  /** The key locations the tracker had the game server check (`/send_location`), written down so a restart doesn't repeat it. */
  private val handoutsSent = mutableSetOf<Long>()
  /** The key locations whose handed-out item the feed has a line for: one each, from the tracker's own line or the packet. */
  private val handoutsShown = mutableSetOf<Long>()
  /** The locked slots whose key's location the server checked (an *Unlock* cheat), by name: their locks say so. */
  private val unlockedByServer = mutableSetOf<String>()
  /**
   * The locations a cheat checks whose `ItemSend` hasn't come yet, by world (its number): such a send is the cheat's,
   * not the player's, so it doesn't make the world online ([onCheat]). Each goes when its send comes; all of them at
   * the game server's start (a cheat the game server refused after its line was kept leaves a few that never come:
   * harmless, a location's send comes only once).
   */
  private val cheatSends = mutableMapOf<Int, MutableSet<Long>>()

  private fun reset(seed: String?) {
    seedName = seed
    serverVersion = null
    generatorVersion = null
    hintCost = null
    players.clear()
    groups.clear()
    events.clear()
    hints.clear()
    slotHints.clear()
    itemNames.clear()
    locationNames.clear()
    locks.clear()
    keyLocations.clear()
    lockScouted.clear()
    handoutsSent.clear()
    handoutsShown.clear()
    cheatSends.clear()
    eventSeq = 0
    deaths = 0
    trapLinks = 0
    progressionPlacements.clear()
    scouted.clear()
    lockSlotSet = emptySet()
  }

  /** [slot]'s player, added if it isn't known yet. */
  private fun player(slot: Int, name: String, game: String): Player = players.getOrPut(slot) {
    if (game in LOCK_GAMES) lockSlotSet = lockSlotSet + slot
    Player(slot, name, game)
  }

  private fun touch() {
    version++
  }

  /** Forgets the session (it was deleted in the admin panel): the dashboard is empty until the next seed. */
  fun clear() {
    reset(null)
    connected = false
    touch()
  }

  /**
   * The seed and its slots from the game server's `room.json`, before any connection: the events are replayed onto
   * them, and the first connection's `RoomInfo` finds the same seed (and keeps what is here). Another seed than the
   * one known: nothing.
   */
  fun prepare(room: Room) {
    if (room.seedName == null || (seedName != null && seedName != room.seedName)) return
    seedName = room.seedName
    for (slot in room.slots) when (slot.type) {
      SlotType.GROUP -> groups.getOrPut(slot.slot) { Group(slot.name, slot.game) }
      SlotType.PLAYER -> player(slot.slot, slot.name, slot.game)
    }
    touch()
  }

  // ------------------------------------------------------------------------------------------------------- packets

  /** @return whether this is another seed than before; the state was reset then. */
  fun onRoomInfo(packet: JsonObject): Boolean {
    val seed = packet.string("seed_name")
    val newSeed = seed != seedName
    if (newSeed) reset(seed)
    serverVersion = packet.obj("version")?.let(::formatVersion)
    generatorVersion = packet.obj("generator_version")?.let(::formatVersion)
    hintCost = packet.int("hint_cost")
    checkPoints = packet.int("location_check_points") ?: 1
    touch()
    return newSeed
  }

  fun onConnected(slot: Int, packet: JsonObject) {
    val aliases = packet.array("players").orEmpty().associate { it.jsonObject.int("slot")!! to it.jsonObject }
    packet.obj("slot_info")?.forEach { (key, value) ->
      val s = key.toInt()
      val (name, game, type) = slotFields(value)
      when (type) {
        SlotType.GROUP -> groups[s] = Group(name, game)
        SlotType.PLAYER -> {
          val player = player(s, name, game)
          player.alias = aliasOf(aliases[s]?.string("alias"), name)
        }
      }
    }
    players[slot]?.let { player ->
      player.checked = packet.longs("checked_locations").toMutableSet()
      player.missing = packet.longs("missing_locations").toMutableSet()
      player.hintPoints = packet.int("hint_points")
    }
    touch()
  }

  fun onReceivedItems(slot: Int, packet: JsonObject) {
    val player = players[slot] ?: return
    val index = packet.int("index") ?: 0
    val items = packet.array("items").orEmpty().map(::networkItem)
    when {
      index == 0 -> player.items = items.toMutableList() // full resync
      index <= player.items.size -> player.items = (player.items.take(index) + items).toMutableList()
      else -> player.items.addAll(items) // missed some; the next connect resyncs
    }
    touch()
  }

  /** What lies at [slot]'s own locations (`LocationInfo`, the answer to its scouting). */
  fun onLocationInfo(slot: Int, packet: JsonObject) {
    val own = progressionPlacements.getOrPut(slot) { mutableMapOf() }
    packet.array("locations").orEmpty().map(::networkItem).forEach {
      if (it.flags and ItemFlags.PROGRESSION != 0) own[it.location] = it.player else own.remove(it.location)
      if (slot in lockSlots()) lockScouted[it.location] = it
    }
    scouted += slot
    touch()
  }

  /** [slot] has no locations to scout. */
  fun onNothingToScout(slot: Int) {
    scouted += slot
    touch()
  }

  /** [p]'s own progression locations, the checked ones, and of those the ones meant for others; `null` until scouted. */
  private data class ProgressionChecks(val locations: Int, val checked: Int, val sent: Int)

  private fun progressionChecks(p: Player): ProgressionChecks? {
    if (p.slot !in scouted) return null
    val own = progressionPlacements[p.slot].orEmpty()
    var checked = 0
    var sent = 0
    for ((location, receiver) in own) if (location in p.checked) {
      checked++
      if (receiver != p.slot) sent++
    }
    return ProgressionChecks(own.size, checked, sent)
  }

  /**
   * The slots to ask the session's logic about: those whose items or checks changed since it was last asked about
   * them, with what they received (without the starting inventory: the logic has it) and checked. Every slot is asked
   * again when the World Locks slot received another key ([locksFound]): a key opens a world the logic had locked.
   */
  fun availableAsks(): List<AvailableSlot> {
    val keys = locksFound()?.items?.size ?: 0
    return logicSlots().filter { a -> players[a.slot]?.availableAsked != Triple(a.items.size, a.checked.size, keys) }
  }

  /**
   * Every slot the session's logic is asked about (not the lock slots), with what it received (without the starting
   * inventory: the logic has it) and checked: [availableAsks]' slots whether they changed or not, as a question about
   * what blocks a check gives them (the chain runs through every slot's checks).
   */
  fun logicSlots(): List<AvailableSlot> {
    val lockSlots = lockSlots()
    return players.values.filter { it.slot !in lockSlots && it.game !in LOCK_GAMES }.map { p ->
      AvailableSlot(p.slot, p.items.filter { it.location != STARTING_INVENTORY }.map { it.item }, p.checked.toList())
    }
  }

  /** [slot]'s location named [name], checked or not; `null`: it has none of that name (or there is no such slot). */
  fun locationId(slot: Int, name: String): Long? =
    players[slot]?.let { p -> (p.missing + p.checked).firstOrNull { locationName(it, slot) == name } }

  /**
   * The IDs of the slot named [slotName]'s locations named in [names], checked or not, by name, in one pass over its
   * locations; a name it has no location of isn't in it, and nothing is for a slot that isn't there.
   */
  fun locationIds(slotName: String, names: Collection<String>): Map<String, Long> {
    val p = players.values.firstOrNull { it.name == slotName } ?: return emptyMap()
    val wanted = names.toSet()
    return (p.missing + p.checked)
      .mapNotNull { id -> locationName(id, p.slot).takeIf { it in wanted }?.let { it to id } }
      .toMap()
  }

  /** The number of the slot named [slotName]; `null`: there is none of that name. */
  fun slotNumber(slotName: String): Int? = players.values.firstOrNull { it.name == slotName }?.slot

  /**
   * The names of [slot]'s game's items, as the data package has them (the cheats' names, [cheatNames]); `null`: no such
   * slot. Empty until the data package came.
   */
  fun itemNamesOf(slot: Int): Collection<String>? = players[slot]?.let { p -> itemNames[p.game]?.values.orEmpty() }

  /** [slot]'s game's item named [name] ([itemNamesOf]); `null`: it has none of that name (or there is no such slot). */
  fun itemId(slot: Int, name: String): Long? =
    players[slot]?.let { p -> itemNames[p.game]?.entries?.firstOrNull { it.value == name }?.key }

  /**
   * The logic's [check] of what blocks a check, by names: each check's slot by its name (as the dashboard names it, a
   * lock slot too) and game, its location's name only where [checks] asks for them (the check asked about, [top],
   * always); each item by its name in its own slot ([BlockedItem.player]: a key of the lock slot by the worlds it opens,
   * as [displayItemName] has it), with its flags where they are at hand ([itemFlags]). A check's number in the answer
   * and whether it stands there again (since 0.24.18: [BlockedCheck.ref], [BlockedCheck.again]) are passed on as they
   * are; one that stands again is named as any other check and has nothing below it.
   */
  fun blockedStep(check: BlockedCheck, checks: Boolean, top: Boolean = true): BlockedStep = BlockedStep(
    slot = check.slot,
    slotName = playerName(check.slot),
    game = gameOf(check.slot).orEmpty(),
    location = locationName(check.location, check.slot).takeIf { checks || top },
    state = check.state,
    by = check.by,
    needs = check.needs.map { blockedNeed(it, checks) },
    more = check.more,
    enough = check.enough,
    note = check.note,
    ref = check.ref,
    again = check.again,
  )

  /**
   * The logic's [found] about where an item of [slot] still lies, by names: [slot] by its name and game, the item and
   * the checks that hold its copies as in [blockedStep] (none of them is the check asked about: their names only where
   * [checks] asks for them).
   */
  fun blockedItemStep(slot: Int, found: BlockedItemFound, checks: Boolean): BlockedItemStep = BlockedItemStep(
    slot = slot,
    slotName = playerName(slot),
    game = gameOf(slot).orEmpty(),
    need = blockedNeed(found.item, checks),
    placed = found.placed,
  )

  /** [need] by names, for [blockedStep] and [blockedItemStep]: its places' checks named only where [checks] asks for them. */
  private fun blockedNeed(need: BlockedItem, checks: Boolean): BlockedNeed = BlockedNeed(
    item = displayItemName(need.item, need.player),
    flags = itemFlags(need.item, need.player, need.at),
    playerName = playerName(need.player),
    at = need.at.map { blockedStep(it, checks, top = false) },
    copies = need.copies,
  )

  /**
   * The flags (classification) of [item] for [receiver], as the feed has them: from a copy it received, a feed line or a
   * hint of one, the lock slots' scouting of one of [at], or the scouting of the progression items there; 0 where none
   * of them is at hand.
   */
  private fun itemFlags(item: Long, receiver: Int, at: List<BlockedCheck>): Int {
    players[receiver]?.items?.firstOrNull { it.item == item }?.let { return it.flags }
    events.lastOrNull { it.item == item && it.receiver == receiver && it.type in ITEM_EVENTS }?.let { return it.flags }
    hints.values.firstOrNull { it.item == item && it.receivingPlayer == receiver }?.let { return it.itemFlags }
    for (place in at) {
      if (place.slot in lockSlots()) {
        lockScouted[place.location]?.takeIf { it.item == item && it.player == receiver }?.let { return it.flags }
      }
      if (progressionPlacements[place.slot]?.get(place.location) == receiver) return ItemFlags.PROGRESSION
    }
    return 0
  }

  /**
   * The keys found, given with every question to the logic so that a world whose key was found is open there: the
   * World Locks slot and the item IDs it received (without its starting inventory: the logic has it); `null`: the
   * session has no locks. A seed with more than one World Locks slot (refused since 0.23.6): the first.
   */
  fun locksFound(): LocksFound? {
    val slot = lockSlots().minOrNull() ?: return null
    val items = players[slot]?.items.orEmpty().filter { it.location != STARTING_INVENTORY }.map { it.item }
    return LocksFound(slot, items)
  }

  /** The slots whose map the logic wasn't asked for since it was built (a game it has none for isn't asked again). */
  fun mapsWanted(): List<Int> {
    val lockSlots = lockSlots()
    return players.values
      .filter { it.slot !in lockSlots && it.game !in LOCK_GAMES && it.map == null && !it.mapAsked }
      .map { it.slot }
  }

  /**
   * The logic's [answer] to [asked] (with the keys found, [locks]): each slot's available checks (`null`: it has no
   * answer for that slot), whether its goal is in reach (`null`: not said), whether its rebuild fits the seed, and the
   * maps of the slots in [maps].
   */
  fun onAvailable(
    asked: List<AvailableSlot>,
    answer: AvailableAnswer,
    maps: List<Int> = emptyList(),
    locks: LocksFound? = null,
  ) {
    asked.forEach { a ->
      val p = players[a.slot] ?: return@forEach
      p.available = answer.available[a.slot]
      answer.locations[a.slot]?.let { p.availableLocations = it.toSet() }
      p.finishable = answer.finishable[a.slot]
      answer.regions[a.slot]?.let { p.reachedRegions = it.toSet() }
      p.regionNeeds = answer.needs[a.slot].orEmpty()
      p.logicMismatch = answer.mismatches[a.slot]
      p.availableAsked = Triple(a.items.size, a.checked.size, locks?.items?.size ?: 0)
    }
    maps.forEach { slot -> players[slot]?.mapAsked = true }
    answer.maps.forEach { (slot, map) -> players[slot]?.map = map }
    touch()
  }

  /** The logic was built again: every slot is asked anew (its map too, kept until then). */
  fun forgetAvailableAsks() = players.values.forEach { it.availableAsked = null; it.mapAsked = false }

  /**
   * Every slot's game and the names of its open checks, for the pack's own logic: only the slots it counts
   * ([packCounts]; the lock games' slots and the ones still locked aren't asked).
   */
  fun openChecks(): Map<Int, Pair<String, Set<String>>> = players.values.filter { packCounts(it) }.associate { p ->
    p.slot to (p.game to p.missing.filter { it !in p.checked }.mapTo(mutableSetOf()) { locationName(it, p.slot) })
  }

  /**
   * Whether the pack's own logic counts [p]'s available checks, the one rule for it: not for a slot of the lock games
   * (it holds keys, nobody plays it), nor for one still locked ([lock]: its key not found), whose available checks are
   * none as the session's logic counts them and whose pack isn't asked (no PopTracker runs for it) until its key is
   * found. A pack count kept for a slot it doesn't count is never shown ([packAvailableOf]) and goes at the next round
   * ([dropPacksOtherThan]).
   */
  private fun packCounts(p: Player, lock: LockInfo? = lockOf(p.slot)): Boolean =
    p.slot !in lockSlots() && p.game !in LOCK_GAMES && lock?.unlocked != false

  /** [p]'s available checks by its pack ([Player.packAvailable]) where the pack counts them ([packCounts]); else `null`. */
  private fun packAvailableOf(p: Player, lock: LockInfo? = lockOf(p.slot)): Set<Long>? =
    if (packCounts(p, lock)) p.packAvailable() else null

  /**
   * Which logic counts [p]'s available checks where both know them, the one rule for it: the pack counts them
   * ([packAvailable], [packAvailableOf]) and the session's logic knows its count ([Player.available]); then its choice
   * ([Player.availableBy], the pack's unless chosen otherwise). `null`: it hasn't both, there is nothing to choose.
   */
  private fun availableByOf(p: Player, packAvailable: Set<Long>?): AvailableBy? =
    if (packAvailable != null && p.available != null) p.availableBy ?: AvailableBy.PACK else null

  /**
   * [p]'s available checks by its pack where they are its count: where the pack counts them ([packAvailable]) and the
   * slot's choice isn't the session's logic ([availableByOf]); else `null` (the session's logic counts).
   */
  private fun packShownOf(p: Player, packAvailable: Set<Long>?): Set<Long>? =
    packAvailable?.takeIf { availableByOf(p, it) != AvailableBy.OURS }

  /** [slot]'s name as the game server knows it (not its alias): who plays it is set by it; `null`: no such slot. */
  fun slotName(slot: Int): String? = players[slot]?.takeIf { it.slot !in lockSlots() && it.game !in LOCK_GAMES }?.name

  /**
   * [slot]'s choice of the logic that counts its available checks ([by]), only where both know them ([availableByOf]):
   * `null` where it hasn't both (or there is no such slot), nothing changed. The pack's count and list stay kept either
   * way (its PopTracker is asked as before), so a change back shows at once. The dashboard hears of it only where the
   * choice changed (`true`); `false`: it was so already.
   */
  fun chooseAvailableBy(slot: Int, by: AvailableBy): Boolean? {
    val p = players[slot] ?: return null
    val before = availableByOf(p, packAvailableOf(p)) ?: return null
    p.availableBy = by
    if (before == by) return false
    touch()
    return true
  }

  /**
   * What the background question for [slot]'s pack logic gave ([count], see `packCountOf`): a live judgement (its
   * checks' names as IDs), the last one kept as not live, or none (its count is the session logic's again). The
   * dashboard hears of it only where something changed.
   */
  fun onPackCount(slot: Int, count: PackCount) {
    val p = players[slot] ?: return
    when (count) {
      is PackCount.Live -> {
        val ids = (p.missing + p.checked).associateBy { locationName(it, slot) }
        val judged = count.judged.judged.mapNotNullTo(mutableSetOf()) { ids[it] }
        val reachable = count.judged.reachable.mapNotNullTo(mutableSetOf()) { ids[it] }
        if (p.packJudged == judged && p.packReachable == reachable && p.packLive) return
        p.packJudged = judged
        p.packReachable = reachable
        p.packLive = true
      }
      PackCount.Kept -> {
        if (p.packJudged == null || !p.packLive) return
        p.packLive = false
      }
      PackCount.Dropped -> {
        if (p.packJudged == null) return
        dropPack(p)
      }
    }
    touch()
  }

  /** No PopTracker reports now for any slot (the game server sleeps, the tracker isn't connected): the counts kept are the last known. */
  fun packNotLive() {
    val live = players.values.filter { it.packJudged != null && it.packLive }
    if (live.isEmpty()) return
    live.forEach { it.packLive = false }
    touch()
  }

  /**
   * The pack counts of the slots whose game isn't one of [games] (no pack in use for it any more, or no PopTracker) go,
   * and those of the slots the pack doesn't count ([packCounts]: one still locked, kept from before 0.24.9.1).
   */
  fun dropPacksOtherThan(games: Set<String>) {
    val gone = players.values.filter { it.packJudged != null && (it.game !in games || !packCounts(it)) }
    if (gone.isEmpty()) return
    gone.forEach(::dropPack)
    touch()
  }

  private fun dropPack(p: Player) {
    p.packJudged = null
    p.packReachable = emptySet()
    p.packLive = false
  }

  /**
   * What [slot]'s PopTracker reported ([report]: to a viewer or to the tracker's own background question): a running
   * one's items, where it reported some, are the slot's last known ones from now on ([lastItemsOf]); any other report
   * leaves the last known as they are (a PopTracker that doesn't run now drops nothing). None for a slot the pack
   * doesn't count ([packCounts]). Nothing every viewer hears of (no new [version]): only who asks for the items gets
   * them, and they are kept with the state ([keptJson]) when it is kept next.
   */
  fun onPackItems(slot: Int, report: PopTrackerReport) {
    val p = players[slot]?.takeIf { packCounts(it) } ?: return
    p.packItems = lastItemsOf(report) ?: return
  }

  /** [slot]'s last known items ([onPackItems]); `null`: none known, or a slot the pack doesn't count (one still locked). */
  fun lastPackItems(slot: Int): PopTrackerReport? = players[slot]?.takeIf { packCounts(it) }?.packItems

  /** Every slot's last known items ([lastPackItems]), by slot: for a finished session's archive. */
  fun lastPackItems(): Map<Int, PopTrackerReport> =
    players.values.filter { packCounts(it) }.mapNotNull { p -> p.packItems?.let { p.slot to it } }.toMap()

  /**
   * The last known items of the slots whose game's pack in use ([packs]: game -> the pack's ID) isn't the one they are
   * of (another pack in use, or none) go, and those of the slots the pack doesn't count ([packCounts]: one still
   * locked). Nothing every viewer hears of, as [onPackItems].
   */
  fun dropPackItemsOtherThan(packs: Map<String, String>) {
    for (p in players.values) {
      val pack = p.packItems?.pack ?: continue
      if (packs[p.game] != pack || !packCounts(p)) p.packItems = null
    }
  }

  /** Progression items [p] received from a location (not the starting inventory, not a cheat's). */
  private fun progressionReceived(p: Player): Int = p.items.count { it.location >= 0 && it.flags and ItemFlags.PROGRESSION != 0 }

  fun onRoomUpdate(slot: Int, packet: JsonObject) {
    players[slot]?.let { player ->
      val new = packet.longs("checked_locations")
      player.checked.addAll(new)
      player.missing.removeAll(new.toSet())
      if ("hint_points" in packet) player.hintPoints = packet.int("hint_points")
    }
    packet.array("players")?.forEach { p ->
      val o = p.jsonObject
      o.int("slot")?.let { players[it] }?.let { it.alias = aliasOf(o.string("alias"), it.name) }
    }
    touch()
  }

  /**
   * A data storage value from `Retrieved` or `SetReply`. Who is connected comes from the joins and leaves the gateway
   * hears (every one since 0.19.9), not from a status change here.
   */
  fun onSetReply(key: String, value: JsonElement?) {
    when {
      key.startsWith("_read_client_status_") -> {
        val player = players[key.substringAfterLast('_').toInt()]
        val status = (value as? JsonPrimitive)?.intOrNull
        if (player != null && status != null) player.status = status
      }

      key.startsWith("_read_slot_data_") -> (value as? JsonObject)?.obj("locks")?.forEach { (item, world) ->
        locks[item] = when (world) {
          is JsonPrimitive -> listOf(world.content)
          is JsonObject -> (world["slots"] as? JsonArray).orEmpty().map { it.jsonPrimitive.content }
          else -> emptyList()
        }
        ((world as? JsonObject)?.get("location_id") as? JsonPrimitive)?.longOrNull?.let { keyLocations[it] = item }
      }

      key.startsWith("_read_hints_") -> (value as? JsonArray)?.forEach { element ->
        val h = element.jsonObject
        val hint = Hint(
          receivingPlayer = h.int("receiving_player")!!,
          findingPlayer = h.int("finding_player")!!,
          location = h.long("location")!!,
          item = h.long("item")!!,
          found = h.bool("found") ?: false,
          entrance = h.string("entrance") ?: "",
          itemFlags = h.int("item_flags") ?: 0,
          status = h.int("status") ?: 0,
        )
        // Every hint is sent to both players it concerns; one entry per location
        hints[HintKey(hint.findingPlayer, hint.location)] = hint
      }
    }
    touch()
  }

  fun onDataPackage(packet: JsonObject) {
    packet.obj("data")?.obj("games")?.forEach { (game, data) ->
      val o = data.jsonObject
      itemNames[game] = o.obj("item_name_to_id").orEmpty().entries.associate { (k, v) -> v.jsonPrimitive.long to k }
      locationNames[game] =
        o.obj("location_name_to_id").orEmpty().entries.associate { (k, v) -> v.jsonPrimitive.long to k }
    }
    touch()
  }

  /**
   * One of the session's events as they are kept ([id]: its place in their order, [at]: when, [kind] and its JSON
   * [payload]): a packet of the game server for the feed and the slots' presence, the game server's start or end
   * (after which nobody is connected), or a cheat's feed line. Replayed in their order, they bring back everything
   * of it; one already taken ([serverCursor]) isn't taken twice.
   */
  fun onServerEvent(id: Long, at: Long, kind: String, payload: String) {
    if (id <= serverCursor) return
    // One that can't be taken (a packet without a field it needs) is passed over, not the end of every later one
    try {
      when (kind) {
        SessionEventStore.START, SessionEventStore.STOP -> {
          players.values.forEach {
            // A new start: whoever was connected before isn't; an end: nobody is
            it.online = 0
            it.goOffline(at, cut = kind == SessionEventStore.START)
          }
          // A command the game server took may not have run before it went down: what it sent and the room doesn't
          // show checked is due again (sending it twice is harmless, a check already made is not repeated)
          if (kind == SessionEventStore.START) {
            handoutsSent.clear()
            // A cheat's sends not come by now never come
            cheatSends.clear()
          }
        }
        SessionEventStore.PACKET -> json(payload)?.let { packet ->
          when (packet.string("cmd")) {
            "PrintJSON" -> onPrintJson(packet, at)
            "Bounced" -> onBounced(packet, at)
          }
        }
        SessionEventStore.HANDOUT -> runCatching { ApiJson.decodeFromString(HandoutLine.serializer(), payload) }.getOrNull()?.let {
          onHandout(it.location, at)
        }
        SessionEventStore.CHEAT -> runCatching { ApiJson.decodeFromString(CheatLine.serializer(), payload) }.getOrNull()?.let {
          onCheat(it.message, it.action, it.by, it.role, it.slot, it.value, at, it.slotHint, it.count, it.checks)
        }
      }
    } catch (e: Exception) {
      logger.warn("Passed over event {} ({}) of seed {}: {}", id, kind, seedName, e.message ?: e::class.simpleName)
    }
    serverCursor = id
    touch()
  }

  private fun json(text: String): JsonObject? =
    runCatching { ApiJson.parseToJsonElement(text) as? JsonObject }.getOrNull()

  /** The tracker's own connection is gone; who plays is known from the gateway's events, not from it. */
  fun onTrackerDisconnected() {
    connected = false
  }

  /** Nobody is known to be online after the connection to the server was lost. */
  fun onConnectionLost(now: Long = clock()) {
    players.values.forEach {
      it.online = 0
      it.goOffline(now, cut = true)
    }
    connected = false
  }

  /** [location] of the world [slot] was a cheat's to check ([cheatSends]): `true` once, its send has come now. */
  private fun cheatSent(slot: Int, location: Long): Boolean {
    val due = cheatSends[slot] ?: return false
    val cheated = due.remove(location)
    if (due.isEmpty()) cheatSends.remove(slot)
    return cheated
  }

  /** A world shows signs of life although no game client was seen joining (the tracker restarted meanwhile). */
  private fun seenPlaying(player: Player, now: Long) {
    if (player.online == 0) {
      player.online = 1
      player.goOnline(now, implicit = true)
    }
  }

  fun onPrintJson(packet: JsonObject, now: Long = clock()) {
    val event: FeedEvent? = when (val type = packet.string("type")) {
      "ItemSend", "ItemCheat" -> {
        val item = networkItem(packet["item"]!!)
        val receiver = packet.int("receiving")!!
        if (type == "ItemSend") {
          players[item.player]?.let { sender ->
            // A location a cheat checked ([cheatSends]): the cheat's send, neither the player's activity nor a client
            val cheated = cheatSent(item.player, item.location)
            if (!cheated) sender.lastActivity = now
            sender.lastCheckAt = now
            if (sender.firstCheckAt == null) sender.firstCheckAt = now
            // Only an own item proves the world is being played: collect and release send items for others
            if (item.player == receiver && !cheated) seenPlaying(sender, now)
            // Progress is up to date even before the sender's RoomUpdate arrives
            sender.checked.add(item.location)
            sender.missing.remove(item.location)
          }
        }
        // What the Lockageddon slot sends is a key's handed-out item: its own kind of line, once per location (the
        // tracker's own line, made when it had the item handed out, may be there already). A key that comes out of a
        // key's location is a key found
        val handedOut = type == "ItemSend" && item.player in lockSlots()
        if (handedOut) {
          handoutsSent += item.location
          // A key out of a key's location is a key found: that line is its line
          if (receiver in lockSlots()) handoutsShown += item.location
        }
        when {
          receiver in lockSlots() -> EventType.UNLOCK
          handedOut -> if (handoutsShown.add(item.location)) EventType.HANDOUT else null
          else -> EventType.ITEM
        }?.let { kind ->
          event(
            now, kind, sender = item.player, receiver = receiver, item = item.item, location = item.location,
            flags = item.flags, cheat = type == "ItemCheat",
          )
        }
      }

      "Hint" -> {
        val item = networkItem(packet["item"]!!)
        event(
          now, EventType.HINT, finder = item.player, receiver = packet.int("receiving"), item = item.item,
          location = item.location, flags = item.flags, found = packet.bool("found") ?: false,
        )
      }

      "Goal" -> {
        val slot = packet.int("slot")!!
        players[slot]?.let {
          it.status = ClientStatus.GOAL
          it.lastActivity = now
          if (it.goalAt == null) it.goalAt = now
        }
        event(now, EventType.GOAL, slot = slot)
      }

      "Release", "Collect" -> {
        val slot = packet.int("slot")!!
        if (type == "Release") players[slot]?.let { if (it.releasedAt == null) it.releasedAt = now }
        event(now, if (type == "Release") EventType.RELEASE else EventType.COLLECT, slot = slot)
      }

      "Join" -> {
        val slot = packet.int("slot")!!
        val tags = packet.array("tags").orEmpty().map { it.jsonPrimitive.content }.toSet()
        if (tags.any { it in NON_GAME_TAGS }) return // trackers and text clients (including us) are noise
        players[slot]?.let {
          // Seen playing before this Join: that guessed client is this one, the session goes on
          if (it.openSession?.implicit == true && it.online == 1) it.online = 0
          if (it.online == 0) it.goOnline(now, implicit = false)
          it.online++
          it.lastActivity = now
        }
        event(now, EventType.JOIN, slot = slot)
      }

      "Part" -> {
        // Part carries no tags, but its text ends with the client's: a tracker or text client leaving (ours too) isn't
        // a game leaving. And only count down what was counted up
        if (nonGameLeft(packet)) return
        val slot = packet.int("slot")!!
        val player = players[slot]?.takeIf { it.online > 0 } ?: return
        player.online--
        if (player.online == 0) player.goOffline(now)
        event(now, EventType.PART, slot = slot)
      }

      "Chat" -> {
        packet.int("slot")?.let { players[it] }?.let { seenPlaying(it, now) }
        event(now, EventType.CHAT, slot = packet.int("slot"), message = chatLine(packet))
      }
      "ServerChat" -> event(now, EventType.CHAT, slot = 0, message = chatLine(packet))
      "Countdown" -> if (packet.int("countdown") == 0) event(now, EventType.COUNTDOWN, message = "GO!") else null
      else -> return
    }
    event?.let(::feed)
    touch()
  }

  /** A chat line as its player wrote it, made one line of at most [MAX_CHAT] characters ([playerText]). */
  private fun chatLine(packet: JsonObject): String = packet.string("message")?.let { playerText(it, MAX_CHAT) }.orEmpty()

  /**
   * A link between games (a `Bounced` packet with one of [LINK_TAGS]): a death or a trap passed on to every game
   * linked. Its texts are the sending client's own: cut, one line, without control or direction-changing characters
   * ([playerText]).
   */
  fun onBounced(packet: JsonObject, now: Long = clock()) {
    val tags = packet.array("tags").orEmpty().mapNotNull { tag -> (tag as? JsonPrimitive)?.takeIf { it.isString }?.content }
    val link = LINK_TAGS.firstOrNull { it in tags } ?: return
    val data = packet["data"] as? JsonObject ?: return
    fun text(key: String, max: Int): String? = (data[key] as? JsonPrimitive)?.takeIf { it.isString }?.content
      ?.let { playerText(it, max) }
    val source = text("source", 80)
    val slot = source?.let { name -> players.values.firstOrNull { it.alias == name || it.name == name }?.slot }
    val detail = if (link == "DeathLink") text("cause", 200) else text("trap_name", 80)
    if (link == "DeathLink") deaths++ else trapLinks++
    slot?.let { players[it] }?.let { if (link == "DeathLink") it.deaths++ else it.trapLinks++ }
    feed(event(now, EventType.LINK, slot = slot, message = detail).copy(link = link, linkSource = source))
    touch()
  }

  /**
   * An admin cheated from the admin panel: a feed line saying who and what ([message], e.g. "Alice gave …"). An item
   * hint of only the slot also names the copy it hinted ([slotHint]): a row of the hints from then on, without its
   * location. The feed line never has the location: its value is the item. A cheat for several items or locations
   * (since 0.24.18): [count] how many in all, [value] the first few.
   *
   * [checks] (since 0.24.21): the locations a location cheat checks, by world and ID. Their sends are the cheat's: an
   * own item sent from one of them doesn't make its world online, nor is it the player's activity ([onPrintJson]).
   * With an empty [message] that is all (the line kept before the cheat's commands, [CheatLine]): no feed line.
   */
  fun onCheat(
    message: String,
    action: CheatAction? = null,
    by: String? = null,
    role: String? = null,
    slot: String? = null,
    value: String? = null,
    now: Long = clock(),
    slotHint: SlotHint? = null,
    count: Int? = null,
    checks: List<CheckedLocation>? = null,
  ) {
    checks?.forEach { cheatSends.getOrPut(it.slot) { mutableSetOf() }.add(it.location) }
    if (message.isEmpty()) {
      touch()
      return
    }
    feed(
      event(now, EventType.CHEAT, message = message, cheat = true).copy(
        cheatAction = action, cheatBy = by, cheatRole = role, cheatSlot = slot, cheatValue = value, cheatCount = count,
      )
    )
    if (slot != null && (action == CheatAction.UNLOCK || action == CheatAction.KEY_LOCATION)) unlockedByServer += slot
    slotHint?.let {
      // Its hint line, as Archipelago's hints have one: without a location (no ID, no name)
      feed(event(now, EventType.HINT, finder = it.finder, receiver = it.receiver, item = it.item, flags = slotHintFlags(it)))
      onSlotHint(it)
    }
    touch()
  }

  /** Progression or not, as scouting says (the item is named anyway); a hint of only the slot has no other flags. */
  private fun slotHintFlags(h: SlotHint): Int =
    if (progressionPlacements[h.finder]?.get(h.location) == h.receiver) ItemFlags.PROGRESSION else 0

  /**
   * The server message of [hint] for every client's chat ([slotHintLine]): the names as the chat has them (the
   * worlds' aliases, the item in its receiver's game).
   */
  fun chatLineOf(hint: SlotHint): String {
    if (hint.receiver in lockSlots()) {
      val worlds = lockedSlots(itemName(hint.item, hint.receiver))
      if (worlds.isNotEmpty()) return keyHintLine(worlds.map(::playerName), playerName(hint.finder))
    }
    return slotHintLine(playerName(hint.receiver), itemName(hint.item, hint.receiver), playerName(hint.finder))
  }

  /** [hint]'s copy is hinted by its slot alone (once: its cheat's event read back later changes nothing). */
  fun onSlotHint(hint: SlotHint) {
    slotHints.putIfAbsent(HintKey(hint.finder, hint.location), hint)
    touch()
  }

  /** [event] at the end of the feed, which keeps its last [MAX_EVENTS]. */
  private fun feed(event: FeedEvent) {
    events.addLast(event)
    while (events.size > MAX_EVENTS) events.removeFirst()
  }

  private fun event(
    ts: Long, type: EventType, slot: Int? = null, sender: Int? = null, receiver: Int? = null, finder: Int? = null,
    item: Long? = null, location: Long? = null, flags: Int = 0, found: Boolean = false, cheat: Boolean = false,
    message: String? = null,
  ) = FeedEvent(
    id = ++eventSeq, ts = ts, type = type, slot = slot, sender = sender, receiver = receiver, finder = finder,
    item = item, location = location, flags = flags, found = found, cheat = cheat, message = message,
  )

  // -------------------------------------------------------------------------------------------------------- names

  /**
   * Every slot (the World Locks slot aside) has reached its goal or was released: the session can finish. `false`
   * while no slot is known yet.
   */
  fun allDone(): Boolean {
    val slots = players.values.filter { it.game !in LOCK_GAMES }
    return slots.isNotEmpty() && slots.all { it.status == ClientStatus.GOAL || it.goalAt != null || it.releasedAt != null }
  }

  /** The slot names an admin can cheat for (not the World Locks slot). */
  fun cheatSlots(): List<String> = players.values.filter { it.game !in LOCK_GAMES && !it.complete }.map { it.name }

  /** Every slot has checked all its locations: nothing is left to cheat. */
  fun everyCheckDone(): Boolean = players.values.filter { it.game !in LOCK_GAMES }.let { slots ->
    slots.isNotEmpty() && slots.all { it.complete }
  }


  /** For cheats: every item of the slot's game, and the slot's locations not checked yet; `null` for an unknown slot. */
  fun cheatNames(slotName: String): CheatNames? {
    val p = players.values.firstOrNull { it.name == slotName && it.game !in LOCK_GAMES } ?: return null
    return CheatNames(itemNames[p.game]?.values?.sorted().orEmpty(), p.missing.map { locationName(it, p.slot) }.sorted())
  }

  /**
   * For the cheats' list (since 0.24.19): [slotName]'s unchecked locations available now, by their names, from what its
   * count of available checks is made of in [summary] and [playerDetail] (see [AvailableNow]); `null` for an unknown
   * slot, as [cheatNames].
   */
  fun availableNow(slotName: String): AvailableNow? {
    val p = players.values.firstOrNull { it.name == slotName && it.game !in LOCK_GAMES } ?: return null
    val open = p.missing.filterTo(HashSet()) { it !in p.checked }
    fun names(ids: Collection<Long>) = ids.filter { it in open }.map { locationName(it, p.slot) }.sorted()
    return AvailableNow(
      pack = packShownOf(p, packAvailableOf(p))?.let(::names),
      ours = p.available?.let { names(p.availableLocations) },
      asked = p.availableAsked != null,
    )
  }

  /** Each world's locations not checked yet, by its name (World Locks' slots left out). */
  fun openLocations(): Map<String, Set<String>> = players.values.filter { it.game !in LOCK_GAMES }
    .associate { p -> p.name to p.missing.mapTo(mutableSetOf()) { locationName(it, p.slot) } }

  /** Each world's hinted locations, by its name: where a hint says an item is, found or not. */
  fun hintedLocations(): Map<String, Set<String>> = hints.keys
    .groupBy({ players[it.findingPlayer]?.name }, { locationName(it.location, it.findingPlayer) })
    .mapNotNull { (world, locations) -> world?.let { it to locations.toSet() } }.toMap()

  /**
   * Each world's locations whose copy was hinted by its slot alone, by its name (the tracker's own: for picking the
   * next copy, never shown).
   */
  fun slotHintedLocations(): Map<String, Set<String>> = slotHints.keys
    .groupBy({ players[it.findingPlayer]?.name }, { locationName(it.location, it.findingPlayer) })
    .mapNotNull { (world, locations) -> world?.let { it to locations.toSet() } }.toMap()

  /**
   * The copy of [item] for [receiver] at [location] of [finder] (slot names, as the spoiler log has them) by slots and
   * IDs, for a hint of only its slot; `null` when one of them isn't known (the location among the finder's own, the
   * item among the receiver's game's). A key's receiver is the lock slot (World Locks or Lockageddon).
   */
  fun slotHintOf(receiver: String, finder: String, item: String, location: String): SlotHint? {
    val to = players.values.firstOrNull { it.name == receiver } ?: return null
    val from = players.values.firstOrNull { it.name == finder && it.game !in LOCK_GAMES } ?: return null
    val at = (from.missing + from.checked).firstOrNull { locationName(it, from.slot) == location } ?: return null
    val id = listOfNotNull(gameOf(to.slot), "Archipelago")
      .firstNotNullOfOrNull { game -> itemNames[game]?.entries?.firstOrNull { it.value == item }?.key } ?: return null
    return SlotHint(to.slot, from.slot, id, at)
  }

  /** [slot]'s game and the names of all its locations, checked ones and the ones left; `null`: no such slot. */
  fun locationsOf(slot: Int): Pair<String, Set<String>>? = players[slot]?.let { p ->
    p.game to (p.missing + p.checked).mapTo(mutableSetOf()) { locationName(it, slot) }
  }

  /** Each world's checked locations, by its name (World Locks' slots left out). */
  fun checkedLocations(): Map<String, Set<String>> = players.values.filter { it.game !in LOCK_GAMES }
    .associate { p -> p.name to p.checked.mapTo(mutableSetOf()) { locationName(it, p.slot) } }

  /**
   * The slots still locked, for the lock cheats: each one's name, its key, and the World Locks slot that gets the key
   * (by their names).
   */
  fun lockedSlots(): List<Triple<String, String, String>> {
    val lockSlot = lockSlots().firstNotNullOfOrNull { players[it]?.name } ?: return emptyList()
    return players.values.filter { it.game !in LOCK_GAMES }.sortedBy { it.slot }.mapNotNull { p ->
      lockOf(p.slot)?.takeIf { !it.unlocked }?.let { Triple(p.name, it.key, lockSlot) }
    }
  }

  /** Whether [slot] is still locked: it starts locked and none of its keys is found yet. */
  fun stillLocked(slot: Int): Boolean = lockOf(slot)?.unlocked == false

  /** The keys that open [slotName]'s world (raw names, as the lock slot's data has them); any one of them opens it. */
  fun keysTo(slotName: String): List<String> = locks.entries.filter { slotName in it.value }.map { it.key }

  /** The names of the worlds that [keyName] opens, for a key hint's refusal ([KeyNames]'s "Key to …"). */
  fun keyDisplayName(keyName: String, lockSlotName: String): String {
    val lockSlot = players.values.firstOrNull { it.name == lockSlotName }?.slot ?: return keyName
    val id = itemNames[gameOf(lockSlot)]?.entries?.firstOrNull { it.value == keyName }?.key ?: return keyName
    return displayItemName(id, lockSlot)
  }

  /** A key location the tracker has the game server check: the lock slot's name and the location's ID. */
  data class Handout(val slotName: String, val location: Long)

  /**
   * The items to hand out now: the locations of the keys the Lockageddon slot received (found, or given by *Unlock*)
   * that the room doesn't show checked and the tracker hasn't had checked yet. What worked is read from the room's
   * checked locations, not from the console (it can't say: `LOCKAGEDDON.md`, Step 1). A location sent before the game
   * server's last start and not shown checked is due again: the command may have been lost with it.
   */
  fun handoutsDue(): List<Handout> {
    val slot = lockSlots().minOrNull() ?: return emptyList()
    val p = players[slot]?.takeIf { it.game == LOCKAGEDDON_GAME } ?: return emptyList()
    val received = p.items.map { itemName(it.item, slot) }.toSet()
    return keyLocations.filter { (location, key) -> key in received && location !in p.checked && location !in handoutsSent }
      .keys.sorted().map { Handout(p.name, it) }
  }

  /** The game server was told to check [location]: not again, also after a restart (kept with the events and the baseline). */
  fun markHandoutSent(location: Long) {
    handoutsSent += location
  }

  /**
   * The game server was told to check [location] at [now] (replayed from the events after a restart): the feed gets
   * the line of what it hands out, from the scouting, unless the packet made it already.
   */
  fun onHandout(location: Long, now: Long = clock()) {
    handoutsSent += location
    val slot = lockSlots().minOrNull()
    val item = lockScouted[location]
    // A key that comes out of a key's location is a key found (the unlock line), not a handed-out item
    if (slot != null && item != null && item.player in lockSlots()) handoutsShown += location
    else if (slot != null && item != null && handoutsShown.add(location)) {
      feed(event(now, EventType.HANDOUT, sender = slot, receiver = item.player, item = item.item, location = location, flags = item.flags))
    }
    touch()
  }

  /** Slots of the World Locks game: they hold keys, they are not worlds anyone plays. */
  fun lockSlots(): Set<Int> = lockSlotSet

  /** The slots of the worlds that [keyName] opens (one, but a SyncLock's key opens several). */
  private fun lockedSlots(keyName: String): List<Int> =
    locks[keyName].orEmpty().mapNotNull { name -> players.values.firstOrNull { it.name == name }?.slot }

  /**
   * The lock of [slot], if it starts locked: the key and whether, by whom and where it was found. With several keys
   * any one opens the world: the key found, else the one hinted, else the first.
   */
  private fun lockOf(slot: Int): LockInfo? {
    val name = players[slot]?.name ?: return null
    val keys = locks.entries.filter { name in it.value }.map { it.key }.ifEmpty { return null }
    for (lockSlot in lockSlots()) {
      val received = players[lockSlot]?.items?.firstNotNullOfOrNull { item -> keys.firstOrNull { itemName(item.item, lockSlot) == it }?.let { item to it } }
      if (received != null) {
        val (item, key) = received
        val found = events.lastOrNull { it.type == EventType.UNLOCK && it.item == item.item && it.receiver == lockSlot }
        return LockInfo(key, unlocked = true, foundBy = playerName(item.player), foundAt = found?.ts, byServer = name in unlockedByServer)
      }
    }
    val hint = hints.values.firstOrNull { it.receivingPlayer in lockSlots() && itemName(it.item, it.receivingPlayer) in keys }
    if (hint == null) {
      // A key hinted by its slot alone: the world that holds it, never its location
      val bySlot = slotHints.filterKeys { it !in hints }.values
        .firstOrNull { it.receiver in lockSlots() && itemName(it.item, it.receiver) in keys }
      if (bySlot != null) {
        val world = playerName(bySlot.finder)
        return LockInfo(itemName(bySlot.item, bySlot.receiver), unlocked = false, hintedAt = world, hintSlot = world)
      }
    }
    val key = hint?.let { itemName(it.item, it.receivingPlayer) } ?: keys.first()
    val location = hint?.let { locationName(it.location, it.findingPlayer) }
    val slot = hint?.let { playerName(it.findingPlayer) }
    return LockInfo(
      key, unlocked = false, hintedAt = hint?.let { "$location (in $slot)" }, hintLocation = location, hintSlot = slot,
    )
  }

  /**
   * Keys are shown as "Key to <world>" ([KeyNames]: the game's own word, the plural and the worlds of a SyncLock's
   * key; "Key 2 to <world>" when the world has several keys) instead of the apworld's generic "World Key N".
   */
  fun displayItemName(item: Long, ownerSlot: Int): String {
    val name = itemName(item, ownerSlot)
    if (ownerSlot !in lockSlots()) return name
    val opened = lockedSlots(name).ifEmpty { return name }
    // Its place among the keys of the very same worlds, when there are several
    val same = locks.entries.filter { it.value == locks[name] }.map { it.key }
    val number = if (same.size > 1) same.indexOf(name) + 1 else null
    return KeyNames.of(opened.map(::playerName), opened.map(::gameOf), number)
  }

  fun playerName(slot: Int): String = when (slot) {
    0 -> "Server"
    else -> players[slot]?.alias ?: groups[slot]?.name ?: "Player $slot"
  }

  private fun gameOf(slot: Int): String? = players[slot]?.game ?: groups[slot]?.game

  /** Items and locations are named in the game of their owner, or in the generic "Archipelago" game. */
  private fun lookup(names: Map<String, Map<Long, String>>, id: Long, ownerSlot: Int): String? =
    listOfNotNull(gameOf(ownerSlot), "Archipelago").firstNotNullOfOrNull { names[it]?.get(id) }

  fun itemName(item: Long, ownerSlot: Int): String = lookup(itemNames, item, ownerSlot) ?: "Item $item"

  fun locationName(location: Long, ownerSlot: Int): String =
    lookup(locationNames, location, ownerSlot) ?: "Location $location"

  // ------------------------------------------------------------------------------------------------------- output

  fun summary(
    title: String,
    error: String?,
    people: Map<String, List<String>> = emptyMap(),
    pointHints: Boolean = true,
    autoHints: Boolean = true,
    maxEvents: Int = 200,
  ): Summary {
    val costPercent = hintCost ?: 0
    val lockSlots = lockSlots()
    val personOf = people.flatMap { (person, worlds) -> worlds.map { it to person } }.toMap()
    // Every slot's received items by the slot whose location held them
    val sentBy = players.values.flatMap { it.items }.groupingBy { it.player }.eachCount()
    val list = players.values.filter { it.slot !in lockSlots }.map { p ->
      val total = p.total
      val lock = lockOf(p.slot)
      val checks = progressionChecks(p)
      val packAvailable = packShownOf(p, packAvailableOf(p, lock))
      PlayerSummary(
        slot = p.slot,
        name = p.alias,
        game = p.game,
        checked = p.checked.size,
        total = total,
        percent = percent(p.checked.size, total),
        status = statusOf(p, lock),
        online = p.online > 0,
        connections = p.online,
        lastActivity = p.lastActivity,
        itemsReceived = p.items.size,
        itemsSent = sentBy[p.slot] ?: 0,
        progressionReceived = progressionReceived(p),
        progressionChecks = checks?.locations,
        progressionChecked = checks?.checked ?: 0,
        sent = checks?.sent,
        // The pack's own logic's where it judged an open check (never for a slot still locked) and the slot's choice
        // isn't the session's logic, live only while its PopTracker reports and the tracker is connected
        available = packAvailable?.size ?: p.available,
        availablePack = packAvailable?.let { p.packLive && connected },
        finishable = p.finishable,
        deaths = p.deaths,
        trapLinks = p.trapLinks,
        hintPoints = p.hintPoints,
        // As MultiServer's Context.get_hint_cost
        hintCost = if (costPercent == 0) 0 else maxOf(1, (costPercent * 0.01 * total).toInt()),
        person = personOf[p.name],
        playTimeMs = p.playTimeMs,
        onlineSince = p.openSession?.start,
        firstCheckAt = p.firstCheckAt,
        goalAt = p.goalAt,
        releasedAt = p.releasedAt,
        lastCheckAt = p.lastCheckAt,
        completedAt = p.lastCheckAt?.takeIf { p.complete },
        lock = lock,
        logicMismatch = p.logicMismatch,
      )
    }
    val checked = list.sumOf { it.checked }
    // Found at a location, not the starting inventory (no location) or a cheat's
    val sent = players.values.filter { it.slot !in lockSlots }.flatMap { p -> p.items.filter { it.location >= 0 } }
    val total = list.sumOf { it.total }
    return Summary(
      title = title,
      connected = connected,
      error = error,
      seedName = seedName,
      serverVersion = serverVersion,
      generatorVersion = generatorVersion,
      hintCost = hintCost,
      hintSettings = HintSettings(pointHints, autoHints, costPercent, checkPoints),
      startedAt = startedAt,
      version = version,
      totals = Totals(
        checked = checked,
        total = total,
        percent = percent(checked, total),
        players = list.size,
        goals = list.count { it.status.done },
        online = list.count { it.online },
        locked = list.count { it.lock?.unlocked == false },
        lockable = list.count { it.lock != null },
        itemsSent = sent.size,
        progressionSent = sent.count { it.flags and ItemFlags.PROGRESSION != 0 },
        trapsSent = sent.count { it.flags and ItemFlags.TRAP != 0 },
        deaths = deaths,
        trapLinks = trapLinks,
      ),
      people = people(list, people),
      players = list,
      events = shownEvents().takeLast(maxEvents).map(::render),
      hints = renderHints(),
    )
  }

  fun playerDetail(slot: Int): PlayerDetail? {
    val p = players[slot] ?: return null
    val checks = progressionChecks(p)
    val packAvailable = packAvailableOf(p)
    // The count by the slot's choice where both know it; the pack's list goes with it whatever the choice (the maps)
    val by = availableByOf(p, packAvailable)
    val packShown = packShownOf(p, packAvailable)
    return PlayerDetail(
      slot = slot,
      name = p.alias,
      game = p.game,
      items = p.items.map { (item, location, sender, flags) ->
        ReceivedItemView(
          item = displayItemName(item, slot),
          from = playerName(sender),
          location = if (sender != 0) locationName(location, sender) else "",
          flags = flags,
        )
      },
      missing = p.missing.map { locationName(it, slot) }.sorted(),
      checked = p.checked.size,
      total = p.total,
      progressionReceived = progressionReceived(p),
      progressionChecks = checks?.locations,
      progressionChecked = checks?.checked ?: 0,
      sent = checks?.sent,
      // As in the summary: the pack's where it judged an open check, unless the slot's choice is the session's logic
      available = packShown?.size ?: p.available,
      // Still remaining (a check since the last count is no longer available); always the session logic's
      availableLocations = (p.availableLocations intersect p.missing.toSet()).map { locationName(it, slot) }.sorted(),
      availablePack = packShown?.let { p.packLive && connected },
      packAvailableLocations = packAvailable?.map { locationName(it, slot) }?.sorted(),
      availableBy = by,
      finishable = p.finishable,
      deaths = p.deaths,
      trapLinks = p.trapLinks,
      sessions = p.sessions.toList(),
      hintPoints = p.hintPoints,
      // Every slot's received items that came from this one's locations
      sentItems = players.values.flatMap { receiver ->
        receiver.items.filter { it.player == slot }.map { (item, location, _, flags) ->
          SentItemView(
            item = displayItemName(item, receiver.slot),
            to = playerName(receiver.slot),
            location = locationName(location, slot),
            flags = flags,
          )
        }
      }.sortedBy { it.location },
      map = p.map?.let { map ->
        MapView(
          map.regions.map { region -> MapRegionView(region.name, region.locations.map { locationName(it, slot) }) }, map.links,
          // What its logic didn't reach when last asked
          blocked = p.reachedRegions?.let { reached -> map.regions.indices.filter { it !in reached } }.orEmpty(),
          needs = mapNeeds(p),
        )
      },
      logicMismatch = p.logicMismatch,
    )
  }

  /**
   * The items that open [p]'s blocked regions, by their names only: where one is (its slot, its check) the map never
   * says, hinted or not, so the hints aren't read here.
   */
  private fun mapNeeds(p: Player): List<MapNeedView> {
    val reached = p.reachedRegions ?: return emptyList()
    return p.regionNeeds.filterKeys { it !in reached }.toSortedMap().flatMap { (region, codes) ->
      codes.map { MapNeedView(region, displayItemName(it, p.slot)) }
    }
  }

  /**
   * The feed as it is shown: without the server's chat line of a hint of only the slot (MultiServer says it to
   * everyone; the feed has its hint line already). Left out when shown, whichever of the two was kept first; a console
   * line of the very same text goes with it.
   */
  /** Every event the feed keeps ([MAX_EVENTS]), oldest first, as shown: the events route's. */
  fun feedEvents(): List<FeedEvent> = shownEvents().map(::render)

  private fun shownEvents(): List<FeedEvent> {
    if (slotHints.isEmpty()) return events.toList()
    // As the feed keeps a chat line ([chatLine])
    val lines = slotHints.values.mapTo(mutableSetOf()) { playerText(chatLineOf(it), MAX_CHAT) }
    return events.filterNot { it.type == EventType.CHAT && it.slot == 0 && it.message in lines }
  }

  fun render(e: FeedEvent): FeedEvent {
    val receiver = e.receiver ?: 0
    return when (e.type) {
      EventType.ITEM -> {
        val sender = e.sender ?: 0
        e.copy(
          senderName = playerName(sender), receiverName = playerName(receiver),
          itemName = displayItemName(e.item ?: 0, receiver), locationName = locationName(e.location ?: 0, sender),
        )
      }

      EventType.UNLOCK -> {
        val sender = e.sender ?: 0
        val worlds = lockedSlots(itemName(e.item ?: 0, receiver))
        e.copy(
          slot = worlds.firstOrNull(), playerName = worlds.takeIf { it.isNotEmpty() }?.let { KeyNames.list(it.map(::playerName)) },
          senderName = playerName(sender),
          itemName = displayItemName(e.item ?: 0, receiver), locationName = locationName(e.location ?: 0, sender),
        )
      }

      EventType.HANDOUT -> {
        val sender = e.sender ?: 0
        // The key whose location it was: its worlds
        val worlds = keyLocations[e.location ?: 0]?.let(::lockedSlots).orEmpty()
        e.copy(
          slot = worlds.firstOrNull(), playerName = worlds.takeIf { it.isNotEmpty() }?.let { KeyNames.list(it.map(::playerName)) },
          senderName = playerName(sender), receiverName = playerName(receiver),
          itemName = displayItemName(e.item ?: 0, receiver), locationName = locationName(e.location ?: 0, sender),
        )
      }

      EventType.HINT -> {
        val finder = e.finder ?: 0
        e.copy(
          finderName = playerName(finder), receiverName = playerName(receiver),
          itemName = displayItemName(e.item ?: 0, receiver),
          // A hint of only the slot has no location: no name either (not "Location 0")
          locationName = e.location?.let { locationName(it, finder) },
        )
      }

      else -> e.slot?.let { e.copy(playerName = playerName(it)) } ?: e
    }
  }

  /**
   * The hints: Archipelago's, and the copies hinted by their slot alone that no hint of Archipelago's names yet (one
   * row each, without the location: [HintView.slotOnly]; found once that location is checked).
   */
  fun renderHints(): List<HintView> = (hints.values.map { h ->
    HintView(
      receivingPlayer = h.receivingPlayer,
      findingPlayer = h.findingPlayer,
      location = h.location,
      item = h.item,
      found = h.found,
      entrance = h.entrance,
      itemFlags = h.itemFlags,
      status = h.status,
      finderName = playerName(h.findingPlayer),
      receiverName = receiverNameOf(h.item, h.receivingPlayer),
      itemName = displayItemName(h.item, h.receivingPlayer),
      locationName = locationName(h.location, h.findingPlayer),
    )
  } + slotHints.filterKeys { it !in hints }.values.map { h ->
    HintView(
      receivingPlayer = h.receiver,
      findingPlayer = h.finder,
      // Never its location, in no form
      location = 0,
      item = h.item,
      found = players[h.finder]?.checked?.contains(h.location) == true,
      itemFlags = slotHintFlags(h),
      finderName = playerName(h.finder),
      receiverName = receiverNameOf(h.item, h.receiver),
      itemName = displayItemName(h.item, h.receiver),
      locationName = "",
      slotOnly = true,
    )
  }).sortedWith(compareBy<HintView> { it.found }.thenBy { it.receiverName }.thenBy { it.itemName })

  /** A key is "for" the worlds it unlocks, not for the World Locks slot that technically receives it. */
  private fun receiverNameOf(item: Long, receiver: Int): String =
    if (receiver in lockSlots()) {
      lockedSlots(itemName(item, receiver)).takeIf { it.isNotEmpty() }?.let { KeyNames.list(it.map(::playerName)) } ?: playerName(receiver)
    } else playerName(receiver)

  // ------------------------------------------------------------------------------------------------------ baseline

  /**
   * What the tracker's history file of before held ([text], the baseline), as it wrote it every 15 s until 0.19.10;
   * a test makes one so. The events after its [serverCursor] are replayed onto it.
   */
  internal fun historyJson(): String = ApiJson.encodeToString(SavedState.serializer(), saved(all = false))

  /**
   * Everything its events have made of the state, up to [serverCursor] (who is connected too): kept with a running
   * session's live snapshot as the baseline the events after it are replayed onto, so a restart replays only what came
   * after.
   */
  internal fun keptJson(): String = ApiJson.encodeToString(SavedState.serializer(), saved(all = true))

  private fun saved(all: Boolean) = SavedState(
    seedName, eventSeq, events.toList(), serverCursor = serverCursor,
    lastActivity = players.mapNotNull { (s, p) -> p.lastActivity?.let { s to it } }.toMap(),
    sessions = players.filterValues { it.sessions.isNotEmpty() }.mapValues { it.value.sessions.toList() },
    firstCheckAt = players.mapNotNull { (s, p) -> p.firstCheckAt?.let { s to it } }.toMap(),
    goalAt = players.mapNotNull { (s, p) -> p.goalAt?.let { s to it } }.toMap(),
    savedAt = clock(),
  ).let { history ->
    if (!all) return@let history
    history.copy(
      online = players.mapValues { it.value.online }.filterValues { it > 0 },
      lastCheckAt = players.mapNotNull { (s, p) -> p.lastCheckAt?.let { s to it } }.toMap(),
      releasedAt = players.mapNotNull { (s, p) -> p.releasedAt?.let { s to it } }.toMap(),
      deaths = players.mapValues { it.value.deaths }.filterValues { it > 0 },
      trapLinks = players.mapValues { it.value.trapLinks }.filterValues { it > 0 },
      totalDeaths = deaths,
      totalTrapLinks = trapLinks,
      unlockedByServer = unlockedByServer.toSet(),
      handoutsSent = handoutsSent.toSet(),
      handoutsShown = handoutsShown.toSet(),
      slotHints = slotHints.values.toList(),
      packItems = lastPackItems(),
      availableBy = players.mapNotNull { (s, p) -> p.availableBy?.let { s to it } }.toMap(),
      cheatSends = cheatSends.mapValues { it.value.toSet() },
    )
  }

  /** Reads the baseline ([historyJson]); it is only applied by [applySaved], once the seed is known to match. */
  fun loadSaved(text: String?) {
    saved = text?.let { runCatching { ApiJson.decodeFromString(SavedState.serializer(), it) }.getOrNull() }
  }

  fun applySaved() {
    val data = saved ?: return
    // The seed isn't known yet (no room.json, no connection): it stays for when it is
    if (seedName == null) return
    saved = null
    if (data.seedName != seedName) return
    // Events that arrived before the history was restored come after it
    val current = events.map { it.copy(id = it.id + data.eventSeq) }
    events.clear()
    events.addAll(data.events + current)
    while (events.size > MAX_EVENTS) events.removeFirst()
    eventSeq += data.eventSeq
    serverCursor = maxOf(serverCursor, data.serverCursor)
    data.lastActivity.forEach { (s, ts) ->
      players[s]?.let { p -> if (p.lastActivity.let { it == null || ts > it }) p.lastActivity = ts }
    }
    data.sessions.forEach { (s, saved) ->
      val p = players[s] ?: return@forEach
      // Still connected when it was kept (a state kept while running): the events after it say when they left
      val online = data.online?.get(s)?.takeIf { it > 0 && p.sessions.isEmpty() && p.online == 0 && saved.lastOrNull()?.end == null }
      // Else sessions still open at the last save were cut by the restart
      val closed = saved.mapIndexed { i, it ->
        if (it.end == null && !(online != null && i == saved.lastIndex)) it.copy(end = data.savedAt ?: it.start, cut = true) else it
      }
      p.sessions = (closed + p.sessions).takeLast(MAX_SESSIONS).toMutableList()
      if (online != null) p.online = online
    }
    data.firstCheckAt.forEach { (s, ts) -> players[s]?.let { p -> p.firstCheckAt = minOf(ts, p.firstCheckAt ?: ts) } }
    data.goalAt.forEach { (s, ts) -> players[s]?.let { p -> p.goalAt = minOf(ts, p.goalAt ?: ts) } }
    data.lastCheckAt.forEach { (s, ts) -> players[s]?.let { p -> p.lastCheckAt = maxOf(ts, p.lastCheckAt ?: ts) } }
    data.releasedAt.forEach { (s, ts) -> players[s]?.let { p -> p.releasedAt = minOf(ts, p.releasedAt ?: ts) } }
    data.deaths.forEach { (s, n) -> players[s]?.let { p -> p.deaths += n } }
    data.trapLinks.forEach { (s, n) -> players[s]?.let { p -> p.trapLinks += n } }
    deaths += data.totalDeaths
    trapLinks += data.totalTrapLinks
    unlockedByServer += data.unlockedByServer
    handoutsSent += data.handoutsSent
    handoutsShown += data.handoutsShown
    // A cheat's sends still to come when it was kept: they come among the events after it
    data.cheatSends.forEach { (s, locations) -> cheatSends.getOrPut(s) { mutableSetOf() }.addAll(locations) }
    // Before the ones heard since, in their order
    val since = slotHints.toMap()
    slotHints.clear()
    data.slotHints.forEach { slotHints[HintKey(it.finder, it.location)] = it }
    since.forEach { (key, hint) -> slotHints.putIfAbsent(key, hint) }
    // The last items known when it was kept, where none were reported since (never shown of another pack: see the routes)
    data.packItems.forEach { (s, items) -> players[s]?.let { p -> if (p.packItems == null) p.packItems = items } }
    // Each slot's choice of the logic that counts its available checks, where none was made since
    data.availableBy.forEach { (s, by) -> players[s]?.let { p -> if (p.availableBy == null) p.availableBy = by } }
    // The history file had no release times: its feed has them (its last 500 events)
    data.events.filter { it.type == EventType.RELEASE }.forEach { e ->
      e.slot?.let { players[it] }?.let { p -> p.releasedAt = minOf(e.ts, p.releasedAt ?: e.ts) }
    }
    touch()
  }
}

/**
 * Groups the worlds by person: first the people of `session.yaml` in its order, then every world nobody claimed as a
 * person of its own.
 */
private fun people(worlds: List<PlayerSummary>, people: Map<String, List<String>>): List<PersonSummary> {
  val byName = worlds.associateBy { it.name }
  val claimed = mutableSetOf<Int>()
  val groups = people.map { (person, names) ->
    person to names.mapNotNull { byName[it] }.also { list -> list.forEach { claimed += it.slot } }
  } + worlds.filter { it.slot !in claimed }.map { it.name to listOf(it) }
  return groups.filter { it.second.isNotEmpty() }.map { (person, list) ->
    val checked = list.sumOf { it.checked }
    val total = list.sumOf { it.total }
    PersonSummary(
      name = person,
      slots = list.map { it.slot },
      checked = checked,
      total = total,
      percent = percent(checked, total),
      goals = list.count { it.status.done },
      online = list.any { it.online },
      lastActivity = list.mapNotNull { it.lastActivity }.maxOrNull(),
      playTimeMs = list.sumOf { it.playTimeMs },
    )
  }
}

/**
 * A release this soon after the slot's goal is the automatic one (release mode `auto`): MultiServer sends `Goal`, then
 * (`Collect` and) `Release` in the same moment (`on_goal_achieved`).
 */
private const val AUTO_RELEASE_MS = 5_000L

/** The first that applies; see [PlayerStatus]. */
internal fun statusOf(p: Player, lock: LockInfo?): PlayerStatus {
  val goal = p.goalAt ?: if (p.status == ClientStatus.GOAL) Long.MAX_VALUE else null
  val released = p.releasedAt
  val atGoal = released != null && goal != null && released - goal in 0..AUTO_RELEASE_MS
  return when {
    released != null && !atGoal -> PlayerStatus.RELEASED
    p.complete -> PlayerStatus.COMPLETE
    goal != null -> PlayerStatus.GOAL
    lock?.unlocked == false -> PlayerStatus.LOCKED
    p.online > 0 -> PlayerStatus.ONLINE
    p.sessions.isNotEmpty() && p.checked.isNotEmpty() -> PlayerStatus.IDLE
    else -> PlayerStatus.NOT_STARTED
  }
}

/**
 * [part] of [total] in percent, to a tenth. 100 only when nothing is left: 4 998 of 5 000 is 99.9, not a rounded 100.0
 * (what is complete goes by it, [net.eratiem.randogeddon.server.session.completed]).
 */
internal fun percent(part: Int, total: Int): Double = when {
  total == 0 -> 0.0
  part >= total -> 100.0
  else -> minOf(round(1000.0 * part / total) / 10, 99.9)
}

private fun formatVersion(v: JsonObject): String = "${v.int("major") ?: 0}.${v.int("minor") ?: 0}.${v.int("build") ?: 0}"

/** `NetworkSlot` arrives as an object (`{"name", "game", "type", ...}`) or, from older servers, as a list. */
private fun slotFields(info: JsonElement): Triple<String, String, Int> = when (info) {
  is JsonObject -> Triple(info.string("name")!!, info.string("game")!!, info.int("type")!!)
  else -> info.jsonArray.let { Triple(it[0].jsonPrimitive.content, it[1].jsonPrimitive.content, it[2].jsonPrimitive.int) }
}
