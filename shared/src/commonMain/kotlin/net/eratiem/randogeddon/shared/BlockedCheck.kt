package net.eratiem.randogeddon.shared

import kotlinx.serialization.Serializable

// What blocks a check (since 0.24.13): for those who look after a session (an Administrator, its Session-Managers, its
// support), the chain from a check that isn't reachable to what would open it: the items still to come that it needs,
// the checks that hold them and their slots, what blocks those, and so on. Worked out by the session's logic
// (`logic_run.py`, which has every slot's rules and the seed's placements); the gateway passes the question on, the
// tracker gives it the slots' states and turns the IDs into names.

/**
 * Tracker → gateway: `POST /internal/sessions/{id}/logic/blocked`: what blocks [location] (its ID) of [slot]. [slots]:
 * every slot of the session the logic may be asked about, each with its items and checked locations as for
 * [AvailableRequest] (the chain runs through other slots' checks); [locks] likewise. [depth]: how many checks deep the
 * chain is followed at the most; [most]: how many items one check names at the most, and how many places of one item.
 * [full] (since 0.24.18): resolved fully: the chain followed as deep as the logic follows one at all, every item and
 * every place named, within the script's longer time for it (`logic_run.py`'s BLOCKED_FULL_SECONDS); [depth] and [most]
 * count for nothing then.
 */
@Serializable
data class BlockedRequest(
  val slots: List<AvailableSlot>,
  val slot: Int,
  val location: Long,
  val locks: LocksFound? = null,
  val depth: Int = 8,
  val most: Int = 6,
  val full: Boolean = false,
)

/** How a check of the chain stands. */
@Serializable
enum class BlockedState {
  /** It is checked already. */
  CHECKED,

  /** Its slot's logic reaches it now: the chain ends here, with something that can be done. */
  REACHABLE,

  /** Not reachable now: [BlockedCheck.by] and [BlockedCheck.needs] say what it waits for. */
  BLOCKED,

  /** Not followed: [BlockedCheck.note] says why. */
  UNKNOWN,
}

/** What the items a blocked check names are to it. */
@Serializable
enum class BlockedBy {
  /** Each of them alone opens it: one is enough. */
  ANY,

  /**
   * None alone opens it. Each of them is needed (without it the check isn't reached, whatever else comes);
   * [BlockedCheck.enough] says whether they together open it or more is needed besides, in some combination.
   */
  ALL,

  /** No single item opens it and none is needed for sure: several ways, each of several items. No items named. */
  UNCLEAR,

  /** Not reached even with every item still to come: its logic never reaches it. No items named. */
  NEVER,
}

/** Why a check of the chain wasn't followed. */
@Serializable
enum class BlockedNote {
  /** The chain is [BlockedRequest.depth] checks deep here. */
  DEPTH,

  /** The check is in the chain above already: the items wait for each other. */
  LOOP,

  /** The logic has no answer for its slot (its world doesn't fit the seed, or the slot wasn't asked about). */
  NO_LOGIC,

  /** Working it out took too long: stopped here. */
  TIME,
}

/**
 * A check of the chain: [location] (its ID) of [slot] and how it stands. Where it is [BlockedState.BLOCKED]: [by] and
 * the items it waits for ([needs]; [more]: how many further ones aren't named, [BlockedRequest.most]); [enough]: see
 * [BlockedBy.ALL]. Where it is [BlockedState.UNKNOWN]: [note].
 *
 * Since 0.24.18 a check is worked out once in an answer and stands in it once with what it waits for: [ref] is its
 * number in that answer (from 1; `null`: a check that wasn't worked out, see [BlockedNote.DEPTH], [BlockedNote.LOOP],
 * [BlockedNote.TIME]). Where the chain comes to it again, it stands there as that only ([again]: its [slot], [location],
 * [state] and [ref], nothing of what it waits for): the one with the same [ref] and without [again] has the rest. One
 * that stands [again] always comes after the other in the answer's order (each check before the items it waits for,
 * those in their order, each with its places in theirs), so following them never leads round in a circle.
 */
@Serializable
data class BlockedCheck(
  val slot: Int,
  val location: Long,
  val state: BlockedState,
  val by: BlockedBy? = null,
  val needs: List<BlockedItem> = emptyList(),
  val more: Int = 0,
  val enough: Boolean = true,
  val note: BlockedNote? = null,
  val ref: Int? = null,
  val again: Boolean = false,
)

/**
 * An item a blocked check waits for: [item] (its ID) of the slot [player] (the check's own slot, or the lock slot for a
 * key), still to come. [at]: the checks that hold a copy of it not found yet, each followed on (those its slot reaches
 * now first; [BlockedRequest.most] at the most); [copies]: how many such checks there are in all.
 */
@Serializable
data class BlockedItem(val item: Long, val player: Int, val at: List<BlockedCheck> = emptyList(), val copies: Int = 0)

/**
 * `GET /api/sessions/{id}/manage/blocked?slot=…&location=…&checks=…&full=…` (an Administrator, the session's Session-Managers
 * and its support): the chain with names, from the check asked about. A check of the chain: its slot ([slot], its name
 * [slotName], its [game]) and, only where the checks' names were asked for (`checks=true`; always for the check asked
 * about), its [location]. The rest as [BlockedCheck], [ref] and [again] too. With `full=true` (since 0.24.18) the
 * chain is resolved fully ([BlockedRequest.full]), which can take minutes: the answer is `202 Accepted` with a
 * [BlockedWorking] while it is worked out, and the same question asked again gets the chain once it is.
 */
@Serializable
data class BlockedStep(
  val slot: Int,
  val slotName: String,
  val game: String,
  val location: String? = null,
  val state: BlockedState,
  val by: BlockedBy? = null,
  val needs: List<BlockedNeed> = emptyList(),
  val more: Int = 0,
  val enough: Boolean = true,
  val note: BlockedNote? = null,
  val ref: Int? = null,
  val again: Boolean = false,
)

/**
 * `202 Accepted` to a question for a chain resolved fully (`full=true`) that is still being worked out: [seconds] it
 * has been at it, of at most [most]. Asked again with the same slot and check (or item), the question gets the chain
 * once it is there.
 */
@Serializable
data class BlockedWorking(val seconds: Int, val most: Int)

/**
 * An item a blocked check waits for, by name ([item]; [flags] its classification as in the feed), whose it is
 * ([playerName]: the check's own slot, or the lock slot for a key), and where its copies still to come lie ([at],
 * [copies] as [BlockedItem]).
 */
@Serializable
data class BlockedNeed(
  val item: String,
  val flags: Int = 0,
  val playerName: String,
  val at: List<BlockedStep> = emptyList(),
  val copies: Int = 0,
)
// Where an item lies (since 0.24.14): the same chain asked from an item of a slot instead of a check: the checks that
// hold its copies not found yet, and what blocks those.

/**
 * Tracker → gateway: `POST /internal/sessions/{id}/logic/blocked-item`: where [item] (its ID) of [slot] (the slot that
 * gets it) still lies and what blocks those checks. [slots], [locks], [depth], [most] and [full] as [BlockedRequest].
 */
@Serializable
data class BlockedItemRequest(
  val slots: List<AvailableSlot>,
  val slot: Int,
  val item: Long,
  val locks: LocksFound? = null,
  val depth: Int = 8,
  val most: Int = 6,
  val full: Boolean = false,
)

/**
 * The logic's answer about an item: [item] with the checks that hold a copy of it not found yet, each followed on
 * ([BlockedItem.at], [BlockedItem.copies]), and [placed]: how many copies of it the seed has for the slot in all,
 * found or not (0: none, it isn't in this seed for that slot).
 */
@Serializable
data class BlockedItemFound(val item: BlockedItem, val placed: Int = 0)

/**
 * `GET /api/sessions/{id}/manage/blocked/item?slot=…&item=…&checks=…&full=…` (an Administrator, the session's
 * Session-Managers and its support): where the item still lies, by names. [slot], [slotName], [game]: the slot asked
 * about; [need]: the item and its copies' checks, as in a check's chain (the checks' names only with `checks=true`);
 * [placed] as [BlockedItemFound]. `full=true` as for a check's chain ([BlockedStep], [BlockedWorking]).
 */
@Serializable
data class BlockedItemStep(
  val slot: Int,
  val slotName: String,
  val game: String,
  val need: BlockedNeed,
  val placed: Int = 0,
)

/**
 * `GET /api/sessions/{id}/manage/blocked/items?slot=…` (the same people): the names of the items the slot can be asked
 * about, sorted: its game's items as the game server names them. Says nothing about where anything lies.
 */
@Serializable
data class BlockedItemNames(val items: List<String>)
