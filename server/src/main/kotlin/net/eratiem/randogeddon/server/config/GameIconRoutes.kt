package net.eratiem.randogeddon.server.config

import io.ktor.http.ContentType
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.server.request.receive
import io.ktor.server.response.header
import io.ktor.server.response.respond
import io.ktor.server.response.respondBytes
import io.ktor.server.routing.Route
import io.ktor.server.routing.get
import io.ktor.server.routing.post
import io.ktor.server.routing.route
import java.lang.invoke.MethodHandles
import net.eratiem.randogeddon.server.session.GameIconFiles
import net.eratiem.randogeddon.server.state.LOCK_GAMES
import net.eratiem.randogeddon.server.util.logger
import net.eratiem.randogeddon.shared.GAME_ICON_MAX_BYTES
import net.eratiem.randogeddon.shared.GameIconAdminList
import net.eratiem.randogeddon.shared.GameIconIndex
import net.eratiem.randogeddon.shared.GameIconRef
import net.eratiem.randogeddon.shared.GameIconRemoval
import net.eratiem.randogeddon.shared.GameIconResult
import net.eratiem.randogeddon.shared.GameIconUpload
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.Refusal
import net.eratiem.randogeddon.shared.gameIconPath

private val logger = logger(MethodHandles.lookup().lookupClass())

/** The largest icon, as base64. */
private const val MAX_GAME_ICON_BASE64 = GAME_ICON_MAX_BYTES / 3 * 4 + 4

/** An icon's hash in a path, as the gateway makes them. */
private val ICON_HASH = Regex("^[0-9a-f]{16,64}$")

/** The gateway's keeping of the games' icons (its internal API: [net.eratiem.randogeddon.server.admin.GameServerClient]). */
interface GameIconGateway {
  suspend fun gameIcons(): GameIconIndex
  suspend fun uploadGameIcon(upload: GameIconUpload): GameIconResult
  suspend fun removeGameIcon(removal: GameIconRemoval): GameIconIndex
}

/**
 * Under the protected `/api` branch, for everyone logged in: which games have an icon (`GET /gameicons`, each at the
 * path of its hash, so a new picture is a new path) and an icon's picture (`GET /gameicons/{hash}`): a browser keeps
 * it ([SecurityHeaders]) and asks again by its ETag, answered 304 while it is the same.
 */
fun Route.gameIconRoutes(files: GameIconFiles) {
  route("/gameicons") {
    get { call.respond(files.all().map { GameIconRef(it.game, gameIconPath(it.hash)) }) }
    get("/{hash}") {
      val hash = call.parameters["hash"].orEmpty().takeIf { ICON_HASH.matches(it) }
      val image = hash?.let { files.image(it) } ?: return@get call.refuse(HttpStatusCode.NotFound, Refusal(Problem.NO_GAME_ICON))
      val tag = "\"${image.hash}\""
      call.response.header(HttpHeaders.ETag, tag)
      val asked = call.request.headers.getAll(HttpHeaders.IfNoneMatch).orEmpty().flatMap { it.split(',') }.map { it.trim().removePrefix("W/") }
      if (tag in asked || "*" in asked) return@get call.respond(HttpStatusCode.NotModified)
      call.respondBytes(image.bytes, ContentType.parse(image.type))
    }
  }
}

/**
 * Under the Administrators' `/admin`: every icon and the games of current and past sessions ([sessionGames]) without
 * one (`GET /gameicons`), an upload (new or replacing, `POST`) and a removal (`POST /gameicons/remove`), kept by the
 * gateway. Every change is logged with who made it.
 */
fun Route.adminGameIconRoutes(gateway: GameIconGateway, files: GameIconFiles, sessionGames: suspend () -> Set<String>) {
  route("/gameicons") {
    get {
      // Without the gateway, the tracker's own read of its files
      val asked = runCatching { gateway.gameIcons() }
      val icons = asked.getOrNull()?.icons ?: files.all()
      val games = runCatching { sessionGames() }.getOrDefault(emptySet())
      val missing = (games - LOCK_GAMES - "Archipelago" - icons.map { it.game }.toSet()).filter { it.isNotBlank() }
        .sortedBy { it.lowercase() }
      call.respond(GameIconAdminList(icons, missing, asked.exceptionOrNull()?.let { it.message ?: "The gateway can't be reached" }))
    }
    post {
      val upload = call.receive<GameIconUpload>()
      if (upload.base64.length > MAX_GAME_ICON_BASE64) {
        return@post call.refuse(HttpStatusCode.PayloadTooLarge, Refusal(Problem.GAME_ICON_TOO_LARGE))
      }
      logger.info("{} uploads the icon of {}", call.loggedIn.user.name, upload.game.take(200))
      apiCall { call.respond(gateway.uploadGameIcon(upload)) }
    }
    post("/remove") {
      val removal = call.receive<GameIconRemoval>()
      logger.info("{} removes the icon of {}", call.loggedIn.user.name, removal.game.take(200))
      apiCall { call.respond(gateway.removeGameIcon(removal)) }
    }
  }
}
