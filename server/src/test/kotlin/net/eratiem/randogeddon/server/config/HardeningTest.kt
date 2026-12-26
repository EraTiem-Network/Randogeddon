package net.eratiem.randogeddon.server.config

import io.ktor.client.request.get
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsText
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpMethod
import io.ktor.http.HttpStatusCode
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.install
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.request.receiveText
import io.ktor.server.response.respondText
import io.ktor.server.routing.get
import io.ktor.server.routing.post
import io.ktor.server.routing.routing
import io.ktor.server.testing.ApplicationTestBuilder
import io.ktor.server.testing.testApplication
import net.eratiem.randogeddon.shared.ApiJson
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class HardeningTest {
  private fun test(
    secure: Boolean = true,
    policy: (() -> String)? = null,
    block: suspend ApplicationTestBuilder.(handled: () -> Int) -> Unit,
  ) {
    var handled = 0
    testApplication {
      install(ContentNegotiation) { json(ApiJson) }
      install(SecurityHeaders) {
        this.secure = secure
        if (policy != null) this.policy = policy
      }
      install(RequestLimits)
      routing {
        get("/") { call.respondText("page") }
        get("/_app/immutable/start.js") { call.respondText("start") }
        get("/sw.js") { call.respondText("the service worker") }
        get("/api/me") { call.respondText("me") }
        get("/bridge/info") { call.respondText("info") }
        post("/api/login") {
          handled++
          call.respondText("got ${call.receiveText().length}")
        }
        post("/api/sessions") {
          handled++
          call.respondText("got ${call.receiveText().length}")
        }
      }
      block { handled }
    }
  }

  @Test
  fun `every answer says what a browser may do with it`() = test {
    val page = client.get("/")
    assertEquals("nosniff", page.headers["X-Content-Type-Options"])
    assertEquals("no-referrer", page.headers["Referrer-Policy"])
    assertEquals("DENY", page.headers["X-Frame-Options"])
    val policy = pagePolicy(emptyList())
    assertEquals(policy, page.headers["Content-Security-Policy"])
    assertTrue("frame-ancestors 'none'" in policy)
    // Scripts only from the page's own files: nothing inline (without its build's hashes), no eval, no WebAssembly
    assertTrue("script-src 'self';" in policy, policy)
    assertFalse("unsafe-eval" in policy || "script-src 'self' 'unsafe" in policy, policy)
    // Nothing comes from a data: or blob: URL (the QR code is inline SVG); the service worker is the page's own file
    assertFalse("data:" in policy || "blob:" in policy, policy)
    assertTrue("img-src 'self';" in policy && "font-src 'self';" in policy, policy)
    assertTrue("worker-src 'self';" in policy && "manifest-src 'self';" in policy, policy)
    // Full screen and the clipboard for the page itself, nothing else; a window of its own
    assertEquals(PERMISSIONS_POLICY, page.headers["Permissions-Policy"])
    assertTrue("fullscreen=(self)" in PERMISSIONS_POLICY && "clipboard-write=(self)" in PERMISSIONS_POLICY)
    assertTrue("camera=()" in PERMISSIONS_POLICY && "microphone=()" in PERMISSIONS_POLICY && "geolocation=()" in PERMISSIONS_POLICY)
    assertEquals("same-origin", page.headers["Cross-Origin-Opener-Policy"])
    assertEquals("max-age=31536000; includeSubDomains", page.headers[HttpHeaders.StrictTransportSecurity])
    // The page itself may be kept (it is revalidated); the API's answers not
    assertNull(page.headers[HttpHeaders.CacheControl])
    assertEquals("no-store", client.get("/api/me").headers[HttpHeaders.CacheControl])
    // Every API answer, a refusal too (the service worker's rule aside, nothing keeps it)
    assertEquals("no-store", client.get("/api/nothing-here").headers[HttpHeaders.CacheControl])
    // A refusal carries them too
    assertEquals("nosniff", client.get("/nothing-here").headers["X-Content-Type-Options"])
  }

  @Test
  fun `the web app's answers allow its inline start script by hash, the API's none`() = test(
    policy = { pagePolicy(listOf("'sha256-aIvTeQdIJvkhQz8YKrSizr4Jr9rVjpjACSf2kbEYS60='")) },
  ) {
    val page = client.get("/").headers["Content-Security-Policy"].orEmpty()
    assertTrue("script-src 'self' 'sha256-aIvTeQdIJvkhQz8YKrSizr4Jr9rVjpjACSf2kbEYS60=';" in page, page)
    assertFalse("wasm-unsafe-eval" in page || "'unsafe-eval'" in page || "script-src 'self' 'unsafe" in page, page)
    // Everything else as strict as without the hash
    assertTrue(page.endsWith(pagePolicy(emptyList()).substringAfter("script-src 'self'; ")), page)
    assertFalse("data:" in page || "blob:" in page, page)
    // Its files carry it too, the service worker among them
    assertEquals(page, client.get("/_app/immutable/start.js").headers["Content-Security-Policy"])
    assertEquals(page, client.get("/sw.js").headers["Content-Security-Policy"])
    assertEquals(page, client.get("/nothing-here").headers["Content-Security-Policy"])
    // The API's and the bridge's answers are no page: no inline script
    assertEquals(pagePolicy(emptyList()), client.get("/api/me").headers["Content-Security-Policy"])
    assertEquals(pagePolicy(emptyList()), client.get("/bridge/info").headers["Content-Security-Policy"])
    // The rest of the headers are every answer's
    assertEquals("DENY", client.get("/api/me").headers["X-Frame-Options"])
  }

  @Test
  fun `the API's paths and no others`() {
    assertTrue(isApi("/api") && isApi("/api/me") && isApi("/bridge/info"))
    assertFalse(isApi("/") || isApi("/apis") || isApi("/bridged") || isApi("/downloads/bridge") || isApi("/sw.js"))
  }

  @Test
  fun `over plain HTTP (a local demo) nothing promises HTTPS`()= test(secure = false) {
    assertNull(client.get("/").headers[HttpHeaders.StrictTransportSecurity])
  }

  @Test
  fun `a request larger than its path may be is refused before it is read`() = test { handled ->
    val small = client.post("/api/login") { setBody("x".repeat(1000)) }
    assertEquals("got 1000", small.bodyAsText())
    val large = client.post("/api/login") { setBody("x".repeat(300 * 1024)) }
    assertEquals(HttpStatusCode.PayloadTooLarge, large.status)
    assertTrue("256 KB" in large.bodyAsText(), large.bodyAsText())
    assertEquals(1, handled())
    // The YAMLs of a new session may be larger, up to their own limit
    assertEquals("got ${300 * 1024}", client.post("/api/sessions") { setBody("x".repeat(300 * 1024)) }.bodyAsText())
    assertEquals(HttpStatusCode.PayloadTooLarge, client.post("/api/sessions") { setBody("x".repeat(9 * 1024 * 1024)) }.status)
    assertEquals(2, handled())
  }

  @Test
  fun `a body without a length doesn't get around the limit`() {
    val limit = 1000L
    assertFalse(tooLarge(HttpMethod.Post, limit, "1000", null))
    assertTrue(tooLarge(HttpMethod.Post, limit, "1001", null))
    // Sent in chunks, or with a length that isn't one
    assertTrue(tooLarge(HttpMethod.Post, limit, null, "chunked"))
    assertTrue(tooLarge(HttpMethod.Put, limit, "lots", null))
    // No body at all (a plain POST), and requests that bring none
    assertFalse(tooLarge(HttpMethod.Post, limit, null, null))
    assertFalse(tooLarge(HttpMethod.Get, limit, "5000", null))
  }

  @Test
  fun `paths have their limits`() {
    assertEquals(256L * 1024, bodyLimit("/api/login"))
    assertEquals(256L * 1024, bodyLimit("/api/sessions/brave-otter/manage/command"))
    assertEquals(8L * 1024 * 1024, bodyLimit("/api/sessions"))
    assertEquals(8L * 1024 * 1024, bodyLimit("/api/sessions/new/inspect"))
    assertEquals(96L * 1024 * 1024, bodyLimit("/api/admin/apworlds"))
    assertEquals(96L * 1024 * 1024, bodyLimit("/api/admin/trackerpacks"))
    assertEquals(6L * 1024 * 1024, bodyLimit("/api/admin/gameicons"))
    assertEquals(256L * 1024, bodyLimit("/api/admin/gameicons/remove"))
    // Not its siblings
    assertEquals(256L * 1024, bodyLimit("/api/admin/apworlds/remove"))
    assertEquals(256L * 1024, bodyLimit("/api/admin/trackerpacks/meadow_pack-1.2.0"))
  }

  @Test
  fun `only a tracker pack's map image may be kept by the browser, and asked again each time`() {
    assertTrue(PACK_IMAGE.matches("/api/sessions/brave-otter/player/1/pack/maps/0"))
    assertFalse(PACK_IMAGE.matches("/api/sessions/brave-otter/player/1/pack"))
    assertFalse(PACK_IMAGE.matches("/api/sessions/brave-otter/player/1/pack/maps/0/more"))
    assertFalse(PACK_IMAGE.matches("/api/sessions/brave-otter/connection"))
    assertTrue(GAME_ICON_IMAGE.matches("/api/gameicons/0123456789abcdef"))
    assertFalse(GAME_ICON_IMAGE.matches("/api/gameicons"))
  }

  // What counts as one address for the rate limits (an IPv6 /64 as one): shared's addressKey, AddressesTest
}
