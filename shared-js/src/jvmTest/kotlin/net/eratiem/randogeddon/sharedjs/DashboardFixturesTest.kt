package net.eratiem.randogeddon.sharedjs

import java.io.File
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AvailableBy
import net.eratiem.randogeddon.shared.BridgeDownloads
import net.eratiem.randogeddon.shared.BridgeKey
import net.eratiem.randogeddon.shared.Connection
import net.eratiem.randogeddon.shared.GameIconRef
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.SessionPeople
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.ShareLinkView
import net.eratiem.randogeddon.shared.SlotFiles
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.web.countsByPack
import net.eratiem.randogeddon.shared.web.dashboard.connectionSlot
import net.eratiem.randogeddon.shared.web.shownAvailable
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The web app's e2e fixtures of a session's dashboard (web/e2e/fixtures/) are what the server sends: each decodes with
 * ApiJson, and also with no unknown key allowed, as in [WatchFixturesTest].
 */
class DashboardFixturesTest {
  private val strict = Json(ApiJson) { ignoreUnknownKeys = false }
  private val dir = File("../web/e2e/fixtures")

  private fun <T> decode(name: String, serializer: KSerializer<T>): T {
    val text = File(dir, name).readText()
    ApiJson.decodeFromString(serializer, text)
    return strict.decodeFromString(serializer, text)
  }

  @Test
  fun `the connection and the files are Alice's slots of the summary`() {
    val summary = decode("summary.json", Summary.serializer())
    val connection = decode("connection.json", Connection.serializer())
    assertEquals(listOf("Alice", "Alice-2"), connection.slots.map { it.name })
    assertTrue(connection.slots.all { slot -> summary.players.any { it.name == slot.name && it.game == slot.game } })
    // Alice plays now: her first slot is the one shown
    assertEquals("Alice", connectionSlot(connection.slots, summary.players, null)?.name)
    val files = decode("files.json", SlotFiles.serializer()).files
    assertTrue(files.isNotEmpty() && files.all { file -> connection.slots.any { it.name == file.slotName } })
  }

  @Test
  fun `the bridge's downloads and a new key decode`() {
    val offered = decode("bridge-downloads.json", BridgeDownloads.serializer())
    assertTrue(offered.signed)
    assertEquals(setOf("windows", "linux"), offered.downloads.map { it.os }.toSet())
    assertTrue(decode("bridge-key.json", BridgeKey.serializer()).key.isNotEmpty())
  }

  @Test
  fun `the slot's detail with its pack counts by the pack, for whoever may change that`() {
    val detail = decode("player-1-pack.json", PlayerDetail.serializer())
    assertEquals(AvailableBy.PACK, detail.availableBy)
    assertTrue(detail.availableByChangeable)
    assertTrue(countsByPack(detail))
    assertEquals(detail.packAvailableLocations, shownAvailable(detail))
    assertTrue(shownAvailable(detail).all { it in detail.missing })
  }

  @Test
  fun `one game of the summary has an icon, served under the API`() {
    val summary = decode("summary.json", Summary.serializer())
    val icons = decode("gameicons.json", ListSerializer(GameIconRef.serializer()))
    assertEquals(listOf("Hollow Knight"), icons.map { it.game })
    assertTrue(icons.all { icon -> summary.players.any { it.game == icon.game } })
    assertTrue(icons.all { it.image.startsWith("api/gameicons/") })
  }

  @Test
  fun `the watchers, the accounts to add and the share link decode`() {
    val watchers = decode("watchers.json", SessionPeople.serializer()).people
    assertTrue(watchers.all { it.role == SessionRole.WATCHER })
    assertTrue(watchers.any { it.deleted })
    val choices = decode("watcher-choices.json", ListSerializer(UserRef.serializer()))
    assertTrue(choices.none { choice -> watchers.any { it.id == choice.id } })
    val on = decode("share-on.json", ShareLinkView.serializer())
    assertTrue(on.on)
    assertNull(on.token)
    assertNotNull(decode("share-new.json", ShareLinkView.serializer()).token)
  }
}
