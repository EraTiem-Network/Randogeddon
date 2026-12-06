package net.eratiem.randogeddon.shared.web

import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus

// A slot's Map tab in three views (0.24.12), the tabs of the map's frame: the map generated from the session's logic,
// the game's maps from its tracker pack coloured by the session's logic, and the game's maps coloured by the pack's own
// logic (PopTracker's), which never shows the session's. Which view the browser chose, how a view colours its checks,
// and what the line under the frame says are worked out here, tested on the JVM.

/**
 * The Map tab's views: [GENERATED] the map made from the session's logic; [MIXED] the pack's maps coloured by the
 * session's logic; [PACK_LOGIC] the pack's maps coloured by the pack's own logic (the default).
 */
enum class SlotMapView { GENERATED, MIXED, PACK_LOGIC }

/**
 * The view kept in the browser ([view], its `ap-map-view` setting): `generated`, `mixed`, anything else (none) the
 * pack's logic. Without one, the two settings before the views stand for it: the generated map ([source] `generated`),
 * the game's map by the session's logic ([logic] `ours`).
 */
fun storedMapView(view: String?, source: String?, logic: String?): SlotMapView = when (view) {
  "generated" -> SlotMapView.GENERATED
  "mixed" -> SlotMapView.MIXED
  null -> when {
    source == "generated" -> SlotMapView.GENERATED
    logic == "ours" -> SlotMapView.MIXED
    else -> SlotMapView.PACK_LOGIC
  }
  else -> SlotMapView.PACK_LOGIC
}

/** The setting that keeps [view] ([storedMapView] reads it back); `null` for the default, none kept. */
fun mapViewSetting(view: SlotMapView): String? = when (view) {
  SlotMapView.GENERATED -> "generated"
  SlotMapView.MIXED -> "mixed"
  SlotMapView.PACK_LOGIC -> null
}

/**
 * Whether the pack's item grid shows with [view]: with the two views of the pack's maps, not with the generated map
 * (the grid is the pack's, as those views are). Where the pack has no map ([packMaps] false) there are no views to
 * choose and the generated map stands alone: the grid shows with it, else it could never be seen.
 */
fun itemGridWith(view: SlotMapView, packMaps: Boolean): Boolean = view != SlotMapView.GENERATED || !packMaps

/** Whose logic colours a view's checks, and how much of it is known. */
enum class MapLogic {
  /** The session's (*Generated*, *Mixed*): checked, open, available now. */
  OURS,

  /** The pack's own, as PopTracker reports it now: its five states ([PackStates]). */
  PACK,

  /**
   * The pack's last known available checks while PopTracker doesn't run (the slot's `packAvailableLocations`):
   * available or not reachable (no sequence breaks, nothing to inspect, nothing hidden), drawn muted.
   */
  PACK_LAST_KNOWN,

  /** Nothing known of the pack's logic (it never reported, or the slot is still locked): checked or open only. */
  NONE,
  ;

  /** Its open checks are the pack's not reachable ones. */
  val packs: Boolean get() = this == PACK || this == PACK_LAST_KNOWN

  /** Its states are drawn muted: the pack's from before. */
  val muted: Boolean get() = this == PACK_LAST_KNOWN
}

/**
 * How a view colours a slot's checks: by [logic], with [available] the checks available now (for [checkState],
 * [countStates] and the rest beside [pack]) and [pack] the pack's states while PopTracker reports.
 */
data class MapColouring(val logic: MapLogic, val available: Set<String>, val pack: PackStates? = null)

/**
 * How [view] colours the checks: by the session's logic ([ours]) on the generated map and the mixed one; by the pack's
 * logic on its own view: PopTracker's states while it runs ([logic]; a check it has no level for is available where
 * the pack's list has it, [packAvailable], which counts such a check by the session's logic), else the pack's list as
 * it was last known, else (no list: the pack never reported, or the slot is still locked) nothing but checked and open.
 */
fun mapColouring(view: SlotMapView, ours: Set<String>, packAvailable: Set<String>?, logic: PackLogic?): MapColouring {
  if (view != SlotMapView.PACK_LOGIC) return MapColouring(MapLogic.OURS, ours)
  packStates(logic)?.let { return MapColouring(MapLogic.PACK, packAvailable.orEmpty(), it) }
  return if (packAvailable != null) MapColouring(MapLogic.PACK_LAST_KNOWN, packAvailable) else MapColouring(MapLogic.NONE, emptySet())
}

/** How long the map keeps PopTracker's last running answer while the answers after it aren't running (ms). */
const val KEEP_RUNNING_MS = 10_000L

/**
 * The pack's logic the map shows [now]: the [latest] answer where it runs; else the last running one ([running], come
 * at [runningAt]) for [KEEP_RUNNING_MS] after it came, so that one failed or missing answer between two running ones
 * doesn't turn the map to the last known and back; else [latest].
 */
fun keptLogic(latest: PackLogic?, running: PackLogic?, runningAt: Long, now: Long): PackLogic? = when {
  latest?.status == PackLogicStatus.RUNNING -> latest
  running != null && now - runningAt < KEEP_RUNNING_MS -> running
  else -> latest
}

/** When [keptLogic] stops showing [running] while [latest] isn't running (epoch ms); `null`: nothing is kept for it. */
fun keptUntil(latest: PackLogic?, running: PackLogic?, runningAt: Long): Long? =
  if (running == null || latest?.status == PackLogicStatus.RUNNING) null else runningAt + KEEP_RUNNING_MS

/** What the line under a view's frame says. */
enum class ViewLineKind {
  /** The generated map: made from the session's logic. */
  GENERATED,

  /** The pack's maps by the session's logic. */
  MIXED,

  /** The pack's own logic, live. */
  PACK_LIVE,

  /** The pack's maps as the pack last saw them, and why it doesn't now. */
  PACK_LAST_KNOWN,

  /** Nothing known from the pack yet, and why. */
  PACK_NOT_KNOWN,

  /** The slot is still locked: nothing is available. */
  SLOT_LOCKED,
}

/**
 * The line under a view's frame: its [kind]; where the pack's logic isn't live, why: the last answer's [status]
 * (`null`: none came, [answered] one was asked for and failed, else the first is still being asked for).
 */
data class ViewLine(val kind: ViewLineKind, val status: PackLogicStatus? = null, val answered: Boolean = false)

/**
 * The line under [view]'s frame, coloured by [logic] ([mapColouring]), with [status] the last answer's of the pack's
 * logic (`null`: none) and [answered] whether any came (or failed) since the panel opened: what the view is, and on the
 * pack's view whether it is live, as the pack last saw it, or not known, and why.
 */
fun viewLine(view: SlotMapView, logic: MapLogic, status: PackLogicStatus?, answered: Boolean): ViewLine = when {
  view == SlotMapView.GENERATED -> ViewLine(ViewLineKind.GENERATED)
  view == SlotMapView.MIXED -> ViewLine(ViewLineKind.MIXED)
  logic == MapLogic.PACK -> ViewLine(ViewLineKind.PACK_LIVE)
  status == PackLogicStatus.SLOT_LOCKED -> ViewLine(ViewLineKind.SLOT_LOCKED)
  logic == MapLogic.PACK_LAST_KNOWN -> ViewLine(ViewLineKind.PACK_LAST_KNOWN, status, answered)
  else -> ViewLine(ViewLineKind.PACK_NOT_KNOWN, status, answered)
}
