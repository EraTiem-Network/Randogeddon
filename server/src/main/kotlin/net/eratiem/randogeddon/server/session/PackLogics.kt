package net.eratiem.randogeddon.server.session

import java.lang.invoke.MethodHandles
import java.util.concurrent.ConcurrentHashMap
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import net.eratiem.randogeddon.server.util.logger
import net.eratiem.randogeddon.shared.ArchivedSession
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackLevel
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackTab
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.PopTrackerReport
import net.eratiem.randogeddon.shared.PreparedPack
import net.eratiem.randogeddon.shared.Summary

private val logger = logger(MethodHandles.lookup().lookupClass())

/** How long an answer of the gateway for a slot is kept: the web app asks every few seconds while a pack map is open. */
const val PACK_LOGIC_KEPT_MS = 1_000L

/** The most items of a slot taken from a report, and the longest icon and text of one (as the gateway cuts them). */
const val MAX_PACK_ITEMS = 4_000
private const val MAX_ITEM_ICON = 400
private const val MAX_ITEM_TEXT = 60

/**
 * The pack's own logic of the slots, from the gateway's PopTrackers ([ask]: the gateway's answer for a session's slot by
 * its number, and whether the question is the tracker's own background one). Each slot's answer is kept for [kept] ms
 * after it came, and while it is asked for, everyone else who asks for the same slot waits for it: several viewers of
 * one slot cost one call to the gateway. The viewers' answers and the background's are kept apart, so that a viewer's
 * question always reaches the gateway as a viewer's (it may take the place of a PopTracker the background asked for, see
 * the gateway's `PopTrackers.view`). A gateway that doesn't answer is [PackLogicStatus.GATEWAY_UNAVAILABLE] (kept as
 * long). [onReport] hears of each answer the gateway gave, of either kind, once (not of one kept, nor of none): a slot's
 * last known items come from there ([lastItemsOf]).
 */
class PackLogics(
  private val ask: suspend (id: String, slot: Int, background: Boolean) -> PopTrackerReport,
  private val clock: () -> Long = System::currentTimeMillis,
  private val kept: Long = PACK_LOGIC_KEPT_MS,
  private val onReport: suspend (id: String, slot: Int, report: PopTrackerReport) -> Unit = { _, _, _ -> },
) {
  private class Asked(val answer: CompletableDeferred<PopTrackerReport>) {
    /** When the answer came; 0: not yet. */
    @Volatile
    var at = 0L
  }

  private val mutex = Mutex()
  private val asked = ConcurrentHashMap<String, Asked>()

  /**
   * What the gateway says of session [id]'s slot [slot]'s PopTracker: its last answer, or a new one. [background]: the
   * tracker's own regular question for the available checks (nobody looking).
   */
  suspend fun report(id: String, slot: Int, background: Boolean = false): PopTrackerReport {
    val key = if (background) "$id/$slot/background" else "$id/$slot"
    var mine = false
    val entry = mutex.withLock {
      val now = clock()
      // Old answers go (a slot nobody looks at any more)
      asked.values.removeIf { it.at > 0 && now - it.at >= kept }
      asked[key] ?: Asked(CompletableDeferred()).also {
        asked[key] = it
        mine = true
      }
    }
    if (mine) {
      try {
        val answer = try {
          ask(id, slot, background)
        } catch (e: CancellationException) {
          throw e
        } catch (e: Exception) {
          // The background asks every few seconds: its failures only for whoever looks for them
          if (background) logger.debug("The gateway's PopTracker for {} didn't answer: {}", key, e.message)
          else logger.info("The gateway's PopTracker for {} didn't answer: {}", key, e.message)
          null
        }
        entry.answer.complete(answer ?: PopTrackerReport(PackLogicStatus.GATEWAY_UNAVAILABLE))
        entry.at = clock()
        // After the others got it: they don't wait for it
        if (answer != null) {
          try {
            onReport(id, slot, answer)
          } catch (e: CancellationException) {
            throw e
          } catch (e: Exception) {
            logger.debug("Could not keep the items of {}: {}", key, e.message)
          }
        }
      } finally {
        // Asked for by a request that ended meanwhile: the others aren't left waiting, the next one asks anew
        if (entry.answer.complete(PopTrackerReport(PackLogicStatus.GATEWAY_UNAVAILABLE))) asked.remove(key, entry)
      }
    }
    return entry.answer.await()
  }
}

/** A section's `AccessibilityLevel` (PopTracker's) as a check's level; `null`: none PopTracker gives. */
internal fun packLevelOf(level: Int): PackLevel? = when (level) {
  0 -> PackLevel.NOT_REACHABLE
  3 -> PackLevel.INSPECT
  5 -> PackLevel.SEQUENCE_BREAK
  // Normal; Partial (some of it) and Cleared (all done: whether a check is checked is ours to say) as reachable
  1, 6, 7 -> PackLevel.REACHABLE
  else -> null
}

/**
 * The map the pack shows after the tab switches [burst] (in their order), by [tabs] (the pack's tabs and their maps),
 * among [maps] (the names of the slot's pack map's maps): the map of the last title that shows exactly one of them, else
 * the first map of the last one that shows several; `null`: no title shows any (none came, or of another pack).
 */
internal fun packMapOf(burst: List<String>, tabs: List<PackTab>, maps: List<String>): String? {
  val byTitle = tabs.associateBy { it.title }
  val shown = burst.mapNotNull { title -> byTitle[title]?.maps?.filter { it in maps }?.takeIf { it.isNotEmpty() } }
  return shown.lastOrNull { it.size == 1 }?.single() ?: shown.lastOrNull()?.first()
}

/**
 * What the web app gets of [report] for a slot whose checks are [names], with [pack] (the one in use for its game): each
 * check's level by its section's state ([PreparedPack.checkSections]), the hidden ones, the map the pack shows. Anything
 * but a running PopTracker's report is its status alone; one of another preparation of the pack than [pack] (it was just
 * prepared again: the gateway starts it anew) is [PackLogicStatus.STARTING].
 *
 * With [items] (`?items=true`) also the items' states ([PackLogic.items]): a running PopTracker's, as it reported them
 * now (cut as [lastItemsOf] cuts them); with any other status the slot's last known ones, [last] ([withLastItems]),
 * but none for [PackLogicStatus.SLOT_LOCKED]. Without it they are `null`, the answer as before 0.24.11.
 */
fun packLogicOf(
  report: PopTrackerReport,
  pack: PreparedPack,
  names: Set<String>,
  items: Boolean = false,
  last: PopTrackerReport? = null,
): PackLogic {
  val logic = levelsOf(report, pack, names)
  return when {
    // A slot still locked has none, also none last known
    !items || logic.status == PackLogicStatus.SLOT_LOCKED -> logic
    logic.status == PackLogicStatus.RUNNING -> logic.copy(items = cutItems(report.items), itemsAt = report.itemsAt)
    else -> logic.withLastItems(last, pack)
  }
}

/**
 * [this] answer with a slot's last known items ([last], see [lastItemsOf]) where they are of [pack] (another pack in use
 * now: none); what `?items=true` gets while no PopTracker reports for the slot. `null` items: none known.
 */
fun PackLogic.withLastItems(last: PopTrackerReport?, pack: PreparedPack): PackLogic {
  val known = last?.takeIf { it.pack == pack.id && it.items.isNotEmpty() }
  return copy(items = known?.items, itemsAt = known?.itemsAt)
}

/**
 * The items [report] says the slot has now, as they are kept as its last known ones: only a running PopTracker's that
 * reported some, of its pack ([PopTrackerReport.pack] set), cut to [MAX_PACK_ITEMS] (see [cutItems]); a report of only
 * that pack, the items and when they came. `null`: it has none to keep (anything else keeps the last known as they are).
 */
fun lastItemsOf(report: PopTrackerReport): PopTrackerReport? {
  if (report.status != PackLogicStatus.RUNNING || report.items.isEmpty()) return null
  val pack = report.pack ?: return null
  return PopTrackerReport(PackLogicStatus.RUNNING, pack, items = cutItems(report.items), itemsAt = report.itemsAt ?: report.reportedAt)
}

/**
 * [items] with at most [MAX_PACK_ITEMS] of them (the first ones; one whose code is longer than 400 characters is left
 * out), each icon cut to 400 characters and each text (type, badge, its colour) to 60, as the gateway cuts
 * them; [items] itself where nothing is to be cut.
 */
internal fun cutItems(items: Map<String, PackItemState>): Map<String, PackItemState> {
  fun fits(code: String, state: PackItemState) = code.length <= MAX_ITEM_ICON && state.icon.length <= MAX_ITEM_ICON &&
    state.type.length <= MAX_ITEM_TEXT && state.badge.length <= MAX_ITEM_TEXT && state.badgeColor.length <= MAX_ITEM_TEXT
  if (items.size <= MAX_PACK_ITEMS && items.all { (code, state) -> fits(code, state) }) return items
  val cut = LinkedHashMap<String, PackItemState>()
  for ((code, state) in items) {
    if (cut.size >= MAX_PACK_ITEMS) break
    if (code.length > MAX_ITEM_ICON) continue
    cut[code] = state.copy(
      icon = state.icon.take(MAX_ITEM_ICON), type = state.type.take(MAX_ITEM_TEXT), badge = state.badge.take(MAX_ITEM_TEXT),
      badgeColor = state.badgeColor.take(MAX_ITEM_TEXT),
    )
  }
  return cut
}

/** [packLogicOf] without the items. */
private fun levelsOf(report: PopTrackerReport, pack: PreparedPack, names: Set<String>): PackLogic {
  if (report.status != PackLogicStatus.RUNNING) return PackLogic(report.status)
  if (report.pack != null && report.pack != pack.id) return PackLogic(PackLogicStatus.STARTING)
  val levels = sortedMapOf<String, PackLevel>()
  val hidden = mutableListOf<String>()
  for (name in names) {
    val section = pack.checkSections[name]?.let { report.sections[it] } ?: continue
    levels[name] = packLevelOf(section.level) ?: continue
    if (!section.visible) hidden += name
  }
  return PackLogic(
    PackLogicStatus.RUNNING, levels, hidden.sorted(), packMapOf(report.tabs, pack.tabs, pack.maps.map { it.name }), report.reportedAt,
  )
}

/**
 * What the pack's own logic judged of a slot's open checks (by their location names): [judged], the ones whose section
 * PopTracker reported with a level it has and shows; of those [reachable], the ones whose level is
 * [PackLevel.REACHABLE] (a sequence break or one to be looked at only isn't available). An open check not in [judged]
 * is the session's logic's to count.
 */
data class PackJudged(val judged: Set<String>, val reachable: Set<String>)

/** What a background answer of the gateway does to a slot's count of available checks (see [packCountOf]). */
sealed interface PackCount {
  /** PopTracker reports now: its judgement, live. */
  data class Live(val judged: PackJudged) : PackCount

  /** The last judgement stays, as the last known (PopTracker is starting, the game server doesn't run, no answer). */
  data object Kept : PackCount

  /** None: the slot's count is the session's logic's again. */
  data object Dropped : PackCount
}

/**
 * What [report] (the gateway's answer to the background question) does to the count of a slot whose open checks are
 * [open], with [pack] in use for its game. A running PopTracker's: each open check whose section ([PreparedPack.checkSections])
 * it reported with a level [packLevelOf] knows and as visible is judged, reachable where that level is
 * [PackLevel.REACHABLE]; one it judged none of is [PackCount.Dropped] (the session's logic counts them all). A report of
 * another preparation of the pack (it was just prepared again: the gateway starts it anew), a PopTracker starting, a
 * game server not running and a gateway not answering keep the last judgement ([PackCount.Kept]); no PopTracker, no
 * pack, no room for it, one that failed and a slot still locked drop it.
 */
fun packCountOf(report: PopTrackerReport, pack: PreparedPack, open: Set<String>): PackCount = when (report.status) {
  PackLogicStatus.RUNNING -> if (report.pack != null && report.pack != pack.id) PackCount.Kept else {
    val judged = mutableSetOf<String>()
    val reachable = mutableSetOf<String>()
    for (name in open) {
      val section = pack.checkSections[name]?.let { report.sections[it] } ?: continue
      val level = packLevelOf(section.level) ?: continue
      if (!section.visible) continue
      judged += name
      if (level == PackLevel.REACHABLE) reachable += name
    }
    if (judged.isEmpty()) PackCount.Dropped else PackCount.Live(PackJudged(judged, reachable))
  }
  PackLogicStatus.STARTING, PackLogicStatus.SERVER_NOT_RUNNING, PackLogicStatus.GATEWAY_UNAVAILABLE -> PackCount.Kept
  PackLogicStatus.NO_PACK, PackLogicStatus.NO_POPTRACKER, PackLogicStatus.BUSY, PackLogicStatus.FAILED -> PackCount.Dropped
  // The gateway never says it (a locked slot isn't asked): if it came, the pack doesn't count the slot
  PackLogicStatus.SLOT_LOCKED -> PackCount.Dropped
}

/**
 * [this] summary with every pack's count as the last known ([net.eratiem.randogeddon.shared.PlayerSummary.availablePack]
 * `false` where it was `true`): kept for later or archived, nothing reports for it any more.
 */
fun Summary.withPackNotLive(): Summary =
  copy(players = players.map { p -> if (p.availablePack == true) p.copy(availablePack = false) else p })

/** [this] slot's details with its pack's count as the last known ([PlayerDetail.availablePack] `false` where it was `true`). */
fun PlayerDetail.withPackNotLive(): PlayerDetail = if (availablePack == true) copy(availablePack = false) else this

/**
 * [this] kept dashboard without a pack count for a slot its summary shows still locked (its key not found): 0.24.9 kept
 * the pack's count of such a slot, though the pack never counts one (see `SessionState.packCounts`). Its count is then
 * the session's logic's, which is none for a locked slot, in its summary and its details alike.
 */
fun ArchivedSession.withoutLockedPacks(): ArchivedSession {
  val locked = summary.players.filter { it.lock?.unlocked == false }.map { it.slot }.toSet()
  val players = summary.players.map { p ->
    if (p.slot in locked && p.availablePack != null) p.copy(available = 0, availablePack = null) else p
  }
  val details = details.map { d ->
    if (d.slot in locked && (d.availablePack != null || d.packAvailableLocations != null)) {
      d.copy(available = 0, availablePack = null, packAvailableLocations = null, availableBy = null)
    } else d
  }
  if (players == summary.players && details == this.details) return this
  return copy(summary = summary.copy(players = players), details = details)
}
