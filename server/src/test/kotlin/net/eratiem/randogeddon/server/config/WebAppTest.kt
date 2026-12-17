package net.eratiem.randogeddon.server.config

import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.bodyAsBytes
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.server.application.install
import io.ktor.server.plugins.compression.Compression
import io.ktor.server.plugins.compression.gzip
import io.ktor.server.plugins.conditionalheaders.ConditionalHeaders
import io.ktor.server.response.respondText
import io.ktor.server.routing.get
import io.ktor.server.routing.routing
import io.ktor.server.testing.ApplicationTestBuilder
import io.ktor.server.testing.testApplication
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.file.Files
import java.util.zip.GZIPOutputStream
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class WebAppTest {
  // SvelteKit's start script, inline, and the hash a browser takes of it (openssl dgst -sha256 -binary | base64)
  private val start = """console.log("start")"""
  private val startHash = "'sha256-aIvTeQdIJvkhQz8YKrSizr4Jr9rVjpjACSf2kbEYS60='"
  private val index = """<!doctype html><html><head><script src="./theme-head.js"></script></head>""" +
    """<body><div id="app"></div><script>$start</script></body></html>"""
  private val script = "_app/immutable/entry/start.0123abcd.js"
  private val plain = ByteArray(4096) { "const a = 1;\n"[it % 13].code.toByte() }
  // Stand-ins: what the build's brotli would write is just bytes to the server
  private val brotli = "brotli of the script".toByteArray()

  private fun gzip(bytes: ByteArray): ByteArray =
    ByteArrayOutputStream().also { out -> GZIPOutputStream(out).use { it.write(bytes) } }.toByteArray()

  private fun folder(): File = Files.createTempDirectory("web").toFile().apply { deleteOnExit() }

  /** A build as web/build has it; [compressed]: with the `.br` and `.gz` files the image build writes. */
  private fun built(compressed: Boolean = true): File = folder().apply {
    resolve("index.html").writeText(index)
    resolve("theme-head.js").writeText("// the theme before the first paint")
    resolve("sw.js").writeText("// the service worker")
    resolve("manifest.webmanifest").writeText("""{"name":"Randogeddon","start_url":"./","scope":"./"}""")
    resolve(script).apply { parentFile.mkdirs() }.writeBytes(plain)
    resolve("_app/version.json").writeText("""{"version":"1"}""")
    // The default face in fonts/, the themes' in shared/fonts/ (copied from shared-js)
    resolve("fonts/licences").mkdirs()
    resolve("fonts/roboto-regular.ttf").writeText("roboto")
    resolve("shared/fonts/licences").mkdirs()
    resolve("shared/fonts/nes-regular.ttf").writeText("press start")
    resolve("shared/fonts/licences/Press Start 2P.txt").writeText("SIL Open Font License")
    if (compressed) {
      resolve("index.html.br").writeBytes("brotli of the page".toByteArray())
      resolve("$script.br").writeBytes(brotli)
      resolve("$script.gz").writeBytes(gzip(plain))
    }
  }

  // As in the application: the static files with the per-request gzip and the conditional headers around them
  private fun test(dir: File, block: suspend ApplicationTestBuilder.() -> Unit) = testApplication {
    install(ConditionalHeaders)
    install(Compression) { gzip() }
    install(SecurityHeaders) { policy = InlineScripts(dir.resolve("index.html"))::policy }
    routing {
      get("/healthz") { call.respondText("""{"ok":true}""") }
      get("/api/me") { call.respondText("me") }
      webApp(dir)
    }
    // The bytes and the redirects as sent (the test client would decode gzip and follow redirects itself)
    client = createClient { followRedirects = false }
    block()
  }

  @Test
  fun `the page is served at the root, revalidated, with its start script allowed by hash`() = test(built()) {
    val page = client.get("/") { header(HttpHeaders.AcceptEncoding, "identity") }
    assertEquals(HttpStatusCode.OK, page.status)
    assertEquals(index, page.bodyAsText())
    assertTrue("no-cache" in page.headers[HttpHeaders.CacheControl].orEmpty())
    assertEquals(pagePolicy(listOf(startHash)), page.headers["Content-Security-Policy"])
    // index.html by its name too
    assertEquals(index, client.get("/index.html") { header(HttpHeaders.AcceptEncoding, "identity") }.bodyAsText())
    // The API's answers without the page's hashes
    assertEquals(pagePolicy(emptyList()), client.get("/api/me").headers["Content-Security-Policy"])
  }

  @Test
  fun `next and everything below it lead to the root`() = test(built()) {
    for (path in listOf("/next", "/next/", "/next/index.html", "/next/$script", "/next/manifest.webmanifest")) {
      val response = client.get(path)
      assertEquals(HttpStatusCode.Found, response.status, path)
      assertEquals("/", response.headers[HttpHeaders.Location], path)
    }
    // A path that only begins alike is no old address
    assertEquals(HttpStatusCode.NotFound, client.get("/nextdoor").status)
  }

  @Test
  fun `its immutable files are kept a year, the rest is revalidated, the service worker too`() = test(built()) {
    val immutable = client.get("/$script")
    assertEquals(HttpStatusCode.OK, immutable.status)
    assertTrue("max-age=31536000" in immutable.headers[HttpHeaders.CacheControl].orEmpty())
    for (path in listOf("/_app/version.json", "/theme-head.js", "/sw.js", "/manifest.webmanifest")) {
      val response = client.get(path)
      assertEquals(HttpStatusCode.OK, response.status, path)
      assertTrue("no-cache" in response.headers[HttpHeaders.CacheControl].orEmpty(), path)
      assertFalse("max-age" in response.headers[HttpHeaders.CacheControl].orEmpty(), path)
    }
    val manifest = client.get("/manifest.webmanifest").headers[HttpHeaders.ContentType]?.let(ContentType::parse)
    assertEquals(ContentType("application", "manifest+json"), manifest?.withoutParameters())
    val worker = client.get("/sw.js").headers[HttpHeaders.ContentType]?.let(ContentType::parse)
    assertEquals("javascript", worker?.contentSubtype)
  }

  @Test
  fun `a browser that takes Brotli gets the build's br file as it is`() = test(built()) {
    val response = client.get("/$script") { header(HttpHeaders.AcceptEncoding, "gzip, deflate, br") }
    assertEquals(HttpStatusCode.OK, response.status)
    assertEquals("br", response.headers[HttpHeaders.ContentEncoding])
    assertContentEquals(brotli, response.bodyAsBytes())
    // A cache between keeps the encodings apart
    assertEquals("Accept-Encoding", response.headers[HttpHeaders.Vary])
  }

  @Test
  fun `one that takes only gzip gets the build's gz file, not one compressed again`() = test(built()) {
    val response = client.get("/$script") { header(HttpHeaders.AcceptEncoding, "gzip") }
    assertEquals("gzip", response.headers[HttpHeaders.ContentEncoding])
    assertContentEquals(gzip(plain), response.bodyAsBytes())
  }

  @Test
  fun `one that takes neither gets the plain file`() = test(built()) {
    val response = client.get("/$script") { header(HttpHeaders.AcceptEncoding, "identity") }
    assertNull(response.headers[HttpHeaders.ContentEncoding])
    assertContentEquals(plain, response.bodyAsBytes())
  }

  @Test
  fun `a local build without compressed files is gzipped per request`() = test(built(compressed = false)) {
    val response = client.get("/$script") { header(HttpHeaders.AcceptEncoding, "gzip, br") }
    assertEquals(HttpStatusCode.OK, response.status)
    assertEquals("gzip", response.headers[HttpHeaders.ContentEncoding])
  }

  @Test
  fun `the themes' fonts are at fonts as the old app had them, for Randogeddon Bridge`() = test(built()) {
    val theme = client.get("/fonts/nes-regular.ttf") { header(HttpHeaders.AcceptEncoding, "identity") }
    assertEquals(HttpStatusCode.OK, theme.status)
    assertEquals("press start", theme.bodyAsText())
    assertTrue("no-cache" in theme.headers[HttpHeaders.CacheControl].orEmpty())
    val licence = client.get("/fonts/licences/Press%20Start%202P.txt") {
      header(HttpHeaders.AcceptEncoding, "identity")
    }
    assertEquals("SIL Open Font License", licence.bodyAsText())
    // Where the app itself has them, and the default face, which is in the build's own fonts/
    assertEquals(HttpStatusCode.OK, client.get("/shared/fonts/nes-regular.ttf").status)
    val roboto = client.get("/fonts/roboto-regular.ttf") { header(HttpHeaders.AcceptEncoding, "identity") }
    assertEquals("roboto", roboto.bodyAsText())
    // Nothing else of shared/ by that way, and no font that isn't there
    assertEquals(HttpStatusCode.NotFound, client.get("/fonts/none-regular.ttf").status)
    assertEquals(HttpStatusCode.NotFound, client.get("/nes-regular.ttf").status)
  }

  @Test
  fun `without the app's build the tracker runs as before`() = test(File(folder(), "missing")) {
    assertEquals(HttpStatusCode.OK, client.get("/healthz").status)
    val page = client.get("/")
    assertEquals(HttpStatusCode.NotFound, page.status)
    assertEquals(pagePolicy(emptyList()), page.headers["Content-Security-Policy"])
    assertEquals(HttpStatusCode.NotFound, client.get("/fonts/nes-regular.ttf").status)
    assertEquals(HttpStatusCode.Found, client.get("/next/").status)
  }

  @Test
  fun `the inline scripts' hashes, without the ones that name a file`() {
    assertEquals(listOf(startHash), inlineScriptHashes(index))
    // Line ends as the browser's parser leaves them (LF), each script once, an empty one none
    val lf = inlineScriptHashes("<script>a\nb</script>")
    assertEquals(listOf("'sha256-fhj3NzEbLcOy8mndeDlrA1HxT7Zu+oefdoyyMYGIPHg='"), lf)
    val crlf = "<SCRIPT type=\"module\">a\r\nb</script><script>a\rb</script><script> </script>"
    assertEquals(lf, inlineScriptHashes(crlf))
    val named = """<script type="module" src="/_app/start.js"></script>"""
    assertEquals(emptyList<String>(), inlineScriptHashes(named))
  }

  @Test
  fun `a new build under a running tracker is read again`() {
    val dir = built()
    val scripts = InlineScripts(dir.resolve("index.html"))
    assertTrue(startHash in scripts.policy())
    dir.resolve("index.html").writeText("<html><script>a\nb</script></html>")
    // Another time than the first file's, as a later build's would be
    dir.resolve("index.html").setLastModified(System.currentTimeMillis() + 10_000)
    val policy = scripts.policy()
    assertFalse(startHash in policy, policy)
    assertTrue("'sha256-fhj3NzEbLcOy8mndeDlrA1HxT7Zu+oefdoyyMYGIPHg='" in policy, policy)
    dir.resolve("index.html").delete()
    assertEquals(pagePolicy(emptyList()), scripts.policy())
  }
}
