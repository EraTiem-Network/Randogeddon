package net.eratiem.randogeddon.server.config

import io.ktor.http.CacheControl
import io.ktor.http.ContentType
import io.ktor.server.http.content.CompressedFileType
import io.ktor.server.http.content.preCompressed
import io.ktor.server.http.content.staticFiles
import io.ktor.server.response.respondRedirect
import io.ktor.server.routing.Route
import io.ktor.server.routing.get
import java.io.File
import java.security.MessageDigest
import java.util.Base64

/** Where the new web app (web/, SvelteKit) is served, beside the old one until it takes its place. */
const val NEXT_PATH = "/next"

/** Whether [path] is the new web app's: [NEXT_PATH] and everything below it. */
internal fun isNextApp(path: String): Boolean = path == NEXT_PATH || path.startsWith("$NEXT_PATH/")

/**
 * The new web app from [dir] at [NEXT_PATH]. Its `_app/immutable/` files are named after their content and never
 * change: a year in the browser. Everything else, index.html first, is revalidated (ETag/Last-Modified), as the old
 * app's files are ([webApp]), and the `.br` and `.gz` files the image build wrote beside them go out as they are.
 * `/next` itself leads to `/next/`: the page names its files relative to its folder. Without the folder (a tracker
 * run without the new app's build) its paths answer 404; nothing else changes.
 */
fun Route.nextApp(dir: File) {
  val immutable = dir.toPath().toAbsolutePath().normalize().resolve("_app").resolve("immutable")
  // Only the bare path (Ktor's routing tells it from /next/, which is the folder's index below); the hash of a link
  // (/next#/kit) stays with the browser, which keeps it across the redirect
  get(NEXT_PATH) { call.respondRedirect("$NEXT_PATH/") }
  staticFiles(NEXT_PATH, dir, index = "index.html") {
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
  }
}

/**
 * The new web app's content policy ([nextPagePolicy]) with the inline scripts of its index.html ([file]) allowed by
 * their hashes: SvelteKit's build starts the page with one, and no hash is written by hand. Read at the tracker's
 * start, and again when the file has changed since (a new local build under a running tracker); no file, no hash.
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
    return nextPagePolicy(hashes).also { known = Known(modified, size, it) }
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
