package net.eratiem.randogeddon.server.config

import io.ktor.client.request.cookie
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsText
import io.ktor.client.statement.readRawBytes
import io.ktor.http.ContentType
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.contentType
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.install
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.routing.route
import io.ktor.server.routing.routing
import io.ktor.server.testing.ApplicationTestBuilder
import io.ktor.server.testing.testApplication
import java.nio.file.Files
import java.nio.file.Path
import java.util.Base64
import kotlin.io.path.createDirectories
import kotlin.io.path.writeBytes
import kotlin.io.path.writeText
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.uuid.Uuid
import kotlinx.serialization.SerializationException
import net.eratiem.randogeddon.database.DatabaseConfig
import net.eratiem.randogeddon.database.User
import net.eratiem.randogeddon.server.account.LoginCheck
import net.eratiem.randogeddon.server.admin.GameServerUnavailable
import net.eratiem.randogeddon.server.session.GameIconFiles
import net.eratiem.randogeddon.shared.ApiError
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.GAME_ICON_MAX_BYTES
import net.eratiem.randogeddon.shared.GameIcon
import net.eratiem.randogeddon.shared.GameIconAdminList
import net.eratiem.randogeddon.shared.GameIconIndex
import net.eratiem.randogeddon.shared.GameIconRef
import net.eratiem.randogeddon.shared.GameIconRemoval
import net.eratiem.randogeddon.shared.GameIconResult
import net.eratiem.randogeddon.shared.GameIconUpload
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.Refusal
import net.eratiem.randogeddon.shared.SessionRole

/** The games' icons: the Administrators' upload, replace and removal (to a made-up gateway), and serving them. */
class GameIconRoutesTest {
  private val ada = User(Uuid.random(), "Ada", "hash", administrator = true)
  private val alice = User(Uuid.random(), "alice", "hash")

  private val check = object : LoginCheck {
    override suspend fun userOf(token: String) = mapOf("ada" to ada, "a" to alice)[token]
    override fun maySee(user: User, id: String) = false
    override fun roleIn(user: User, id: String): SessionRole? = null
    override fun administratorProblem(user: User) = if (user.administrator) null else Refusal(Problem.ONLY_ADMINISTRATORS)
  }

  private val data: Path = Files.createTempDirectory("data")
  private val dir = data.resolve("gameicons").createDirectories()
  private val png = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 1, 2, 3)

  /** As the gateway keeps them: each picture by its hash, the index naming them. Refuses what isn't a "PNG". */
  private val gateway = object : GameIconGateway {
    var index = GameIconIndex()
    var reachable = true

    private fun save(icons: List<GameIcon>) {
      index = GameIconIndex(icons.sortedBy { it.game })
      dir.resolve("index.json").writeText(ApiJson.encodeToString(GameIconIndex.serializer(), index))
    }

    override suspend fun gameIcons(): GameIconIndex {
      if (!reachable) throw GameServerUnavailable(HttpStatusCode.BadGateway, "The gateway can't be reached: down")
      return index
    }

    override suspend fun gatewayVersion() = "0.24.6"

    override suspend fun uploadGameIcon(upload: GameIconUpload): GameIconResult {
      val bytes = Base64.getDecoder().decode(upload.base64)
      if (!bytes.copyOf(4).contentEquals(png.copyOf(4))) return GameIconResult(index.icons, "It is no PNG, JPEG, GIF or WebP image")
      val hash = bytes.joinToString("") { "%02x".format(it) }.padEnd(16, '0').take(32)
      dir.resolve("$hash.png").writeBytes(bytes)
      save(index.icons.filter { it.game != upload.game } + GameIcon(upload.game, "$hash.png", "image/png", 16, 16, bytes.size, hash))
      return GameIconResult(index.icons)
    }

    override suspend fun removeGameIcon(removal: GameIconRemoval): GameIconIndex {
      save(index.icons.filter { it.game != removal.game })
      return index
    }
  }

  private val config = TrackerConfig(
    0, "Randogeddon", Path.of("."), Path.of("."), data, "{id}.example.org:443", "localhost", DatabaseConfig("", "", ""), "http://localhost:1", "",
  )
  private val files = GameIconFiles(config)

  private fun test(block: suspend ApplicationTestBuilder.() -> Unit) = testApplication {
    install(ContentNegotiation) { json(ApiJson) }
    install(SecurityHeaders)
    routing {
      route("/api") {
        install(RequireLogin) { logins = check }
        gameIconRoutes(files)
        route("/admin") {
          install(RequireAdministrator) { logins = check }
          adminGameIconRoutes(gateway, files) { setOf("Celeste", "Hollow Knight", "Lockageddon", "Archipelago", "") }
        }
      }
    }
    block()
  }

  private suspend fun ApplicationTestBuilder.upload(game: String, bytes: ByteArray, who: String = "ada") =
    client.post("/api/admin/gameicons") {
      cookie(SESSION_COOKIE, who)
      contentType(ContentType.Application.Json)
      setBody(ApiJson.encodeToString(GameIconUpload.serializer(), GameIconUpload(game, Base64.getEncoder().encodeToString(bytes))))
    }

  private suspend fun ApplicationTestBuilder.adminList() = ApiJson.decodeFromString(
    GameIconAdminList.serializer(), client.get("/api/admin/gameicons") { cookie(SESSION_COOKIE, "ada") }.bodyAsText(),
  )

  private suspend fun ApplicationTestBuilder.refs() = ApiJson.decodeFromString(
    kotlinx.serialization.builtins.ListSerializer(GameIconRef.serializer()),
    client.get("/api/gameicons") { cookie(SESSION_COOKIE, "a") }.bodyAsText(),
  )

  @Test
  fun `an Administrator uploads an icon, everyone logged in gets it, with its ETag`() = test {
    assertEquals(listOf("Celeste", "Hollow Knight"), adminList().missing)
    val result = ApiJson.decodeFromString(GameIconResult.serializer(), upload("Celeste", png).bodyAsText())
    assertNull(result.error)
    assertEquals(listOf("Hollow Knight"), adminList().missing)

    val ref = refs().single()
    assertEquals("Celeste", ref.game)
    assertTrue(ref.image.startsWith("api/gameicons/"))
    val response = client.get("/${ref.image}") { cookie(SESSION_COOKIE, "a") }
    assertEquals(HttpStatusCode.OK, response.status)
    assertEquals("image/png", response.headers[HttpHeaders.ContentType])
    assertContentEquals(png, response.readRawBytes())
    val tag = response.headers[HttpHeaders.ETag]!!
    assertEquals("private, no-cache", response.headers[HttpHeaders.CacheControl])
    assertEquals("nosniff", response.headers["X-Content-Type-Options"])
    val again = client.get("/${ref.image}") { cookie(SESSION_COOKIE, "a"); header(HttpHeaders.IfNoneMatch, tag) }
    assertEquals(HttpStatusCode.NotModified, again.status)
    // Without a login, nothing
    assertEquals(HttpStatusCode.Unauthorized, client.get("/${ref.image}").status)
  }

  @Test
  fun `a refused upload says why, and changes nothing`() = test {
    val result = ApiJson.decodeFromString(GameIconResult.serializer(), upload("Celeste", "<svg/>".toByteArray()).bodyAsText())
    assertEquals("It is no PNG, JPEG, GIF or WebP image", result.error)
    assertTrue(refs().isEmpty())
    // Too large for the tracker already: the gateway isn't asked
    assertEquals(HttpStatusCode.PayloadTooLarge, upload("Celeste", ByteArray(GAME_ICON_MAX_BYTES + 3)).status)
  }

  @Test
  fun `a new icon replaces the old one, which isn't served any more`() = test {
    upload("Celeste", png)
    val old = refs().single().image
    upload("Celeste", png + byteArrayOf(9, 9))
    val new = refs().single().image
    assertTrue(old != new)
    assertEquals(HttpStatusCode.NotFound, client.get("/$old") { cookie(SESSION_COOKIE, "a") }.status)
    assertEquals(HttpStatusCode.OK, client.get("/$new") { cookie(SESSION_COOKIE, "a") }.status)
  }

  @Test
  fun `a removed icon is gone, and its game is missing one again`() = test {
    upload("Celeste", png)
    val image = refs().single().image
    val removed = client.post("/api/admin/gameicons/remove") {
      cookie(SESSION_COOKIE, "ada")
      contentType(ContentType.Application.Json)
      setBody(ApiJson.encodeToString(GameIconRemoval.serializer(), GameIconRemoval("Celeste")))
    }
    assertEquals(HttpStatusCode.OK, removed.status)
    assertTrue(refs().isEmpty())
    assertEquals(HttpStatusCode.NotFound, client.get("/$image") { cookie(SESSION_COOKIE, "a") }.status)
    assertEquals(listOf("Celeste", "Hollow Knight"), adminList().missing)
  }

  @Test
  fun `only Administrators manage icons`() = test {
    assertEquals(HttpStatusCode.Forbidden, upload("Celeste", png, who = "a").status)
    assertEquals(HttpStatusCode.Forbidden, client.get("/api/admin/gameicons") { cookie(SESSION_COOKIE, "a") }.status)
    assertTrue(refs().isEmpty())
  }

  @Test
  fun `a path that is no hash, or an index naming a file elsewhere, serves nothing`() = test {
    data.resolve("secret.txt").writeText("not for the web")
    val evil = listOf("../secret.txt", "0123456789abcdef.txt", "0123456789abcdef.png/../../secret.txt")
      .mapIndexed { i, file -> GameIcon("Evil $i", file, "image/png", 16, 16, 1, "0123456789abcde$i") } +
      GameIcon("Html", "0123456789abcdef.png", "text/html", 16, 16, 1, "fedcba9876543210")
    dir.resolve("0123456789abcdef.png").writeBytes(png)
    dir.resolve("index.json").writeText(ApiJson.encodeToString(GameIconIndex.serializer(), GameIconIndex(evil)))
    for (icon in evil) {
      assertEquals(HttpStatusCode.NotFound, client.get("/api/gameicons/${icon.hash}") { cookie(SESSION_COOKIE, "a") }.status, icon.file)
    }
    assertEquals(HttpStatusCode.NotFound, client.get("/api/gameicons/..%2Fsecret.txt") { cookie(SESSION_COOKIE, "a") }.status)
  }

  @Test
  fun `without the gateway, the list is the tracker's own read of the files, with the problem`() = test {
    upload("Celeste", png)
    gateway.reachable = false
    val list = adminList()
    assertEquals(listOf("Celeste"), list.icons.map { it.game })
    assertTrue(list.problem!!.contains("The gateway can't be reached"), list.problem)
  }

  @Test
  fun `no icons yet, and no gameicons folder at all, is an empty list with no problem`() = test {
    Files.delete(dir)
    val list = adminList()
    assertTrue(list.icons.isEmpty())
    assertNull(list.problem)
    assertEquals(listOf("Celeste", "Hollow Knight"), list.missing)
    assertTrue(refs().isEmpty())
  }

  @Test
  fun `an index that doesn't read is no icons, not a failure`() = test {
    dir.resolve("index.json").writeText("{ not json")
    dir.resolve("stray.txt").writeText("left here")
    assertEquals(HttpStatusCode.OK, client.get("/api/gameicons") { cookie(SESSION_COOKIE, "a") }.status)
    assertTrue(refs().isEmpty())
  }

  @Test
  fun `a failure past the gateway (as a serializer the native image lacked) is a clear refusal, not a bare 500`() {
    val broken = object : GameIconGateway by gateway {
      override suspend fun gameIcons(): GameIconIndex =
        throw SerializationException("Serializer for class 'GameIconIndex' is not found")
      override suspend fun uploadGameIcon(upload: GameIconUpload): GameIconResult = throw IllegalStateException("broken")
    }
    testApplication {
      install(ContentNegotiation) { json(ApiJson) }
      routing {
        route("/api/admin") {
          install(RequireLogin) { logins = check }
          adminGameIconRoutes(broken, files) { emptySet() }
        }
      }
      val list = adminList()
      assertTrue(list.problem!!.contains("The game icons failed"), list.problem)
      assertTrue(list.problem!!.contains("Serializer for class 'GameIconIndex' is not found"), list.problem)
      val response = upload("Celeste", png)
      assertEquals(HttpStatusCode.InternalServerError, response.status)
      val error = ApiJson.decodeFromString(ApiError.serializer(), response.bodyAsText())
      assertEquals(Problem.GAME_ICONS_FAILED, error.code)
      assertTrue(error.detail!!.contains("broken"), error.detail)
    }
  }
}
