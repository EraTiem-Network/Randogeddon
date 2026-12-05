package net.eratiem.randogeddon.server.config

import io.ktor.http.HttpStatusCode
import io.ktor.server.application.ApplicationCall
import io.ktor.server.response.respond
import io.ktor.server.routing.Route
import io.ktor.server.routing.get
import net.eratiem.randogeddon.server.session.Archives
import net.eratiem.randogeddon.server.session.LiveSession
import net.eratiem.randogeddon.shared.CheckList
import net.eratiem.randogeddon.shared.CheckRange
import net.eratiem.randogeddon.shared.EventRange
import net.eratiem.randogeddon.shared.FeedEvent
import net.eratiem.randogeddon.shared.FeedKind
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.ReceivedItemRange
import net.eratiem.randogeddon.shared.SentItemRange
import net.eratiem.randogeddon.shared.checksOf
import net.eratiem.randogeddon.shared.feedOf
import net.eratiem.randogeddon.shared.rangeOf
import net.eratiem.randogeddon.shared.receivedItemsOf
import net.eratiem.randogeddon.shared.sentItemsOf

/** The longest search a range route takes (longer: cut). */
private const val MAX_QUERY = 100

/**
 * The long lists by ranges (Phase 24), under a session's routes (its members' and a share link's): the feed's events
 * (`…/events`, newest first, filtered by `slots` (comma-separated), `kind` and `q`), a slot's checks
 * (`…/player/{slot}/checks?list=available|missing&q`) and items (`…/player/{slot}/items?list=sent|received&q`). Each
 * filters the whole list and answers `from` on, at most `count` rows, with the total. [events]: the session's kept
 * events, oldest first (`null`: no such session, 404); [detail]: a slot's details (`null`: none, 404).
 */
fun Route.rangeRoutes(
  events: suspend ApplicationCall.() -> List<FeedEvent>?,
  detail: suspend ApplicationCall.(slot: Int) -> PlayerDetail?,
) {
  get("/events") {
    val all = call.events() ?: return@get call.respond(HttpStatusCode.NotFound)
    val slots = call.request.queryParameters["slots"]?.split(',')?.mapNotNull { it.trim().toIntOrNull() }?.toSet()
    val found = feedOf(all, slots, FeedKind.of(call.request.queryParameters["kind"]), call.query())
    val (from, rows) = call.range(found)
    call.respond<EventRange>(EventRange(found.size, from, rows))
  }
  get("/player/{slot}/checks") {
    val list = CheckList.of(call.request.queryParameters["list"]) ?: return@get call.respond(HttpStatusCode.BadRequest)
    val d = call.slotDetail(detail) ?: return@get
    val found = checksOf(d, list, call.query())
    val (from, rows) = call.range(found)
    call.respond<CheckRange>(CheckRange(found.size, from, rows))
  }
  get("/player/{slot}/items") {
    val list = call.request.queryParameters["list"]
    if (list != "sent" && list != "received") return@get call.respond(HttpStatusCode.BadRequest)
    val d = call.slotDetail(detail) ?: return@get
    if (list == "sent") {
      val found = sentItemsOf(d, call.query())
      val (from, rows) = call.range(found)
      call.respond<SentItemRange>(SentItemRange(found.size, from, rows))
    } else {
      val found = receivedItemsOf(d, call.query())
      val (from, rows) = call.range(found)
      call.respond<ReceivedItemRange>(ReceivedItemRange(found.size, from, rows))
    }
  }
}

/** The path's slot's details; else answered (400 for a slot that isn't a number, 404 for none) and `null`. */
private suspend fun ApplicationCall.slotDetail(detail: suspend ApplicationCall.(Int) -> PlayerDetail?): PlayerDetail? {
  val slot = parameters["slot"]?.toIntOrNull() ?: return null.also { respond(HttpStatusCode.BadRequest) }
  return detail(slot) ?: null.also { respond(HttpStatusCode.NotFound) }
}

private fun ApplicationCall.query(): String = request.queryParameters["q"].orEmpty().trim().take(MAX_QUERY)

private fun <T> ApplicationCall.range(all: List<T>): Pair<Int, List<T>> =
  rangeOf(all, request.queryParameters["from"]?.toIntOrNull(), request.queryParameters["count"]?.toIntOrNull())

/** A session's details of [slot] as `…/player/{slot}` has them, without why its logic doesn't fit (not listed). */
internal suspend fun detailOf(live: LiveSession, archives: Archives, slot: Int): PlayerDetail? {
  val archived = if (live.finished) archives.read(live.id) else live.shownKept
  return if (archived != null) archived.details.firstOrNull { it.slot == slot } else live.tracker.read { playerDetail(slot) }
}
