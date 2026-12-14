package net.eratiem.randogeddon.gateway

import io.ktor.client.HttpClient
import io.ktor.client.engine.cio.CIO
import io.ktor.client.plugins.websocket.DefaultClientWebSocketSession
import io.ktor.client.plugins.websocket.webSocket
import io.ktor.server.application.install
import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import io.ktor.server.routing.routing
import io.ktor.server.websocket.webSocket
import io.ktor.websocket.CloseReason
import io.ktor.websocket.Frame
import io.ktor.websocket.close
import io.ktor.websocket.readText
import java.nio.file.Files
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import net.eratiem.randogeddon.shared.PackLogicStatus
import io.ktor.client.plugins.websocket.WebSockets as ClientWebSockets
import io.ktor.server.websocket.WebSockets as ServerWebSockets

/**
 * The gateway's PopTrackers' way to their game server, over real sockets: a stand-in PopTracker (a WebSocket client
 * with its run's key) through the gateway's entry to a stand-in MultiServer that takes everyone in.
 */
class PopTrackerEntryTest {
  private val dir = Files.createTempDirectory("poptracker-entry")

  /** What the stand-in MultiServer got, each packet as its JSON. */
  private val seen = CopyOnWriteArrayList<JsonObject>()

  /** The warnings of the runs' failures ([PopTrackers]' log). */
  private val warnings = CopyOnWriteArrayList<String>()

  /** Each entry's ping interval and answer time, as its connection had them at its end. */
  private val pings = CopyOnWriteArrayList<Pair<Long, Long>>()

  private val launch = PopTrackerLaunch("brave-otter", "Alice-HK", "meadow-1", dir.resolve("pack"), "")

  /**
   * The gateway's entry with a stand-in MultiServer behind it, and a PopTracker's run started for it. [running]: whether
   * the session's game server runs (asked at each look); [refuse]: MultiServer refuses the `Connect`; [closeAfterConnect]:
   * it closes the connection right after it let it in.
   */
  private fun entry(
    running: () -> Boolean = { true },
    refuse: Boolean = false,
    closeAfterConnect: Boolean = false,
    block: suspend (url: (String) -> String, client: HttpClient, trackers: PopTrackers, secret: String) -> Unit,
  ) = runBlocking {
    val multiServer = embeddedServer(Netty, port = 0) {
      install(ServerWebSockets) { maxFrameSize = Long.MAX_VALUE }
      routing {
        webSocket("/") {
          send(Frame.Text("""[{"cmd":"RoomInfo","password":true,"version":{"major":0,"minor":6,"build":8,"class":"Version"}}]"""))
          for (frame in incoming) {
            if (frame !is Frame.Text) continue
            val packets = Json.parseToJsonElement(frame.readText()).jsonArray.map { it.jsonObject }
            seen += packets
            if (packets.any { it["cmd"]?.jsonPrimitive?.content == "Connect" }) {
              send(Frame.Text(if (refuse) """[{"cmd":"ConnectionRefused","errors":["InvalidSlot"]}]""" else """[{"cmd":"Connected","slot":1}]"""))
              if (closeAfterConnect) {
                close(CloseReason(CloseReason.Codes.NORMAL, "Bye"))
                return@webSocket
              }
            }
          }
        }
      }
    }.start()
    val upstream = "ws://localhost:${multiServer.engine.resolvedConnectors().first().port}/"
    val commands = mutableListOf<List<String>>()
    val trackers = PopTrackers(PopTrackerConfig("/opt/poptracker/poptracker"), dir.resolve("homes"), warn = { warnings += it }) { command, _ ->
      commands += command
      ProcessBuilder("sleep", "30").start()
    }
    val client = HttpClient(CIO) { install(ClientWebSockets) }
    val gateway = embeddedServer(Netty, port = 0) {
      gameClientWebSockets()
      routing {
        webSocket("/$POPTRACKER_PATH/{key}") {
          if (!isLoopback(call.request.local.remoteAddress)) {
            close(CloseReason(CloseReason.Codes.VIOLATED_POLICY, "Not here"))
            return@webSocket
          }
          popTrackerEntry(client, trackers, call.parameters["key"].orEmpty(), goneGraceMillis = 300) { id ->
            if (running() && id == "brave-otter") GameServerAddress(upstream, "r00m-9f2c4e1a") else null
          }
          pings += pingIntervalMillis to timeoutMillis
        }
      }
    }.start()
    try {
      trackers.view("brave-otter/1", launch)
      val secret = commands.single().let { it[it.indexOf("--ap-host") + 1] }.substringAfterLast('/')
      val port = gateway.engine.resolvedConnectors().first().port
      block({ "ws://127.0.0.1:$port/$POPTRACKER_PATH/$it" }, client, trackers, secret)
    } finally {
      trackers.stopAll()
      client.close()
      gateway.stop(100, 500)
      multiServer.stop(100, 500)
    }
  }

  private suspend fun DefaultClientWebSocketSession.next(): String = withTimeout(5.seconds) { (incoming.receive() as Frame.Text).readText() }

  private suspend fun DefaultClientWebSocketSession.closed(): CloseReason? = withTimeout(10.seconds) { closeReason.await() }

  private suspend fun seenAtLeast(n: Int) {
    withTimeoutOrNull(5.seconds) { while (seen.size < n) delay(20) }
    delay(150)
  }

  private fun cmd(packet: JsonObject) = packet["cmd"]?.jsonPrimitive?.content

  @Test
  fun `the Connect goes on as a tracker's of the run's slot with the room's password, which PopTracker never had`() = entry { url, client, trackers, secret ->
    client.webSocket(url(secret)) {
      // The room asks for no password: PopTracker has none to give
      val roomInfo = Json.parseToJsonElement(next()).jsonArray.single().jsonObject
      assertEquals("false", roomInfo["password"]?.jsonPrimitive?.content)
      // As a pack with other flags could make it: another slot's name, a password, a game, tags of a game
      send(
        Frame.Text(
          """[{"cmd":"Connect","name":"Bob-Yacht","password":"guess","game":"Meadow Quest","uuid":"pt-1","items_handling":7,""" +
            """"version":{"major":0,"minor":6,"build":8,"class":"Version"},"tags":["PopTracker","DeathLink","AP"],"slot_data":true}]""",
        ),
      )
      assertEquals("Connected", cmd(Json.parseToJsonElement(next()).jsonArray.single().jsonObject))
      seenAtLeast(1)
      val connect = seen.single()
      assertEquals("r00m-9f2c4e1a", connect["password"]?.jsonPrimitive?.content)
      assertEquals("Alice-HK", connect["name"]?.jsonPrimitive?.content)
      assertEquals("", connect["game"]?.jsonPrimitive?.content)
      assertEquals(listOf("PopTracker", "Tracker", "NoText"), connect["tags"]?.jsonArray?.map { it.jsonPrimitive.content })
      assertEquals("7", connect["items_handling"]?.jsonPrimitive?.content)
      assertEquals("pt-1", connect["uuid"]?.jsonPrimitive?.content)
      // The run counts as connected: it runs once it reported after this
      assertEquals(PackLogicStatus.STARTING, trackers.view("brave-otter/1", launch).status)
    }
  }

  @Test
  fun `only what a tracker asks for goes on, the rest is dropped`() = entry { url, client, _, secret ->
    client.webSocket(url(secret)) {
      next()
      send(Frame.Text("""[{"cmd":"Connect","name":"Alice-HK","password":"","game":"","tags":["Tracker"]}]"""))
      next()
      send(
        Frame.Text(
          """[{"cmd":"GetDataPackage","games":["Meadow Quest"]},{"cmd":"Sync"},{"cmd":"Get","keys":["room"]},""" +
            """{"cmd":"SetNotify","keys":["room"]},{"cmd":"LocationScouts","locations":[1],"create_as_hint":0},""" +
            """{"cmd":"LocationScouts","locations":[2]},{"cmd":"ConnectUpdate","items_handling":7,"tags":["DeathLink"]},""" +
            """{"cmd":"LocationChecks","locations":[1]},{"cmd":"Say","text":"!release"},{"cmd":"Set","key":"k","operations":[]},""" +
            """{"cmd":"Bounce","tags":["DeathLink"]},{"cmd":"StatusUpdate","status":30},""" +
            """{"cmd":"LocationScouts","locations":[3],"create_as_hint":2},{"nocmd":1},"text"]""",
        ),
      )
      // A frame of only dropped ones: nothing reaches MultiServer
      send(Frame.Text("""[{"cmd":"LocationChecks","locations":[2]}]"""))
      send(Frame.Text("not json"))
      send(Frame.Text("""[{"cmd":"Sync"}]"""))
      seenAtLeast(9)
      assertEquals(
        listOf("Connect", "GetDataPackage", "Sync", "Get", "SetNotify", "LocationScouts", "LocationScouts", "ConnectUpdate", "Sync"),
        seen.map(::cmd),
      )
      assertEquals(listOf("Tracker", "NoText"), seen[7]["tags"]?.jsonArray?.map { it.jsonPrimitive.content })
      assertTrue(seen.none { it["create_as_hint"]?.jsonPrimitive?.content == "2" })
    }
  }

  @Test
  fun `a wrong key, a used one and one whose run ended are refused`() = entry { url, client, trackers, secret ->
    client.webSocket(url("not-a-key")) { assertEquals(CloseReason.Codes.VIOLATED_POLICY.code, closed()?.code) }
    client.webSocket(url(secret)) {
      next()
      // The key is in use: a second connection with it gets nowhere
      client.webSocket(url(secret)) { assertEquals(CloseReason.Codes.VIOLATED_POLICY.code, closed()?.code) }
      close()
    }
    // Its connection ended: the run with it, and its key is forgotten
    withTimeoutOrNull(5.seconds) { while (trackers.running > 0) delay(20) }
    assertEquals(0, trackers.running)
    client.webSocket(url(secret)) { assertEquals(CloseReason.Codes.VIOLATED_POLICY.code, closed()?.code) }
    assertTrue(seen.isEmpty(), "MultiServer saw $seen")
  }

  @Test
  fun `a game server that doesn't run isn't reached, and a refused Connect fails the run`() {
    entry(running = { false }) { url, client, _, secret ->
      client.webSocket(url(secret)) { assertEquals(CloseReason.Codes.TRY_AGAIN_LATER.code, closed()?.code) }
      assertTrue(seen.isEmpty())
    }
    entry(refuse = true) { url, client, trackers, secret ->
      client.webSocket(url(secret)) {
        next()
        send(Frame.Text("""[{"cmd":"Connect","name":"Alice-HK","password":"","game":"","tags":["Tracker"]}]"""))
        next()
      }
      assertEquals(PackLogicStatus.FAILED, trackers.view("brave-otter/1", launch).status)
    }
  }

  @Test
  fun `PopTracker gets two minutes to answer the entry's ping, the ping itself as the gateway's WebSockets have it`() =
    entry { url, client, trackers, secret ->
      client.webSocket(url(secret)) {
        next()
        close()
      }
      withTimeoutOrNull(5.seconds) { while (pings.isEmpty()) delay(20) }
      assertEquals(listOf(30_000L to POPTRACKER_ANSWER_MILLIS), pings.toList())
      // It closed its connection by itself: the run failed, and says why
      withTimeoutOrNull(5.seconds) { while (trackers.running > 0) delay(20) }
      assertEquals(PackLogicStatus.FAILED, trackers.view("brave-otter/1", launch).status)
      assertTrue(warnings.any { "failed (failure 1 in a row): it closed its connection" in it }, "$warnings")
    }

  /** Let in (after [roomInfo], once the entry reached the game server), then ended by the entry. */
  private suspend fun DefaultClientWebSocketSession.connectAndWait(roomInfo: () -> Unit = {}) {
    next()
    roomInfo()
    send(Frame.Text("""[{"cmd":"Connect","name":"Alice-HK","password":"","game":"","tags":["Tracker"]}]"""))
    assertEquals("Connected", cmd(Json.parseToJsonElement(next()).jsonArray.single().jsonObject))
    // The game server's side ended: the entry ends PopTracker's
    assertEquals(CloseReason.Codes.TRY_AGAIN_LATER.code, closed()?.code)
  }

  @Test
  fun `the game server closing the connection fails the run while it runs on, not where it went away`() {
    // It runs on: the run failed, and says why
    entry(closeAfterConnect = true) { url, client, trackers, secret ->
      client.webSocket(url(secret)) { connectAndWait() }
      withTimeoutOrNull(5.seconds) { while (trackers.running > 0) delay(20) }
      assertEquals(PackLogicStatus.FAILED, trackers.view("brave-otter/1", launch).status)
      assertTrue(warnings.any { "failed (failure 1 in a row): the game server closed the connection" in it }, "$warnings")
    }
    warnings.clear()
    // It ended (or sleeps) in the meantime: no failure, the next look starts a run at once
    val running = AtomicBoolean(true)
    entry(running = running::get, closeAfterConnect = true) { url, client, trackers, secret ->
      client.webSocket(url(secret)) { connectAndWait { running.set(false) } }
      withTimeoutOrNull(5.seconds) { while (trackers.running > 0) delay(20) }
      assertEquals(PackLogicStatus.STARTING, trackers.view("brave-otter/1", launch).status)
      assertTrue(warnings.isEmpty(), "$warnings")
    }
  }

  @Test
  fun `the filter alone, and only this host's own addresses`() {
    val dropped = mutableListOf<String>()
    assertNull(trackerFrame("""[{"cmd":"Say","text":"hi"}]""", "Alice-HK", "room", dropped::add))
    assertNull(trackerFrame("""{"cmd":"Sync"}""", "Alice-HK", "room", dropped::add))
    assertEquals(listOf("Say", "a frame that isn't a JSON array of packets"), dropped)
    val connect = Json.parseToJsonElement(trackerFrame("""[{"cmd":"Connect","name":"x","tags":"Tracker","slot_data":"no","items_handling":"7"}]""", "Alice-HK", "room") {}!!)
      .jsonArray.single().jsonObject
    assertEquals("true", connect["slot_data"]?.jsonPrimitive?.content)
    assertEquals("7", connect["items_handling"]?.jsonPrimitive?.content)
    assertFalse("version" in connect)
    assertEquals("""[{"cmd":"Connected"}]""", forPopTracker("""[{"cmd":"Connected"}]"""))
    assertTrue(JsonArray(listOf(connect)).toString().contains("\"Tracker\""))
    for (address in listOf("127.0.0.1", "127.8.9.1", "::1", "0:0:0:0:0:0:0:1")) assertTrue(isLoopback(address), address)
    for (address in listOf("10.0.0.2", "172.18.0.5", "fe80::1", "", "localhost", "not an address")) assertFalse(isLoopback(address), address)
  }
}
