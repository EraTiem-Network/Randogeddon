package net.eratiem.randogeddon.server.config

import io.ktor.http.ContentType
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.encodeURLPathPart
import io.ktor.server.response.header
import io.ktor.server.response.respond
import io.ktor.server.response.respondBytes
import io.ktor.server.routing.Route
import io.ktor.server.routing.RoutingContext
import io.ktor.server.routing.get
import net.eratiem.randogeddon.server.session.Archives
import net.eratiem.randogeddon.server.session.LiveSession
import net.eratiem.randogeddon.server.session.LoadedPack
import net.eratiem.randogeddon.server.session.PackImage
import net.eratiem.randogeddon.server.session.PackLogics
import net.eratiem.randogeddon.server.session.SlotLocations
import net.eratiem.randogeddon.server.session.TrackerPackFiles
import net.eratiem.randogeddon.server.session.packLogicOf
import net.eratiem.randogeddon.server.session.slotLocationsOf
import net.eratiem.randogeddon.server.session.slotPackMap
import net.eratiem.randogeddon.server.session.withLastItems
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.Refusal

/** Where the [index]-th map image of session [id]'s slot [slot] is, relative to the page. */
internal fun packImagePath(id: String, slot: Int, index: Int): String =
  "api/sessions/${id.encodeURLPathPart()}/player/$slot/pack/maps/$index"

/** Where the [index]-th item image sheet of session [id]'s slot [slot] is, relative to the page. */
internal fun packSheetPath(id: String, slot: Int, index: Int): String =
  "api/sessions/${id.encodeURLPathPart()}/player/$slot/pack/items/$index"

/**
 * Under a session's routes (its members', as `…/player/{slot}`): a slot's map from the tracker pack in use for its
 * game with the pack's item layouts (`…/player/{slot}/pack`, 404 when its game has none), that map's images
 * (`…/pack/maps/{n}`) and the item image sheets (`…/pack/items/{n}`), each by its index only (a browser keeps one and
 * asks again by its ETag, answered 304 while it is the same), and the pack's own logic for it from the gateway's
 * PopTracker (`…/pack/logic`, [logic]; without it, or for a finished session, as for a game server that doesn't run;
 * for a slot still locked [PackLogicStatus.SLOT_LOCKED], the gateway not asked). With `?items=true` the logic comes with
 * the items' states: a running PopTracker's now, else the slot's last known ones ([SlotLocations.items]; none for a
 * slot still locked). [slotOf]: the path's session's slot, its game, its locations and its last known items; `null`: no
 * such slot (or session).
 */
internal fun Route.trackerPackRoutes(
  packs: TrackerPackFiles,
  logic: PackLogics? = null,
  slotOf: suspend RoutingContext.(slot: Int) -> SlotLocations?,
) {
  get("/player/{slot}/pack") {
    val slot = call.parameters["slot"]?.toIntOrNull() ?: return@get call.respond(HttpStatusCode.BadRequest)
    val locations = slotOf(slot) ?: return@get call.respond(HttpStatusCode.NotFound)
    val loaded = packs.inUse(locations.game) ?: return@get call.refuse(HttpStatusCode.NotFound, Refusal(Problem.NO_TRACKER_PACK))
    val id = call.parameters["id"].orEmpty()
    call.respond(slotPackMap(loaded.pack, locations.names, { packSheetPath(id, slot, it) }) { packImagePath(id, slot, it) })
  }
  get("/player/{slot}/pack/logic") {
    val slot = call.parameters["slot"]?.toIntOrNull() ?: return@get call.respond(HttpStatusCode.BadRequest)
    val locations = slotOf(slot) ?: return@get call.respond(HttpStatusCode.NotFound)
    val loaded = packs.inUse(locations.game) ?: return@get call.refuse(HttpStatusCode.NotFound, Refusal(Problem.NO_TRACKER_PACK))
    val items = call.request.queryParameters["items"] == "true"
    // No PopTracker runs for it: the last items known, if asked for (a finished session's from its archive)
    val last = locations.items.takeUnless { locations.locked }
    if (logic == null || locations.finished) {
      val stopped = PackLogic(PackLogicStatus.SERVER_NOT_RUNNING)
      return@get call.respond<PackLogic>(if (items) stopped.withLastItems(last, loaded.pack) else stopped)
    }
    // Not asked for a slot still locked: no PopTracker is started for it, also not by a viewer
    if (locations.locked) return@get call.respond<PackLogic>(PackLogic(PackLogicStatus.SLOT_LOCKED))
    val report = logic.report(call.parameters["id"].orEmpty(), slot)
    call.respond<PackLogic>(packLogicOf(report, loaded.pack, locations.names, items, last))
  }
  get("/player/{slot}/pack/maps/{n}") { packImage(packs, slotOf) { loaded, n -> packs.image(loaded, n) } }
  get("/player/{slot}/pack/items/{n}") { packImage(packs, slotOf) { loaded, n -> packs.sheet(loaded, n) } }
}

/**
 * Answers an image of the pack in use for the path's slot's game ([read] by the path's index `n`), with its hash as its
 * ETag, 304 to a browser that has it; 404 (`NO_TRACKER_PACK`) where there is none.
 */
private suspend fun RoutingContext.packImage(
  packs: TrackerPackFiles,
  slotOf: suspend RoutingContext.(slot: Int) -> SlotLocations?,
  read: (LoadedPack, Int) -> PackImage?,
) {
  val slot = call.parameters["slot"]?.toIntOrNull() ?: return call.respond(HttpStatusCode.BadRequest)
  val index = call.parameters["n"]?.toIntOrNull() ?: return call.respond(HttpStatusCode.BadRequest)
  val locations = slotOf(slot) ?: return call.respond(HttpStatusCode.NotFound)
  val image = packs.inUse(locations.game)?.let { read(it, index) }
    ?: return call.refuse(HttpStatusCode.NotFound, Refusal(Problem.NO_TRACKER_PACK))
  val tag = "\"${image.hash}\""
  call.response.header(HttpHeaders.ETag, tag)
  val asked = call.request.headers.getAll(HttpHeaders.IfNoneMatch).orEmpty().flatMap { it.split(',') }.map { it.trim().removePrefix("W/") }
  if (tag in asked || "*" in asked) return call.respond(HttpStatusCode.NotModified)
  call.respondBytes(image.bytes, ContentType.parse(image.type))
}

/**
 * What slot [slot] of [live] has of its game: a finished session's from its archive (its details), a running one's from
 * its tracker (or its kept snapshot while that isn't connected yet); whether it is still locked, as the same source
 * says (an archive's or snapshot's summary); its last known pack items, a finished session's from its archive, a
 * running one's from its tracker (which has them from its kept state after a restart; none of a slot still locked);
 * `null`: no such slot.
 */
internal suspend fun slotLocations(live: LiveSession, archives: Archives, slot: Int): SlotLocations? {
  val archived = if (live.finished) archives.read(live.id) else live.shownKept
  if (archived != null) {
    val locked = archived.summary.players.firstOrNull { it.slot == slot }?.lock?.unlocked == false
    val detail = archived.details.firstOrNull { it.slot == slot } ?: return null
    val items = if (live.finished) archives.packItems(live.id)[slot] else live.tracker.read { lastPackItems(slot) }
    return slotLocationsOf(detail).copy(finished = live.finished, locked = locked, items = items.takeUnless { locked })
  }
  return live.tracker.read {
    locationsOf(slot)?.let { (game, names) -> SlotLocations(game, names, live.finished, stillLocked(slot), lastPackItems(slot)) }
  }
}
