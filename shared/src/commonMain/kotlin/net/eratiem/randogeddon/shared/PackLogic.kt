package net.eratiem.randogeddon.shared

import kotlinx.serialization.Serializable

// The pack's own logic on a slot's pack map (0.24.8): PopTracker itself, an unchanged release in the gateway's image,
// run by the gateway on a copy of the tracker pack in use for the slot's game, connected to the session's game server
// as a tracker of the slot (through the gateway, which adds the room's password and passes on only what a tracker
// asks). Only while the game server runs: it is never started or woken for it. The gateway reports each section's
// state ([PopTrackerReport]), the tracker turns that into each check's level ([PackLogic]). Since 0.24.9 the tracker
// also asks by itself, for every slot with a pack in use and checks left while the game server is awake: the pack's
// reachable checks are the slot's available ones ([PlayerSummary.availablePack]). Since 0.24.11 it also reports how
// each item of the pack's item grid looks now ([PackItemState], PackItems.kt), kept by the tracker as the slot's last
// known while PopTracker doesn't run.

/** Whether a slot's pack logic is there, and if not why: one line in the web app (`Texts.dialogs.mapPackLogic`). */
@Serializable
enum class PackLogicStatus {
  /** PopTracker runs for the slot and is connected to its game server: [PackLogic.levels] are its states now. */
  RUNNING,

  /** It is being started, or is connecting, or hasn't reported since it connected: asked again, it comes. */
  STARTING,

  /** This gateway runs no PopTracker (its `POPTRACKER` is empty). */
  NO_POPTRACKER,

  /** The slot's game has no tracker pack in use. */
  NO_PACK,

  /** The session's game server doesn't run (asleep, stopped, finished): it isn't started or woken for this. */
  SERVER_NOT_RUNNING,

  /** As many PopTrackers run as the gateway allows, each of them looked at lately. */
  BUSY,

  /** It didn't start, ended by itself, didn't connect or report in time, or wasn't let in: tried again a minute later. */
  FAILED,

  /** The gateway didn't answer (or is older than the tracker and has no PopTracker at all). */
  GATEWAY_UNAVAILABLE,

  /**
   * The slot is still locked, its key not found (since 0.24.9.1): its available checks are none, and the pack's logic
   * isn't asked for it until then (the tracker says it without asking the gateway, which never does).
   */
  SLOT_LOCKED,
}

/**
 * A check's state in the pack's own logic, from PopTracker's `AccessibilityLevel` of its section (PopTracker's
 * `Partial` and `Cleared` are [REACHABLE]: whether a check is checked is Randogeddon's to say, not the pack's).
 */
@Serializable
enum class PackLevel {
  /** Its rules don't hold with what the slot has (`None`). */
  NOT_REACHABLE,

  /** It can be looked at, not taken (`Inspect`: the pack's `{…}` rules). */
  INSPECT,

  /** Only out of the game's intended order, a glitch or a trick (`SequenceBreak`: the pack's `[…]` rules). */
  SEQUENCE_BREAK,

  /** Its rules hold (`Normal`). */
  REACHABLE,
}

/**
 * `GET /api/sessions/{id}/player/{slot}/pack/logic`: the pack's own logic for a slot's pack map ([SlotPackMap]), for
 * the session's members; 404 (`NO_TRACKER_PACK`) where the slot's game has no pack in use, as the map's route. Asked
 * every few seconds while a pack map is open: the tracker keeps an answer for a second per slot, and asks the gateway
 * once for all who look at the same slot. With `?items=true` (since 0.24.11, while the pack's item grid is shown) also
 * its items' states ([items]).
 */
@Serializable
data class PackLogic(
  /**
   * Whether the levels below are PopTracker's now; anything but [PackLogicStatus.RUNNING]: they are empty (the items'
   * states are then the last known, [items]).
   */
  val status: PackLogicStatus,
  /**
   * Each check's level, by its Archipelago location name (the names of [PackPlace.checks]): the level of the pack's
   * section it belongs to, the same for each check of a section. Only the slot's checks whose section PopTracker
   * reported; a check not in it has no level of the pack's (none of its sections was found for it).
   */
  val levels: Map<String, PackLevel> = emptyMap(),
  /**
   * The slot's checks whose section the pack hides now (its `visibility_rules` don't hold: the seed's settings leave
   * it out, or the pack shows it only later), sorted. They keep their level in [levels].
   */
  val hidden: List<String> = emptyList(),
  /**
   * The map the pack shows now, by its name in [SlotPackMap.maps]: from the tabs the pack's Lua switched to last
   * (`Tracker:UiHint("ActivateTab", …)`, nested ones one after another), the last of them that shows exactly one map,
   * else the first map of the last that shows several. `null`: the pack switched to no tab yet, or to none that shows
   * a map of this pack.
   */
  val map: String? = null,
  /** When PopTracker last reported its states (epoch ms); `null`: not yet. */
  val reportedAt: Long? = null,
  /**
   * Only asked for with `?items=true`: each item of the pack's item grid as PopTracker has it, by its code
   * ([PackItem.code]). With [status] [PackLogicStatus.RUNNING] PopTracker's now; with any other status the last ones
   * known for the slot (as of [itemsAt]). `null`: none known, or not asked for.
   */
  val items: Map<String, PackItemState>? = null,
  /** When PopTracker last reported [items] (epoch ms); `null`: none known. */
  val itemsAt: Long? = null,
)

/**
 * `GET /internal/sessions/{id}/poptracker/{slot}` (the gateway, for the tracker alone): what the slot's PopTracker
 * reported last; asking starts it where none runs (only while the session's game server runs). With
 * `?background=true` (since 0.24.9) it is the tracker's own regular question for the available checks, nobody looking:
 * it never stops another slot's PopTracker (at the gateway's cap it is [PackLogicStatus.BUSY]) and starts none while
 * others are still starting (then [PackLogicStatus.STARTING]); without it, a viewer's (the map's), which may take the
 * place of one no viewer asked for lately.
 */
@Serializable
data class PopTrackerReport(
  /** As [PackLogic.status] (never [PackLogicStatus.GATEWAY_UNAVAILABLE]): [sections] only with RUNNING. */
  val status: PackLogicStatus,
  /** The ID of the pack it runs ([PreparedPack.id]); `null`: none runs. */
  val pack: String? = null,
  /** Each of the pack's sections by its code (`@Location path/Section`, [PreparedPack.checkSections]' values). */
  val sections: Map<String, PopTrackerSection> = emptyMap(),
  /** The tab titles the pack's Lua switched to in its last burst of switches (those a second apart at most), in order. */
  val tabs: List<String> = emptyList(),
  /** When it last reported its sections (epoch ms); `null`: not yet. */
  val reportedAt: Long? = null,
  /**
   * Each item of the pack's item grid as PopTracker has it now, by its code ([PackItem.code]; only the codes that
   * resolved to an item): only with RUNNING.
   */
  val items: Map<String, PackItemState> = emptyMap(),
  /** When it last reported [items] (epoch ms); `null`: not yet. */
  val itemsAt: Long? = null,
)

/** A section's state as PopTracker gives it. */
@Serializable
data class PopTrackerSection(
  /** Its `AccessibilityLevel`: 0 none, 1 partial, 3 inspect, 5 sequence break, 6 normal, 7 cleared. */
  val level: Int,
  /** Its checks not done yet (`AvailableChestCount`). */
  val available: Int = 0,
  /** Whether it is shown: its location's, the ones above it and its own `visibility_rules` hold. */
  val visible: Boolean = true,
)
