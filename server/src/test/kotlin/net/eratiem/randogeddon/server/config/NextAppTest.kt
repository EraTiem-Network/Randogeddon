package net.eratiem.randogeddon.server.config

import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.bodyAsBytes
import io.ktor.client.statement.bodyAsText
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
import java.io.File
import java.nio.file.Files
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class NextAppTest {
  // SvelteKit's start script, inline, and the hash a browser takes of it (openssl dgst -sha256 -binary | base64)
  private val start = """console.log("start")"""
  private val startHash = "'sha256-aIvTeQdIJvkhQz8YKrSizr4Jr9rVjpjACSf2kbEYS60='"
  private val index = """<!doctype html><html><head><script src="./theme.js"></script></head>""" +
    """<body><div id="app"></div><script>$start</script></body></html>"""
  private val script = "_app/immutable/entry/start.0123abcd.js"
  // A stand-in: what the build's brotli would write is just bytes to the server
  private val brotli = "brotli of the page".toByteArray()

  private fun folder(): File = Files.createTempDirectory("web").toFile().apply { deleteOnExit() }

  /** The old app's folder and the new one's (or a path where there is none). */
  private fun test(next: File, block: suspend ApplicationTestBuilder.() -> Unit) = testApplication {
    val old = folder().apply { resolve("index.html").writeText("<html>the old app</html>") }
    install(ConditionalHeaders)
    install(Compression) { gzip() }
    install(SecurityHeaders) { nextPolicy = InlineScripts(next.resolve("index.html"))::policy }
    routing {
      get("/healthz") { call.respondText("""{"ok":true}""") }
      nextApp(next)
      webApp(old)
    }
    // The bytes and the redirects as sent
    client = createClient { followRedirects = false }
    block()
  }

  private fun built(): File = folder().apply {
    resolve("index.html").writeText(index)
    resolve("index.html.br").writeBytes(brotli)
    resolve("theme.js").writeText("// the theme before the first paint")
    resolve(script).apply { parentFile.mkdirs() }.writeText("export const start = 1;")
    resolve("_app/version.json").writeText("""{"version":"1"}""")
  }

  @Test
  fun `the new app's page is served at next, revalidated, with its start script allowed by hash`() = test(built()) {
    val page = client.get("/next/") { header(HttpHeaders.AcceptEncoding, "identity") }
    assertEquals(HttpStatusCode.OK, page.status)
    assertEquals(index, page.bodyAsText())
    assertTrue("no-cache" in page.headers[HttpHeaders.CacheControl].orEmpty())
    assertEquals(nextPagePolicy(listOf(startHash)), page.headers["Content-Security-Policy"])
    // index.html by its name too
    assertEquals(index, client.get("/next/index.html") { header(HttpHeaders.AcceptEncoding, "identity") }.bodyAsText())
  }

  @Test
  fun `next without its slash leads to the folder`() = test(built()) {
    val response = client.get("/next")
    assertEquals(HttpStatusCode.Found, response.status)
    assertEquals("/next/", response.headers[HttpHeaders.Location])
  }

  @Test
  fun `its immutable files are kept a year, the rest is revalidated`() = test(built()) {
    val immutable = client.get("/next/$script")
    assertEquals(HttpStatusCode.OK, immutable.status)
    assertTrue("max-age=31536000" in immutable.headers[HttpHeaders.CacheControl].orEmpty())
    for (path in listOf("/next/_app/version.json", "/next/theme.js")) {
      val response = client.get(path)
      assertEquals(HttpStatusCode.OK, response.status, path)
      assertTrue("no-cache" in response.headers[HttpHeaders.CacheControl].orEmpty(), path)
    }
  }

  @Test
  fun `a browser that takes Brotli gets the build's br file as it is`() = test(built()) {
    val page = client.get("/next/") { header(HttpHeaders.AcceptEncoding, "gzip, deflate, br") }
    assertEquals("br", page.headers[HttpHeaders.ContentEncoding])
    assertContentEquals(brotli, page.bodyAsBytes())
  }

  @Test
  fun `the old app is as it was, and never answers for the new one`() = test(built()) {
    val old = client.get("/") { header(HttpHeaders.AcceptEncoding, "identity") }
    assertEquals("<html>the old app</html>", old.bodyAsText())
    assertEquals(PAGE_POLICY, old.headers["Content-Security-Policy"])
    assertEquals(HttpStatusCode.NotFound, client.get("/next/nothing-here.js").status)
  }

  @Test
  fun `without the new app's build the tracker runs as before`() = test(File(folder(), "missing")) {
    assertEquals(HttpStatusCode.OK, client.get("/healthz").status)
    assertEquals(HttpStatusCode.OK, client.get("/").status)
    val next = client.get("/next/")
    assertEquals(HttpStatusCode.NotFound, next.status)
    assertEquals(nextPagePolicy(emptyList()), next.headers["Content-Security-Policy"])
  }

  @Test
  fun `the inline scripts' hashes, without the ones that name a file`() {
    assertEquals(listOf(startHash), inlineScriptHashes(index))
    // Line ends as the browser's parser leaves them (LF), each script once, an empty one none
    val lf = inlineScriptHashes("<script>a\nb</script>")
    assertEquals(listOf("'sha256-fhj3NzEbLcOy8mndeDlrA1HxT7Zu+oefdoyyMYGIPHg='"), lf)
    val crlf = "<SCRIPT type=\"module\">a\r\nb</script><script>a\rb</script><script> </script>"
    assertEquals(lf, inlineScriptHashes(crlf))
    val named = """<script type="module" src="/next/_app/start.js"></script>"""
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
    assertEquals(nextPagePolicy(emptyList()), scripts.policy())
  }
}
