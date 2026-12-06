package net.eratiem.randogeddon.gateway

import io.ktor.client.HttpClient
import io.ktor.client.engine.cio.CIO
import io.ktor.server.application.install
import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import io.ktor.server.request.path
import io.ktor.server.routing.routing
import io.ktor.server.websocket.WebSockets
import io.ktor.server.websocket.webSocket
import io.ktor.websocket.Frame
import io.ktor.websocket.readText
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import net.eratiem.randogeddon.database.SessionEventStore
import net.eratiem.randogeddon.shared.OWN_CONNECTION_PATH
import java.net.URI
import java.nio.file.Files
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.io.path.writeText
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.seconds
import io.ktor.client.plugins.websocket.WebSockets as ClientWebSockets

class SessionEventsTest {
  private fun packet(text: String) = Json.parseToJsonElement(text) as JsonObject

  @Test
  fun `a chat line is kept cut`() {
    val long = "A".repeat(CLIENT_FRAME_LIMIT)
    val chat = packet("""{"cmd":"PrintJSON","data":[{"text":"Alice: $long"}],"type":"Chat","team":0,"slot":1,"message":"$long"}""")
    assertTrue(kept(chat))
    val stored = keptForm(chat)
    assertEquals(KEPT_TEXT, stored["message"]!!.jsonPrimitive.content.length)
    assertEquals("Alice: " + "A".repeat(KEPT_TEXT - 7), stored["data"]!!.jsonArray.single().jsonObject["text"]!!.jsonPrimitive.content)
    assertEquals("1", stored["slot"]!!.jsonPrimitive.content)
    assertEquals("Chat", stored["type"]!!.jsonPrimitive.content)
    assertTrue(stored.toString().length < 3 * KEPT_TEXT)
    // A real one as it is
    val short = packet("""{"cmd":"PrintJSON","data":[{"text":"Alice: gg"}],"type":"Chat","team":0,"slot":1,"message":"gg"}""")
    assertEquals(short, keptForm(short))
  }

  @Test
  fun `a link's Bounced keeps what the tracker reads, cut`() {
    val death = packet(
      """{"cmd":"Bounced","tags":["DeathLink"],"data":{"time":1763577600.25,"source":"Alice","cause":"Alice fell"}}""",
    )
    assertEquals(death, keptForm(death))
    val junk = "x".repeat(CLIENT_FRAME_LIMIT)
    val flood = packet(
      """{"cmd":"Bounced","games":["$junk"],"tags":["DeathLink","$junk"],"slots":[1],""" +
        """"data":{"time":1,"source":"Alice","cause":"$junk","extra":"$junk","trap_name":7}}""",
    )
    assertTrue(kept(flood))
    val stored = keptForm(flood)
    assertEquals(
      packet("""{"cmd":"Bounced","tags":["DeathLink"],"data":{"time":1,"source":"Alice","cause":"${junk.take(KEPT_TEXT)}","trap_name":7}}"""),
      stored,
    )
  }

  @Test
  fun `what MultiServer makes itself is kept as it is`() {
    val send = packet(
      """{"cmd":"PrintJSON","type":"ItemSend","receiving":2,"item":{"item":1,"location":2,"player":1,"flags":1},""" +
        """"data":[{"text":"${"y".repeat(5000)}"}]}""",
    )
    assertEquals(send, keptForm(send))
  }

  @Test
  fun `a game server's stop is written before the shutdown goes on, and the start's stops directly`() = runBlocking {
    // A database that takes its time
    val rows = CopyOnWriteArrayList<String>()
    val scope = CoroutineScope(SupervisorJob())
    val http = HttpClient(CIO)
    try {
      val events = SessionEvents({ id, _, kind, _ -> delay(200); rows += "$id $kind" }, http, scope)
      // No room.json: the listener has no slot to connect as and only tries again, nothing is reached
      events.started("brave-otter", 1, RoomJson(Files.createTempDirectory("room").resolve("room.json")))
      events.ended("brave-otter")
      events.flush()
      assertEquals(listOf("brave-otter ${SessionEventStore.STOP}"), rows.toList())
      // Nothing left to wait for; a stop at the gateway's start is written when it returns
      events.flush()
      events.stopped("quiet-fox")
      assertEquals(listOf("brave-otter ${SessionEventStore.STOP}", "quiet-fox ${SessionEventStore.STOP}"), rows.toList())
    } finally {
      scope.cancel()
      http.close()
    }
  }

  @Test
  fun `the start's stops skip a folder whose session is gone, and are all tried when the database doesn't answer`() =
    runBlocking<Unit> {
      val rows = CopyOnWriteArrayList<String>()
      val scope = CoroutineScope(SupervisorJob())
      val http = HttpClient(CIO)
      try {
        val events = SessionEvents({ id, _, kind, _ -> rows += "$id $kind" }, http, scope)
        events.stoppedAll(listOf("brave-otter", "gone-heron", "quiet-fox")) { setOf("brave-otter", "quiet-fox") }
        assertEquals(listOf("brave-otter ${SessionEventStore.STOP}", "quiet-fox ${SessionEventStore.STOP}"), rows.toList())
        rows.clear()
        events.stoppedAll(listOf("brave-otter", "gone-heron")) { error("connection refused") }
        assertEquals(listOf("brave-otter ${SessionEventStore.STOP}", "gone-heron ${SessionEventStore.STOP}"), rows.toList())
      } finally {
        scope.cancel()
        http.close()
      }
    }

  @Test
  fun `the listener connects on the path of Randogeddon's own connections, which MultiServer doesn't announce`() =
    runBlocking<Unit> {
      // A stand-in MultiServer that lets everyone in and notes the path each connection asked for
      val paths = CopyOnWriteArrayList<String>()
      val multiServer = embeddedServer(Netty, port = 0) {
        install(WebSockets)
        routing {
          webSocket("/{path...}") {
            paths += call.request.path()
            send(Frame.Text("""[{"cmd":"RoomInfo"}]"""))
            for (frame in incoming) {
              if (frame is Frame.Text && "\"Connect\"" in frame.readText()) send(Frame.Text("""[{"cmd":"Connected"}]"""))
            }
          }
        }
      }.start()
      val scope = CoroutineScope(SupervisorJob())
      val http = HttpClient(CIO) { install(ClientWebSockets) }
      try {
        val room = Files.createTempDirectory("room").resolve("room.json")
        room.writeText(
          """{"seed_name": "111", "slots": [{"slot": 1, "name": "Alice", "game": "Meadow Quest", "type": 1}]}""",
        )
        val events = SessionEvents({ _, _, _, _ -> }, http, scope)
        events.started("brave-otter", multiServer.engine.resolvedConnectors().first().port, RoomJson(room))
        withTimeout(10.seconds) { while (paths.isEmpty()) delay(20) }
        assertEquals(listOf(OWN_CONNECTION_PATH), paths.toList())
        events.ended("brave-otter")
        events.flush()
      } finally {
        scope.cancel()
        http.close()
        multiServer.stop(100, 500)
      }
    }

  @Test
  fun `the PopTrackers' and the room capture's connections carry that path too, a player's relayed one none`() {
    assertEquals("ws://localhost:38281$OWN_CONNECTION_PATH", ownGameServerUrl(38281))
    assertEquals(OWN_CONNECTION_PATH, URI(ownGameServerUrl(38281)).path)
    assertEquals("", URI(playerGameServerUrl(38281)).path)
  }
}
