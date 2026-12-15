package net.eratiem.randogeddon.server.config

import io.ktor.http.HttpHeaders
import io.ktor.http.HttpMethod
import io.ktor.http.HttpStatusCode
import io.ktor.server.application.createApplicationPlugin
import io.ktor.server.request.httpMethod
import io.ktor.server.request.path
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.Refusal

class SecurityHeadersConfig {
  /** Served over HTTPS (the login cookie is Secure): browsers are told to keep to it. */
  var secure: Boolean = true

  /** The new web app's policy ([nextPagePolicy]) as it is now: [InlineScripts.policy]; unset, no inline script. */
  var nextPolicy: () -> String = { nextPagePolicy(emptyList()) }
}

/** Everything of [PAGE_POLICY] after its scripts, the same for the new web app ([nextPagePolicy]). */
private const val PAGE_POLICY_REST = "style-src 'self' 'unsafe-inline'; " +
  "img-src 'self'; font-src 'self'; connect-src 'self'; worker-src 'self'; manifest-src 'self'; " +
  "frame-ancestors 'none'; base-uri 'self'; form-action 'self'; object-src 'none'"

/**
 * What a browser may do with the page, for every answer. Everything comes from the page's own address: scripts only
 * as its files (none inline, no `eval`; the web app is WebAssembly, hence `wasm-unsafe-eval`), requests only to it (the
 * fonts too: the app fetches them as bytes), images only as its files (the two-factor QR code is inline SVG, no
 * image), no `data:` or `blob:` sources. Styles may be inline (index.html's own block). Nothing frames it, nothing is
 * posted elsewhere, no plugins and no `<base>`.
 */
const val PAGE_POLICY = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; $PAGE_POLICY_REST"

/**
 * [PAGE_POLICY] for the new web app ([NEXT_PATH]): its scripts are its files and the inline ones [hashes] name
 * (`'sha256-…'`, [InlineScripts]), nothing else; no WebAssembly, which only the old app needs. The rest is the same.
 */
fun nextPagePolicy(hashes: List<String>): String =
  "default-src 'self'; script-src 'self'${hashes.joinToString("") { " $it" }}; $PAGE_POLICY_REST"

/**
 * What the page may use of the browser: full screen (the dashboard's) and writing to the clipboard (the copy buttons),
 * for itself only; nothing else it doesn't use (camera, microphone, location, payments, devices, sensors).
 */
const val PERMISSIONS_POLICY = "fullscreen=(self), clipboard-write=(self), clipboard-read=(), camera=(), microphone=(), " +
  "geolocation=(), payment=(), usb=(), serial=(), hid=(), midi=(), display-capture=(), accelerometer=(), " +
  "gyroscope=(), magnetometer=()"

/**
 * The headers every answer carries: [PAGE_POLICY] (below [NEXT_PATH] the new web app's [nextPagePolicy]) and
 * [PERMISSIONS_POLICY], a window of its own (no page that opens
 * it, or that it opens, can reach it), HTTPS only for a year (with [SecurityHeadersConfig.secure]), and for the API's
 * and the bridge's answers (the connection with its passwords among them) no storing. A tracker pack's map image
 * ([PACK_IMAGE]) and a game's icon ([GAME_ICON_IMAGE]) are the API answers a browser keeps, for itself only and asking each time whether it changed: their
 * routes answer that by its ETag (304), and a refusal on its path is asked again too.
 */
val SecurityHeaders = createApplicationPlugin("SecurityHeaders", ::SecurityHeadersConfig) {
  val secure = pluginConfig.secure
  val nextPolicy = pluginConfig.nextPolicy
  onCall { call ->
    val headers = call.response.headers
    val path = call.request.path()
    headers.append("X-Content-Type-Options", "nosniff")
    headers.append("Referrer-Policy", "no-referrer")
    headers.append("X-Frame-Options", "DENY")
    // The new web app's answers its own, with its inline start script; every other answer the old one's
    headers.append("Content-Security-Policy", if (isNextApp(path)) nextPolicy() else PAGE_POLICY)
    headers.append("Permissions-Policy", PERMISSIONS_POLICY)
    headers.append("Cross-Origin-Opener-Policy", "same-origin")
    if (secure) headers.append(HttpHeaders.StrictTransportSecurity, "max-age=31536000; includeSubDomains")
    when {
      PACK_IMAGE.matches(path) || GAME_ICON_IMAGE.matches(path) -> headers.append(HttpHeaders.CacheControl, "private, no-cache")
      path.startsWith("/api/") || path.startsWith("/bridge/") -> headers.append(HttpHeaders.CacheControl, "no-store")
    }
  }
}

/** A game's icon (`/api/gameicons/{hash}`): kept like [PACK_IMAGE]. */
internal val GAME_ICON_IMAGE = Regex("^/api/gameicons/[^/]+$")

/** A tracker pack's map image of a slot (`/api/sessions/{id}/player/{slot}/pack/maps/{n}`). */
internal val PACK_IMAGE = Regex("^/api/sessions/[^/]+/player/[^/]+/pack/maps/[^/]+$")

private const val KIB = 1024L

/** The largest body a request to [path] may have: small by default, more where files come in. */
internal fun bodyLimit(path: String): Long = when (path.trimEnd('/')) {
  // The apworlds as base64 (64 MB of files) in JSON
  "/api/admin/apworlds" -> 96 * KIB * KIB
  // A tracker pack as base64 (a zip of 64 MB) in JSON
  "/api/admin/trackerpacks" -> 96 * KIB * KIB
  // A new session's YAMLs
  "/api/sessions", "/api/sessions/new/inspect" -> 8 * KIB * KIB
  // A seed generated elsewhere as base64 (64 MB of zip) in JSON
  "/api/sessions/new/seed" -> 96 * KIB * KIB
  else -> 256 * KIB
}

private fun size(bytes: Long): String = if (bytes >= KIB * KIB) "${bytes / KIB / KIB} MB" else "${bytes / KIB} KB"

private val WITH_BODY = setOf(HttpMethod.Post, HttpMethod.Put, HttpMethod.Patch, HttpMethod.Delete)

/**
 * No request brings more than its path may ([bodyLimit]): refused by its `Content-Length` before the body is read (413),
 * and one that names no length but sends a body (chunked) as well, so the limit can't be gone around.
 */
val RequestLimits = createApplicationPlugin("RequestLimits") {
  onCall { call ->
    val headers = call.request.headers
    val limit = bodyLimit(call.request.path())
    if (tooLarge(call.request.httpMethod, limit, headers[HttpHeaders.ContentLength], headers[HttpHeaders.TransferEncoding])) {
      call.refuse(HttpStatusCode.PayloadTooLarge, Refusal.of(Problem.REQUEST_TOO_LARGE, "max" to size(limit)))
    }
  }
}

/** Whether a request's body is more than [limit], by its headers: a length past it, or none while it sends one (chunked). */
internal fun tooLarge(method: HttpMethod, limit: Long, contentLength: String?, transferEncoding: String?): Boolean {
  if (method !in WITH_BODY) return false
  val length = contentLength?.trim()?.toLongOrNull()
  return when {
    length != null -> length > limit
    // A length that isn't a number, or a body sent in chunks: no telling how much comes
    else -> contentLength != null || transferEncoding != null
  }
}
