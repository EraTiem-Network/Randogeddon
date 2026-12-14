package net.eratiem.randogeddon.server.config

import io.ktor.client.request.cookie
import io.ktor.client.request.get
import io.ktor.client.statement.bodyAsText
import io.ktor.http.HttpStatusCode
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.install
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.routing.route
import io.ktor.server.routing.routing
import io.ktor.server.testing.ApplicationTestBuilder
import io.ktor.server.testing.testApplication
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.uuid.Uuid
import net.eratiem.randogeddon.database.User
import net.eratiem.randogeddon.server.account.LoginCheck
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.CheckRange
import net.eratiem.randogeddon.shared.EventRange
import net.eratiem.randogeddon.shared.EventType
import net.eratiem.randogeddon.shared.FeedEvent
import net.eratiem.randogeddon.shared.ItemFlags
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.ReceivedItemRange
import net.eratiem.randogeddon.shared.ReceivedItemView
import net.eratiem.randogeddon.shared.SentItemRange
import net.eratiem.randogeddon.shared.SentItemView
import net.eratiem.randogeddon.shared.SessionRole

/** The long lists by ranges: filtered as a whole, answered from `from` on with the total, for members only. */
class RangeRoutesTest {
  private val alice = User(Uuid.random(), "alice", "hash")
  private val mallory = User(Uuid.random(), "Mallory", "hash")

  private val check = object : LoginCheck {
    override suspend fun userOf(token: String) = mapOf("a" to alice, "m" to mallory)[token]
    override fun maySee(user: User, id: String) = roleIn(user, id) != null
    override fun roleIn(user: User, id: String) = SessionRole.PLAYER.takeIf { id == "brave-otter" && user.id == alice.id }
  }

  /** 450 events, oldest first: items of slot 1 (every third progression), chat of slot 2 now and then. */
  private val events = (1L..450L).map { id ->
    if (id % 10 == 0L) FeedEvent(id, id, EventType.CHAT, slot = 2, message = "line $id")
    else FeedEvent(id, id, EventType.ITEM, sender = 1, receiver = 1, flags = if (id % 3 == 0L) ItemFlags.PROGRESSION else 0)
  }

  private val detail = PlayerDetail(
    1, "Alice", "Meadow Quest",
    items = (1..120).map { ReceivedItemView("Item $it", "Bob", "Spot $it", 0) },
    missing = (1..300).map { "Check $it" },
    checked = 0, total = 300,
    availableLocations = listOf("Check 2", "Check 5", "Check 7"),
    sentItems = (1..30).map { SentItemView("Gift $it", "Bob", "Check $it", 0) },
  )

  private fun test(block: suspend ApplicationTestBuilder.() -> Unit) = testApplication {
    install(ContentNegotiation) { json(ApiJson) }
    routing {
      route("/api") {
        install(RequireLogin) { logins = check }
        route("/sessions/{id}") {
          install(RequireSessionMember) { logins = check }
          rangeRoutes(events = { events }, detail = { slot -> detail.takeIf { slot == 1 } })
        }
      }
    }
    block()
  }

  private suspend fun ApplicationTestBuilder.events(query: String): EventRange =
    ApiJson.decodeFromString(EventRange.serializer(), client.get("/api/sessions/brave-otter/events?$query") { cookie(SESSION_COOKIE, "a") }.bodyAsText())

  @Test
  fun `the events come newest first, a range at a time, with the total`() = test {
    val first = events("from=0&count=50")
    assertEquals(450, first.total)
    assertEquals(0, first.from)
    assertEquals((450L downTo 401L).toList(), first.events.map { it.id })
    val later = events("from=400&count=100")
    assertEquals(400, later.from)
    assertEquals((50L downTo 1L).toList(), later.events.map { it.id })
    // Past the end: none; too many: the most at once
    assertEquals(emptyList(), events("from=9999").events)
    assertEquals(450, events("from=9999").from)
    assertEquals(EventRange.MAX, events("count=100000").events.size)
  }

  @Test
  fun `the events are filtered as a whole before the range`() = test {
    val chat = events("slots=2&from=40&count=10")
    assertEquals(45, chat.total)
    assertEquals(listOf(50L, 40L, 30L, 20L, 10L), chat.events.map { it.id })
    assertEquals(150 - 15, events("kind=progression").total)
    assertEquals(1, events("q=line%20450").total)
    assertEquals(450, events("slots=1,2").total)
  }

  @Test
  fun `a slot's checks and items by ranges, searched as a whole`() = test {
    suspend fun body(path: String) = client.get("/api/sessions/brave-otter/player/$path") { cookie(SESSION_COOKIE, "a") }.bodyAsText()
    val available = ApiJson.decodeFromString(CheckRange.serializer(), body("1/checks?list=available"))
    assertEquals(CheckRange(3, 0, listOf("Check 2", "Check 5", "Check 7")), available)
    val missing = ApiJson.decodeFromString(CheckRange.serializer(), body("1/checks?list=missing&from=290&count=50"))
    assertEquals(297, missing.total)
    assertEquals((294..300).map { "Check $it" }, missing.checks)
    val searched = ApiJson.decodeFromString(CheckRange.serializer(), body("1/checks?list=missing&q=check%2029"))
    // Check 29 and 290–299
    assertEquals(11, searched.total)
    val received = ApiJson.decodeFromString(ReceivedItemRange.serializer(), body("1/items?list=received&count=2"))
    assertEquals(120, received.total)
    assertEquals(listOf("Item 120", "Item 119"), received.items.map { it.item })
    val sent = ApiJson.decodeFromString(SentItemRange.serializer(), body("1/items?list=sent&q=gift%203"))
    assertEquals(listOf("Gift 3", "Gift 30"), sent.items.map { it.item })
  }

  @Test
  fun `a wrong list or slot is refused, and only members get ranges`() = test {
    suspend fun status(path: String, who: String = "a") = client.get("/api/sessions/brave-otter/$path") { cookie(SESSION_COOKIE, who) }.status
    assertEquals(HttpStatusCode.BadRequest, status("player/1/checks?list=other"))
    assertEquals(HttpStatusCode.BadRequest, status("player/1/items"))
    assertEquals(HttpStatusCode.BadRequest, status("player/x/checks?list=missing"))
    assertEquals(HttpStatusCode.NotFound, status("player/9/checks?list=missing"))
    assertEquals(HttpStatusCode.Forbidden, status("events", "m"))
    assertEquals(HttpStatusCode.Forbidden, status("player/1/items?list=sent", "m"))
  }
}
