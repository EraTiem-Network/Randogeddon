package net.eratiem.randogeddon.server.config

import io.ktor.client.request.cookie
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.bodyAsText
import io.ktor.client.statement.readRawBytes
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.install
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.routing.route
import io.ktor.server.routing.routing
import io.ktor.server.testing.ApplicationTestBuilder
import io.ktor.server.testing.testApplication
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.attribute.FileTime
import kotlin.io.path.createDirectories
import kotlin.io.path.getLastModifiedTime
import kotlin.io.path.setLastModifiedTime
import kotlin.io.path.writeBytes
import kotlin.io.path.writeText
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.uuid.Uuid
import net.eratiem.randogeddon.database.DatabaseConfig
import net.eratiem.randogeddon.database.User
import net.eratiem.randogeddon.server.account.LoginCheck
import net.eratiem.randogeddon.server.session.PackLogics
import net.eratiem.randogeddon.server.session.SlotLocations
import net.eratiem.randogeddon.server.session.TrackerPackFiles
import net.eratiem.randogeddon.server.session.slotLocationsOf
import net.eratiem.randogeddon.server.session.slotPackMap
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.PackItem
import net.eratiem.randogeddon.shared.PackItemNode
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackItems
import net.eratiem.randogeddon.shared.PackLevel
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackMapView
import net.eratiem.randogeddon.shared.PackNodeKind
import net.eratiem.randogeddon.shared.PackSheet
import net.eratiem.randogeddon.shared.PackSprite
import net.eratiem.randogeddon.shared.PackTab
import net.eratiem.randogeddon.shared.PopTrackerReport
import net.eratiem.randogeddon.shared.PopTrackerSection
import net.eratiem.randogeddon.shared.PackPlace
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.PreparedMap
import net.eratiem.randogeddon.shared.PreparedPack
import net.eratiem.randogeddon.shared.SentItemView
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.SlotPackMap

/** A slot's map from its game's tracker pack: made-up packs written as the gateway writes them. */
class TrackerPackRoutesTest {
  private val alice = User(Uuid.random(), "alice", "hash")
  private val mallory = User(Uuid.random(), "Mallory", "hash")

  /** Alice plays in brave-otter; Mallory has a login, but no part in it. */
  private val check = object : LoginCheck {
    override suspend fun userOf(token: String) = mapOf("a" to alice, "m" to mallory)[token]
    override fun maySee(user: User, id: String) = roleIn(user, id) != null
    override fun roleIn(user: User, id: String) = SessionRole.PLAYER.takeIf { id == "brave-otter" && user.id == alice.id }
  }

  private val data: Path = Files.createTempDirectory("data")
  private val packs = data.resolve("trackerpacks")
  private val image = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 1, 2, 3)
  private val sheet = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 9, 8, 7)

  /** The pack's item layouts: one grid of two items, their images on one sheet. */
  private val layouts = PackItems(
    compact = PackItemNode(PackNodeKind.GRID, rows = listOf(listOf(0, -1, 1))),
    items = listOf(PackItem("lamp", "Lamp", "toggle"), PackItem("rope", "Rope", "consumable", max = 3)),
    sheets = listOf(
      PackSheet("items/0-fedcba9876543210.png", hash = "fedcba9876543210", width = 64, height = 32),
      // Names that lead elsewhere (none the gateway writes), and one whose file isn't there
      PackSheet("items/../pack.json", "application/json", "x"),
      PackSheet("../../secret.txt", "text/plain", "y"),
      PackSheet("items/0-0000000000000000.png", hash = "z"),
    ),
    sprites = mapOf(
      "images/lamp.png" to PackSprite(0, 0, 0, 32, 32, 32, 32),
      "images/rope.png" to PackSprite(0, 32, 0, 32, 32, 64, 64),
    ),
  )

  private val meadow = PreparedPack(
    "meadow_pack-1.2.0", "Meadow Map Pack", "Meadow Quest", "meadow_pack", "1.2.0", game = "Meadow Quest", inUse = true,
    maps = listOf(
      PreparedMap(
        "Overworld", "maps/0-0123456789abcdef.png", "image/png", "0123456789abcdef", 64, 48, 20, 2,
        listOf(
          PackPlace("Old Well", "Overworld", 10, 20, 20, listOf("Bucket")),
          PackPlace("Oak", "Overworld", 30, 40, 12, listOf("Chest", "Fish")),
          PackPlace("Mill", "Overworld", 50, 60, 20, listOf("Flour")),
        ),
      ),
      PreparedMap("Cave", size = 16, places = listOf(PackPlace("Pool", "Cave", 1, 2, 16, listOf("Fish")))),
    ),
    tabs = listOf(PackTab("Below", listOf("Cave"))),
    checkSections = mapOf("Bucket" to "@Old Well/Bucket", "Chest" to "@Oak/Chest"),
    items = layouts,
  )

  init {
    write(meadow)
    packs.resolve(meadow.id).resolve("maps/0-0123456789abcdef.png").writeBytes(image)
    packs.resolve(meadow.id).resolve("items/0-fedcba9876543210.png").writeBytes(sheet)
    // Not in use
    write(meadow.copy(id = "lantern-1", game = "Lantern Run", inUse = false))
    // A pack whose file names images outside its maps/ (none the gateway writes): never read
    data.resolve("secret.txt").writeText("not for the web")
    write(
      meadow.copy(
        id = "evil-1", game = "Evil Game",
        maps = listOf("../../secret.txt", "maps/../../../secret.txt", "maps/../pack.json", "/etc/passwd").map {
          PreparedMap("Map", it, "text/plain", "x", 1, 1, 16)
        },
      ),
    )
  }

  private fun write(pack: PreparedPack) {
    val dir = packs.resolve(pack.id).createDirectories()
    dir.resolve("maps").createDirectories()
    dir.resolve("items").createDirectories()
    dir.resolve("pack.json").writeText(ApiJson.encodeToString(PreparedPack.serializer(), pack))
  }

  /** The items' states PopTracker reports now, and the last known ones of a slot whose PopTracker doesn't run. */
  private val now = mapOf(
    "lamp" to PackItemState("images/lamp.png", "toggle", active = true),
    "rope" to PackItemState("images/rope.png", "consumable", count = 2),
  )
  private val lastKnown = PopTrackerReport(
    PackLogicStatus.RUNNING, meadow.id, items = mapOf("lamp" to PackItemState("images/lamp.png:@disabled", "toggle")), itemsAt = 50,
  )

  private val slots = mapOf(
    1 to SlotLocations("Meadow Quest", setOf("Bucket", "Chest", "Gone")),
    2 to SlotLocations("Lantern Run", setOf("Lamp Room")),
    3 to SlotLocations("Evil Game", setOf("Bucket")),
    // Finished: its last items from its archive
    4 to SlotLocations("Meadow Quest", setOf("Bucket"), finished = true, items = lastKnown),
    5 to SlotLocations("Meadow Quest", setOf("Bucket", "Chest"), locked = true, items = lastKnown),
    // Its game server asleep: with its last items known, without, with those of another pack
    6 to SlotLocations("Meadow Quest", setOf("Bucket"), items = lastKnown),
    7 to SlotLocations("Meadow Quest", setOf("Bucket")),
    8 to SlotLocations("Meadow Quest", setOf("Bucket"), items = lastKnown.copy(pack = "meadow_pack-1.1.0")),
  )

  /** What the stand-in gateway was asked for (session/slot; a background question marked so: the map's never is). */
  private val asked = mutableListOf<String>()
  private val logics = PackLogics({ id, slot, background ->
    asked += if (background) "$id/$slot/background" else "$id/$slot"
    if (slot >= 6) PopTrackerReport(PackLogicStatus.SERVER_NOT_RUNNING)
    else PopTrackerReport(
      PackLogicStatus.RUNNING, meadow.id,
      mapOf("@Old Well/Bucket" to PopTrackerSection(6, 1), "@Oak/Chest" to PopTrackerSection(5, 1, visible = false)),
      listOf("Below"), 77, items = now, itemsAt = 76,
    )
  })

  private val config = TrackerConfig(
    0, "Randogeddon", Path.of("."), Path.of("."), data, "{id}.example.org:443", "localhost", DatabaseConfig("", "", ""), "http://localhost:1", "",
  )
  private val files = TrackerPackFiles(config)

  private fun test(block: suspend ApplicationTestBuilder.() -> Unit) = testApplication {
    install(ContentNegotiation) { json(ApiJson) }
    install(SecurityHeaders)
    routing {
      route("/api") {
        install(RequireLogin) { logins = check }
        route("/sessions/{id}") {
          install(RequireSessionMember) { logins = check }
          trackerPackRoutes(files, logics) { slot -> slots[slot] }
        }
      }
    }
    block()
  }

  @Test
  fun `a slot's map has only its own checks, and the rest of them as not on it`() {
    val map = slotPackMap(meadow, setOf("Bucket", "Chest", "Gone", "Attic"), { "sheet/$it" }) { "image/$it" }
    assertEquals(
      SlotPackMap(
        "Meadow Map Pack", "1.2.0",
        listOf(
          PackMapView(
            "Overworld", "image/0", 64, 48, 20, 2,
            listOf(PackPlace("Old Well", "Overworld", 10, 20, 20, listOf("Bucket")), PackPlace("Oak", "Overworld", 30, 40, 12, listOf("Chest"))),
          ),
          // No image: no size either; its only place has no check of the slot's
          PackMapView("Cave", null, null, null, 16, 0, emptyList()),
        ),
        unplaced = listOf("Attic", "Gone"),
        // The item layouts as the pack's file has them, each sheet where it is
        items = layouts.copy(sheets = layouts.sheets.mapIndexed { i, sheet -> sheet.copy(file = "sheet/$i") }),
      ),
      map,
    )
    // A pack without item layouts: none
    assertNull(slotPackMap(meadow.copy(items = null), setOf("Bucket"), { "sheet/$it" }) { "image/$it" }.items)
  }

  @Test
  fun `a member gets the pack's item layouts with the slot's map, each image sheet by where it is`() = test {
    val response = client.get("/api/sessions/brave-otter/player/1/pack") { cookie(SESSION_COOKIE, "a") }
    assertEquals(HttpStatusCode.OK, response.status)
    val items = ApiJson.decodeFromString(SlotPackMap.serializer(), response.bodyAsText()).items
    assertEquals((0..3).map { "api/sessions/brave-otter/player/1/pack/items/$it" }, items?.sheets?.map { it.file })
    // Everything else as the pack's file has it (the hashes too: what a browser asks again by)
    assertEquals(layouts.copy(sheets = layouts.sheets.mapIndexed { i, sheet -> sheet.copy(file = items!!.sheets[i].file) }), items)
  }

  @Test
  fun `an item image sheet comes with its ETag, a second ask for the same is 304, none is read from outside its pack's items`() = test {
    val response = client.get("/api/sessions/brave-otter/player/1/pack/items/0") { cookie(SESSION_COOKIE, "a") }
    assertEquals(HttpStatusCode.OK, response.status)
    assertTrue(sheet.contentEquals(response.readRawBytes()))
    assertEquals("image/png", response.headers[HttpHeaders.ContentType])
    assertEquals("\"fedcba9876543210\"", response.headers[HttpHeaders.ETag])
    val again = client.get("/api/sessions/brave-otter/player/1/pack/items/0") {
      cookie(SESSION_COOKIE, "a")
      header(HttpHeaders.IfNoneMatch, "W/\"fedcba9876543210\"")
    }
    assertEquals(HttpStatusCode.NotModified, again.status)
    assertEquals(0, again.readRawBytes().size)
    // Names that lead elsewhere, a file that isn't there, a sheet that isn't, a slot without a pack
    for (path in listOf("1/pack/items/1", "1/pack/items/2", "1/pack/items/3", "1/pack/items/4", "1/pack/items/-1", "2/pack/items/0")) {
      val failed = client.get("/api/sessions/brave-otter/player/$path") { cookie(SESSION_COOKIE, "a") }
      assertEquals(HttpStatusCode.NotFound, failed.status, path)
      val body = failed.bodyAsText()
      assertTrue("not for the web" !in body && "Meadow" !in body, path)
    }
    assertEquals(HttpStatusCode.BadRequest, client.get("/api/sessions/brave-otter/player/1/pack/items/x") { cookie(SESSION_COOKIE, "a") }.status)
    // Only the session's members
    assertEquals(HttpStatusCode.Unauthorized, client.get("/api/sessions/brave-otter/player/1/pack/items/0").status)
    assertEquals(HttpStatusCode.Forbidden, client.get("/api/sessions/brave-otter/player/1/pack/items/0") { cookie(SESSION_COOKIE, "m") }.status)
  }

  @Test
  fun `the items' states come only when asked for, a running PopTracker's now, else the slot's last known`() = test {
    suspend fun logic(slot: Int, items: Boolean = true): PackLogic {
      val response = client.get("/api/sessions/brave-otter/player/$slot/pack/logic${if (items) "?items=true" else ""}") {
        cookie(SESSION_COOKIE, "a")
      }
      assertEquals(HttpStatusCode.OK, response.status, "$slot")
      return ApiJson.decodeFromString(PackLogic.serializer(), response.bodyAsText())
    }
    // Not asked for: none, as before
    assertEquals(null to null, logic(1, items = false).let { it.items to it.itemsAt })
    // Running: PopTracker's now, and when it reported them
    logic(1).let {
      assertEquals(PackLogicStatus.RUNNING, it.status)
      assertEquals(now, it.items)
      assertEquals(76L, it.itemsAt)
    }
    // The game server not running: the last known and when they were reported; none known, or of another pack: none
    assertEquals(PackLogic(PackLogicStatus.SERVER_NOT_RUNNING, items = lastKnown.items, itemsAt = 50), logic(6))
    assertEquals(PackLogic(PackLogicStatus.SERVER_NOT_RUNNING), logic(6, items = false))
    assertEquals(PackLogic(PackLogicStatus.SERVER_NOT_RUNNING), logic(7))
    assertEquals(PackLogic(PackLogicStatus.SERVER_NOT_RUNNING), logic(8))
    // A finished session: its archive's final ones, nothing asked
    assertEquals(PackLogic(PackLogicStatus.SERVER_NOT_RUNNING, items = lastKnown.items, itemsAt = 50), logic(4))
    // A slot still locked: none, also none last known, nothing asked
    assertEquals(PackLogic(PackLogicStatus.SLOT_LOCKED), logic(5))
    assertEquals(setOf("brave-otter/1", "brave-otter/6", "brave-otter/7", "brave-otter/8"), asked.toSet())
  }

  @Test
  fun `a finished slot's locations are the ones left and the ones whose items went out`() {
    val detail = PlayerDetail(
      1, "Alice", "Meadow Quest", items = emptyList(), missing = listOf("Chest"), checked = 2, total = 3,
      sentItems = listOf(SentItemView("Lamp", "Bob", "Bucket", 0), SentItemView("Rope", "Alice", "Attic", 1)),
    )
    assertEquals(SlotLocations("Meadow Quest", setOf("Chest", "Bucket", "Attic")), slotLocationsOf(detail))
  }

  @Test
  fun `a member gets the slot's map, and 404 where its game has no pack in use`() = test {
    val response = client.get("/api/sessions/brave-otter/player/1/pack") { cookie(SESSION_COOKIE, "a") }
    assertEquals(HttpStatusCode.OK, response.status)
    assertEquals("no-store", response.headers[HttpHeaders.CacheControl])
    val map = ApiJson.decodeFromString(SlotPackMap.serializer(), response.bodyAsText())
    assertEquals("api/sessions/brave-otter/player/1/pack/maps/0", map.maps[0].image)
    assertEquals(listOf("Old Well", "Oak"), map.maps[0].places.map { it.name })
    assertEquals(listOf("Gone"), map.unplaced)
    val none = client.get("/api/sessions/brave-otter/player/2/pack") { cookie(SESSION_COOKIE, "a") }
    assertEquals(HttpStatusCode.NotFound, none.status)
    assertTrue("NO_TRACKER_PACK" in none.bodyAsText(), none.bodyAsText())
    assertEquals(HttpStatusCode.NotFound, client.get("/api/sessions/brave-otter/player/9/pack") { cookie(SESSION_COOKIE, "a") }.status)
    assertEquals(HttpStatusCode.BadRequest, client.get("/api/sessions/brave-otter/player/x/pack") { cookie(SESSION_COOKIE, "a") }.status)
  }

  @Test
  fun `a map's image comes with its ETag, and a second ask for the same is 304`() = test {
    val response = client.get("/api/sessions/brave-otter/player/1/pack/maps/0") { cookie(SESSION_COOKIE, "a") }
    assertEquals(HttpStatusCode.OK, response.status)
    assertTrue(image.contentEquals(response.readRawBytes()))
    assertEquals("image/png", response.headers[HttpHeaders.ContentType])
    assertEquals("\"0123456789abcdef\"", response.headers[HttpHeaders.ETag])
    assertEquals("private, no-cache", response.headers[HttpHeaders.CacheControl])
    val again = client.get("/api/sessions/brave-otter/player/1/pack/maps/0") {
      cookie(SESSION_COOKIE, "a")
      header(HttpHeaders.IfNoneMatch, "\"0123456789abcdef\"")
    }
    assertEquals(HttpStatusCode.NotModified, again.status)
    assertEquals(0, again.readRawBytes().size)
    // A map without an image, one that isn't there, a slot without a pack
    for (path in listOf("1/pack/maps/1", "1/pack/maps/2", "1/pack/maps/-1", "1/pack/maps/x", "2/pack/maps/0")) {
      val status = client.get("/api/sessions/brave-otter/player/$path") { cookie(SESSION_COOKIE, "a") }.status
      assertTrue(status == HttpStatusCode.NotFound || status == HttpStatusCode.BadRequest, "$path: $status")
    }
  }

  @Test
  fun `an image is never read from outside its pack's maps`() = test {
    for (n in 0..3) {
      val response = client.get("/api/sessions/brave-otter/player/3/pack/maps/$n") { cookie(SESSION_COOKIE, "a") }
      assertEquals(HttpStatusCode.NotFound, response.status, "map $n")
      assertTrue("not for the web" !in response.bodyAsText())
      assertTrue("Meadow" !in response.bodyAsText())
    }
  }

  @Test
  fun `only the session's members see a slot's map`() = test {
    for (path in listOf("/api/sessions/brave-otter/player/1/pack", "/api/sessions/brave-otter/player/1/pack/maps/0", "/api/sessions/brave-otter/player/1/pack/logic")) {
      assertEquals(HttpStatusCode.Unauthorized, client.get(path).status, path)
      assertEquals(HttpStatusCode.Forbidden, client.get(path) { cookie(SESSION_COOKIE, "m") }.status, path)
      assertTrue("Meadow" !in client.get(path) { cookie(SESSION_COOKIE, "m") }.bodyAsText(), path)
    }
    // Nobody who may not see it got the gateway asked
    assertTrue(asked.isEmpty(), "$asked")
  }

  @Test
  fun `a member gets the pack's own logic of a slot, by its checks, with the map it shows`() = test {
    val response = client.get("/api/sessions/brave-otter/player/1/pack/logic") { cookie(SESSION_COOKIE, "a") }
    assertEquals(HttpStatusCode.OK, response.status)
    assertEquals("no-store", response.headers[HttpHeaders.CacheControl])
    assertEquals(
      PackLogic(PackLogicStatus.RUNNING, mapOf("Bucket" to PackLevel.REACHABLE, "Chest" to PackLevel.SEQUENCE_BREAK), listOf("Chest"), "Cave", 77),
      ApiJson.decodeFromString(PackLogic.serializer(), response.bodyAsText()),
    )
    assertEquals(listOf("brave-otter/1"), asked)
    // Asked again at once: the same answer, no new call
    client.get("/api/sessions/brave-otter/player/1/pack/logic") { cookie(SESSION_COOKIE, "a") }
    assertEquals(1, asked.size)
    // A finished session's slot: no game server, nothing asked; no pack, no slot
    val finished = client.get("/api/sessions/brave-otter/player/4/pack/logic") { cookie(SESSION_COOKIE, "a") }
    assertEquals(PackLogic(PackLogicStatus.SERVER_NOT_RUNNING), ApiJson.decodeFromString(PackLogic.serializer(), finished.bodyAsText()))
    assertEquals(1, asked.size)
    val none = client.get("/api/sessions/brave-otter/player/2/pack/logic") { cookie(SESSION_COOKIE, "a") }
    assertEquals(HttpStatusCode.NotFound, none.status)
    assertTrue("NO_TRACKER_PACK" in none.bodyAsText(), none.bodyAsText())
    assertEquals(HttpStatusCode.NotFound, client.get("/api/sessions/brave-otter/player/9/pack/logic") { cookie(SESSION_COOKIE, "a") }.status)
    assertEquals(HttpStatusCode.BadRequest, client.get("/api/sessions/brave-otter/player/x/pack/logic") { cookie(SESSION_COOKIE, "a") }.status)
    assertEquals(1, asked.size)
  }

  @Test
  fun `a slot still locked has its map but not the pack's logic, and no PopTracker is asked for it`() = test {
    assertEquals(HttpStatusCode.OK, client.get("/api/sessions/brave-otter/player/5/pack") { cookie(SESSION_COOKIE, "a") }.status)
    val response = client.get("/api/sessions/brave-otter/player/5/pack/logic") { cookie(SESSION_COOKIE, "a") }
    assertEquals(HttpStatusCode.OK, response.status)
    assertEquals(PackLogic(PackLogicStatus.SLOT_LOCKED), ApiJson.decodeFromString(PackLogic.serializer(), response.bodyAsText()))
    assertTrue(asked.isEmpty(), "$asked")
  }

  @Test
  fun `a pack's file is read again once the gateway wrote it anew`() = test {
    assertEquals(HttpStatusCode.OK, client.get("/api/sessions/brave-otter/player/1/pack") { cookie(SESSION_COOKIE, "a") }.status)
    val file = packs.resolve(meadow.id).resolve("pack.json")
    val before = file.getLastModifiedTime()
    write(meadow.copy(inUse = false))
    file.setLastModifiedTime(FileTime.fromMillis(before.toMillis() + 2_000))
    assertEquals(HttpStatusCode.NotFound, client.get("/api/sessions/brave-otter/player/1/pack") { cookie(SESSION_COOKIE, "a") }.status)
  }
}
