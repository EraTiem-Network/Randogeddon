package net.eratiem.randogeddon.server.config

import io.ktor.client.request.cookie
import io.ktor.client.request.get
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.HttpStatusCode
import io.ktor.http.contentType
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.Application
import io.ktor.server.application.install
import io.ktor.server.engine.connector
import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.response.respond
import io.ktor.server.response.respondText
import io.ktor.server.routing.get
import io.ktor.server.routing.post
import io.ktor.server.routing.route
import io.ktor.server.routing.routing
import io.ktor.server.testing.testApplication
import java.net.ServerSocket
import java.nio.file.Files
import java.nio.file.Path
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.uuid.Uuid
import kotlinx.coroutines.runBlocking
import net.eratiem.randogeddon.database.DatabaseConfig
import net.eratiem.randogeddon.database.User
import net.eratiem.randogeddon.server.account.LoginCheck
import net.eratiem.randogeddon.server.admin.GameServerClient
import net.eratiem.randogeddon.server.session.GameIconFiles
import net.eratiem.randogeddon.shared.ApiError
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.GameIconAdminList
import net.eratiem.randogeddon.shared.GameIconUpload
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.RandogeddonVersion
import net.eratiem.randogeddon.shared.Refusal
import net.eratiem.randogeddon.shared.SessionRole

/**
 * The admin panel's game icons with the real client ([GameServerClient]) to a stand-in gateway: one without the
 * routes (older than the tracker), one that can't be reached, one whose icons fail. Each is a clear answer the panel
 * shows, never a bare 500.
 */
class GameIconGatewayTest {
  private val ada = User(Uuid.random(), "Ada", "hash", administrator = true)
  private val check = object : LoginCheck {
    override suspend fun userOf(token: String) = ada.takeIf { token == "ada" }
    override fun maySee(user: User, id: String) = false
    override fun roleIn(user: User, id: String): SessionRole? = null
    override fun administratorProblem(user: User): Refusal? = null
  }
  private val data: Path = Files.createTempDirectory("data")

  private fun config(api: String) = TrackerConfig(
    0, "Randogeddon", Path.of("."), Path.of("."), data, "{id}.example.org:443", "localhost", DatabaseConfig("", "", ""), api, "token",
  )

  /** A gateway at a free port running [module], for [block] with its address. */
  private fun gateway(module: Application.() -> Unit, block: (String) -> Unit) {
    val port = ServerSocket(0).use { it.localPort }
    val server = embeddedServer(Netty, configure = { connector { host = "127.0.0.1"; this.port = port } }, module = module)
    server.start(wait = false)
    try {
      block("http://127.0.0.1:$port")
    } finally {
      server.stop(0, 0)
    }
  }

  private fun tracker(api: String, block: suspend io.ktor.server.testing.ApplicationTestBuilder.() -> Unit) = testApplication {
    val client = GameServerClient(config(api))
    install(ContentNegotiation) { json(ApiJson) }
    routing {
      route("/api/admin") {
        install(RequireLogin) { logins = check }
        install(RequireAdministrator) { logins = check }
        adminGameIconRoutes(client, GameIconFiles(config(api))) { setOf("Celeste") }
      }
    }
    block()
  }

  private suspend fun io.ktor.server.testing.ApplicationTestBuilder.list() = client.get("/api/admin/gameicons") { cookie(SESSION_COOKIE, "ada") }
    .also { assertEquals(HttpStatusCode.OK, it.status) }
    .let { ApiJson.decodeFromString(GameIconAdminList.serializer(), it.bodyAsText()) }

  private suspend fun io.ktor.server.testing.ApplicationTestBuilder.upload() = client.post("/api/admin/gameicons") {
    cookie(SESSION_COOKIE, "ada")
    contentType(ContentType.Application.Json)
    setBody(ApiJson.encodeToString(GameIconUpload.serializer(), GameIconUpload("Celeste", "AAAA")))
  }.let { it.status to ApiJson.decodeFromString(ApiError.serializer(), it.bodyAsText()) }

  @Test
  fun `a gateway without the game icons' routes is named older than the tracker, with both versions`() =
    gateway({ routing { get("/internal/version") { call.respondText("0.24.5") } } }) { api ->
      tracker(api) {
        val list = list()
        assertTrue(list.icons.isEmpty())
        assertEquals(listOf("Celeste"), list.missing)
        assertTrue(list.problem!!.contains("0.24.5") && list.problem!!.contains(RandogeddonVersion.VERSION), list.problem)
        assertTrue(list.problem!!.contains("older than the tracker"), list.problem)
        val (status, error) = upload()
        assertEquals(HttpStatusCode.BadGateway, status)
        assertEquals(Problem.GATEWAY_TOO_OLD, error.code)
        assertEquals("0.24.5", error.args["gateway"])
      }
    }

  @Test
  fun `a gateway that can't be reached says so`() {
    val closed = ServerSocket(0).use { it.localPort }
    tracker("http://127.0.0.1:$closed") {
      val list = list()
      assertTrue(list.icons.isEmpty())
      assertTrue(list.problem!!.contains("The gateway can't be reached"), list.problem)
      val (status, error) = upload()
      assertEquals(HttpStatusCode.BadGateway, status)
      assertEquals(Problem.GATEWAY_UNREACHABLE, error.code)
    }
  }

  @Test
  fun `a gateway whose icons fail passes its reason on`() = gateway({
    install(ContentNegotiation) { json(ApiJson) }
    routing {
      route("/internal/gameicons") {
        val failed = ApiError("The gateway's game icons failed: java.nio.file.AccessDeniedException: /data/gameicons")
        get { call.respond(HttpStatusCode.InternalServerError, failed) }
        post { call.respond(HttpStatusCode.InternalServerError, failed) }
      }
    }
  }) { api ->
    tracker(api) {
      assertTrue(list().problem!!.contains("AccessDeniedException"))
      val (status, error) = upload()
      assertEquals(HttpStatusCode.BadGateway, status)
      assertEquals(Problem.GATEWAY_ANSWERED, error.code)
      assertTrue(error.detail!!.contains("AccessDeniedException"), error.detail)
    }
  }

  @Test
  fun `the version the stand-in reports is read by the client`() = gateway({ routing { get("/internal/version") { call.respondText("0.24.5") } } }) { api ->
    assertEquals("0.24.5", runBlocking { GameServerClient(config(api)).gatewayVersion() })
  }
}
