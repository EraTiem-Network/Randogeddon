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
import net.eratiem.randogeddon.server.session.FULL_BLOCKED_SECONDS
import net.eratiem.randogeddon.server.session.FullBlocked
import net.eratiem.randogeddon.server.session.FullLookup
import net.eratiem.randogeddon.server.session.FullQuestion
import net.eratiem.randogeddon.server.session.LiveSession
import net.eratiem.randogeddon.server.state.SessionState
import net.eratiem.randogeddon.server.util.logger
import net.eratiem.randogeddon.shared.BlockedCheck
import net.eratiem.randogeddon.shared.BlockedItemFound
import net.eratiem.randogeddon.shared.BlockedItemNames
import net.eratiem.randogeddon.shared.BlockedItemRequest
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedRequest
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.BlockedWorking
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.SessionRole
import java.lang.invoke.MethodHandles

private val logger = logger(MethodHandles.lookup().lookupClass())

/**
 * What [blockedRoute] needs of the path's session: whether it is finished, whether its logic can be asked, the question
 * about one of its checks or items, the logic's answer, and that answer by names; the names of a slot's items. A running
 * session's is [LiveSession.blockedChecks].
 */
interface BlockedChecks {
  /** It is finished: nothing is looked up. */
  val finished: Boolean

  /** Its logic runs (while its game server is awake) and its tracker is connected (it knows the slots' items). */
  suspend fun logicRunning(): Boolean

  /**
   * The question about [slot]'s check named [location] ([blockedQuestion]), resolved fully where [full] says so: a
   * [SessionProblem] (404) for none.
   */
  suspend fun question(slot: Int, location: String, full: Boolean): BlockedRequest

  /** The logic's answer to [request]; `null`: none (it doesn't run, or has no answer for the slot). */
  suspend fun ask(request: BlockedRequest): BlockedCheck?

  /** [answer] by names, the checks' names only where [checks] asks for them (see `SessionState.blockedStep`). */
  suspend fun named(answer: BlockedCheck, checks: Boolean): BlockedStep

  /** The names of the items [slot] can be asked about ([blockedItemNames]): a [SessionProblem] (404) for no such slot. */
  suspend fun itemNames(slot: Int): BlockedItemNames

  /**
   * The question about where [slot]'s item named [item] lies ([blockedItemQuestion]), resolved fully where [full] says
   * so: a [SessionProblem] (404) for none.
   */
  suspend fun itemQuestion(slot: Int, item: String, full: Boolean): BlockedItemRequest

  /** The logic's answer to [request]; `null`: none (it doesn't run, or has no answer for the slot). */
  suspend fun askItem(request: BlockedItemRequest): BlockedItemFound?

  /** [found] about [slot]'s item by names, the checks' names only where [checks] asks for them (`SessionState.blockedItemStep`). */
  suspend fun namedItem(slot: Int, found: BlockedItemFound, checks: Boolean): BlockedItemStep

  /** Its one full lookup at a time (since 0.24.18), the same however many ask ([LiveSession.fullBlocked]). */
  val full: FullBlocked

  /** Called once right after a full lookup is done: what was held back for it is asked ([LiveSession.askLogic]). */
  suspend fun afterFull()
}

/**
 * Under a session's management (`/api/sessions/{id}/manage`): `GET …/blocked?slot=&location=&checks=`, what blocks the
 * slot's (its number) check (its name) as the session's logic works it out, the chain by names ([BlockedStep]; the
 * checks' names along it only with `checks=true`). Beside it `GET …/blocked/item?slot=&item=&checks=`, where the slot's
 * item (its name) still lies and what blocks those checks ([BlockedItemStep], the checks' names likewise), and
 * `GET …/blocked/items?slot=`, the names of the items the slot can be asked about ([BlockedItemNames]). For its
 * Session-Managers and its support, and Administrators: its own guard, the one installed nearest to a route being the
 * one that counts, lets support in beside the managers' (and a player or a watcher not). 404 for no such session, slot,
 * check or item; 409 for a finished session, and where its logic doesn't run or gives no answer. Treated like the
 * spoiler log: each lookup of a check or an item goes to the tracker's log (who, the session, the slot, the check or
 * item), nothing to the live feed; the items' names say nothing about where anything lies and aren't logged.
 * [checks]: the path's session's (`null`: none, 404).
 *
 * Since 0.24.18 a check's chain or an item's places can be resolved fully (`full=true`, [BlockedRequest.full]), which
 * can take minutes: one such lookup a session at a time ([FullBlocked]), known by what it asks (not by `checks`: the
 * names are put in when answering). The question is built from the state when it starts; while it is worked out it is
 * `202 Accepted` with a [BlockedWorking], once it is there the chain (the first time whatever was checked meanwhile;
 * then for 2 minutes the same chain to whoever asks it again in the state it was first given for: after a release a new
 * lookup starts), `409` ([Problem.LOGIC_NO_ANSWER]) where it ended without one, and `409` ([Problem.BLOCKED_FULL_BUSY])
 * for another question while one runs, a normal lookup too (it would wait at the gateway until its time is up). The
 * checks before it (404, a finished session, no logic) count each time; the log line is written once per person and
 * lookup.
 */
fun Route.blockedRoute(logins: LoginCheck, checks: suspend ApplicationCall.() -> BlockedChecks?) {
  route("/blocked") {
    install(RequireSessionRole) {
      this.logins = logins
      roles = setOf(SessionRole.MANAGER, SessionRole.SUPPORT)
    }
    get {
      apiCall {
        val (session, slot) = call.blockedSlot(checks)
        val location = call.request.queryParameters["location"].orEmpty()
        val named = call.request.queryParameters["checks"] == "true"
        val full = call.request.queryParameters["full"] == "true"
        val request = session.question(slot, location, full)
        if (!session.logicRunning()) throw SessionProblem(HttpStatusCode.Conflict, Problem.LOGIC_NOT_RUNNING)
        val id = call.parameters["id"]
        val answer = if (full) {
          call.fullAnswer(session, FullQuestion(item = false, slot, location), request, { session.ask(request) }) {
            logger.info("{} looked up fully what blocks {} of slot {} in {}", call.loggedIn.user.name, location, slot, id)
          } ?: return@apiCall
        } else {
          session.notBusy()
          // A real check of a real slot (the question has it): what was looked up, by whom
          logger.info("{} looked up what blocks {} of slot {} in {}", call.loggedIn.user.name, location, slot, id)
          session.ask(request) ?: throw SessionProblem(HttpStatusCode.Conflict, Problem.LOGIC_NO_ANSWER)
        }
        call.respond<BlockedStep>(session.named(answer, named))
      }
    }
    get("/item") {
      apiCall {
        val (session, slot) = call.blockedSlot(checks)
        val item = call.request.queryParameters["item"].orEmpty()
        val named = call.request.queryParameters["checks"] == "true"
        val full = call.request.queryParameters["full"] == "true"
        val request = session.itemQuestion(slot, item, full)
        if (!session.logicRunning()) throw SessionProblem(HttpStatusCode.Conflict, Problem.LOGIC_NOT_RUNNING)
        val id = call.parameters["id"]
        val found = if (full) {
          call.fullAnswer(session, FullQuestion(item = true, slot, item), request, { session.askItem(request) }) {
            logger.info("{} looked up fully where {} of slot {} lies in {}", call.loggedIn.user.name, item, slot, id)
          } ?: return@apiCall
        } else {
          session.notBusy()
          // A real item of a real slot (the question has it): what was looked up, by whom
          logger.info("{} looked up where {} of slot {} lies in {}", call.loggedIn.user.name, item, slot, id)
          session.askItem(request) ?: throw SessionProblem(HttpStatusCode.Conflict, Problem.LOGIC_NO_ANSWER)
        }
        call.respond<BlockedItemStep>(session.namedItem(slot, found, named))
      }
    }
    get("/items") {
      apiCall {
        val (session, slot) = call.blockedSlot(checks)
        call.respond<BlockedItemNames>(session.itemNames(slot))
      }
    }
  }
}

/**
 * A normal lookup (not resolved fully) isn't asked while [this] session's full lookup is worked out: the logic answers
 * one question at a time, so it would wait at the gateway until its time is up. A [SessionProblem] (409,
 * [Problem.BLOCKED_FULL_BUSY]) then.
 */
private fun BlockedChecks.notBusy() {
  if (full.running) throw SessionProblem(HttpStatusCode.Conflict, Problem.BLOCKED_FULL_BUSY)
}

/**
 * [question] asked fully through [session]'s one full lookup ([BlockedChecks.full]; [ask] asks the logic where it starts
 * one, [asked]: the question to the logic as the state makes it now): the logic's answer once it is there (the first
 * time whatever changed while it was worked out; then the same answer for whoever asks it while it is kept and the
 * state is the one it was first given for; once the state moved on from that, a release say, a new lookup starts);
 * `null` while it is worked out, answered here already (`202` with a [BlockedWorking]). A
 * [SessionProblem] (409) where it ended without an answer ([Problem.LOGIC_NO_ANSWER]) or another question's is still
 * worked out ([Problem.BLOCKED_FULL_BUSY]). [logged] once for each person and lookup.
 */
private suspend fun <A : Any> ApplicationCall.fullAnswer(
  session: BlockedChecks,
  question: FullQuestion,
  asked: Any,
  ask: suspend () -> A?,
  logged: () -> Unit,
): A? {
  val lookup = session.full.ask(
    question, asked, loggedIn.user.id.toString(),
    alive = { !session.finished && session.logicRunning() },
    after = { session.afterFull() },
    start = ask,
  )
  return when (lookup) {
    is FullLookup.Busy -> throw SessionProblem(HttpStatusCode.Conflict, Problem.BLOCKED_FULL_BUSY)
    is FullLookup.NoAnswer -> throw SessionProblem(HttpStatusCode.Conflict, Problem.LOGIC_NO_ANSWER)
    is FullLookup.Working -> {
      if (lookup.first) logged()
      respond<BlockedWorking>(HttpStatusCode.Accepted, BlockedWorking(lookup.seconds, FULL_BLOCKED_SECONDS))
      null
    }
    is FullLookup.Done -> {
      if (lookup.first) logged()
      lookup.answer
    }
  }
}

/**
 * The path's session ([checks]) and the query's slot (its number) for [blockedRoute]'s routes: a [SessionProblem] for
 * no such session or no slot number (404), and for a finished session (409).
 */
private suspend fun ApplicationCall.blockedSlot(checks: suspend ApplicationCall.() -> BlockedChecks?): Pair<BlockedChecks, Int> {
  val session = checks() ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NO_SESSION, "id" to parameters["id"].orEmpty())
  val query = request.queryParameters
  val slot = query["slot"]?.toIntOrNull() ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NO_SLOT, "slot" to query["slot"].orEmpty())
  if (session.finished) throw SessionProblem(HttpStatusCode.Conflict, Problem.SESSION_FINISHED)
  return session to slot
}

/**
 * [this] state's question about what blocks [slot]'s check named [location]: every slot the logic is asked about with
 * its items and checked locations, and the keys found, as for the available checks; [full]: resolved fully
 * ([BlockedRequest.full]). A [SessionProblem] (404) where it has no such slot (a lock slot isn't one) or the slot no
 * such check.
 */
internal fun SessionState.blockedQuestion(slot: Int, location: String, full: Boolean = false): BlockedRequest {
  val name = slotName(slot) ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NO_SLOT, "slot" to slot)
  val id = locationId(slot, location)
    ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NOT_A_LOCATION, "value" to location, "slot" to name)
  return BlockedRequest(logicSlots(), slot, id, locks = locksFound(), full = full)
}

/**
 * [this] state's question about where [slot]'s item named [item] still lies (by its ID in the slot's game), with every
 * slot and the keys found as [blockedQuestion], [full] likewise. A [SessionProblem] (404) where it has no such slot (a
 * lock slot isn't one) or the slot's game no such item.
 */
internal fun SessionState.blockedItemQuestion(slot: Int, item: String, full: Boolean = false): BlockedItemRequest {
  val name = slotName(slot) ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NO_SLOT, "slot" to slot)
  val id = itemId(slot, item) ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NOT_AN_ITEM, "value" to item, "slot" to name)
  return BlockedItemRequest(logicSlots(), slot, id, locks = locksFound(), full = full)
}

/**
 * The names of the items [slot] can be asked about ([blockedItemQuestion] takes each): its game's items, each once,
 * sorted without regard to case. A [SessionProblem] (404) where [this] state has no such slot (a lock slot isn't one).
 */
internal fun SessionState.blockedItemNames(slot: Int): BlockedItemNames {
  slotName(slot) ?: throw SessionProblem(HttpStatusCode.NotFound, Problem.NO_SLOT, "slot" to slot)
  return BlockedItemNames(itemNamesOf(slot).orEmpty().distinct().sortedWith(String.CASE_INSENSITIVE_ORDER.thenBy { it }))
}

/** [this] running session's checks for [blockedRoute], its logic asked through [gameServer]. */
internal fun LiveSession.blockedChecks(gameServer: GameServerClient): BlockedChecks = object : BlockedChecks {
  override val finished: Boolean get() = this@blockedChecks.finished

  override suspend fun logicRunning(): Boolean =
    server?.logic?.status == LogicStatus.RUNNING && tracker.read { connected }

  override suspend fun question(slot: Int, location: String, full: Boolean): BlockedRequest =
    tracker.read { blockedQuestion(slot, location, full) }

  override suspend fun ask(request: BlockedRequest): BlockedCheck? = gameServer.blocked(id, request)

  override suspend fun named(answer: BlockedCheck, checks: Boolean): BlockedStep = tracker.read { blockedStep(answer, checks) }

  override suspend fun itemNames(slot: Int): BlockedItemNames = tracker.read { blockedItemNames(slot) }

  override suspend fun itemQuestion(slot: Int, item: String, full: Boolean): BlockedItemRequest =
    tracker.read { blockedItemQuestion(slot, item, full) }

  override suspend fun askItem(request: BlockedItemRequest): BlockedItemFound? = gameServer.blockedItem(id, request)

  override suspend fun namedItem(slot: Int, found: BlockedItemFound, checks: Boolean): BlockedItemStep =
    tracker.read { blockedItemStep(slot, found, checks) }

  override val full: FullBlocked get() = fullBlocked

  override suspend fun afterFull() = askLogic(gameServer)
}
