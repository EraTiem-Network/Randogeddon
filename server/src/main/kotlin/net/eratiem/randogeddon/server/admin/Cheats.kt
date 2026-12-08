package net.eratiem.randogeddon.server.admin

import io.ktor.http.HttpStatusCode
import java.lang.invoke.MethodHandles
import java.time.Instant
import kotlin.coroutines.cancellation.CancellationException
import kotlin.random.asKotlinRandom
import kotlin.random.Random
import net.eratiem.randogeddon.server.session.Placement
import net.eratiem.randogeddon.database.CheatEntry
import net.eratiem.randogeddon.database.CheatLogStore
import net.eratiem.randogeddon.server.session.LiveSession
import net.eratiem.randogeddon.server.session.LiveSessions
import net.eratiem.randogeddon.server.session.require
import net.eratiem.randogeddon.server.session.Spoilers
import net.eratiem.randogeddon.server.util.logger
import net.eratiem.randogeddon.server.util.secureRandom
import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.server.session.stepLocation
import net.eratiem.randogeddon.server.state.AvailableNow
import net.eratiem.randogeddon.server.state.CheckedLocation
import net.eratiem.randogeddon.server.state.SlotHint
import net.eratiem.randogeddon.shared.AvailableUnknown
import net.eratiem.randogeddon.shared.HintDetail
import net.eratiem.randogeddon.shared.HintPick
import net.eratiem.randogeddon.shared.CheatLogEntry
import net.eratiem.randogeddon.shared.CheatNames
import net.eratiem.randogeddon.shared.CheatPick
import net.eratiem.randogeddon.shared.CheatRequest
import net.eratiem.randogeddon.shared.CheatView
import net.eratiem.randogeddon.shared.GameServerStatus
import net.eratiem.randogeddon.shared.IncomingCheck
import net.eratiem.randogeddon.shared.LOCK_CHEATS
import net.eratiem.randogeddon.shared.LockedSlot
import net.eratiem.randogeddon.shared.LogicProgress
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.MAX_CHEAT_COPIES
import net.eratiem.randogeddon.shared.MAX_CHEAT_PICKS
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.Refusal
import org.koin.core.annotation.Single

private val logger = logger(MethodHandles.lookup().lookupClass())

private val HINTS = setOf(CheatAction.HINT, CheatAction.HINT_LOCATION)
private val NEEDS_VALUE = setOf(CheatAction.ITEM, CheatAction.LOCATION, CheatAction.HINT, CheatAction.HINT_LOCATION)

/**
 * A word for MultiServer's console, which splits most commands like a shell (shlex): in double quotes, `\` and `"`
 * escaped, without control characters (a line break would start another command). `/release` and `/collect` take
 * the rest of the line as it is instead, so the name goes there unquoted ([consoleText]).
 */
internal fun consoleWord(text: String): String = "\"" + consoleText(text).replace("\\", "\\\\").replace("\"", "\\\"") + "\""

/** [text] for the console as it is, without control characters. */
internal fun consoleText(text: String): String = text.filterNot { it.isISOControl() }

/** The server console command of a cheat. */
internal fun cheatCommand(action: CheatAction, slot: String, value: String?): String {
  val target = consoleWord(slot)
  val what = value?.let(::consoleWord).orEmpty()
  return when (action) {
    CheatAction.ITEM -> "/send $target $what"
    CheatAction.LOCATION -> "/send_location $target $what"
    CheatAction.RELEASE -> "/release ${consoleText(slot)}"
    CheatAction.COLLECT -> "/collect ${consoleText(slot)}"
    CheatAction.HINT -> "/hint $target $what"
    CheatAction.HINT_LOCATION -> "/hint_location $target $what"
    // [slot]: the world the key's location is in (Unlock without the placements is a /send, see runLock)
    CheatAction.KEY_LOCATION -> "/send_location $target $what"
    CheatAction.KEY_HINT -> "/hint_location $target $what"
    CheatAction.UNLOCK -> "/send_location $target $what"
  }
}

/**
 * One copy of [item] for the slot [slot] to hint: a placement of it whose location is neither checked ([checked]) nor
 * hinted ([hinted]) in its world; `null` when none is left. Archipelago's `/hint` would name every copy. The copies at
 * [first] (by world) come first, if one of them is left (a hint with its location names a copy hinted by its slot
 * alone first). [pick]: by chance, or the first in [playthrough] (its steps' locations in order, as world to
 * location); a copy the playthrough doesn't have comes after those, in the spoiler log's order.
 */
internal fun pickHint(
  placed: List<Placement>,
  slot: String,
  item: String,
  checked: Map<String, Set<String>>,
  hinted: Map<String, Set<String>>,
  random: Random,
  pick: HintPick = HintPick.RANDOM,
  playthrough: List<Pair<String, String>> = emptyList(),
  first: Map<String, Set<String>> = emptyMap(),
): Placement? {
  val left = unhinted(placed, slot, checked, hinted).filter { it.item == item }
  val copies = left.filter { it.location in first[it.finder].orEmpty() }.ifEmpty { left }
  if (pick == HintPick.RANDOM) return copies.randomOrNull(random)
  val order = playthrough.withIndex().associate { (n, step) -> step to n }
  return copies.minByOrNull { order[it.finder to it.location] ?: Int.MAX_VALUE }
}

/**
 * The key for a key hint of a locked world: a placement of one of its [keys] for [lockSlot] at a location still open
 * ([open], by world) and not hinted ([hinted]); any one of them opens the world. The ones at [first] (by world) come
 * first, if one is left (a hint with its location names a key hinted by its slot alone first). `null` when none is
 * left: a SyncLock's key hinted for one of its worlds is hinted for all of them.
 */
internal fun pickKeyHint(
  placed: List<Placement>,
  lockSlot: String,
  keys: Collection<String>,
  open: Map<String, Set<String>>,
  hinted: Map<String, Set<String>>,
  first: Map<String, Set<String>> = emptyMap(),
): Placement? {
  val left = placed.filter {
    it.receiver == lockSlot && it.item in keys && it.location in open[it.finder].orEmpty() && it.location !in hinted[it.finder].orEmpty()
  }
  return left.firstOrNull { it.location in first[it.finder].orEmpty() } ?: left.firstOrNull()
}

/**
 * The key a key hint names, as [pickKeyHint] picks it ([hinted]: Archipelago's hints, [slotHinted]: those of only the
 * slot). Only the slot ([HintDetail.SLOT]): a key hinted neither way; `null` without the spoiler log's placements, so
 * such a hint never names a location. With its location: a key hinted by its slot alone first, else one not hinted,
 * else [fallback] (the lock's own key, as before 0.24).
 */
internal fun keyHintPlacement(
  detail: HintDetail,
  placed: List<Placement>,
  lockSlot: String,
  keys: Collection<String>,
  open: Map<String, Set<String>>,
  hinted: Map<String, Set<String>>,
  slotHinted: Map<String, Set<String>>,
  fallback: Placement? = null,
): Placement? = when (detail) {
  HintDetail.SLOT -> pickKeyHint(placed, lockSlot, keys, open, both(hinted, slotHinted))
  HintDetail.LOCATION -> pickKeyHint(placed, lockSlot, keys, open, hinted, first = slotHinted) ?: fallback
}

/** The locations of [a] and of [b], by world. */
internal fun both(a: Map<String, Set<String>>, b: Map<String, Set<String>>): Map<String, Set<String>> =
  (a.keys + b.keys).associateWith { a[it].orEmpty() + b[it].orEmpty() }

/** The placements of the slot's items that are neither checked nor hinted yet. */
internal fun unhinted(placed: List<Placement>, slot: String, checked: Map<String, Set<String>>, hinted: Map<String, Set<String>>) =
  placed.filter {
    it.receiver == slot && it.location !in checked[it.finder].orEmpty() && it.location !in hinted[it.finder].orEmpty()
  }

/**
 * The placements of [slot]'s items that a hint can name: one of [items] (its game's item names) at a location of
 * Archipelago's, one its world has ([locations]: each world's locations, checked or not, by its name). The spoiler log
 * places a seed's events too (Hollow Knight's rooms and transitions, say), with neither an item nor a location of
 * Archipelago's: a hint can't name those.
 */
internal fun hintable(placed: List<Placement>, slot: String, items: Collection<String>, locations: Map<String, Set<String>>): List<Placement> {
  val known = items.toSet()
  return placed.filter { it.receiver == slot && it.item in known && it.location in locations[it.finder].orEmpty() }
}

/** For the live feed: "Alice gave Mantis Claw to Alice-HK", "Bob (support) …" for anyone but an Administrator. */
internal fun cheatText(admin: String, action: CheatAction, slot: String, value: String?, byRole: String = "administrator"): String =
  who(admin, byRole) + " " + when (action) {
  CheatAction.ITEM -> "gave $value to $slot"
  CheatAction.LOCATION -> "checked $value in $slot"
  CheatAction.RELEASE -> "released $slot"
  CheatAction.COLLECT -> "collected for $slot"
  CheatAction.HINT -> "hinted $value for $slot"
  CheatAction.HINT_LOCATION -> "hinted what is at $value in $slot"
  CheatAction.KEY_LOCATION -> "checked the key to $slot at $value"
  CheatAction.KEY_HINT -> "hinted where the key to $slot is: $value"
  CheatAction.UNLOCK -> if (value != null) "unlocked $slot (its key at $value)" else "unlocked $slot"
}

/**
 * [request] with its slot by the name the game server knows: where it names the slot by its number
 * ([CheatRequest.number]), the name [nameOf] gives for that number ([CheatRequest.slot] only said what was shown, an
 * alias perhaps); a [SessionProblem] where there is no such slot, as for an unknown name. Without a number, as it is.
 */
internal inline fun bySlotNumber(request: CheatRequest, nameOf: (Int) -> String?): CheatRequest {
  val number = request.number ?: return request
  val name = nameOf(number) ?: throw SessionProblem(HttpStatusCode.BadRequest, Problem.NO_SLOT, "slot" to number)
  return request.copy(slot = name)
}

/**
 * The name of [known] that a cheat's [value] asks for, as the list has it: [value] itself where the list has it, else
 * its trimmed form where the list has that, else the one name of the list whose trimmed form is the trimmed value (a
 * game's name may end in a space, as Elden Ring's `"LL/RVV: Golden Seed - seedtree to SW "` does). `null`, not known:
 * a blank value, none of these, or more than one name that trims to it.
 */
internal fun knownName(value: String, known: Collection<String>): String? {
  if (value.isBlank()) return null
  if (value in known) return value
  val trimmed = value.trim()
  if (trimmed in known) return trimmed
  var found: String? = null
  for (name in known) {
    if (name.trim() != trimmed) continue
    if (found != null && found != name) return null
    found = name
  }
  return found
}

/**
 * The console command of a single location cheat for [name] in [world]: by its [id] where the tracker knows it
 * ([locationsCommand] with that one ID), else `/send_location` by name ([cheatCommand]). Archipelago's
 * `/send_location` joins the name's words with single spaces and looks it up by likeness, so a name ending in a space
 * only goes through exactly by its ID.
 */
internal fun oneLocationCommand(world: String, name: String, id: Long?): String =
  id?.let { locationsCommand(world, listOf(it)) } ?: cheatCommand(CheatAction.LOCATION, world, name)

/** The cheats that take several items or locations at once ([CheatRequest.picks]). */
private val PICK_ACTIONS = setOf(CheatAction.ITEM, CheatAction.LOCATION)

/**
 * [request]'s picks ([CheatRequest.picks]), each with its slot by the name the game server knows: its number's
 * ([nameOf], as [bySlotNumber]; a [SessionProblem] where there is no such slot), else its own name, else the request's
 * ([CheatRequest.slot], by its number already). More than [MAX_CHEAT_PICKS] are refused before any is looked at.
 */
internal fun picksBySlot(request: CheatRequest, nameOf: (Int) -> String?): List<CheatPick> {
  if (request.picks.size > MAX_CHEAT_PICKS) {
    throw SessionProblem(HttpStatusCode.BadRequest, Problem.TOO_MANY_PICKS, "max" to MAX_CHEAT_PICKS)
  }
  return request.picks.map { pick ->
    val slot = pick.number?.let { number ->
      nameOf(number) ?: throw SessionProblem(HttpStatusCode.BadRequest, Problem.NO_SLOT, "slot" to number)
    } ?: pick.slot?.takeIf { it.isNotBlank() } ?: request.slot
    pick.copy(slot = slot, number = null)
  }
}

/**
 * One item or location of a cheat for several, looked at: [value] given [count] times to [slot] (an item) or checked
 * once (a location). [world]: the slot the console command names and the log keeps it under: for a location checked
 * to the slot, the other world it is in (as the single cheat logs it); else [slot].
 */
internal data class PlannedPick(val slot: String, val world: String, val value: String, val count: Int = 1)

/**
 * Every pick of a cheat for several ([action]: [CheatAction.ITEM] or [CheatAction.LOCATION]; [picks] with their slots
 * by name, [picksBySlot]) looked at before any is carried out, in the order asked. The first that fails refuses the
 * whole cheat as the single cheat refuses it: its slot one of [names] (`null`: no such slot; each slot's items and open
 * locations, with [CheatNames.incoming] where a location is checked to it) and of [cheatSlots]; an item of its game, 1
 * to [MAX_CHEAT_COPIES] copies; a location open in its slot, or one of the incoming ones where it is checked to the slot
 * ([CheatPick.from]). Each value is matched with its list by [knownName] and planned by the name as the list has it
 * (with a space at its end where the game's name has one). The same location twice is checked once; the same item
 * twice for a slot is given as often as both say together (at most [MAX_CHEAT_COPIES]).
 */
internal fun planPicks(
  action: CheatAction,
  picks: List<CheatPick>,
  cheatSlots: Collection<String>,
  names: Map<String, CheatNames?>,
): List<PlannedPick> {
  if (action !in PICK_ACTIONS) throw SessionProblem(HttpStatusCode.BadRequest, Problem.CHEAT_PICKS_ACTION, "action" to action.name)
  val planned = LinkedHashMap<Pair<String, String>, PlannedPick>()
  for (pick in picks) {
    val slot = pick.slot.orEmpty()
    val known = names[slot] ?: throw SessionProblem(HttpStatusCode.BadRequest, Problem.NO_SLOT, "slot" to slot)
    if (slot !in cheatSlots) throw SessionProblem(HttpStatusCode.Conflict, Problem.SLOT_ALL_CHECKED, "slot" to slot)
    // What was asked, as a refusal shows it
    val shown = pick.value.trim().ifEmpty { "–" }
    if (action == CheatAction.ITEM) {
      val value = knownName(pick.value, known.items)
        ?: throw SessionProblem(HttpStatusCode.BadRequest, Problem.NOT_AN_ITEM, "value" to shown, "slot" to slot)
      if (pick.count !in 1..MAX_CHEAT_COPIES) {
        throw SessionProblem(HttpStatusCode.BadRequest, Problem.CHEAT_COPIES, "value" to value, "max" to MAX_CHEAT_COPIES)
      }
      val before = planned[slot to value]?.count ?: 0
      planned[slot to value] = PlannedPick(slot, slot, value, minOf(before + pick.count, MAX_CHEAT_COPIES))
      continue
    }
    // A location checked to the slot: one of another world's that holds an item for it
    val from = pick.from?.takeIf { it != slot }
    val world = from ?: slot
    val locations = if (from == null) {
      known.locations
    } else {
      known.incoming.filter { it.world == from }.map { it.location }
    }
    val value = knownName(pick.value, locations)
      ?: throw SessionProblem(HttpStatusCode.BadRequest, Problem.NOT_A_LOCATION, "value" to shown, "slot" to world)
    planned.getOrPut(world to value) { PlannedPick(slot, world, value) }
  }
  return planned.values.toList()
}

/**
 * What of a cheat for several went to the game server: [done], the picks given or checked (an item only as often as
 * it went out), [commands] the console commands that went, in order. [stopped]: the game server stopped taking them on
 * the way, or sending one failed ([failure]); the rest wasn't sent.
 */
internal data class PicksSent(
  val done: List<PlannedPick>,
  val commands: List<String>,
  val stopped: Boolean = false,
  val failure: Exception? = null,
)

/** At most this many location IDs go in one `/send_locations` ([locationsCommand]): a console line of a few KB. */
internal const val LOCATIONS_A_COMMAND = 200

/**
 * The console command that checks several of [world]'s locations at once, by their [ids]: the game server's own
 * (`archipelago/serve.py`). Archipelago's `/send_location` looks a name up by its likeness to every location name of
 * the game, about half a second where a game has many thousands of them, and the console runs the lines waiting for
 * it without letting the server do anything else in between: hundreds of them held the server for minutes, and every
 * client's connection timed out (0.24.19, 425 locations of one slot).
 */
internal fun locationsCommand(world: String, ids: List<Long>): String =
  "/send_locations ${consoleWord(world)} ${ids.joinToString(" ")}"

/**
 * Sends [planned] ([action]) to the console through [send] (`false`: no game server took it): the locations whose IDs
 * [ids] has (by their world and name) in one command a world, [LOCATIONS_A_COMMAND] at most ([locationsCommand]),
 * then one command a copy of an item, and one a location of the others (by name). Stops at the first that isn't taken
 * or fails. What was done is given in the order asked.
 */
internal suspend fun sendPicks(
  action: CheatAction,
  planned: List<PlannedPick>,
  ids: Map<Pair<String, String>, Long> = emptyMap(),
  send: suspend (String) -> Boolean,
): PicksSent {
  val done = HashMap<Pair<String, String>, PlannedPick>()
  val commands = mutableListOf<String>()
  fun sent(stopped: Boolean = false, failure: Exception? = null) =
    PicksSent(planned.mapNotNull { done[it.world to it.value] }, commands, stopped, failure)
  // `null`: taken; else how it ended
  suspend fun go(command: String): PicksSent? {
    val taken = try {
      send(command)
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      return sent(stopped = true, failure = e)
    }
    if (!taken) return sent(stopped = true)
    commands += command
    return null
  }
  if (action == CheatAction.LOCATION) {
    val byId = planned.filter { (it.world to it.value) in ids }
    for ((world, picks) in byId.groupBy { it.world }) {
      for (part in picks.chunked(LOCATIONS_A_COMMAND)) {
        go(locationsCommand(world, part.map { ids.getValue(it.world to it.value) }))?.let { return it }
        part.forEach { done[it.world to it.value] = it }
      }
    }
  }
  for (pick in planned) {
    if ((pick.world to pick.value) in done) continue
    val command = cheatCommand(action, pick.world, pick.value)
    for (copy in 0 until pick.count) {
      go(command)?.let { ended ->
        if (copy > 0) done[pick.world to pick.value] = pick.copy(count = copy)
        return if (copy > 0) sent(ended.stopped, ended.failure) else ended
      }
    }
    done[pick.world to pick.value] = pick
  }
  return sent()
}

/**
 * How a cheat for several is logged and shown, of what was carried out ([done], in the order asked): [slot] its slot
 * (several: each once, in one line), [values] each pick as it is shown ("5 × Small Key", "Bow"; with several slots each
 * as "Slot · Location"), [value] the first three of those in one line, [count] how many in all (copies counted). One
 * pick of one copy is as the single cheat: [value] alone, no [values].
 */
internal data class PicksRecord(val slot: String, val value: String, val count: Int, val values: List<String>)

internal fun picksRecord(done: List<PlannedPick>): PicksRecord {
  val slot = done.map { it.world }.distinct().joinToString(", ")
  val count = done.sumOf { it.count }
  if (done.size == 1 && count == 1) return PicksRecord(slot, done.single().value, 1, emptyList())
  val values = done.map { pick ->
    val shown = if (pick.count > 1) "${pick.count} × ${pick.value}" else pick.value
    if (pick.world != slot) "${pick.world} · $shown" else shown
  }
  return PicksRecord(slot, values.take(3).joinToString(", "), count, values)
}

/**
 * For the live feed, a cheat for several: "Alice gave 5 × Small Key, Bow to Alice-HK", "Alice checked 12 locations in
 * Alice-HK: A, B, C, …" (the count where [PicksRecord.value] doesn't name them all). One pick of one copy as
 * [cheatText].
 */
internal fun picksText(admin: String, action: CheatAction, record: PicksRecord, byRole: String = "administrator"): String {
  if (record.values.isEmpty()) return cheatText(admin, action, record.slot, record.value, byRole)
  val all = record.values.size <= 3
  return who(admin, byRole) + " " + when {
    action == CheatAction.ITEM && all -> "gave ${record.value} to ${record.slot}"
    action == CheatAction.ITEM -> "gave ${record.count} items to ${record.slot}: ${record.value}, …"
    all -> "checked ${record.value} in ${record.slot}"
    else -> "checked ${record.count} locations in ${record.slot}: ${record.value}, …"
  }
}

/**
 * The slot's locations available now for the cheats' list ([CheatNames.availableLocations]), or why the logic can't say
 * ([CheatNames.availableUnknown]), from what its count of available checks on the dashboard is made of ([now]; `null`:
 * no such slot). Only while its game server runs and the tracker is connected to it ([running]). Then its pack's list
 * where that is its count ([AvailableNow.pack]), else the session's logic's ([logic]) while that runs and has counted
 * the slot ([AvailableNow.ours]).
 */
internal fun availableLocations(
  running: Boolean,
  logic: LogicProgress?,
  now: AvailableNow?,
): Pair<List<String>?, AvailableUnknown?> =
  when {
    now == null -> null to AvailableUnknown.NO_LOGIC
    !running -> null to AvailableUnknown.NOT_RUNNING
    now.pack != null -> now.pack to null
    logic == null -> null to AvailableUnknown.NO_LOGIC
    logic.status == LogicStatus.STARTING -> null to AvailableUnknown.LOGIC_STARTING
    logic.status == LogicStatus.FAILED -> null to AvailableUnknown.LOGIC_FAILED
    logic.status != LogicStatus.RUNNING -> null to AvailableUnknown.LOGIC_STOPPED
    now.ours != null -> now.ours to null
    // Asked, without a count: no answer for its game
    now.asked -> null to AvailableUnknown.NO_LOGIC
    else -> null to AvailableUnknown.NOT_YET
  }

/**
 * How many copies of each item the seed places for [slot] ([placed]: the spoiler log's placements a hint can name,
 * [hintable]: real items at real locations), checked or not, by the item's name.
 */
internal fun itemCopies(placed: List<Placement>, slot: String): Map<String, Int> =
  placed.filter { it.receiver == slot }.groupingBy { it.item }.eachCount()

/**
 * Cheats from the admin panel: items, checks, release and collect, and free hints if the session allows them. They
 * go to the session's server console; every one is logged with the admin's name and shown in its live feed. A hint
 * names one place: a location not hinted yet, or one copy of an item that is neither checked nor hinted (with its
 * location, or only the world it is in: [itemHint]). Since 0.24.18 items and locations also go several at once, logged
 * and shown once ([runPicks]).
 */
@Single
class Cheats(
  private val gameServer: GameServerClient,
  private val sessions: LiveSessions,
  private val log: CheatLogStore,
  private val spoilers: Spoilers,
) {
  suspend fun view(id: String): CheatView {
    val session = sessions.require(id)
    val tracker = session.tracker
    val running = runCatching { gameServer.state(id).status == GameServerStatus.RUNNING }.getOrDefault(false)
    return CheatView(
      slots = tracker.read { cheatSlots() },
      done = tracker.read { everyCheckDone() },
      cheatHints = session.options?.cheatHints == true,
      available = running && !session.finished,
      log = log.of(session.seedName).map {
        CheatLogEntry(
          it.at.toEpochMilli(), who(it.admin, it.byRole), CheatAction.valueOf(it.action), it.slotName, it.value, it.count, it.values,
        )
      },
      locked = locked(session),
    )
  }

  /** The slots still locked, each with where its key lies (not checked yet), if the spoiler log says. */
  private suspend fun locked(session: LiveSession): List<LockedSlot> {
    val locked = session.tracker.read { lockedSlots() }
    if (locked.isEmpty()) return emptyList()
    val keys = keyPlacements(session, locked)
    return locked.map { (slot, key, _) ->
      val at = keys[slot]
      LockedSlot(slot, key, at?.location, at?.finder)
    }
  }

  /**
   * Where each of [locked]'s keys lies, by the locked slot: the placement of its key for the World Locks slot, at a
   * location not checked yet (none without the spoiler log's placements).
   */
  private suspend fun keyPlacements(session: LiveSession, locked: List<Triple<String, String, String>>): Map<String, Placement> {
    val log = runCatching { spoilers.of(session.id, session.seedName) }.getOrNull() ?: return emptyMap()
    val open = session.tracker.read { openLocations() }
    val placed = log.placements(open.keys + locked.map { it.third }.toSet())
    return locked.mapNotNull { (slot, key, lockSlot) ->
      placed.firstOrNull { it.item == key && it.receiver == lockSlot && it.location in open[it.finder].orEmpty() }?.let { slot to it }
    }.toMap()
  }

  /**
   * A lock cheat for the locked slot [slot]: its key's location checked (*Unlock*: the key comes from that world, the
   * lock says the server did it; without the placements the key given to the World Locks slot), or hinted. Logged and
   * shown under the locked slot, with where the key was.
   */
  private suspend fun runLock(
    session: LiveSession,
    action: CheatAction,
    slot: String,
    admin: String,
    byRole: String,
    detail: HintDetail = HintDetail.LOCATION,
  ) {
    val tracker = session.tracker
    val lock = tracker.read { lockedSlots() }.firstOrNull { it.first == slot }
      ?: throw SessionProblem(HttpStatusCode.Conflict, Problem.NO_SLOT, "slot" to slot)
    val (_, key, lockSlot) = lock
    if (action == CheatAction.KEY_HINT) return keyHint(session, lock, admin, byRole, detail)
    val at = keyPlacements(session, listOf(lock))[slot]
    val (command, shown) = when {
      at != null -> cheatCommand(action, at.finder, at.location) to "${at.location} (in ${at.finder})"
      // Unlock without the placements: the key straight to the World Locks slot
      action == CheatAction.UNLOCK -> "/send ${consoleWord(lockSlot)} ${consoleWord(key)}" to null
      else -> throw SessionProblem(HttpStatusCode.Conflict, Problem.NOT_A_LOCATION, "value" to key, "slot" to slot)
    }
    carryOut(session, command, action, slot, shown, admin, byRole, about = slot)
  }

  /**
   * A key hint for the locked slot of [lock] (its name, key and lock slot): one of the keys to its world, at a location
   * neither checked nor hinted (any key opens it; a SyncLock's key hinted once names every world it opens). With its
   * location ([HintDetail.LOCATION]): Archipelago's hint of that location, a key hinted by its slot alone first, else
   * the key the lock names as today. Only the slot ([HintDetail.SLOT]): a server message for every client's chat
   * naming the world that holds it, recorded with the cheat as a hint row without its location. Without the spoiler
   * log's placements neither can say where a key is: refused, so no location is ever revealed.
   */
  private suspend fun keyHint(session: LiveSession, lock: Triple<String, String, String>, admin: String, byRole: String, detail: HintDetail) {
    val (slot, key, lockSlot) = lock
    val tracker = session.tracker
    val log = runCatching { spoilers.of(session.id, session.seedName) }.getOrNull()
    val open = tracker.read { openLocations() }
    val placed = log?.placements(open.keys + lockSlot).orEmpty()
    val keys = tracker.read { keysTo(slot) }.ifEmpty { listOf(key) }
    val hinted = tracker.read { hintedLocations() }
    val slotHinted = tracker.read { slotHintedLocations() }
    if (detail == HintDetail.LOCATION) {
      val at = keyHintPlacement(detail, placed, lockSlot, keys, open, hinted, slotHinted, keyPlacements(session, listOf(lock))[slot])
        ?: throw SessionProblem(HttpStatusCode.Conflict, Problem.NOT_A_LOCATION, "value" to key, "slot" to slot)
      val command = cheatCommand(CheatAction.KEY_HINT, at.finder, at.location)
      return carryOut(session, command, CheatAction.KEY_HINT, slot, "${at.location} (in ${at.finder})", admin, byRole, about = slot)
    }
    // Without the placements: refused as a key hint with its location is (nothing to name, no location revealed)
    if (placed.isEmpty()) throw SessionProblem(HttpStatusCode.Conflict, Problem.NOT_A_LOCATION, "value" to key, "slot" to slot)
    val shownKey = tracker.read { keyDisplayName(key, lockSlot) }
    val none = { SessionProblem(HttpStatusCode.Conflict, Problem.NO_UNHINTED_COPY, "value" to shownKey, "slot" to slot) }
    val at = keyHintPlacement(detail, placed, lockSlot, keys, open, hinted, slotHinted) ?: throw none()
    val (slotHint, line) = tracker.read {
      slotHintOf(at.receiver, at.finder, at.item, at.location)?.let { it to chatLineOf(it) }
    } ?: throw none()
    carryOut(session, line, CheatAction.KEY_HINT, slot, "in ${at.finder}", admin, byRole, about = slot, slotHint = slotHint)
  }

  /**
   * Runs [command] on [session]'s console and records it as [action] on [slot] with [shown] by [admin] ([byRole]): in
   * the log (for the slot [about], if it is said), its cheat log and its live feed; an item hint of only the slot with
   * the copy it named ([slotHint], whose location none of these has). Refused when no server runs. A location cheat's
   * [checks] are kept before the command goes (`TrackerService.cheatChecks`): their sends come after them among the
   * events, and don't make their worlds online; the cheat's line comes after the command, as before, so a refused
   * cheat has none (its checks, never sent, are harmless and go at the game server's next start).
   */
  private suspend fun carryOut(
    session: LiveSession,
    command: String,
    action: CheatAction,
    slot: String,
    shown: String?,
    admin: String,
    byRole: String,
    about: String? = null,
    slotHint: SlotHint? = null,
    checks: List<CheckedLocation> = emptyList(),
  ) {
    session.tracker.cheatChecks(action, checks)
    if (!gameServer.command(session.id, command)) throw SessionProblem(HttpStatusCode.Conflict, Problem.SERVER_NOT_RUNNING)
    logger.info("{} cheated in {}{}: {}", admin, session.id, about?.let { " for $it" }.orEmpty(), command)
    log.add(session.seedName, CheatEntry(Instant.now(), admin, action.name, slot, shown, byRole))
    session.tracker.cheat(cheatText(admin, action, slot, shown, byRole), action, admin, byRole, slot, shown, slotHint)
  }

  /**
   * The slot's items and open locations, and the open locations of other worlds holding one of its items (from the
   * spoiler log's placements, if it has them; checking one of those sends the item to the slot). With the placements,
   * also how many copies of each item the seed places for the slot ([itemCopies]). Since 0.24.19 also which of its open
   * locations are available now, as its count of available checks counts them ([availableLocations]): read from what
   * the tracker keeps of both logics' last answers (the session's logic is asked every few seconds about each slot
   * whose items or checks changed), so the names come as fast as before.
   */
  suspend fun names(id: String, slot: String): CheatNames {
    val session = sessions.require(id)
    val found = session.tracker.read { cheatNames(slot) } ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NO_SLOT, "slot" to slot)
    val hinted = session.tracker.read { hintedLocations() }
    val (available, unknown) = availableOf(session, slot)
    // A hinted location isn't hinted again
    val names = found.copy(
      hintLocations = found.locations.filter { it !in hinted[slot].orEmpty() }, hintItems = found.items,
      availableLocations = available, availableUnknown = unknown,
    )
    val placed = placed(session)
    if (placed.isEmpty()) return names
    val open = session.tracker.read { openLocations() }
    val checked = session.tracker.read { checkedLocations() }
    val incoming = placed.filter { it.receiver == slot && it.finder != slot && it.location in open[it.finder].orEmpty() }
      .map { IncomingCheck(it.location, it.finder, it.item) }
      .sortedWith(compareBy({ it.item.lowercase() }, { it.world.lowercase() }, { it.location.lowercase() }))
    // An item is hinted while a copy of it is neither checked nor hinted; by its slot alone while one isn't that either.
    // Only the slot's items at real locations ([hintable]): the log's events aren't offered
    val mine = hintable(placed, slot, found.items, both(open, checked))
    fun items(hinted: Map<String, Set<String>>) =
      unhinted(mine, slot, checked, hinted).map { it.item }.distinct().sortedBy { it.lowercase() }
    val slotHinted = session.tracker.read { slotHintedLocations() }
    return names.copy(
      incoming = incoming, placementsKnown = true, hintItems = items(hinted), slotHintItems = items(both(hinted, slotHinted)),
      itemCopies = itemCopies(mine, slot),
    )
  }

  /**
   * [slot]'s locations available now, or why the logic can't say ([availableLocations]): its game server running as
   * the gateway last said, and the tracker connected to it.
   */
  private suspend fun availableOf(session: LiveSession, slot: String): Pair<List<String>?, AvailableUnknown?> {
    val (connected, now) = session.tracker.read { connected to availableNow(slot) }
    val server = session.server
    val running = connected && server?.state?.status == GameServerStatus.RUNNING
    return availableLocations(running, server?.logic, now)
  }

  /** The seed's placements from its spoiler log; empty without them (or without a log). */
  private suspend fun placed(session: LiveSession): List<Placement> {
    val log = runCatching { spoilers.of(session.id, session.seedName) }.getOrNull() ?: return emptyList()
    return log.placements(session.tracker.read { openLocations() }.keys)
  }

  /**
   * [byRole]: `administrator`, `manager` or `support`; the log and the feed say so. [freeHints]: hints without the
   * session's cheat hints (support gives them). [asked]'s slot by its number where it names one ([bySlotNumber]).
   * With [CheatRequest.picks] (only items and locations): a cheat for several ([runPicks]). The value is matched
   * with its list ([knownName]: items, open locations, a world's incoming locations) and goes on as the list has it,
   * a space at its end included: the command, the cheat log and the live feed. A location goes by its ID where the
   * tracker knows it (`/send_locations` with one ID), else by name.
   */
  suspend fun run(id: String, asked: CheatRequest, admin: String, byRole: String = "administrator", freeHints: Boolean = false) {
    val session = sessions.require(id)
    val tracker = session.tracker
    // The slot by the name the game server knows, before anything looks at it
    val request = bySlotNumber(asked) { number -> tracker.read { slotName(number) } }
    if (session.finished) throw SessionProblem(HttpStatusCode.Conflict, Problem.SESSION_FINISHED)
    if (request.picks.isNotEmpty()) return runPicks(session, request, admin, byRole)
    if (request.action in HINTS && !freeHints && session.options?.cheatHints != true) {
      throw SessionProblem(HttpStatusCode.Forbidden, Problem.NO_CHEAT_HINTS)
    }
    if (request.action in LOCK_CHEATS) return runLock(session, request.action, request.slot, admin, byRole, request.detail)
    val names = tracker.read { cheatNames(request.slot) } ?: throw SessionProblem(HttpStatusCode.BadRequest, Problem.NO_SLOT, "slot" to request.slot)
    if (request.slot !in tracker.read { cheatSlots() }) {
      throw SessionProblem(HttpStatusCode.Conflict, Problem.SLOT_ALL_CHECKED, "slot" to request.slot)
    }
    // What was asked, as a refusal shows it; the value itself is matched with its list by [knownName]
    val shown = request.value?.trim()?.takeIf { it.isNotEmpty() } ?: "–"
    // A location checked to the slot: one of another world's that holds an item for it; logged as that world's check
    val from = request.from?.takeIf { request.action == CheatAction.LOCATION && it != request.slot }
    if (from != null) {
      val incoming = names(id, request.slot).incoming.filter { it.world == from }.map { it.location }
      val location = request.value?.let { knownName(it, incoming) }
        ?: throw SessionProblem(HttpStatusCode.BadRequest, Problem.NOT_A_LOCATION, "value" to shown, "slot" to from)
      val (command, checks) = singleLocation(session, from, location)
      carryOut(session, command, request.action, from, location, admin, byRole, about = request.slot, checks = checks)
      return
    }
    // The name as its list has it (a space at its end included); none for the cheats without a value
    val value = if (request.action !in NEEDS_VALUE) null else {
      val items = request.action == CheatAction.ITEM || request.action == CheatAction.HINT
      request.value?.let { knownName(it, if (items) names.items else names.locations) } ?: throw SessionProblem(
        HttpStatusCode.BadRequest, if (items) Problem.NOT_AN_ITEM else Problem.NOT_A_LOCATION,
        "value" to shown, "slot" to request.slot,
      )
    }
    if (request.action == CheatAction.HINT_LOCATION && value in tracker.read { hintedLocations() }[request.slot].orEmpty()) {
      throw SessionProblem(HttpStatusCode.Conflict, Problem.ALREADY_HINTED, "value" to value!!, "slot" to request.slot)
    }
    if (request.action == CheatAction.HINT) {
      val (command, slotHint) = itemHint(session, request.slot, value!!, names.items, request.pick, request.detail)
      carryOut(session, command, request.action, request.slot, value, admin, byRole, slotHint = slotHint)
      return
    }
    val (command, checks) = if (request.action == CheatAction.LOCATION) {
      singleLocation(session, request.slot, value!!)
    } else {
      cheatCommand(request.action, request.slot, value) to emptyList<CheckedLocation>()
    }
    carryOut(session, command, request.action, request.slot, value, admin, byRole, checks = checks)
  }

  /**
   * The console command of a single location cheat for [name] in [world]: by its ID where the tracker knows the
   * location ([oneLocationCommand]), else by name. With the location it checks where the tracker knows its ID (none
   * else), for its line kept before the command ([carryOut]).
   */
  private suspend fun singleLocation(
    session: LiveSession,
    world: String,
    name: String,
  ): Pair<String, List<CheckedLocation>> {
    val (number, id) = session.tracker.read { slotNumber(world) to locationIds(world, listOf(name))[name] }
    val checks = if (number != null && id != null) listOf(CheckedLocation(number, id)) else emptyList()
    return oneLocationCommand(world, name, id) to checks
  }

  /** The locations of [ids] (by their world's name and the location's name) by world number and ID ([runPicks]). */
  private suspend fun checksOf(session: LiveSession, ids: Map<Pair<String, String>, Long>): List<CheckedLocation> {
    val worlds = ids.keys.map { it.first }.toSet()
    val numbers = session.tracker.read { worlds.associateWith { slotNumber(it) } }
    return ids.mapNotNull { (key, id) -> numbers[key.first]?.let { CheckedLocation(it, id) } }
  }

  /**
   * A cheat for several items or locations ([CheatRequest.picks]): every pick looked at first ([planPicks]; one that
   * fails refuses all, nothing sent), then the console commands ([sendPicks]: since 0.24.20 the locations by their
   * IDs, many in one command; one command a copy of an item), and recorded once ([recordPicks]). One pick of one copy
   * goes as the single cheat (a location by its ID where the tracker knows it). Where the game server stops taking
   * them on the way, what was carried out is recorded, then the refusal goes out (nothing recorded where nothing was
   * carried out).
   */
  private suspend fun runPicks(session: LiveSession, request: CheatRequest, admin: String, byRole: String) {
    val tracker = session.tracker
    if (request.action !in PICK_ACTIONS) {
      throw SessionProblem(HttpStatusCode.BadRequest, Problem.CHEAT_PICKS_ACTION, "action" to request.action.name)
    }
    val numbers = request.picks.mapNotNull { it.number }.toSet()
    val byNumber = tracker.read { numbers.associateWith { slotName(it) } }
    val picks = picksBySlot(request) { byNumber[it] }
    val known = picks.mapNotNull { it.slot }.distinct().associateWith { slot -> tracker.read { cheatNames(slot) } }
      .mapValues { (slot, found) ->
        // The incoming locations (from the spoiler log's placements) only for a slot that has a location checked to it
        val incoming = request.action == CheatAction.LOCATION && picks.any { it.slot == slot && it.from != null && it.from != slot }
        if (found != null && incoming) found.copy(incoming = names(session.id, slot).incoming) else found
      }
    val planned = planPicks(request.action, picks, tracker.read { cheatSlots() }, known)
    planned.singleOrNull()?.takeIf { it.count == 1 }?.let { pick ->
      val (command, checks) = if (request.action == CheatAction.LOCATION) {
        singleLocation(session, pick.world, pick.value)
      } else {
        cheatCommand(request.action, pick.world, pick.value) to emptyList<CheckedLocation>()
      }
      val about = pick.slot.takeIf { it != pick.world }
      return carryOut(
        session, command, request.action, pick.world, pick.value, admin, byRole, about = about, checks = checks,
      )
    }
    // The locations' IDs, by their world and name: they go several at once (a name the tracker can't place goes alone)
    val ids: Map<Pair<String, String>, Long> = if (request.action != CheatAction.LOCATION) {
      emptyMap()
    } else {
      planned.groupBy { it.world }.flatMap { (world, picks) ->
        tracker.read { locationIds(world, picks.map { it.value }) }.map { (name, id) -> (world to name) to id }
      }.toMap()
    }
    // The locations it checks by their IDs, kept before any command goes: their sends don't make their worlds online
    // (the cheat's line comes after the commands, of what was carried out; what wasn't is harmless, see [carryOut])
    tracker.cheatChecks(request.action, checksOf(session, ids))
    val sent = sendPicks(request.action, planned, ids) { gameServer.command(session.id, it) }
    if (sent.done.isNotEmpty()) recordPicks(session, request.action, sent, admin, byRole)
    sent.failure?.let { throw it }
    if (sent.stopped) throw SessionProblem(HttpStatusCode.Conflict, Problem.SERVER_NOT_RUNNING)
  }

  /**
   * Records what a cheat for several carried out ([sent]) once: a line in the tracker's log (the commands, or their
   * count where there are many), one entry in its cheat log and one line in its live feed ([picksRecord],
   * [picksText]).
   */
  private suspend fun recordPicks(session: LiveSession, action: CheatAction, sent: PicksSent, admin: String, byRole: String) {
    val record = picksRecord(sent.done)
    val commands = sent.commands.takeIf { it.size <= 10 }?.joinToString(" | ") ?: "${sent.commands.size} commands"
    logger.info("{} cheated in {} for {}, {} at once: {}", admin, session.id, record.slot, record.count, commands)
    log.add(session.seedName, CheatEntry(Instant.now(), admin, action.name, record.slot, record.value, byRole, record.count, record.values))
    val count = record.count.takeIf { record.values.isNotEmpty() }
    session.tracker.cheat(picksText(admin, action, record, byRole), action, admin, byRole, record.slot, record.value, count = count)
  }

  /**
   * The command of a hint for [item] of [slot], with the copy it hints by its slot alone if it does: one copy of it
   * ([pick]), neither checked nor hinted. With its location ([HintDetail.LOCATION]): Archipelago's hint of that
   * location (`/hint_location` in the world that holds it), a copy hinted by its slot alone first (the hint names its
   * location now, its row becomes Archipelago's). Only the slot ([HintDetail.SLOT]): a copy not hinted by its slot
   * alone either, and a server message for every client's chat (`SessionState.chatLineOf`); the copy is recorded
   * with the cheat. Without the spoiler log's placements the tracker can't know where a copy is: Archipelago's own `/hint`, which
   * names every copy with its location, whichever [detail] is asked for (the page offers neither choice then).
   * [items]: the slot's game's item names; a copy is one of the spoiler log's placements a hint can name ([hintable]).
   */
  private suspend fun itemHint(
    session: LiveSession,
    slot: String,
    item: String,
    items: Collection<String>,
    pick: HintPick,
    detail: HintDetail,
  ): Pair<String, SlotHint?> {
    val all = placed(session)
    if (all.isEmpty()) return cheatCommand(CheatAction.HINT, slot, item) to null
    // The next copy is the playthrough's: not before the spoiler log has it (the page doesn't offer it until then)
    if (pick == HintPick.NEXT && !session.playthroughReady) throw SessionProblem(HttpStatusCode.Conflict, Problem.PLAYTHROUGH_NOT_YET)
    val checked = session.tracker.read { checkedLocations() }
    val placed = hintable(all, slot, items, both(session.tracker.read { openLocations() }, checked))
    val hinted = session.tracker.read { hintedLocations() }
    val slotHinted = session.tracker.read { slotHintedLocations() }
    // The playthrough's steps in order, sphere by sphere (world to location)
    val playthrough = if (pick != HintPick.NEXT) emptyList() else runCatching {
      spoilers.of(session.id, session.seedName)?.spoiler?.spheres.orEmpty()
        .flatMap { sphere -> sphere.entries.mapNotNull { stepLocation(it)?.let { (location, world) -> world to location } } }
    }.getOrDefault(emptyList())
    val copy = when (detail) {
      HintDetail.LOCATION -> pickHint(placed, slot, item, checked, hinted, random, pick, playthrough, first = slotHinted)
      HintDetail.SLOT -> pickHint(placed, slot, item, checked, both(hinted, slotHinted), random, pick, playthrough)
    } ?: throw SessionProblem(HttpStatusCode.Conflict, Problem.NO_UNHINTED_COPY, "value" to item, "slot" to slot)
    if (detail == HintDetail.LOCATION) return cheatCommand(CheatAction.HINT_LOCATION, copy.finder, copy.location) to null
    val (slotHint, line) = session.tracker.read {
      slotHintOf(copy.receiver, copy.finder, copy.item, copy.location)?.let { it to chatLineOf(it) }
    } ?: throw SessionProblem(HttpStatusCode.Conflict, Problem.NO_UNHINTED_COPY, "value" to item, "slot" to slot)
    return line to slotHint
  }

  /** Which copy a hint names. */
  private val random: Random = secureRandom.asKotlinRandom()
}

/** Who ran a cheat as the log and the feed show it: an Administrator by name, the others with their role. */
internal fun who(name: String, byRole: String): String = when (byRole) {
  "manager" -> "$name (Session-Manager)"
  "support" -> "$name (support)"
  else -> name
}
