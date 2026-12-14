package net.eratiem.randogeddon.gateway

import java.nio.file.Files
import java.nio.file.Path
import java.util.Base64
import kotlin.io.path.exists
import kotlin.io.path.listDirectoryEntries
import kotlin.io.path.name
import kotlin.io.path.readBytes
import kotlin.io.path.readText
import kotlin.io.path.writeText
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.PackSprite
import net.eratiem.randogeddon.shared.PackTab
import net.eratiem.randogeddon.shared.PreparedPack
import net.eratiem.randogeddon.shared.TrackerPackSetting
import net.eratiem.randogeddon.shared.TrackerPackUpload

/** The tracker packs' files under the data directory: made-up packs and a made-up game's locations. */
class TrackerPacksTest {
  private val dir: Path = Files.createTempDirectory("trackerpacks")
  private val asked = mutableListOf<String>()
  private val packs = TrackerPacks(
    dir,
    games = { PackGames("0.6.8", listOf("Lantern Run", "Meadow Quest")) },
    locations = { game ->
      asked += game
      when (game) {
        "Meadow Quest" -> mapOf("Bucket" to 1L, "Chest" to 2L, "Fish" to 3L)
        "Lantern Run" -> mapOf("Lamp Room" to 10L)
        else -> error("Archipelago has no world for $game")
      }
    },
    clock = { 1_000L },
  )

  private val maps = """
    [
      {"name": "Overworld", "img": "images/overworld.png", "location_size": 20},
      {"name": "Cave", "img": "images/cave.webp"},
      {"name": "Sky", "img": "images/sky.png"},
      {"name": "Huge", "img": "images/huge.png"},
      {"name": "Lost", "img": "images/lost.png"}
    ]
  """.trimIndent()

  private val locations = """
    [
      {"name": "Old Well", "sections": [{"name": "Bucket"}], "map_locations": [{"map": "Overworld", "x": 10, "y": 20}]},
      {"name": "Oak", "sections": [{"name": "Chest"}], "map_locations": [{"map": "Overworld", "x": 30, "y": 40}, {"map": "Cave", "x": 1, "y": 2}]}
    ]
  """.trimIndent()

  private fun meadow(version: String = "1.2.0", gameName: String = "meadow quest", extra: List<Pair<String, Any>> = emptyList()) = zip(
    "manifest.json" to """{"name": "Meadow Map Pack", "game_name": "$gameName", "package_uid": "meadow pack", "package_version": "$version"}""",
    "scripts/init.lua" to """Tracker:AddMaps("maps/maps.json") Tracker:AddLocations("locations/world.json")""",
    "maps/maps.json" to maps,
    "locations/world.json" to locations,
    "images/overworld.png" to png(64, 48),
    // A WebP's VP8X header
    "images/cave.webp" to "RIFF".encodeToByteArray() + bytes(30, 0, 0, 0) + "WEBPVP8X".encodeToByteArray() +
      bytes(10, 0, 0, 0, 0, 0, 0, 0, 31, 0, 0, 15, 0, 0),
    // Over the image cap (zeros pack small)
    "images/sky.png" to png(10, 10) + ByteArray(MAX_PACK_IMAGE.toInt()),
    // Over 25 megapixels
    "images/huge.png" to png(6000, 5000),
    *extra.toTypedArray(),
  )

  private fun upload(bytes: ByteArray, replace: Boolean = false, file: String = "meadow.zip") =
    runBlocking { packs.upload(TrackerPackUpload(file, Base64.getEncoder().encodeToString(bytes), replace)) }

  private fun prepared(id: String): PreparedPack =
    ApiJson.decodeFromString(PreparedPack.serializer(), dir.resolve(id).resolve("pack.json").readText())

  @Test
  fun `an upload is kept and prepared, with its game suggested and not in use`() {
    val zip = meadow()
    val result = upload(zip)
    val info = assertNotNull(result.pack, result.error)
    assertEquals("meadow_pack-1.2.0", info.id)
    assertEquals("Meadow Quest", info.suggestion)
    assertNull(info.game)
    assertFalse(info.inUse)
    // Counted with the suggested game until one is set
    assertEquals("Meadow Quest", info.matchedWith)
    assertEquals(3, info.locations)
    assertEquals(2, info.placed)
    assertEquals(5, info.maps)
    assertEquals(2, info.images)
    val home = dir.resolve(info.id)
    assertTrue(zip.contentEquals(home.resolve("pack.zip").readBytes()))
    val pack = prepared(info.id)
    val overworld = pack.maps[0]
    assertEquals(64, overworld.width)
    assertEquals(48, overworld.height)
    assertEquals("image/png", overworld.type)
    assertTrue(overworld.image!!.matches(Regex("maps/0-[0-9a-f]{16}\\.png")), overworld.image)
    assertTrue(png(64, 48).contentEquals(home.resolve(overworld.image!!).readBytes()))
    assertEquals(listOf("Bucket", "Chest"), overworld.places.flatMap { it.checks })
    assertEquals("image/webp", pack.maps[1].type)
    assertEquals(32 to 16, pack.maps[1].width to pack.maps[1].height)
    // Too large, too many pixels, not there: listed without an image, and why
    assertEquals(listOf(null, null, null), pack.maps.drop(2).map { it.image })
    assertTrue(pack.notes.any { "images/sky.png" in it && "32 MB" in it }, pack.notes.toString())
    assertTrue(pack.notes.any { "6000 × 5000" in it }, pack.notes.toString())
    assertTrue(pack.notes.any { "images/lost.png" in it }, pack.notes.toString())
    // Only the images taken, under names of our own
    assertEquals(2, home.resolve("maps").listDirectoryEntries().size)
    assertEquals(listOf("Meadow Quest"), asked)
  }

  @Test
  fun `the same pack and version again is a question, and replaced only when asked to`() {
    upload(meadow())
    runBlocking { packs.set("meadow_pack-1.2.0", TrackerPackSetting("Meadow Quest", null, inUse = true)) }
    val again = upload(meadow(gameName = "Meadow Quest", extra = listOf("notes.json" to "[]")))
    assertNull(again.pack)
    assertEquals("meadow_pack-1.2.0", again.conflict?.id)
    assertTrue(prepared("meadow_pack-1.2.0").inUse)
    val replaced = assertNotNull(upload(meadow(gameName = "Meadow Quest", extra = listOf("notes.json" to "[]")), replace = true).pack)
    // Its game stays, its use doesn't
    assertEquals("Meadow Quest", replaced.game)
    assertFalse(replaced.inUse)
    // Another version is another pack
    assertEquals("meadow_pack-1.3.0", upload(meadow("1.3.0")).pack?.id)
    assertEquals(2, runBlocking { packs.list() }.packs.size)
  }

  @Test
  fun `one pack in use per game, and only with a game`() {
    upload(meadow("1.2.0"))
    upload(meadow("1.3.0"))
    val refused = assertFailsWith<TrackerPackProblem> {
      runBlocking { packs.set("meadow_pack-1.2.0", TrackerPackSetting(null, null, inUse = true)) }
    }
    assertTrue("game" in refused.message.orEmpty())
    assertFailsWith<TrackerPackProblem> { runBlocking { packs.set("meadow_pack-1.2.0", TrackerPackSetting("Nowhere", null, true)) } }
    assertFailsWith<TrackerPackProblem> { runBlocking { packs.set("meadow_pack-1.2.0", TrackerPackSetting("Meadow Quest", "full", true)) } }
    assertFailsWith<TrackerPackProblem> { runBlocking { packs.set("../meadow", TrackerPackSetting()) } }
    runBlocking { packs.set("meadow_pack-1.2.0", TrackerPackSetting("Meadow Quest", null, inUse = true)) }
    val list = runBlocking { packs.set("meadow_pack-1.3.0", TrackerPackSetting("Meadow Quest", null, inUse = true)) }
    assertEquals(listOf(false, true), list.packs.map { it.inUse })
    assertFalse(prepared("meadow_pack-1.2.0").inUse)
    // Another game: matched with its locations (it places none of them)
    val other = runBlocking { packs.set("meadow_pack-1.2.0", TrackerPackSetting("Lantern Run", null, inUse = true)) }
    assertEquals(listOf(true, true), other.packs.map { it.inUse })
    assertEquals("Lantern Run", prepared("meadow_pack-1.2.0").matchedWith)
    assertEquals(0, prepared("meadow_pack-1.2.0").placed)
    assertEquals(1, prepared("meadow_pack-1.2.0").locations)
    assertEquals(listOf("Lantern Run", "Meadow Quest"), list.games)
  }

  @Test
  fun `a pack's variant is prepared on its own, the first with maps by default`() {
    val pack = zip(
      "manifest.json" to """{"name": "Meadow", "variants": {"items": {"display_name": "Items only"}, "map": {"display_name": "Map"}}}""",
      "map/maps/maps.json" to """[{"name": "Overworld", "img": "images/overworld.png"}]""",
      "map/locations/world.json" to locations,
      "images/overworld.png" to png(8, 8),
      "items/items.json" to """[{"name": "Lantern", "type": "toggle", "img": "images/lantern.png"}]""",
    )
    val info = assertNotNull(upload(pack).pack)
    assertEquals("map", info.variant)
    assertEquals(listOf(0, 1), info.variants.map { it.maps })
    val items = runBlocking { packs.set(info.id, TrackerPackSetting(null, "items", false)) }.packs.single()
    assertEquals("items", items.variant)
    assertEquals(0, items.maps)
    assertTrue(dir.resolve(info.id).resolve("maps").listDirectoryEntries().isEmpty())
  }

  @Test
  fun `a refused upload leaves nothing, a deleted pack goes with its directory`() {
    val refused = upload(zip("maps.json" to maps), file = "../odd name.zip")
    assertEquals("odd name.zip", refused.file)
    assertTrue("manifest.json" in refused.error.orEmpty())
    assertEquals("not base64", runBlocking { packs.upload(TrackerPackUpload("x.zip", "%%%")) }.error)
    assertTrue(dir.listDirectoryEntries().isEmpty())
    upload(meadow())
    assertTrue(dir.resolve("meadow_pack-1.2.0").exists())
    assertTrue(runBlocking { packs.delete("meadow_pack-1.2.0") }.packs.isEmpty())
    assertFalse(dir.resolve("meadow_pack-1.2.0").exists())
    assertFailsWith<TrackerPackProblem> { runBlocking { packs.delete("meadow_pack-1.2.0") } }
    assertEquals(emptyList(), dir.listDirectoryEntries().map { it.name })
  }

  @Test
  fun `a game's locations that can't be read leave the pack without counts, and say why`() {
    val info = assertNotNull(upload(meadow(gameName = "Meadow Quest")).pack)
    runBlocking { packs.set(info.id, TrackerPackSetting("Lantern Run", null, false)) }
    val failing = TrackerPacks(dir, games = { PackGames("0.6.8", listOf("Meadow Quest")) }, locations = { error("Python failed") })
    val list = runBlocking { failing.set(info.id, TrackerPackSetting("Meadow Quest", null, false)) }
    val pack = list.packs.single()
    assertNull(pack.locations)
    assertTrue(pack.notes.any { "Python failed" in it }, pack.notes.toString())
  }

  @Test
  fun `a pack an older reader prepared is prepared again by itself, its assignment kept`() {
    val zip = zip(
      "Meadow/manifest.json" to """{"name": "Meadow", "game_name": "Meadow Quest", "variants": {"full": {}, "small": {}}}""",
      "Meadow/scripts/init.lua" to """Tracker:AddMaps("maps/maps.jsonc") Tracker:AddLocations("locations/world.jsonc")""",
      "Meadow/maps/maps.jsonc" to maps,
      "Meadow/small/maps/maps.jsonc" to """[{"name": "Overworld", "img": "images/overworld.png", "location_size": 20},]""",
      "Meadow/locations/world.jsonc" to locations,
      "Meadow/images/overworld.png" to png(64, 48),
    )
    val id = assertNotNull(upload(zip).pack).id
    runBlocking { packs.set(id, TrackerPackSetting("Meadow Quest", "small", inUse = true)) }
    assertEquals(PACK_READER, prepared(id).reader)
    // As a reader before the version was written down left it: no maps, and no "reader"
    val old = ApiJson.encodeToJsonElement(PreparedPack.serializer(), prepared(id).copy(maps = emptyList(), placed = 0)).jsonObject
    dir.resolve(id).resolve("pack.json").writeText(JsonObject(old - "reader").toString())
    assertEquals(0, prepared(id).reader)
    // The games not listed, or the game's locations not read: it stays as it is, to be tried again
    val unlisted = TrackerPacks(dir, games = { error("no release yet") }, locations = { error("not asked") })
    assertEquals(0, runBlocking { unlisted.refresh() })
    val failing = TrackerPacks(dir, games = { PackGames("0.6.8", listOf("Meadow Quest")) }, locations = { error("Python failed") })
    assertEquals(0, runBlocking { failing.list() }.packs.single().maps)
    assertEquals(0, prepared(id).reader)
    assertEquals(0, prepared(id).maps.size)
    // Then: prepared again, with its game, variant and use
    val info = runBlocking { packs.list() }.packs.single()
    assertEquals(1, info.maps)
    assertEquals(2, info.placed)
    assertEquals("Meadow Quest", info.game)
    assertEquals("small", info.variant)
    assertTrue(info.inUse)
    assertEquals(PACK_READER, prepared(id).reader)
    assertEquals(listOf("Bucket", "Chest"), prepared(id).maps.single().places.flatMap { it.checks })
    // Once only
    assertEquals(0, runBlocking { packs.refresh() })
  }

  @Test
  fun `a pack's tabs with their maps are in its pack json, and a file without them reads`() {
    val layouts = """{"tracker_default": {"type": "tabbed", "tabs": [{"title": "Below", "content": {"type": "map", "maps": ["Cave"]}}]}}"""
    val id = assertNotNull(upload(meadow(extra = listOf("layouts/tracker.jsonc" to layouts))).pack).id
    assertEquals(listOf(PackTab("Below", listOf("Cave"))), prepared(id).tabs)
    val old = ApiJson.encodeToJsonElement(PreparedPack.serializer(), prepared(id)).jsonObject
    dir.resolve(id).resolve("pack.json").writeText(JsonObject(old - "tabs").toString())
    assertEquals(emptyList(), prepared(id).tabs)
  }

  @Test
  fun `each matched check's section is in its pack json`() {
    val id = assertNotNull(upload(meadow()).pack).id
    assertEquals(mapOf("Bucket" to "@Old Well/Bucket", "Chest" to "@Oak/Chest"), prepared(id).checkSections)
  }

  @Test
  fun `PopTracker's copy of the pack in use is written once, used again, and written anew once the pack was prepared again`() {
    val id = assertNotNull(upload(meadow()).pack).id
    val copies = dir.resolveSibling("${dir.fileName}-copies")
    assertNull(runBlocking { packs.inUse("Meadow Quest") })
    runBlocking { packs.set(id, TrackerPackSetting("Meadow Quest", null, inUse = true)) }
    assertNull(runBlocking { packs.inUse("Lantern Run") })
    val pack = assertNotNull(runBlocking { packs.inUse("Meadow Quest") })
    assertEquals(id, pack.id)
    val copy = runBlocking { packs.runCopy(pack, copies) }
    assertEquals("$id~~r$PACK_READER~c$RUN_COPY", copy.name)
    assertTrue("rg_pack_init.lua" in copy.resolve("scripts/init.lua").readText())
    assertTrue("@Old Well/Bucket" in copy.resolve("scripts/rg_sections.lua").readText())
    // Used again while the pack is as it was
    copy.resolve("marker").writeText("kept")
    assertEquals(copy, runBlocking { packs.runCopy(pack, copies) })
    assertTrue(copy.resolve("marker").exists())
    // Prepared again (its pack json written anew): another stamp, a new copy in the same place
    val json = dir.resolve(id).resolve("pack.json")
    json.writeText(json.readText())
    Files.setLastModifiedTime(json, java.nio.file.attribute.FileTime.fromMillis(Files.getLastModifiedTime(json).toMillis() + 5_000))
    val again = assertNotNull(runBlocking { packs.inUse("Meadow Quest") })
    assertTrue(again.stamp != pack.stamp)
    assertEquals(copy, runBlocking { packs.runCopy(again, copies) })
    assertFalse(copy.resolve("marker").exists())
    // Out of use: none
    runBlocking { packs.set(id, TrackerPackSetting("Meadow Quest", null, inUse = false)) }
    assertNull(runBlocking { packs.inUse("Meadow Quest") })
    assertEquals(listOf(copy.name), copies.listDirectoryEntries().map { it.name })
  }

  @Test
  fun `a copy an earlier revision wrote is written anew once, without the pack being prepared again`() {
    val manifest = "\uFEFF" + """{"name": "Meadow Map Pack", "game_name": "meadow quest", "package_uid": "meadow pack", """ +
      """"package_version": "1", "versions_url": "https://example.invalid/versions.json"}"""
    val id = assertNotNull(
      upload(
        zip(
          "manifest.json" to manifest,
          "scripts/init.lua" to """Tracker:AddMaps("maps/maps.json") Tracker:AddLocations("locations/world.json")""",
          "maps/maps.json" to """[{"name": "Overworld", "img": "images/overworld.png"}]""",
          "locations/world.json" to """[{"name": "Old Well", "sections": [{"name": "Bucket"}], "map_locations": [{"map": "Overworld", "x": 1, "y": 2}]}]""",
          "images/overworld.png" to png(64, 48),
        ),
      ).pack,
    ).id
    runBlocking { packs.set(id, TrackerPackSetting("Meadow Quest", null, inUse = true)) }
    val pack = assertNotNull(runBlocking { packs.inUse("Meadow Quest") })
    // The copy as the revision before wrote it, of this very preparation: its manifest as uploaded
    val copies = dir.resolveSibling("${dir.fileName}-earlier-copies")
    val earlier = Files.createDirectories(copies.resolve("$id~~r$PACK_READER"))
    earlier.resolve("manifest.json").writeText(manifest)
    earlier.resolve(".randogeddon-stamp").writeText(pack.stamp)
    val copy = runBlocking { packs.runCopy(pack, copies) }
    assertEquals("$id~~r$PACK_READER~c$RUN_COPY", copy.name)
    assertEquals(listOf(copy.name), copies.listDirectoryEntries().map { it.name })
    val written = copy.resolve("manifest.json").readText()
    assertFalse("versions_url" in written, written)
    assertTrue(written.startsWith("{\"name\":\"Meadow Map Pack\""), written)
    // Once: used again after that; the pack wasn't prepared again
    copy.resolve("marker").writeText("kept")
    assertEquals(copy, runBlocking { packs.runCopy(pack, copies) })
    assertTrue(copy.resolve("marker").exists())
    assertEquals(PACK_READER, prepared(id).reader)
    assertEquals(0, runBlocking { packs.refresh() })
  }

  /** What the stand-in for pack_sprites.py was asked, and the sheet it makes (every image at its corner). */
  private val baked = mutableListOf<List<SpriteImage>>()
  private var sheetBytes = png(20, 10)
  private val baker: SpriteBaker = { _, images ->
    baked += images
    SpriteSheets(listOf(SpriteSheet(sheetBytes, 20, 10)), images.associate { it.key to PackSprite(0, 0, 0, 8, 8, 32, 32) }, listOf("A note of the sheets"))
  }

  private fun baking(sprites: SpriteBaker = baker) = TrackerPacks(
    dir, games = { PackGames("0.6.8", listOf("Meadow Quest")) }, locations = { mapOf("Bucket" to 1L, "Chest" to 2L) }, sprites = sprites,
  )

  private val itemFiles = listOf(
    "items/items.json" to """
      [{"name": "Lantern", "type": "toggle", "img": "/images/Lantern.png", "codes": "lantern"},
       {"name": "Rope", "type": "consumable", "img": "images/rope.png", "codes": "rope"}]
    """.trimIndent(),
    "layouts/tracker.json" to """
      {"tracker_default": {"type": "itemgrid", "rows": [["lantern", "rope", "", "lua_item"]]},
       "tracker_broadcast": {"type": "itemgrid", "item_size": 4, "rows": [["lantern"]]}}
    """.trimIndent(),
    "images/lantern.png" to png(32, 32),
    "images/rope.png" to png(16, 16),
  )

  private fun upload(with: TrackerPacks, bytes: ByteArray, replace: Boolean = false) =
    runBlocking { with.upload(TrackerPackUpload("meadow.zip", Base64.getEncoder().encodeToString(bytes), replace)) }

  @Test
  fun `a pack's item grid is prepared with its images on sheets, and a sheet no longer named goes`() {
    val packs = baking()
    val info = assertNotNull(upload(packs, meadow(extra = itemFiles)).pack)
    assertEquals(3, info.itemsAll)
    assertEquals(1, info.itemsCompact)
    val items = assertNotNull(prepared(info.id).items)
    assertEquals(listOf("lantern", "rope", "lua_item"), items.items.map { it.code })
    assertEquals(48, items.compact?.width)
    // Each image once, its largest cell, its entry in the zip
    assertEquals(
      listOf(SpriteImage("images/lantern.png", "images/lantern.png", 48, 48), SpriteImage("images/rope.png", "images/rope.png", 32, 32)),
      baked.single(),
    )
    val sheet = items.sheets.single()
    assertTrue(sheet.file.matches(Regex("items/0-[0-9a-f]{16}\\.png")), sheet.file)
    assertEquals("image/png", sheet.type)
    assertEquals(sheet.file.substringAfter('-').removeSuffix(".png"), sheet.hash)
    assertEquals(20 to 10, sheet.width to sheet.height)
    val home = dir.resolve(info.id)
    assertTrue(png(20, 10).contentEquals(home.resolve(sheet.file).readBytes()))
    assertEquals(setOf("images/lantern.png", "images/rope.png"), items.sprites.keys)
    assertTrue("A note of the sheets" in prepared(info.id).notes, prepared(info.id).notes.toString())
    // Prepared again with another sheet: the one before goes
    sheetBytes = png(20, 12)
    assertNotNull(upload(packs, meadow(extra = itemFiles), replace = true).pack)
    val again = prepared(info.id).items!!.sheets.single()
    assertTrue(again.file != sheet.file)
    assertEquals(listOf(again.file.removePrefix("items/")), home.resolve("items").listDirectoryEntries().map { it.name })
    // No item layout any more: no item grid, no sheets
    assertNotNull(upload(packs, meadow(), replace = true).pack)
    assertNull(prepared(info.id).items)
    assertTrue(home.resolve("items").listDirectoryEntries().isEmpty())
    assertEquals(0, runBlocking { packs.list() }.packs.single().itemsAll)
  }

  @Test
  fun `a pack whose sheets can't be made keeps its item grid without pictures, and one of an older reader gets its grid`() {
    val failing = baking { _, _ -> error("Python failed") }
    val id = assertNotNull(upload(failing, meadow(extra = itemFiles)).pack).id
    val items = assertNotNull(prepared(id).items)
    assertTrue(items.sheets.isEmpty())
    assertTrue(items.sprites.isEmpty())
    assertEquals(3, items.items.size)
    assertTrue(prepared(id).notes.any { "Python failed" in it }, prepared(id).notes.toString())
    // As reader 4 left it: no item grid; prepared again by itself, with one
    assertEquals(5, PACK_READER)
    val old = ApiJson.encodeToJsonElement(PreparedPack.serializer(), prepared(id).copy(reader = 4, items = null)).jsonObject
    dir.resolve(id).resolve("pack.json").writeText(JsonObject(old - "items").toString())
    assertNull(prepared(id).items)
    val info = runBlocking { baking().list() }.packs.single()
    assertEquals(3, info.itemsAll)
    assertEquals(PACK_READER, prepared(id).reader)
    assertEquals(1, prepared(id).items?.sheets?.size)
  }

  @Test
  fun `a pack's ID is its uid (or name) and version, safe as a directory's name`() {
    fun id(uid: String?, name: String, version: String?) = packId(PackManifest(name, null, uid, version, emptyList()))
    assertEquals("meadow_pack-1.2.0", id("meadow pack", "Meadow", "1.2.0"))
    assertEquals("Meadow_Map-v2", id(null, "Meadow Map", "v2"))
    assertEquals("etc_passwd", id("../etc/passwd", "x", null))
    assertEquals("pack", id(null, "...", ""))
    assertEquals("Meadow Quest", suggestion("meadow QUEST", listOf("Lantern Run", "Meadow Quest")))
    assertEquals("meadow quest", suggestion("meadow quest", listOf("Meadow Quest", "meadow quest")))
    assertNull(suggestion("Nowhere", listOf("Meadow Quest")))
    assertNull(suggestion(null, listOf("Meadow Quest")))
  }
}
