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
import kotlinx.coroutines.CancellationException
import io.ktor.server.plugins.BadRequestException
import io.ktor.server.routing.RoutingContext
import net.eratiem.randogeddon.server.admin.GameServerUnavailable
import net.eratiem.randogeddon.server.admin.GatewayLacksRoute
import net.eratiem.randogeddon.server.admin.SessionProblem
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
import net.eratiem.randogeddon.shared.RandogeddonVersion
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
  suspend fun gatewayVersion(): String
}

/**
 * Under the protected `/api` branch, for everyone logged in: which games have an icon (`GET /gameicons`, each at the
 * path of its hash, so a new picture is a new path) and an icon's picture (`GET /gameicons/{hash}`): a browser keeps
 * it ([SecurityHeaders]) and asks again by its ETag, answered 304 while it is the same.
 */
fun Route.gameIconRoutes(files: GameIconFiles) {
  route("/gameicons") {
    get {
      val refs = runCatching { files.all() }.onFailure { logger.error("Could not list the game icons", it) }.getOrDefault(emptyList())
        .map { GameIconRef(it.game, gameIconPath(it.hash)) }
      call.respond<List<GameIconRef>>(refs)
    }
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
      gameIconCall(gateway) {
        // Without the gateway, the tracker's own read of its files, and why the gateway's isn't there
        val asked = try {
          Result.success(gateway.gameIcons())
        } catch (e: CancellationException) {
          throw e
        } catch (e: Exception) {
          Result.failure(e)
        }
        val problem = asked.exceptionOrNull()?.let { call.apiError(gatewayProblem(gateway, it)).let { e -> listOfNotNull(e.message, e.detail).joinToString("\n") } }
        val icons = asked.getOrNull()?.icons ?: files.all()
        val games = runCatching { sessionGames() }.onFailure { logger.warn("Could not read the sessions' games: {}", it.toString()) }
          .getOrDefault(emptySet())
        val missing = (games - LOCK_GAMES - "Archipelago" - icons.map { it.game }.toSet()).filter { it.isNotBlank() }
          .sortedBy { it.lowercase() }
        call.respond<GameIconAdminList>(GameIconAdminList(icons, missing, problem))
      }
    }
    post {
      gameIconCall(gateway) {
        val upload = call.receive<GameIconUpload>()
        if (upload.base64.length > MAX_GAME_ICON_BASE64) {
          return@gameIconCall call.refuse(HttpStatusCode.PayloadTooLarge, Refusal(Problem.GAME_ICON_TOO_LARGE))
        }
        logger.info("{} uploads the icon of {}", call.loggedIn.user.name, upload.game.take(200))
        call.respond<GameIconResult>(gateway.uploadGameIcon(upload))
      }
    }
    post("/remove") {
      gameIconCall(gateway) {
        val removal = call.receive<GameIconRemoval>()
        logger.info("{} removes the icon of {}", call.loggedIn.user.name, removal.game.take(200))
        call.respond<GameIconIndex>(gateway.removeGameIcon(removal))
      }
    }
  }
}

/**
 * Runs a game icons' route: a gateway problem (unreachable, refusing, without the route: [gatewayProblem]) and any
 * other failure (logged with its cause) are answered as a refusal the panel shows, never as a bare 500.
 */
private suspend fun RoutingContext.gameIconCall(gateway: GameIconGateway, block: suspend () -> Unit) {
  try {
    block()
  } catch (e: CancellationException) {
    throw e
  } catch (e: BadRequestException) {
    call.refuse(HttpStatusCode.BadRequest, Refusal(Problem.NOT_POSSIBLE))
  } catch (e: SessionProblem) {
    logger.warn("Game icons: {}", e.message)
    call.refuse(e.status, e.refusal)
  } catch (e: Exception) {
    val refusal = gatewayProblem(gateway, e)
    call.refuse(if (e is GatewayLacksRoute || e is GameServerUnavailable) HttpStatusCode.BadGateway else HttpStatusCode.InternalServerError, refusal)
  }
}

/**
 * [e] as a refusal (logged): a gateway without the route is older than the tracker (both versions named), one that
 * can't be reached says so with its client's words, a refusal is passed on; anything else is [Problem.GAME_ICONS_FAILED]
 * with its cause (only Administrators see it).
 */
private suspend fun gatewayProblem(gateway: GameIconGateway, e: Throwable): Refusal = when (e) {
  is GatewayLacksRoute -> {
    val version = try {
      gateway.gatewayVersion()
    } catch (c: CancellationException) {
      throw c
    } catch (_: Exception) {
      "?"
    }
    logger.error("Game icons: the gateway ({}) has no {}: deploy the gateway's image of the tracker's version {}", version, e.path, RandogeddonVersion.VERSION)
    Refusal.of(Problem.GATEWAY_TOO_OLD, "gateway" to version, "tracker" to RandogeddonVersion.VERSION)
  }
  is GameServerUnavailable -> {
    logger.warn("Game icons: {}", e.message)
    Refusal(Problem.GATEWAY_UNREACHABLE, detail = e.message)
  }
  is SessionProblem -> {
    logger.warn("Game icons: {}", e.message)
    e.refusal
  }
  else -> {
    logger.error("Game icons failed", e)
    Refusal(Problem.GAME_ICONS_FAILED, detail = e.toString())
  }
}
