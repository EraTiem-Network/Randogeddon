package net.eratiem.randogeddon.server.config

import io.ktor.http.CacheControl
import io.ktor.http.ContentType
import io.ktor.http.HttpHeaders
import io.ktor.server.http.content.CompressedFileType
import io.ktor.server.http.content.preCompressed
import io.ktor.server.http.content.staticFiles
import io.ktor.server.response.header
import io.ktor.server.response.respondFile
import io.ktor.server.response.respondRedirect
import io.ktor.server.routing.Route
import io.ktor.server.routing.get
import io.ktor.server.routing.route
import io.ktor.util.combineSafe
import java.io.File
import java.security.MessageDigest
import java.util.Base64

/**
 * Where the web app was while the old one (Compose, Kotlin/Wasm) still had `/` (0.25.3 to 0.25.9): its addresses lead
 * to `/` now ([webApp]).
 */
const val OLD_NEXT_PATH = "/next"

/** The folder of the web app's build that holds the themes' stylesheets and fonts (`shared-js`, web/static/shared/). */
private const val SHARED = "shared"

/**
 * The web app (web/, SvelteKit's static files) from [dir] at `/`. Its `_app/immutable/` files are named after their
 * content and never change: a year in the browser. Everything else (index.html, the service worker `sw.js`, the
 * manifest, the icons, the themes' files) is revalidated (ETag/Last-Modified), so a new build is picked up on the next
 * load, and the `.br` and `.gz` files the image build wrote beside them go out as they are; the others (a local build)
 * are compressed per request by [Compression][io.ktor.server.plugins.compression.Compression].
 *
 * `/next` and everything below it (the app's address before 0.25.10: bookmarks, the links in Discord's changelog
 * posts) lead to `/`; a link's `#/…` never reaches the server, the browser keeps it across the redirect. The themes'
 * fonts are at `/fonts/<file>` too, where the old app had them: Randogeddon Bridge fetches them there (the path
 * [BridgeFont][net.eratiem.randogeddon.shared.BridgeFont] names, which a bridge checks), and the app keeps them in
 * `shared/fonts/`. Without the folder (a tracker run without the app's build) its paths answer 404; the API is as ever.
 */
fun Route.webApp(dir: File) {
  val immutable = dir.toPath().toAbsolutePath().normalize().resolve("_app").resolve("immutable")
  route(OLD_NEXT_PATH) {
    get { call.respondRedirect("/") }
    get("{rest...}") { call.respondRedirect("/") }
  }
  staticFiles("/", dir, index = "index.html") {
    preCompressed(CompressedFileType.BROTLI, CompressedFileType.GZIP)
    cacheControl { file ->
      if (file.toPath().toAbsolutePath().normalize().startsWith(immutable)) {
        listOf(CacheControl.MaxAge(maxAgeSeconds = 31_536_000, visibility = CacheControl.Visibility.Public))
      } else {
        listOf(CacheControl.NoCache(null))
      }
    }
    contentType { file ->
      when (file.extension) {
        "webmanifest" -> ContentType("application", "manifest+json")
        else -> null
      }
    }
    // Not in the build's fonts/ (the default face's): a theme's font in shared/fonts/, revalidated as the rest. The
    // path comes with the system's separators (Ktor joins its segments so)
    fallback { asked, call ->
      val path = asked.replace(File.separatorChar, '/')
      if (path.startsWith("fonts/")) {
        val file = dir.resolve(SHARED).combineSafe(path)
        if (file.isFile) {
          call.response.header(HttpHeaders.CacheControl, CacheControl.NoCache(null).toString())
          call.respondFile(file)
        }
      }
    }
  }
}

/**
 * The web app's content policy ([pagePolicy]) with the inline scripts of its index.html ([file]) allowed by their
 * hashes: SvelteKit's build starts the page with one, and no hash is written by hand. Read at the tracker's start, and
 * again when the file has changed since (a new local build under a running tracker); no file, no hash.
 */
class InlineScripts(private val file: File) {
  private class Known(val modified: Long, val size: Long, val policy: String)

  @Volatile
  private var known: Known? = null

  init {
    policy()
  }

  /** The policy for the file as it is now (a file that can't be read: none of its scripts allowed). */
  fun policy(): String {
    // Both 0 for a file that isn't there
    val modified = file.lastModified()
    val size = file.length()
    known?.takeIf { it.modified == modified && it.size == size }?.let { return it.policy }
    val hashes = if (!file.isFile) emptyList<String>()
    else runCatching { inlineScriptHashes(file.readText()) }.getOrDefault(emptyList())
    return pagePolicy(hashes).also { known = Known(modified, size, it) }
  }
}

private val SCRIPT = Regex(
  "<script\\b([^>]*)>(.*?)</script\\s*>",
  setOf(RegexOption.DOT_MATCHES_ALL, RegexOption.IGNORE_CASE),
)
private val SOURCE = Regex("\\bsrc\\s*=", RegexOption.IGNORE_CASE)

/**
 * The CSP hash sources (`'sha256-<base64>'`) of the inline scripts in [html], each once, in their order; a script
 * that names its file (`src=`) is no inline one. The browser hashes a script's text as its HTML parser left it: line
 * ends as LF (a CR LF or a lone CR becomes one), so they are hashed that way here too.
 */
internal fun inlineScriptHashes(html: String): List<String> = SCRIPT.findAll(html)
  .filterNot { SOURCE.containsMatchIn(it.groupValues[1]) }
  .map { it.groupValues[2].replace("\r\n", "\n").replace('\r', '\n') }
  .filter { it.isNotBlank() }
  .map { text ->
    val digest = MessageDigest.getInstance("SHA-256").digest(text.toByteArray(Charsets.UTF_8))
    "'sha256-${Base64.getEncoder().encodeToString(digest)}'"
  }
  .distinct()
  .toList()
