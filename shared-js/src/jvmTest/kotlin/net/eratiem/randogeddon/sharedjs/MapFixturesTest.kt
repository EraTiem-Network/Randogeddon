package net.eratiem.randogeddon.sharedjs

import java.io.File
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.PackLevel
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.SlotPackMap
import net.eratiem.randogeddon.shared.web.packImageKey
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/**
 * The web app's e2e fixtures of a slot's maps (web/e2e/fixtures/) are what the server sends: the pack map and the
 * pack's logic decode with ApiJson, and also with no unknown key allowed, as in [DashboardFixturesTest]; they fit the
 * slot's detail (its checks, its generated map) and each other (the logic's map and checks, the items' images).
 */
class MapFixturesTest {
  private val strict = Json(ApiJson) { ignoreUnknownKeys = false }
  private val dir = File("../web/e2e/fixtures")

  private fun <T> decode(name: String, serializer: KSerializer<T>): T {
    val text = File(dir, name).readText()
    ApiJson.decodeFromString(serializer, text)
    return strict.decodeFromString(serializer, text)
  }

  private val detail = decode("player-1-pack.json", PlayerDetail.serializer())
  private val pack = decode("pack-map.json", SlotPackMap.serializer())

  @Test
  fun `the pack map's places stand for the slot's checks, its images under the slot's path`() {
    val checked = detail.sentItems.map { it.location }.toSet()
    val places = pack.maps.flatMap { it.places }.flatMap { it.checks }
    assertTrue(places.all { it in detail.missing || it in checked })
    assertTrue(detail.missing.all { it in places || it in pack.unplaced })
    assertTrue(pack.maps.all { it.image?.startsWith("api/sessions/Testrun/player/1/pack/maps/") == true })
    val items = assertNotNull(pack.items)
    assertNotNull(items.compact)
    assertNotNull(items.all)
    assertTrue(items.sheets.all { it.file.startsWith("api/sessions/Testrun/player/1/pack/items/") })
  }

  @Test
  fun `the pack's logic names the pack's map, its checks and its items`() {
    val places = pack.maps.flatMap { it.places }.flatMap { it.checks }.toSet()
    val items = assertNotNull(pack.items)
    for (name in listOf("pack-logic.json", "pack-logic-2.json")) {
      val logic = decode(name, PackLogic.serializer())
      assertEquals(PackLogicStatus.RUNNING, logic.status)
      assertTrue(pack.maps.any { it.name == logic.map })
      assertTrue(logic.levels.keys.all { it in places })
      val states = assertNotNull(logic.items)
      assertEquals(items.items.map { it.code }.toSet(), states.keys)
      assertTrue(states.values.all { packImageKey(it.icon) in items.sprites })
    }
    val first = decode("pack-logic.json", PackLogic.serializer())
    val second = decode("pack-logic-2.json", PackLogic.serializer())
    assertEquals(PackLevel.NOT_REACHABLE, first.levels["Fungal Wastes Grub"])
    assertEquals(PackLevel.REACHABLE, second.levels["Fungal Wastes Grub"])
  }

  @Test
  fun `the slot's generated map has its checks in its regions`() {
    for (name in listOf("player-1-pack.json", "player-1.json")) {
      val map = assertNotNull(decode(name, PlayerDetail.serializer()).map)
      val locations = map.regions.flatMap { it.locations }
      assertTrue(detail.missing.all { it in locations })
      assertTrue(map.links.all { link -> link.size == 2 && link.all { it in map.regions.indices } })
      assertTrue(map.blocked.all { it in map.regions.indices })
      assertTrue(map.needs.all { it.region in map.blocked })
    }
  }
}
