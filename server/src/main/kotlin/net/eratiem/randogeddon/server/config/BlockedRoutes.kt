package net.eratiem.randogeddon.server.config

import io.ktor.http.HttpStatusCode
import io.ktor.server.application.ApplicationCall
import io.ktor.server.response.respond
import io.ktor.server.routing.Route
import io.ktor.server.routing.get
import io.ktor.server.routing.route
import net.eratiem.randogeddon.server.account.LoginCheck
import net.eratiem.randogeddon.server.admin.GameServerClient
import net.eratiem.randogeddon.server.admin.SessionProblem
import net.eratiem.randogeddon.server.session.LiveSession
import net.eratiem.randogeddon.server.state.SessionState
import net.eratiem.randogeddon.server.util.logger
import net.eratiem.randogeddon.shared.BlockedCheck
import net.eratiem.randogeddon.shared.BlockedRequest
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.SessionRole
import java.lang.invoke.MethodHandles

private val logger = logger(MethodHandles.lookup().lookupClass())

/**
 * What [blockedRoute] needs of the path's session: whether it is finished, whether its logic can be asked, the question
 * about one of its checks, the logic's answer, and that answer by names. A running session's is
 * [LiveSession.blockedChecks].
 */
interface BlockedChecks {
  /** It is finished: nothing is looked up. */
  val finished: Boolean

  /** Its logic runs (while its game server is awake) and its tracker is connected (it knows the slots' items). */
  suspend fun logicRunning(): Boolean

  /** The question about [slot]'s check named [location] ([blockedQuestion]): a [SessionProblem] (404) for none. */
  suspend fun question(slot: Int, location: String): BlockedRequest

  /** The logic's answer to [request]; `null`: none (it doesn't run, or has no answer for the slot). */
  suspend fun ask(request: BlockedRequest): BlockedCheck?

  /** [answer] by names, the checks' names only where [checks] asks for them (see `SessionState.blockedStep`). */
  suspend fun named(answer: BlockedCheck, checks: Boolean): BlockedStep
}

/**
 * Under a session's management (`/api/sessions/{id}/manage`): `GET …/blocked?slot=&location=&checks=`, what blocks the
 * slot's (its number) check (its name) as the session's logic works it out, the chain by names ([BlockedStep]; the
 * checks' names along it only with `checks=true`). For its Session-Managers and its support, and Administrators: its own
 * guard, the one installed nearest to a route being the one that counts, lets support in beside the managers' (and a
 * player or a watcher not). 404 for no such session, slot or check; 409 for a finished session, and where its logic
 * doesn't run or gives no answer. Treated like the spoiler log: each lookup goes to the tracker's log (who, the
 * session, the slot, the check), nothing to the live feed. [checks]: the path's session's (`null`: none, 404).
 */
fun Route.blockedRoute(logins: LoginCheck, checks: suspend ApplicationCall.() -> BlockedChecks?) {
  route("/blocked") {
    install(RequireSessionRole) {
      this.logins = logins
      roles = setOf(SessionRole.MANAGER, SessionRole.SUPPORT)
    }
    get {
      apiCall {
        val id = call.parameters["id"].orEmpty()
        val session = call.checks() ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NO_SESSION, "id" to id)
        val query = call.request.queryParameters
        val slot = query["slot"]?.toIntOrNull() ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NO_SLOT, "slot" to query["slot"].orEmpty())
        val location = query["location"].orEmpty()
        val named = query["checks"] == "true"
        if (session.finished) throw SessionProblem(HttpStatusCode.Conflict, Problem.SESSION_FINISHED)
        val request = session.question(slot, location)
        if (!session.logicRunning()) throw SessionProblem(HttpStatusCode.Conflict, Problem.LOGIC_NOT_RUNNING)
        // A real check of a real slot (the question has it): what was looked up, by whom
        logger.info("{} looked up what blocks {} of slot {} in {}", call.loggedIn.user.name, location, slot, id)
        val answer = session.ask(request) ?: throw SessionProblem(HttpStatusCode.Conflict, Problem.LOGIC_NO_ANSWER)
        call.respond<BlockedStep>(session.named(answer, named))
      }
    }
  }
}

/**
 * [this] state's question about what blocks [slot]'s check named [location]: every slot the logic is asked about with
 * its items and checked locations, and the keys found, as for the available checks. A [SessionProblem] (404) where it
 * has no such slot (a lock slot isn't one) or the slot no such check.
 */
internal fun SessionState.blockedQuestion(slot: Int, location: String): BlockedRequest {
  val name = slotName(slot) ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NO_SLOT, "slot" to slot)
  val id = locationId(slot, location)
    ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NOT_A_LOCATION, "value" to location, "slot" to name)
  return BlockedRequest(logicSlots(), slot, id, locks = locksFound())
}

/** [this] running session's checks for [blockedRoute], its logic asked through [gameServer]. */
internal fun LiveSession.blockedChecks(gameServer: GameServerClient): BlockedChecks = object : BlockedChecks {
  override val finished: Boolean get() = this@blockedChecks.finished

  override suspend fun logicRunning(): Boolean =
    server?.logic?.status == LogicStatus.RUNNING && tracker.read { connected }

  override suspend fun question(slot: Int, location: String): BlockedRequest = tracker.read { blockedQuestion(slot, location) }

  override suspend fun ask(request: BlockedRequest): BlockedCheck? = gameServer.blocked(id, request)

  override suspend fun named(answer: BlockedCheck, checks: Boolean): BlockedStep = tracker.read { blockedStep(answer, checks) }
}
