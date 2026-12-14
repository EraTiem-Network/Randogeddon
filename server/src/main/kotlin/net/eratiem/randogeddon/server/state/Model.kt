package net.eratiem.randogeddon.server.state

import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive
import net.eratiem.randogeddon.server.util.int
import net.eratiem.randogeddon.server.util.long
import net.eratiem.randogeddon.shared.AvailableBy
import net.eratiem.randogeddon.shared.ConnectionSession
import net.eratiem.randogeddon.shared.PopTrackerReport
import net.eratiem.randogeddon.shared.SlotMap

/** `NetUtils.ClientStatus` */
object ClientStatus {
  const val UNKNOWN = 0
  const val READY = 10
  const val GOAL = 30
}

/** `NetUtils.SlotType` */
object SlotType {
  const val PLAYER = 1
  const val GROUP = 2
}

/** The game of the World Locks apworld (apworlds/world_locks); its slot holds the keys of the locked worlds. */
const val WORLD_LOCKS_GAME = "World Locks"

/** The game of the Lockageddon apworld (apworlds/lockageddon); its slot holds the keys of the locked worlds. */
const val LOCKAGEDDON_GAME = "Lockageddon"

/** The games whose slot holds keys: a session made before Lockageddon has World Locks', a new one Lockageddon's. */
val LOCK_GAMES = setOf(WORLD_LOCKS_GAME, LOCKAGEDDON_GAME)

const val MAX_SESSIONS = 200

/** A session cut by a tracker restart continues if the world is seen again within this time. */
const val SESSION_MERGE_GAP_MS = 5 * 60_000L

/** The location of an item in the starting inventory, as MultiServer sends it. */
const val STARTING_INVENTORY = -2L

/** One `NetworkItem`: the item, the location it was found at, the player it came from (or went to) and its flags. */
data class NetworkItem(val item: Long, val location: Long, val player: Int, val flags: Int)

class Player(val slot: Int, val name: String, val game: String) {
  var alias: String = name
  var checked: MutableSet<Long> = mutableSetOf()
  var missing: MutableSet<Long> = mutableSetOf()

  /** Received items; [NetworkItem.player] is the sender. */
  var items: MutableList<NetworkItem> = mutableListOf()
  var status: Int = ClientStatus.UNKNOWN

  /** Game clients connected to this slot, counted from Join/Part since the tracker connected. */
  var online: Int = 0
  /** When it was released ([Release] message); with [goalAt] it tells the automatic release at the goal. */
  var releasedAt: Long? = null
  /** Its newest check: the newest `ItemSend` it found. */
  var lastCheckAt: Long? = null
  var lastActivity: Long? = null
  var hintPoints: Int? = null
  var sessions: MutableList<ConnectionSession> = mutableListOf()
  var firstCheckAt: Long? = null
  var goalAt: Long? = null
  /** The deaths it passed on by DeathLink, the traps by TrapLink. */
  var deaths: Int = 0
  var trapLinks: Int = 0
  /** Its checks available now, as the session's logic last counted them; `null`: not known. */
  var available: Int? = null
  /** Which of its locations those are (their IDs), as the logic counted them last. */
  var availableLocations: Set<Long> = emptySet()
  /** Its goal is in reach with the items it has, as the logic said when last asked; `null`: not known. */
  var finishable: Boolean? = null
  /**
   * Its received items, its checks and the keys the World Locks slot had received when the logic was last asked about
   * it (asked again once one of them changes: a key found can open its world).
   */
  var availableAsked: Triple<Int, Int, Int>? = null
  /** Why its logic's rebuild doesn't fit the seed, as the logic said when last asked; `null`: it fits. */
  var logicMismatch: String? = null
  /** Its map, as the session's logic gave it; [mapAsked]: asked for since the logic was built (once, answer or not). */
  var map: SlotMap? = null
  var mapAsked: Boolean = false
  /** Which of its map's regions its logic reached when last asked (their indices); `null`: not known. */
  var reachedRegions: Set<Int>? = null
  /** For each of its blocked regions (their indices), the item IDs still to come of which one opens it, as the logic said. */
  var regionNeeds: Map<Int, List<Long>> = emptyMap()

  /**
   * The open checks the pack's own logic judged when last asked (location IDs: a visible section with a level, see
   * `packCountOf`), and of those the ones it reaches ([packReachable]); `null`: none kept, its count is the session
   * logic's. [packLive]: its PopTracker reported it now (else it is the last known).
   */
  var packJudged: Set<Long>? = null
  var packReachable: Set<Long> = emptySet()
  var packLive: Boolean = false

  /**
   * Its items as its PopTracker last reported them (a running one's report with only its pack, its items and when: see
   * `SessionState.onPackItems`); `null`: none known. The last known while no PopTracker runs; never in its summary or
   * details (they go to every viewer on every change), only to who asks for them.
   */
  var packItems: PopTrackerReport? = null

  /**
   * Which logic counts its available checks where both know them (`SessionState.availableByOf`), as chosen in its
   * panel; `null`: never chosen, the pack's ([AvailableBy.PACK]). Kept with the state ([SessionState.keptJson]).
   */
  var availableBy: AvailableBy? = null

  /**
   * Its checks available now where the pack's logic counts them, the one rule for its count and its list: of its open
   * locations, those the pack judged where it reaches them, the others where the session's logic does
   * ([availableLocations]); `null`: none kept, or the pack judged none of those still open (the session's logic counts).
   */
  fun packAvailable(): Set<Long>? {
    val judged = packJudged ?: return null
    val open = missing.filter { it !in checked }
    if (open.none { it in judged }) return null
    return open.filterTo(sortedSetOf()) { if (it in judged) it in packReachable else it in availableLocations }
  }

  val openSession: ConnectionSession? get() = sessions.lastOrNull()?.takeIf { it.end == null }

  /** Every location checked (by playing, or by a release). */
  val complete: Boolean get() = total > 0 && missing.isEmpty()

  /** Finished sessions only; the open one is added by whoever knows the current time. */
  val playTimeMs: Long get() = sessions.sumOf { s -> s.end?.let { it - s.start } ?: 0 }

  fun goOnline(now: Long, implicit: Boolean) {
    if (openSession != null) return
    val last = sessions.lastOrNull()
    val lastEnd = last?.end
    if (last != null && last.cut && lastEnd != null && now - lastEnd <= SESSION_MERGE_GAP_MS) {
      // Only the tracker was gone: the same session goes on
      sessions[sessions.lastIndex] = last.copy(end = null, cut = false)
      return
    }
    sessions += ConnectionSession(now, implicit = implicit)
    while (sessions.size > MAX_SESSIONS) sessions.removeFirst()
  }

  /** [cut]: the tracker stops seeing the world (restart, lost server), the client itself may still be there. */
  fun goOffline(now: Long, cut: Boolean = false) {
    openSession?.let { sessions[sessions.lastIndex] = it.copy(end = now, cut = cut) }
  }

  /** Its locations, checked or not (a location in both counts once). */
  val total: Int get() = checked.size + missing.count { it !in checked }
}

/** `NetworkItem` arrives as `{"item", "location", "player", "flags", "class"}` or as a list. */
internal fun networkItem(raw: JsonElement): NetworkItem = when (raw) {
  is JsonObject -> NetworkItem(raw.long("item")!!, raw.long("location")!!, raw.int("player")!!, raw.int("flags") ?: 0)
  else -> raw.jsonArray.let {
    NetworkItem(it[0].jsonPrimitive.long, it[1].jsonPrimitive.long, it[2].jsonPrimitive.int, it.getOrNull(3)?.jsonPrimitive?.int ?: 0)
  }
}
