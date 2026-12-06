package net.eratiem.randogeddon.server.config

import io.ktor.client.request.cookie
import io.ktor.client.request.get
import io.ktor.client.statement.HttpResponse
import io.ktor.client.statement.bodyAsText
import io.ktor.http.HttpStatusCode
import io.ktor.http.encodeURLParameter
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.install
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.response.respond
import io.ktor.server.routing.get
import io.ktor.server.routing.route
import io.ktor.server.routing.routing
import io.ktor.server.testing.ApplicationTestBuilder
import io.ktor.server.testing.testApplication
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.uuid.Uuid
import net.eratiem.randogeddon.database.User
import net.eratiem.randogeddon.server.account.LoginCheck
import net.eratiem.randogeddon.server.state.blockedAnswer
import net.eratiem.randogeddon.server.state.blockedItemFound
import net.eratiem.randogeddon.server.state.blockedSession
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.BlockedCheck
import net.eratiem.randogeddon.shared.BlockedItem
import net.eratiem.randogeddon.shared.BlockedItemFound
import net.eratiem.randogeddon.shared.BlockedItemNames
import net.eratiem.randogeddon.shared.BlockedItemRequest
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedRequest
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.SessionRole

/** What blocks a check: who may look it up, the chain by names, and when the session's logic can't say. */
class BlockedRoutesTest {
  private val player = User(Uuid.random(), "alice", "hash")
  private val manager = User(Uuid.random(), "Manager", "hash")
  private val support = User(Uuid.random(), "Support", "hash")
  private val watcher = User(Uuid.random(), "Watcher", "hash")
  private val admin = User(Uuid.random(), "Admin", "hash", administrator = true, twoFactor = true)
  private val mallory = User(Uuid.random(), "Mallory", "hash")

  private val users = mapOf("p" to player, "m" to manager, "s" to support, "w" to watcher, "x" to admin, "o" to mallory)
  private val roles = mapOf(
    player.id to SessionRole.PLAYER, manager.id to SessionRole.MANAGER, support.id to SessionRole.SUPPORT,
    watcher.id to SessionRole.WATCHER,
  )

  private val check = object : LoginCheck {
    override suspend fun userOf(token: String) = users[token]
    override fun maySee(user: User, id: String) = id in setOf("brave-otter", "quiet-heron") && (user.administrator || user.id in roles)
    override fun roleIn(user: User, id: String) = roles[user.id]
  }

  private val state = blockedSession()

  /** Whether the session's logic runs, and what it answers. */
  private var running = true
  private var answer: BlockedCheck? = blockedAnswer

  /** What the logic answers about an item. */
  private var itemAnswer: BlockedItemFound? = blockedItemFound

  /** The questions the logic was asked, about checks and about items. */
  private val asked = mutableListOf<BlockedRequest>()
  private val askedItems = mutableListOf<BlockedItemRequest>()

  /** brave-otter runs, quiet-heron is finished; any other session isn't there. */
  private fun checksOf(id: String): BlockedChecks? = if (id !in setOf("brave-otter", "quiet-heron")) null else object : BlockedChecks {
    override val finished = id == "quiet-heron"
    override suspend fun logicRunning() = running
    override suspend fun question(slot: Int, location: String) = state.blockedQuestion(slot, location)
    override suspend fun ask(request: BlockedRequest) = answer.also { asked += request }
    override suspend fun named(answer: BlockedCheck, checks: Boolean) = state.blockedStep(answer, checks)
    override suspend fun itemNames(slot: Int) = state.blockedItemNames(slot)
    override suspend fun itemQuestion(slot: Int, item: String) = state.blockedItemQuestion(slot, item)
    override suspend fun askItem(request: BlockedItemRequest) = itemAnswer.also { askedItems += request }
    override suspend fun namedItem(slot: Int, found: BlockedItemFound, checks: Boolean) = state.blockedItemStep(slot, found, checks)
  }

  /** As the tracker wires it: under the managers' routes, with a route of theirs beside it. */
  private fun test(block: suspend ApplicationTestBuilder.() -> Unit) = testApplication {
    install(ContentNegotiation) { json(ApiJson) }
    routing {
      route("/api") {
        install(RequireLogin) { logins = check }
        route("/sessions/{id}/manage") {
          install(RequireSessionRole) {
            logins = check
            roles = setOf(SessionRole.MANAGER)
          }
          get { call.respond(HttpStatusCode.NoContent) }
          blockedRoute(check) { checksOf(parameters["id"].orEmpty()) }
        }
      }
    }
    block()
  }

  private suspend fun ApplicationTestBuilder.blocked(
    who: String,
    slot: Any = 1,
    location: String = "Boss",
    checks: Boolean? = null,
    id: String = "brave-otter",
  ): HttpResponse {
    val names = checks?.let { "&checks=$it" }.orEmpty()
    return client.get("/api/sessions/$id/manage/blocked?slot=$slot&location=${location.encodeURLParameter()}$names") {
      cookie(SESSION_COOKIE, who)
    }
  }

  private suspend fun HttpResponse.step(): BlockedStep = ApiJson.decodeFromString(BlockedStep.serializer(), bodyAsText())

  private suspend fun ApplicationTestBuilder.item(
    who: String,
    slot: Any = 1,
    item: String = "Rope",
    checks: Boolean? = null,
    id: String = "brave-otter",
  ): HttpResponse {
    val names = checks?.let { "&checks=$it" }.orEmpty()
    return client.get("/api/sessions/$id/manage/blocked/item?slot=$slot&item=${item.encodeURLParameter()}$names") {
      cookie(SESSION_COOKIE, who)
    }
  }

  private suspend fun ApplicationTestBuilder.items(who: String, slot: Any = 1, id: String = "brave-otter"): HttpResponse =
    client.get("/api/sessions/$id/manage/blocked/items?slot=$slot") { cookie(SESSION_COOKIE, who) }

  private suspend fun HttpResponse.itemStep(): BlockedItemStep = ApiJson.decodeFromString(BlockedItemStep.serializer(), bodyAsText())

  private suspend fun HttpResponse.names(): BlockedItemNames = ApiJson.decodeFromString(BlockedItemNames.serializer(), bodyAsText())

  @Test
  fun `a Session-Manager, support and an Administrator may look it up, a player and a watcher not`() = test {
    for (who in listOf("m", "s", "x")) {
      val response = blocked(who)
      assertEquals(HttpStatusCode.OK, response.status, "$who: ${response.bodyAsText()}")
      assertEquals("Boss", response.step().location)
    }
    for (who in listOf("p", "w")) {
      val response = blocked(who)
      assertEquals(HttpStatusCode.Forbidden, response.status, who)
      assertTrue("ONLY_ROLES" in response.bodyAsText(), response.bodyAsText())
    }
    assertEquals(HttpStatusCode.Forbidden, blocked("o").status)
    assertEquals(HttpStatusCode.Unauthorized, client.get("/api/sessions/brave-otter/manage/blocked?slot=1&location=Boss").status)
    // Only the three lookups that passed asked the logic, each about every slot and the keys found
    assertEquals(3, asked.size)
    assertEquals(listOf(1, 2, 3), asked.first().slots.map { it.slot })
    assertEquals(12L to 1, asked.first().location to asked.first().slot)
    assertEquals(4, asked.first().locks?.slot)
    // The guard of the managers' routes beside it stays theirs
    assertEquals(HttpStatusCode.Forbidden, client.get("/api/sessions/brave-otter/manage") { cookie(SESSION_COOKIE, "s") }.status)
    assertEquals(HttpStatusCode.NoContent, client.get("/api/sessions/brave-otter/manage") { cookie(SESSION_COOKIE, "m") }.status)
  }

  @Test
  fun `the chain names the slots and items, the checks only with the tick, a key by the world it opens`() = test {
    val plain = blocked("s").step()
    assertEquals("Alice-HK" to "Boss", plain.slotName to plain.location)
    val rope = plain.needs.single()
    assertEquals("Rope" to "Alice-HK", rope.item to rope.playerName)
    val carol = rope.at.single()
    assertEquals("Carol" to null, carol.slotName to carol.location)
    val key = carol.needs.single()
    // The lock slot's key, named by the world it opens; the lock slot as the dashboard names it
    assertEquals("Key to Carol" to "Locks", key.item to key.playerName)
    assertEquals("Alice-HK" to null, key.at.single().slotName to key.at.single().location)
    assertEquals(plain, blocked("s", checks = false).step())

    val named = blocked("m", checks = true).step()
    assertEquals("Chest A", named.needs.single().at.single().location)
    assertEquals("Chest B", named.needs.single().at.single().needs.single().at.single().location)
  }

  @Test
  fun `no logic is a 409, as is no answer and a finished session`() = test {
    running = false
    val off = blocked("m")
    assertEquals(HttpStatusCode.Conflict, off.status)
    assertTrue("LOGIC_NOT_RUNNING" in off.bodyAsText(), off.bodyAsText())
    assertTrue(asked.isEmpty())
    running = true
    answer = null
    val none = blocked("s")
    assertEquals(HttpStatusCode.Conflict, none.status)
    assertTrue("LOGIC_NO_ANSWER" in none.bodyAsText(), none.bodyAsText())
    val finished = blocked("x", id = "quiet-heron")
    assertEquals(HttpStatusCode.Conflict, finished.status)
    assertTrue("SESSION_FINISHED" in finished.bodyAsText(), finished.bodyAsText())
  }

  @Test
  fun `an unknown session, slot or check is a 404`() = test {
    assertEquals(HttpStatusCode.NotFound, blocked("x", id = "lost-lantern").status)
    for (slot in listOf<Any>(9, 4, "x")) {
      val response = blocked("m", slot = slot)
      assertEquals(HttpStatusCode.NotFound, response.status, "$slot")
      assertTrue("NO_SLOT" in response.bodyAsText(), response.bodyAsText())
    }
    val attic = blocked("m", location = "Attic")
    assertEquals(HttpStatusCode.NotFound, attic.status)
    assertTrue("NOT_A_LOCATION" in attic.bodyAsText(), attic.bodyAsText())
    // A name with a space, encoded as the web app sends it
    assertEquals(HttpStatusCode.OK, blocked("m", location = "Chest B").status)
    assertEquals(11L, asked.single().location)
  }

  @Test
  fun `a Session-Manager, support and an Administrator may look up where an item lies and the items' names, a player and a watcher not`() = test {
    for (who in listOf("m", "s", "x")) {
      val response = item(who)
      assertEquals(HttpStatusCode.OK, response.status, "$who: ${response.bodyAsText()}")
      assertEquals("Rope", response.itemStep().need.item)
      val names = items(who)
      assertEquals(HttpStatusCode.OK, names.status, "$who: ${names.bodyAsText()}")
      assertEquals(listOf("arrow", "Lamp", "Rope", "Sword"), names.names().items)
    }
    for (who in listOf("p", "w")) {
      for (response in listOf(item(who), items(who))) {
        assertEquals(HttpStatusCode.Forbidden, response.status, who)
        assertTrue("ONLY_ROLES" in response.bodyAsText(), response.bodyAsText())
      }
    }
    assertEquals(HttpStatusCode.Forbidden, item("o").status)
    assertEquals(HttpStatusCode.Forbidden, items("o").status)
    assertEquals(HttpStatusCode.Unauthorized, client.get("/api/sessions/brave-otter/manage/blocked/item?slot=1&item=Rope").status)
    assertEquals(HttpStatusCode.Unauthorized, client.get("/api/sessions/brave-otter/manage/blocked/items?slot=1").status)
    // Only the three lookups of an item asked the logic, each about every slot and the keys found; the names didn't
    assertEquals(3, askedItems.size)
    assertTrue(asked.isEmpty())
    assertEquals(listOf(1, 2, 3), askedItems.first().slots.map { it.slot })
    assertEquals(102L to 1, askedItems.first().item to askedItems.first().slot)
    assertEquals(4, askedItems.first().locks?.slot)
  }

  @Test
  fun `where an item lies names its slot and the checks only with the tick, with how many copies the seed has`() = test {
    val plain = item("s").itemStep()
    assertEquals(Triple(1, "Alice-HK", "APQuest"), Triple(plain.slot, plain.slotName, plain.game))
    assertEquals(2, plain.placed)
    assertEquals("Rope" to "Alice-HK", plain.need.item to plain.need.playerName)
    assertEquals(1, plain.need.copies)
    val carol = plain.need.at.single()
    // No check is the one asked about: none is named without the tick
    assertEquals("Carol" to null, carol.slotName to carol.location)
    val key = carol.needs.single()
    assertEquals("Key to Carol" to "Locks", key.item to key.playerName)
    assertEquals("Alice-HK" to null, key.at.single().slotName to key.at.single().location)
    assertEquals(plain, item("s", checks = false).itemStep())

    val named = item("m", checks = true).itemStep()
    assertEquals("Chest A", named.need.at.single().location)
    assertEquals("Chest B", named.need.at.single().needs.single().at.single().location)
    // An item the seed hasn't for the slot: nothing to follow, passed on as the logic says
    itemAnswer = BlockedItemFound(BlockedItem(103, 1))
    val none = item("x", item = "arrow").itemStep()
    assertEquals(0 to emptyList(), none.placed to none.need.at)
    assertEquals("arrow", none.need.item)
  }

  @Test
  fun `no logic is a 409 for an item, as is no answer and a finished session, the names need no logic`() = test {
    running = false
    val off = item("m")
    assertEquals(HttpStatusCode.Conflict, off.status)
    assertTrue("LOGIC_NOT_RUNNING" in off.bodyAsText(), off.bodyAsText())
    assertTrue(askedItems.isEmpty())
    assertEquals(HttpStatusCode.OK, items("m").status)
    running = true
    itemAnswer = null
    val none = item("s")
    assertEquals(HttpStatusCode.Conflict, none.status)
    assertTrue("LOGIC_NO_ANSWER" in none.bodyAsText(), none.bodyAsText())
    for (finished in listOf(item("x", id = "quiet-heron"), items("x", id = "quiet-heron"))) {
      assertEquals(HttpStatusCode.Conflict, finished.status)
      assertTrue("SESSION_FINISHED" in finished.bodyAsText(), finished.bodyAsText())
    }
  }

  @Test
  fun `an unknown session, slot or item is a 404 for an item and the names, a lock slot too`() = test {
    assertEquals(HttpStatusCode.NotFound, item("x", id = "lost-lantern").status)
    assertEquals(HttpStatusCode.NotFound, items("x", id = "lost-lantern").status)
    for (slot in listOf<Any>(9, 4, "x")) {
      for (response in listOf(item("m", slot = slot), items("m", slot = slot))) {
        assertEquals(HttpStatusCode.NotFound, response.status, "$slot")
        assertTrue("NO_SLOT" in response.bodyAsText(), response.bodyAsText())
      }
    }
    for (name in listOf("Kite", "rope", "")) {
      val response = item("m", item = name)
      assertEquals(HttpStatusCode.NotFound, response.status, name)
      assertTrue("NOT_AN_ITEM" in response.bodyAsText(), response.bodyAsText())
    }
    assertTrue(askedItems.isEmpty())
    // An item of the slot's game: the logic is asked about its ID
    itemAnswer = BlockedItemFound(BlockedItem(101, 1))
    assertEquals(HttpStatusCode.OK, item("m", item = "Lamp").status)
    assertEquals(101L, askedItems.single().item)
  }
}
