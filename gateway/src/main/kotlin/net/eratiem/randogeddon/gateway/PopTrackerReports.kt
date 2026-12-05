package net.eratiem.randogeddon.gateway

import java.nio.file.Path
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import net.eratiem.randogeddon.shared.GameServerStatus
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PopTrackerReport
import org.slf4j.LoggerFactory

private val logger = LoggerFactory.getLogger("net.eratiem.randogeddon.gateway.PopTrackerReports")

/**
 * What a slot's PopTracker reports, for the tracker (`GET /internal/sessions/{id}/poptracker/{slot}`): it is started
 * where none runs ([PopTrackers.view]), on the copy of the pack in use for the slot's game ([TrackerPacks.runCopy], in
 * [copies]), for the slot's name in its session's room.json, only while the session's game server runs: one asleep,
 * stopped or starting stays so, and no PopTracker runs for it.
 */
class PopTrackerReports(
  private val sessions: Sessions,
  private val packs: TrackerPacks,
  private val trackers: PopTrackers,
  private val copies: Path,
) {
  /**
   * Session [id]'s slot [slot] (its number); `null`: no such session, or no player's slot of that number. [background]:
   * the tracker's own regular question, nobody looking ([PopTrackers.view] says what it may start).
   */
  suspend fun report(id: String, slot: Int, background: Boolean = false): PopTrackerReport? {
    val session = sessions.get(id) ?: return null
    val roomSlot = session.room.slot(slot) ?: return null
    if (!trackers.enabled) return PopTrackerReport(PackLogicStatus.NO_POPTRACKER)
    val pack = runCatching { packs.inUse(roomSlot.game) }.getOrNull() ?: return PopTrackerReport(PackLogicStatus.NO_PACK)
    if (session.server.state.status != GameServerStatus.RUNNING || session.port == null) {
      return PopTrackerReport(PackLogicStatus.SERVER_NOT_RUNNING, pack.id)
    }
    val copy = try {
      packs.runCopy(pack, copies)
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      logger.warn("PopTracker's copy of tracker pack {} couldn't be written: {}", pack.id, e.message)
      return PopTrackerReport(PackLogicStatus.FAILED, pack.id)
    }
    // A start writes its home and starts a process: not on a request's thread
    val launch = PopTrackerLaunch(id, roomSlot.name, pack.id, copy, pack.variant, pack.stamp)
    val view = withContext(Dispatchers.IO) { trackers.view("$id/$slot", launch, background) }
    val state = view.state?.takeIf { view.status == PackLogicStatus.RUNNING }
    return PopTrackerReport(
      view.status, view.pack, state?.sections.orEmpty(), state?.tabs.orEmpty(), state?.updated?.takeIf { it > 0 },
      items = state?.items.orEmpty(), itemsAt = state?.itemsAt?.takeIf { it > 0 },
    )
  }
}
