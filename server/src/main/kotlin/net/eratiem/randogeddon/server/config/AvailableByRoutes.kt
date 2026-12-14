package net.eratiem.randogeddon.server.config

import io.ktor.http.HttpStatusCode
import io.ktor.server.application.ApplicationCall
import io.ktor.server.request.receive
import io.ktor.server.response.respond
import io.ktor.server.routing.Route
import io.ktor.server.routing.put
import kotlinx.coroutines.CancellationException
import net.eratiem.randogeddon.database.User
import net.eratiem.randogeddon.server.admin.SessionProblem
import net.eratiem.randogeddon.server.session.LiveSession
import net.eratiem.randogeddon.server.util.logger
import net.eratiem.randogeddon.shared.AvailableBy
import net.eratiem.randogeddon.shared.AvailableByChoice
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.SessionRole
import java.lang.invoke.MethodHandles

private val logger = logger(MethodHandles.lookup().lookupClass())

/**
 * What [availableByRoute] needs of the path's session: whether it is finished, who may choose for one of its slots,
 * and the choice itself. A running session's is [LiveSession.slotChoices].
 */
interface SlotChoices {
  /** It is finished: its slots' settings stay as they were. */
  val finished: Boolean

  /** Whether [user] may choose for [slot] ([mayChooseAvailableBy]); `null`: no such slot. */
  suspend fun mayChoose(user: User, slot: Int): Boolean?

  /**
   * Sets [slot]'s choice (see `SessionState.chooseAvailableBy`): `true` it changed, `false` it was so already, `null`
   * the slot hasn't both counts (nothing to choose).
   */
  suspend fun choose(slot: Int, by: AvailableBy): Boolean?
}

/**
 * Who may choose which logic counts a slot's available checks ([PlayerDetail.availableBy]): an Administrator, a
 * Session-Manager of the session, or one who plays the slot ([played], the slots they play by name: their own and the
 * ones open to all); not support or watchers.
 */
internal fun mayChooseAvailableBy(
  administrator: Boolean,
  role: SessionRole?,
  played: Collection<String>,
  slot: String,
): Boolean = administrator || role == SessionRole.MANAGER || slot in played

/**
 * Under a session's routes (its members', never a share link's): `PUT …/player/{slot}/available-by` with
 * [AvailableByChoice], which logic counts the slot's available checks from now on, for everyone who sees it. Only for
 * who may choose ([mayChooseAvailableBy], 403 for anyone else), while the session runs (409 once finished), for a slot
 * whose count both logics know (409 otherwise); 204 when it is set. The dashboards and open panels hear of it as of any
 * change of the state, only where it changed. [choices]: the path's session's (`null`: none, 404).
 */
fun Route.availableByRoute(choices: suspend ApplicationCall.() -> SlotChoices?) {
  put("/player/{slot}/available-by") {
    apiCall {
      val id = call.parameters["id"].orEmpty()
      val session = call.choices() ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NO_SESSION, "id" to id)
      val slot = call.parameters["slot"]?.toIntOrNull() ?: throw SessionProblem(HttpStatusCode.BadRequest, Problem.NOT_POSSIBLE)
      if (session.finished) throw SessionProblem(HttpStatusCode.Conflict, Problem.SESSION_FINISHED)
      val user = call.actor
      val may = session.mayChoose(user, slot) ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NO_SLOT, "slot" to slot)
      if (!may) throw SessionProblem(HttpStatusCode.Forbidden, Problem.NOT_POSSIBLE)
      // Read only for who may choose
      val by = try {
        call.receive<AvailableByChoice>().by
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        throw SessionProblem(HttpStatusCode.BadRequest, Problem.NOT_POSSIBLE)
      }
      val changed = session.choose(slot, by) ?: throw SessionProblem(HttpStatusCode.Conflict, Problem.NOT_POSSIBLE)
      if (changed) logger.info("{} has slot {} of {} counted by {}", user.name, slot, id, by)
      call.respond(HttpStatusCode.NoContent)
    }
  }
}

/** Whether [user] may choose for [this] session's slot [name] (its name as the game server knows it): see [mayChooseAvailableBy]. */
internal fun LiveSession.choosesAvailableBy(user: User, name: String): Boolean =
  mayChooseAvailableBy(user.administrator, roleOf(user), playedBy(personOf(user)), name)

/**
 * [this] running session's slots' choices for [availableByRoute]. A change is kept at once ([LiveSession.keep]), so it
 * stays through a restart also while the game server sleeps.
 */
internal fun LiveSession.slotChoices(): SlotChoices = object : SlotChoices {
  override val finished: Boolean get() = this@slotChoices.finished

  override suspend fun mayChoose(user: User, slot: Int): Boolean? =
    tracker.read { slotName(slot) }?.let { choosesAvailableBy(user, it) }

  override suspend fun choose(slot: Int, by: AvailableBy): Boolean? =
    tracker.chooseAvailableBy(slot, by)?.also { changed -> if (changed) keep() }
}

/**
 * Whether [user] may change [detail]'s choice ([PlayerDetail.availableByChangeable]): it has one, the session runs and
 * its tracker's own state is shown (not the one kept from before its start, which can't change), and [user] may choose
 * for the slot ([choosesAvailableBy]).
 */
internal suspend fun LiveSession.mayChangeAvailableBy(user: User, detail: PlayerDetail): Boolean {
  if (detail.availableBy == null || finished || shownKept != null) return false
  val name = tracker.read { slotName(detail.slot) } ?: return false
  return choosesAvailableBy(user, name)
}
