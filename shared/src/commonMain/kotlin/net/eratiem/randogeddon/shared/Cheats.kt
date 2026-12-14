package net.eratiem.randogeddon.shared

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** What an admin can cheat. */
@Serializable
enum class CheatAction {
  /** Gives the slot an item (`/send`). */
  @SerialName("item") ITEM,
  /** Checks a location of the slot (`/send_location`): its item goes to whoever it belongs to. */
  @SerialName("location") LOCATION,
  /** Sends the slot's remaining items to their owners (`/release`). */
  @SerialName("release") RELEASE,
  /** Gives the slot its items that are still in other slots (`/collect`). */
  @SerialName("collect") COLLECT,
  /** A free hint for one of the slot's items (`/hint`), if the session allows cheat hints. */
  @SerialName("hint") HINT,
  /** A free hint for what is at one of the slot's locations (`/hint_location`), likewise. */
  @SerialName("hint_location") HINT_LOCATION,
  /** Until 0.21.7 (not offered since, still taken): the location that holds a locked slot's key checked, as [UNLOCK] now. */
  @SerialName("key_location") KEY_LOCATION,
  /**
   * A locked slot: a free hint for one of its keys not found or hinted yet (any one opens it; a SyncLock's key, once,
   * names every world it opens). [CheatRequest.detail] says what it names: the location that holds it (`/hint_location`
   * in that world), or only that world (a server message to every client's chat, a hint row without the location;
   * only with the spoiler log's placements, refused without them).
   */
  @SerialName("key_hint") KEY_HINT,
  /**
   * A locked slot: the location that holds its key is checked (`/send_location` in that world), so the key comes from
   * that world and the slot opens; its lock says the server unlocked it. Without the spoiler log's placements, its key
   * is given to the World Locks slot instead (`/send`).
   */
  @SerialName("unlock") UNLOCK,
}

/** The cheats for a locked slot: no item or location to pick, the slot is one of [CheatView.locked]. */
val LOCK_CHEATS = setOf(CheatAction.KEY_LOCATION, CheatAction.KEY_HINT, CheatAction.UNLOCK)

/**
 * A slot still locked, for the lock cheats: its key, and where that lies ([keyLocation] in [keyWorld], not checked
 * yet; `null` without the spoiler log's placements).
 */
@Serializable
data class LockedSlot(val slot: String, val key: String, val keyLocation: String? = null, val keyWorld: String? = null)

/** The most items or locations one cheat takes ([CheatRequest.picks]), and the most copies of one item in it. */
const val MAX_CHEAT_PICKS = 500
const val MAX_CHEAT_COPIES = 99

/**
 * One of the items or locations of a cheat for several ([CheatRequest.picks], since 0.24.18): [value], the item or the
 * location; [from] as [CheatRequest.from] (a location checked to the slot: the other world it is in); [count]: how many
 * copies of an item are given (1 to [MAX_CHEAT_COPIES]; a location is checked once). [slot] and [number]: the slot it
 * is for where that isn't the request's own (the Blocked check's picture releases checks of several slots in one
 * cheat), as [CheatRequest.slot] and [CheatRequest.number].
 */
@Serializable
data class CheatPick(
  val value: String,
  val from: String? = null,
  val count: Int = 1,
  val slot: String? = null,
  val number: Int? = null,
)

/**
 * `POST /api/admin/cheat`; [value]: the item or location, for the actions that need one. [from]: a location checked
 * *to* the slot: the other world it is in (one of [CheatNames.incoming]); `null`: the slot's own location.
 */
@Serializable
data class CheatRequest(
  val action: CheatAction,
  val slot: String,
  val value: String? = null,
  val from: String? = null,
  /** An item hint: which of its copies it names. */
  val pick: HintPick = HintPick.RANDOM,
  /**
   * An item or key hint ([CheatAction.HINT], [CheatAction.KEY_HINT], since 0.24 for keys): whether it names only the
   * slot whose world holds the copy or key, or its location there too.
   */
  val detail: HintDetail = HintDetail.SLOT,
  /**
   * The slot by its number instead of [slot], for a caller that knows the slot only as it is shown (an alias isn't the
   * name the game server knows); where it is given the server takes the slot's name from it, and [slot] only says what
   * was shown.
   */
  val number: Int? = null,
  /**
   * Several items given ([CheatAction.ITEM]) or locations checked ([CheatAction.LOCATION]) in one cheat (since 0.24.18;
   * at most [MAX_CHEAT_PICKS]): where it isn't empty, these count and [value] and [from] don't. All of them are looked at
   * before any is carried out (one that isn't an item or an open location refuses the whole cheat); then they go to
   * the game server one after the other, and the cheat is logged and shown in the live feed once.
   */
  val picks: List<CheatPick> = emptyList(),
)

/** What an item or key hint names: only the slot whose world holds the item or key, or its location there too. */
@Serializable
enum class HintDetail {
  /**
   * The tracker's own hint, not Archipelago's: a server message to every client's chat, a feed line and a row of the
   * hints without the location. Only with the spoiler log's placements (Archipelago's `/hint` without them).
   */
  @SerialName("slot") SLOT,
  /** Archipelago's hint (`/hint_location` in the world that holds the copy). */
  @SerialName("location") LOCATION,
}

/** Which copy of an item a hint names: one by chance, or the one the playthrough needs first. */
@Serializable
enum class HintPick {
  @SerialName("random") RANDOM,
  /**
   * The copy in the earliest sphere of the playthrough; a copy the playthrough doesn't need comes after those. Only
   * once the spoiler log has its playthrough (refused before).
   */
  @SerialName("next") NEXT,
}

/**
 * One cheat, as logged. A cheat for several items or locations (since 0.24.18) is one entry: [count] how many it took
 * in all (copies counted; 1 for any other cheat), [values] each of them as it is shown ("5 × Small Key", "Bow"; a
 * location of another slot than [slot] as "Slot · Location"), [value] the first few of those in one line, and [slot]
 * its slot (several slots: their names in one line).
 */
@Serializable
data class CheatLogEntry(
  val ts: Long,
  val admin: String,
  val action: CheatAction,
  val slot: String,
  val value: String? = null,
  val count: Int = 1,
  val values: List<String> = emptyList(),
)

/**
 * `GET /api/admin/cheat`: the slots to cheat for (those with locations left to check), whether hints are allowed, and
 * the session's cheats so far.
 */
@Serializable
data class CheatView(
  val slots: List<String> = emptyList(),
  /** Every slot has checked all its locations (100 %): nothing is left to cheat. */
  val done: Boolean = false,
  val cheatHints: Boolean = false,
  /** The game server runs and the session isn't finished. */
  val available: Boolean = false,
  val log: List<CheatLogEntry> = emptyList(),
  /** The slots still locked (with World Locks), for the lock cheats. */
  val locked: List<LockedSlot> = emptyList(),
)

/**
 * `GET /api/admin/cheat/names?slot=`: the items of the slot's game, and its locations not checked yet. [incoming]:
 * the locations of other worlds, not checked yet, that hold one of the slot's items (from the spoiler log's
 * placements; [placementsKnown] `false` without them). For hints: [hintLocations], its open locations not hinted yet;
 * [hintItems], with the placements known, the items of which a copy for the slot is neither checked nor hinted yet
 * (a hint with its location, [HintDetail.LOCATION], names one of them); [slotHintItems] likewise, but no copy hinted
 * by its slot alone either (a hint of only the slot, [HintDetail.SLOT]). [itemCopies] (since 0.24.18): with the
 * placements known, how many copies of each item the seed places for the slot (checked or not; an item it doesn't place
 * isn't in it): an item with exactly one copy is given once, any other can be given several times in one cheat.
 * [availableLocations] (since 0.24.19): of [locations], those reachable now as the slot's count of available checks on
 * the dashboard counts them (its pack's logic where that is its count, else the session's logic), for the list's
 * "available"; `null`: the logic can't say for the slot now, [availableUnknown] says why (a tracker of before says
 * neither).
 */
@Serializable
data class CheatNames(
  val items: List<String> = emptyList(),
  val locations: List<String> = emptyList(),
  val incoming: List<IncomingCheck> = emptyList(),
  val placementsKnown: Boolean = false,
  val hintLocations: List<String> = emptyList(),
  val hintItems: List<String> = emptyList(),
  val slotHintItems: List<String> = emptyList(),
  val itemCopies: Map<String, Int> = emptyMap(),
  val availableLocations: List<String>? = null,
  val availableUnknown: AvailableUnknown? = null,
)

/** Why the logic can't say which of a slot's locations are reachable now ([CheatNames.availableUnknown]). */
@Serializable
enum class AvailableUnknown {
  /** The game server doesn't run (stopped, or asleep), or the tracker isn't connected to it. */
  @SerialName("not_running") NOT_RUNNING,
  /** The session has no logic (a seed from elsewhere, a race), or its logic has no answer for the slot's game. */
  @SerialName("no_logic") NO_LOGIC,
  /** Its logic is being built. */
  @SerialName("logic_starting") LOGIC_STARTING,
  /** Its logic isn't running (it starts with the game server). */
  @SerialName("logic_stopped") LOGIC_STOPPED,
  /** Its logic's build failed. */
  @SerialName("logic_failed") LOGIC_FAILED,
  /** Its logic hasn't counted the slot yet (since it was built, or since the tracker's start). */
  @SerialName("not_yet") NOT_YET,
}

/** A location of [world], not checked yet, that holds [item] for the slot asked about. */
@Serializable
data class IncomingCheck(val location: String, val world: String, val item: String)
