package net.eratiem.randogeddon.gateway

import io.ktor.client.HttpClient
import io.ktor.client.plugins.websocket.webSocket
import io.ktor.server.websocket.DefaultWebSocketServerSession
import io.ktor.websocket.CloseReason
import io.ktor.websocket.Frame
import io.ktor.websocket.close
import io.ktor.websocket.readText
import java.net.InetAddress
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.selects.select
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.add
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import org.slf4j.LoggerFactory

// The gateway's PopTrackers reach their slot's game server only through here, never by themselves: PopTracker would
// take the slot's password on its command line (`--ap-password`), which every process in the container can read, and a
// pack's Lua could act on the game through its connection (send checks, say things, hint). So each PopTracker connects
// to the gateway, on 127.0.0.1 alone, with its run's key in the path (`ws://127.0.0.1:<port>/poptracker/<key>`: made
// for that run, one connection, forgotten when the run ends, PopTrackers.kt), and the gateway connects on to the game
// server as a tracker of the run's slot: it puts the room's password into the `Connect` itself and passes on only what
// a tracker asks for. Nothing of it counts as a player: the game server sleeps as if it weren't there.

private val logger = LoggerFactory.getLogger("net.eratiem.randogeddon.gateway.PopTrackerEntry")

/** The first part of the entry's path; the run's key is the second. */
const val POPTRACKER_PATH = "poptracker"

/** The packets a tracker sends that pass on as they are: the data package, the items again, the data storage read. */
private val PASSED = setOf("GetDataPackage", "Sync", "Get", "SetNotify")

/** Of the tags PopTracker gives, the one kept besides [TRACKER_TAGS] (its name: MultiServer's log says who it is). */
private const val OWN_TAG = "PopTracker"

/** The tags every `Connect` and `ConnectUpdate` of a PopTracker has: a tracker without text, never a game's client. */
private val TRACKER_TAGS = listOf("Tracker", "NoText")

/** Where a session's game server listens while it runs, and the room password it lets clients in with. */
data class GameServerAddress(val url: String, val roomPassword: String?)

private val ADDRESS_V4 = Regex("""^[0-9]{1,3}(\.[0-9]{1,3}){3}$""")
private val ADDRESS_V6 = Regex("""^[0-9A-Fa-f:.]*:[0-9A-Fa-f:.]*(%[0-9A-Za-z]+)?$""")

/** Whether a connection's peer [address] (its IP, as the socket has it) is this host's own (127.0.0.0/8, ::1). */
internal fun isLoopback(address: String): Boolean = runCatching {
  // Only an address literal (IPv4, or IPv6 with its colons): getByName looks nothing up for one
  (ADDRESS_V4.matches(address) || ADDRESS_V6.matches(address)) && InetAddress.getByName(address).isLoopbackAddress
}.getOrDefault(false)

/** The tags a tracker's `Connect` or `ConnectUpdate` goes on with: [TRACKER_TAGS], and PopTracker's own name if it gave it. */
private fun trackerTags(given: JsonElement?): JsonArray {
  val own = (given as? JsonArray).orEmpty().any { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content == OWN_TAG }
  return JsonArray((listOfNotNull(OWN_TAG.takeIf { own }) + TRACKER_TAGS).map(::JsonPrimitive))
}

private fun JsonObject.text(key: String): String? = (this[key] as? JsonPrimitive)?.takeIf { it.isString }?.content

/**
 * A `Connect` of PopTracker as it goes on to the game server: as the run's [slot], with the room's password [room], no
 * game (a tracker's), the tags of a tracker ([trackerTags]); its own `uuid`, `version`, `items_handling` and `slot_data`
 * kept where they are of their kind. Nothing else of it passes.
 */
private fun connectAsTracker(packet: JsonObject, slot: String, room: String): JsonObject = buildJsonObject {
  put("cmd", "Connect")
  put("password", room)
  put("name", slot)
  put("game", "")
  put("uuid", packet.text("uuid") ?: "randogeddon-poptracker")
  (packet["version"] as? JsonObject)?.let { put("version", it) }
  put("items_handling", (packet["items_handling"] as? JsonPrimitive)?.intOrNull ?: 7)
  put("tags", trackerTags(packet["tags"]))
  put("slot_data", (packet["slot_data"] as? JsonPrimitive)?.takeIf { !it.isString }?.content?.toBooleanStrictOrNull() ?: true)
}

/**
 * What of a frame of PopTracker ([text]) goes on to the game server: of its packets `Connect` (made a tracker's of
 * [slot] with the room's password [room], [connectAsTracker]), `ConnectUpdate` (its `items_handling`, and a tracker's
 * tags whatever it asked), those of [PASSED], and `LocationScouts` that make no hint (`create_as_hint` 0); `null`: none
 * of them. Each other packet is dropped and its kind told to [dropped] (`LocationChecks`, `Say`, `Set`, `Bounce`,
 * `StatusUpdate`, …): a pack's Lua can't act on the game through it.
 */
internal fun trackerFrame(text: String, slot: String, room: String, dropped: (String) -> Unit): String? {
  val packets = runCatching { Json.parseToJsonElement(text) }.getOrNull() as? JsonArray
    ?: return null.also { dropped("a frame that isn't a JSON array of packets") }
  val kept = packets.mapNotNull { element ->
    val packet = element as? JsonObject ?: return@mapNotNull null.also { dropped("a packet that isn't an object") }
    when (val cmd = packet.text("cmd")) {
      "Connect" -> connectAsTracker(packet, slot, room)
      "ConnectUpdate" -> buildJsonObject {
        put("cmd", "ConnectUpdate")
        (packet["items_handling"] as? JsonPrimitive)?.intOrNull?.let { put("items_handling", it) }
        put("tags", trackerTags(packet["tags"]))
      }
      in PASSED -> packet
      "LocationScouts" -> {
        val hint = packet["create_as_hint"]
        if (hint == null || (hint as? JsonPrimitive)?.takeIf { !it.isString }?.intOrNull == 0) packet
        else null.also { dropped("LocationScouts making hints") }
      }
      else -> null.also { dropped(cmd ?: "a packet without a cmd") }
    }
  }
  return if (kept.isEmpty()) null else JsonArray(kept).toString()
}

/**
 * A frame of the game server for PopTracker ([text]): its `RoomInfo` saying that no password is asked (the gateway gives
 * the room's: PopTracker, which has none, would ask for one), anything else as it is.
 */
internal fun forPopTracker(text: String): String {
  if ("RoomInfo" !in text) return text
  val packets = runCatching { Json.parseToJsonElement(text) }.getOrNull() as? JsonArray ?: return text
  if (packets.none { it is JsonObject && it.text("cmd") == "RoomInfo" }) return text
  return JsonArray(
    packets.map { if (it is JsonObject && it.text("cmd") == "RoomInfo") JsonObject(it + ("password" to JsonPrimitive(false))) else it },
  ).toString()
}

/** What the game server answered a `Connect` with, in its frame [text]: `true` let in, `false` refused (with [why]), `null` neither. */
private fun connectAnswer(text: String, why: (String) -> Unit): Boolean? {
  if ("Connected" !in text && "ConnectionRefused" !in text) return null
  val packets = runCatching { Json.parseToJsonElement(text) }.getOrNull() as? JsonArray ?: return null
  for (packet in packets) {
    when ((packet as? JsonObject)?.text("cmd")) {
      "Connected" -> return true
      "ConnectionRefused" -> {
        why((packet["errors"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content }?.joinToString().orEmpty())
        return false
      }
    }
  }
  return null
}

/**
 * One PopTracker's connection with its run's key [secret] ([PopTrackers.enter]: refused where no run has it, or its
 * connection came in already), forwarded to its session's game server at [gameServer] (`null`: it doesn't run; never
 * started or woken for this) as a tracker of the run's slot ([trackerFrame] one way, [forPopTracker] the other).
 * However it ends, its run ends with it ([PopTrackers.left]); a `Connect` the game server refuses fails the run.
 */
suspend fun DefaultWebSocketServerSession.popTrackerEntry(
  http: HttpClient,
  trackers: PopTrackers,
  secret: String,
  gameServer: suspend (session: String) -> GameServerAddress?,
) {
  val slot = trackers.enter(secret)
  if (slot == null) {
    logger.info("Refused a PopTracker's connection: no run has its key (any more), or its connection came in already")
    close(CloseReason(CloseReason.Codes.VIOLATED_POLICY, "Unknown key"))
    return
  }
  val client = this
  try {
    val target = gameServer(slot.session)
    if (target == null) {
      close(CloseReason(CloseReason.Codes.TRY_AGAIN_LATER, "The game server doesn't run"))
      return
    }
    // Each kind of packet dropped is said once a connection
    val said = mutableSetOf<String>()
    val dropped: (String) -> Unit = { kind -> if (said.add(kind)) logger.info("PopTracker for {}: {} not passed on", slot.key, printable(kind)) }
    var answered = false
    http.webSocket(target.url) {
      val upstream = this
      coroutineScope {
        val down = launch {
          for (frame in upstream.incoming) {
            if (frame !is Frame.Text) continue
            val text = frame.readText()
            if (!answered) {
              connectAnswer(text) { why -> trackers.refused(secret, why.ifEmpty { "no reason given" }) }?.let { ok ->
                answered = ok
                if (ok) {
                  trackers.connected(secret)
                  logger.info("PopTracker for {} connected to its game server", slot.key)
                }
              }
            }
            // Its RoomInfo comes first of all: what comes once it is in passes as it is
            client.send(Frame.Text(if (answered) text else forPopTracker(text)))
          }
        }
        val up = launch {
          for (frame in client.incoming) {
            if (frame !is Frame.Text) continue
            // The room's password of the game server that runs: one started again ends this connection
            trackerFrame(frame.readText(), slot.slot, target.roomPassword.orEmpty(), dropped)?.let { upstream.send(Frame.Text(it)) }
          }
        }
        select {
          down.onJoin {}
          up.onJoin {}
        }
        down.cancel()
        up.cancel()
      }
      upstream.close()
    }
    runCatching { client.close(CloseReason(CloseReason.Codes.TRY_AGAIN_LATER, "Connection ended")) }
  } catch (e: CancellationException) {
    throw e
  } catch (e: Exception) {
    logger.info("PopTracker for {}: its connection ended ({})", slot.key, e.message ?: e::class.simpleName)
    runCatching { client.close(CloseReason(CloseReason.Codes.TRY_AGAIN_LATER, "Connection ended")) }
  } finally {
    trackers.left(secret)
  }
}
