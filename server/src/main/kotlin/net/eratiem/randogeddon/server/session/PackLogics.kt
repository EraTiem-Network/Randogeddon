package net.eratiem.randogeddon.server.session

import java.lang.invoke.MethodHandles
import java.util.concurrent.ConcurrentHashMap
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import net.eratiem.randogeddon.server.util.logger
import net.eratiem.randogeddon.shared.PackLevel
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackTab
import net.eratiem.randogeddon.shared.PopTrackerReport
import net.eratiem.randogeddon.shared.PreparedPack

private val logger = logger(MethodHandles.lookup().lookupClass())

/** How long an answer of the gateway for a slot is kept: the web app asks every few seconds while a pack map is open. */
const val PACK_LOGIC_KEPT_MS = 1_000L

/**
 * The pack's own logic for the slots looked at, from the gateway's PopTrackers ([ask]: the gateway's answer for a
 * session's slot by its number). Each slot's answer is kept for [kept] ms after it came, and while it is asked for,
 * everyone else who asks for the same slot waits for it: several viewers of one slot cost one call to the gateway.
 * A gateway that doesn't answer is [PackLogicStatus.GATEWAY_UNAVAILABLE] (kept as long).
 */
class PackLogics(
  private val ask: suspend (id: String, slot: Int) -> PopTrackerReport,
  private val clock: () -> Long = System::currentTimeMillis,
  private val kept: Long = PACK_LOGIC_KEPT_MS,
) {
  private class Asked(val answer: CompletableDeferred<PopTrackerReport>) {
    /** When the answer came; 0: not yet. */
    @Volatile
    var at = 0L
  }

  private val mutex = Mutex()
  private val asked = ConcurrentHashMap<String, Asked>()

  /** What the gateway says of session [id]'s slot [slot]'s PopTracker: its last answer, or a new one. */
  suspend fun report(id: String, slot: Int): PopTrackerReport {
    val key = "$id/$slot"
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
        entry.answer.complete(
          try {
            ask(id, slot)
          } catch (e: CancellationException) {
            throw e
          } catch (e: Exception) {
            logger.info("The gateway's PopTracker for {} didn't answer: {}", key, e.message)
            PopTrackerReport(PackLogicStatus.GATEWAY_UNAVAILABLE)
          },
        )
        entry.at = clock()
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
 */
fun packLogicOf(report: PopTrackerReport, pack: PreparedPack, names: Set<String>): PackLogic {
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
