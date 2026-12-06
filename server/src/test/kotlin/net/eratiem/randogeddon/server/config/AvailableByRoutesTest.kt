package net.eratiem.randogeddon.server.config

import io.ktor.client.request.cookie
import io.ktor.client.request.put
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.HttpStatusCode
import io.ktor.http.contentType
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.install
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.routing.route
import io.ktor.server.routing.routing
import io.ktor.server.testing.ApplicationTestBuilder
import io.ktor.server.testing.testApplication
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.uuid.Uuid
import net.eratiem.randogeddon.database.User
import net.eratiem.randogeddon.server.account.LoginCheck
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AvailableBy
import net.eratiem.randogeddon.shared.AvailableByChoice
import net.eratiem.randogeddon.shared.SessionRole

/** The slot's choice of the logic that counts its available checks: who may set it, and when. */
class AvailableByRoutesTest {
  private val alice = User(Uuid.random(), "alice", "hash")
  private val bob = User(Uuid.random(), "bob", "hash")
  private val manager = User(Uuid.random(), "Manager", "hash")
  private val support = User(Uuid.random(), "Support", "hash")
  private val watcher = User(Uuid.random(), "Watcher", "hash")
  private val admin = User(Uuid.random(), "Admin", "hash", administrator = true, twoFactor = true)
  private val mallory = User(Uuid.random(), "Mallory", "hash")

  private val users = mapOf("a" to alice, "b" to bob, "m" to manager, "s" to support, "w" to watcher, "x" to admin, "o" to mallory)
  private val roles = mapOf(
    alice.id to SessionRole.PLAYER, bob.id to SessionRole.PLAYER, manager.id to SessionRole.MANAGER,
    support.id to SessionRole.SUPPORT, watcher.id to SessionRole.WATCHER,
  )

  /**
   * Alice plays Alice-Meadow, Alice-Second and the slot open to all, Bob Bob-Lantern and that one; Mallory has no part
   * in it.
   */
  private val played = mapOf(
    alice.id to listOf("Alice-Meadow", "Alice-Second", "Together"),
    bob.id to listOf("Bob-Lantern", "Together"),
  )

  private val check = object : LoginCheck {
    override suspend fun userOf(token: String) = users[token]
    override fun maySee(user: User, id: String) = id in setOf("brave-otter", "quiet-heron") && (user.administrator || user.id in roles)
    override fun roleIn(user: User, id: String) = roles[user.id]
  }

  /** The slots by number: their names, and whether both logics know their counts. */
  private val slots = mapOf(
    1 to ("Alice-Meadow" to true), 2 to ("Bob-Lantern" to true), 3 to ("Together" to true),
    4 to ("Alice-Second" to false),
  )

  /** What was chosen, by slot. */
  private val chosen = mutableMapOf<Int, AvailableBy>()

  /** brave-otter runs, quiet-heron is finished. */
  private fun choicesOf(id: String) = object : SlotChoices {
    override val finished = id == "quiet-heron"

    override suspend fun mayChoose(user: User, slot: Int): Boolean? =
      slots[slot]?.first?.let { mayChooseAvailableBy(user.administrator, roles[user.id], played[user.id].orEmpty(), it) }

    override suspend fun choose(slot: Int, by: AvailableBy): Boolean? {
      if (slots[slot]?.second != true) return null
      val before = chosen[slot] ?: AvailableBy.PACK
      chosen[slot] = by
      return before != by
    }
  }

  private fun test(block: suspend ApplicationTestBuilder.() -> Unit) = testApplication {
    install(ContentNegotiation) { json(ApiJson) }
    routing {
      route("/api") {
        install(RequireLogin) { logins = check }
        route("/sessions/{id}") {
          install(RequireSessionMember) { logins = check }
          availableByRoute { choicesOf(parameters["id"].orEmpty()) }
        }
      }
    }
    block()
  }

  private suspend fun ApplicationTestBuilder.choose(who: String, slot: Any, by: String = "OURS", id: String = "brave-otter") =
    client.put("/api/sessions/$id/player/$slot/available-by") {
      cookie(SESSION_COOKIE, who)
      contentType(ContentType.Application.Json)
      setBody("""{"by":"$by"}""")
    }

  @Test
  fun `who plays the slot, a Session-Manager and an Administrator may choose`() = test {
    assertEquals(HttpStatusCode.NoContent, choose("a", 1).status)
    assertEquals(AvailableBy.OURS, chosen[1])
    assertEquals(HttpStatusCode.NoContent, choose("m", 1, "PACK").status)
    assertEquals(AvailableBy.PACK, chosen[1])
    assertEquals(HttpStatusCode.NoContent, choose("x", 2).status)
    assertEquals(AvailableBy.OURS, chosen[2])
    // The slot open to all: each of its players
    assertEquals(HttpStatusCode.NoContent, choose("b", 3).status)
    assertEquals(HttpStatusCode.NoContent, choose("a", 3, "PACK").status)
    assertEquals(AvailableBy.PACK, chosen[3])
    // The same again: fine, nothing changes
    assertEquals(HttpStatusCode.NoContent, choose("a", 3, "PACK").status)
  }

  @Test
  fun `another player, support and watchers may not choose, nor anyone without a part in the session`() = test {
    for (who in listOf("b", "s", "w")) {
      val response = choose(who, 1)
      assertEquals(HttpStatusCode.Forbidden, response.status, who)
      assertTrue("NOT_POSSIBLE" in response.bodyAsText(), response.bodyAsText())
    }
    assertEquals(HttpStatusCode.Forbidden, choose("o", 1).status)
    assertEquals(HttpStatusCode.Unauthorized, client.put("/api/sessions/brave-otter/player/1/available-by").status)
    assertTrue(chosen.isEmpty(), "$chosen")
  }

  @Test
  fun `a slot without both counts, a finished session, no such slot and a wrong body are refused`() = test {
    // Both logics don't know its count: nothing to choose
    val notBoth = choose("a", 4)
    assertEquals(HttpStatusCode.Conflict, notBoth.status)
    assertTrue("NOT_POSSIBLE" in notBoth.bodyAsText(), notBoth.bodyAsText())
    // A finished session's settings stay, also for an Administrator
    val finished = choose("x", 1, id = "quiet-heron")
    assertEquals(HttpStatusCode.Conflict, finished.status)
    assertTrue("SESSION_FINISHED" in finished.bodyAsText(), finished.bodyAsText())
    assertEquals(HttpStatusCode.NotFound, choose("a", 9).status)
    assertEquals(HttpStatusCode.BadRequest, choose("a", "x").status)
    assertEquals(HttpStatusCode.BadRequest, choose("a", 1, "THEIRS").status)
    // A body that isn't the choice, from who may choose
    val empty = client.put("/api/sessions/brave-otter/player/1/available-by") {
      cookie(SESSION_COOKIE, "a")
      contentType(ContentType.Application.Json)
      setBody("{}")
    }
    assertEquals(HttpStatusCode.BadRequest, empty.status)
    assertFalse(1 in chosen)
  }

  @Test
  fun `the rule names the slot's players, Session-Managers and Administrators only`() {
    assertTrue(mayChooseAvailableBy(false, SessionRole.PLAYER, listOf("Alice-Meadow"), "Alice-Meadow"))
    assertFalse(mayChooseAvailableBy(false, SessionRole.PLAYER, listOf("Alice-Meadow"), "Bob-Lantern"))
    assertTrue(mayChooseAvailableBy(false, SessionRole.MANAGER, emptyList(), "Bob-Lantern"))
    assertTrue(mayChooseAvailableBy(true, null, emptyList(), "Bob-Lantern"))
    assertFalse(mayChooseAvailableBy(false, SessionRole.SUPPORT, emptyList(), "Bob-Lantern"))
    assertFalse(mayChooseAvailableBy(false, SessionRole.WATCHER, emptyList(), "Bob-Lantern"))
    assertFalse(mayChooseAvailableBy(false, null, emptyList(), "Bob-Lantern"))
    // The body as the web app sends it
    assertEquals("""{"by":"OURS"}""", ApiJson.encodeToString(AvailableByChoice.serializer(), AvailableByChoice(AvailableBy.OURS)))
  }
}
