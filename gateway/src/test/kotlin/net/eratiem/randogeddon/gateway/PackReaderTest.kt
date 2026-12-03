package net.eratiem.randogeddon.gateway

import java.io.ByteArrayOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.PackPlace
import net.eratiem.randogeddon.shared.PackTab

/** A pack's zip read as data: made-up packs, built here (no real pack's content). */
class PackReaderTest {
  private val manifest = """
    // A made-up pack
    {
      "name": "Meadow Map Pack",
      "game_name": "Meadow Quest",
      "package_uid": "meadow_pack",
      "package_version": "1.2.0",
      /* its variants */
      "variants": {
        "full": {"display_name": "Full map", "flags": ["map"],},
        "items": {"display_name": "Items only", "flags": [],},
      },
    }
  """.trimIndent()

  private val maps = """
    [
      // the overworld
      {"name": "Overworld", "img": "images/overworld.png", "location_size": 20, "location_border_thickness": 2,},
      {"name": "Cave", "img": "images/cave.png"},
    ]
  """.trimIndent()

  @Test
  fun `comments and trailing commas are read, a file that doesn't parse is left out and named`() {
    val pack = readPack(
      zip(
        "manifest.json" to manifest,
        "maps.json" to maps,
        "world.json" to """[{"name": "Old Well", "sections": [{"name": "Bucket",},], "map_locations": [{"map": "Overworld", "x": 100, "y": 50,},],},]""",
        "broken.json" to """[{"name": "Nowhere", "sections": [""",
      ),
    )
    assertEquals("Meadow Map Pack", pack.manifest.name)
    assertEquals("Meadow Quest", pack.manifest.gameName)
    assertEquals("meadow_pack", pack.manifest.uid)
    assertEquals("1.2.0", pack.manifest.version)
    assertEquals(listOf(PackVariant("full", "Full map", listOf("map")), PackVariant("items", "Items only", emptyList())), pack.manifest.variants)
    val layout = pack.layout("full", mapOf("Bucket" to 1L))
    assertEquals(listOf("Overworld", "Cave"), layout.maps.map { it.name })
    assertEquals(20, layout.maps[0].size)
    assertEquals(2, layout.maps[0].border)
    // A map without its own: our defaults
    assertEquals(16, layout.maps[1].size)
    assertEquals(listOf(PackPlace("Old Well", "", 100, 50, 20, listOf("Bucket"))), layout.maps[0].places)
    assertTrue(layout.notes.any { "broken.json" in it && "doesn't parse" in it }, layout.notes.toString())
  }

  @Test
  fun `a pack inside one folder has that folder as its root`() {
    val pack = readPack(
      zip(
        "Meadow Pack/manifest.json" to """{"name": "Meadow"}""",
        "Meadow Pack/maps/maps.json" to maps,
        "Meadow Pack/images/overworld.png" to png(4, 3),
        "Meadow Pack/scripts/init.lua" to """Tracker:AddMaps("maps/maps.json")""",
      ),
    )
    assertEquals("Meadow Pack/", pack.root)
    assertTrue("images/overworld.png" in pack.files)
    // No variants: the root alone
    assertEquals(listOf(""), pack.variants.map { it.key })
    val layout = pack.layout("", null)
    assertEquals("images/overworld.png", layout.maps[0].image)
    // The second map's image isn't there: named in the notes
    assertNull(layout.maps[1].image)
    assertTrue(layout.notes.any { "images/cave.png" in it }, layout.notes.toString())
    // Its bytes, read from the zip once more
    assertEquals(png(4, 3).toList(), pack.read(setOf("images/overworld.png"), MAX_PACK_IMAGE).getValue("images/overworld.png")!!.toList())
  }

  @Test
  fun `a variant's file is taken over the root's of the same path, and another variant's never`() {
    val pack = readPack(
      zip(
        "manifest.json" to manifest,
        "scripts/init.lua" to """Tracker:AddMaps("maps/maps.json")""",
        "maps/maps.json" to maps,
        "full/maps/maps.json" to """[{"name": "Big Overworld", "img": "images/overworld.png", "location_size": 24}]""",
        "full/images/overworld.png" to png(8, 8),
        "images/overworld.png" to png(2, 2),
        // Only the items variant's: not the full one's
        "items/scripts/extra.lua" to """Tracker:AddMaps("items/extra.json")""",
      ),
    )
    val full = pack.layout("full", null)
    assertEquals(listOf("Big Overworld"), full.maps.map { it.name })
    assertEquals(24, full.maps[0].size)
    assertEquals("full/images/overworld.png", full.maps[0].image)
    assertEquals(listOf("Overworld", "Cave"), pack.layout("items", null).maps.map { it.name })
    assertEquals(listOf(1, 2), pack.variants.map { pack.mapsOf(it.key).size })
  }

  @Test
  fun `the maps and locations files are the ones the Lua names, else the ones that look like them`() {
    val lua = """
      -- Tracker:AddMaps("old/maps.json")
      Tracker:AddMaps("maps/maps.json")
      Tracker : AddLocations( 'locations/overworld.json' )
      --[[ Tracker:AddLocations("locations/old.json") ]]
      Tracker:AddLocations("locations/" .. name .. ".json")
      Tracker:AddLocations("locations/missing.json")
    """.trimIndent()
    assertEquals(listOf("maps/maps.json"), declaredFiles(mapOf("init.lua" to lua), locations = false))
    assertEquals(listOf("locations/overworld.json", "locations/missing.json"), declaredFiles(mapOf("init.lua" to lua), locations = true))
    val world = """[{"name": "Old Well", "sections": [{"name": "Bucket"}], "map_locations": [{"map": "Overworld", "x": 1, "y": 2}]}]"""
    val other = """[{"name": "Elsewhere", "sections": [{"name": "Bucket"}], "map_locations": [{"map": "Overworld", "x": 9, "y": 9}]}]"""
    val named = readPack(
      zip(
        "manifest.json" to """{"name": "Meadow"}""", "init.lua" to lua, "maps/maps.json" to maps,
        "locations/overworld.json" to world, "locations/old.json" to other,
      ),
    ).layout("", mapOf("Bucket" to 1L))
    // Only the named file's location
    assertEquals(listOf("Old Well"), named.maps[0].places.map { it.name })
    assertTrue(named.notes.any { "locations/missing.json" in it }, named.notes.toString())
    // Without any call: by their content (a list of items has images too, but it is no maps file)
    val found = readPack(
      zip(
        "manifest.json" to """{"name": "Meadow"}""", "maps/maps.json" to maps, "locations/overworld.json" to world,
        "items/items.json" to """[{"name": "Lantern", "type": "toggle", "img": "images/lantern.png", "codes": "lantern"}]""",
      ),
    ).layout("", mapOf("Bucket" to 1L))
    assertEquals(listOf("Overworld", "Cave"), found.maps.map { it.name })
    assertEquals(listOf("Old Well"), found.maps[0].places.map { it.name })
  }

  @Test
  fun `jsonc files are JSON, the ones the Lua names in the pack's one folder with comments and trailing commas`() {
    val pack = readPack(
      zip(
        "Meadow Pack/manifest.json" to """{"name": "Meadow"}""",
        "Meadow Pack/scripts/init.lua" to """
          Tracker:AddMaps("maps/maps.jsonc")
          Tracker:AddLocations("locations/start.jsonc")
          Tracker:AddLocations("locations/cave.JSONC")
        """.trimIndent(),
        "Meadow Pack/scripts/ids.lua" to """LOCATION_MAPPING = { [7001] = {"@Old Well/Bucket"}, }""",
        "Meadow Pack/maps/maps.jsonc" to maps,
        "Meadow Pack/locations/start.jsonc" to """
          // the start
          [
            {"name": "Old Well", "sections": [{"name": "Bucket",},], "map_locations": [{"map": "Overworld", "x": 100, "y": 50,},],},
          ]
        """.trimIndent(),
        "Meadow Pack/locations/cave.JSONC" to """[/* the cave */ {"name": "Pool", "sections": [{"name": "Fish"}], "map_locations": [{"map": "Cave", "x": 7, "y": 8}]},]""",
        // Not named by the Lua: not taken, though it looks like a locations file
        "Meadow Pack/locations/old.jsonc" to """[{"name": "Elsewhere", "sections": [{"name": "Fish"}], "map_locations": [{"map": "Cave", "x": 9, "y": 9}]}]""",
        "Meadow Pack/images/overworld.png" to png(4, 3),
      ),
    )
    assertEquals("Meadow Pack/", pack.root)
    assertTrue("maps/maps.jsonc" in pack.texts)
    val layout = pack.layout("", mapOf("Bucket from the well" to 7001L, "Fish" to 2L))
    assertEquals(listOf("Overworld", "Cave"), layout.maps.map { it.name })
    assertEquals("images/overworld.png", layout.maps[0].image)
    assertEquals(listOf(PackPlace("Old Well", "", 100, 50, 20, listOf("Bucket from the well"))), layout.maps[0].places)
    assertEquals(listOf(PackPlace("Pool", "", 7, 8, 16, listOf("Fish"))), layout.maps[1].places)
    assertTrue(layout.notes.any { "1 entries; 0 IDs not of the game, 0 sections not found" in it }, layout.notes.toString())
    // Every named file found: only the image that isn't there is missing
    assertEquals(
      listOf("Map Cave: its image images/cave.png isn't in the pack"),
      layout.notes.filter { "isn't in the pack" in it || "No maps" in it || "doesn't parse" in it },
    )
  }

  @Test
  fun `jsonc files are found by their content too, and one over 8 MB isn't read`() {
    val layout = readPack(
      zip(
        "manifest.json" to """{"name": "Meadow"}""",
        "maps/maps.jsonc" to maps,
        "locations/world.jsonc" to """[{"name": "Old Well", "sections": [{"name": "Bucket"}], "map_locations": [{"map": "Overworld", "x": 1, "y": 2},],},]""",
        "huge.jsonc" to "[" + " ".repeat(8 * 1024 * 1024) + "]",
      ),
    ).layout("", mapOf("Bucket" to 1L))
    assertEquals(listOf("Overworld", "Cave"), layout.maps.map { it.name })
    assertEquals(listOf("Old Well"), layout.maps[0].places.map { it.name })
    assertTrue(layout.notes.any { "huge.jsonc" in it && "8 MB" in it }, layout.notes.toString())
  }

  @Test
  fun `a maps or locations file the Lua names that isn't in the pack is named in the notes`() {
    val layout = readPack(
      zip(
        "manifest.json" to """{"name": "Meadow"}""",
        "scripts/init.lua" to """Tracker:AddMaps("maps/maps.jsonc") Tracker:AddLocations("locations/start.jsonc") Tracker:AddMaps("maps/extra.txt")""",
        "maps/extra.txt" to maps,
      ),
    ).layout("", mapOf("Bucket" to 1L))
    assertTrue(layout.maps.isEmpty())
    assertTrue(layout.notes.any { "maps file maps/maps.jsonc, which isn't in the pack" in it }, layout.notes.toString())
    assertTrue(layout.notes.any { "locations file locations/start.jsonc, which isn't in the pack" in it }, layout.notes.toString())
    assertTrue(layout.notes.any { "maps/extra.txt" in it && "not read" in it }, layout.notes.toString())
    assertTrue(layout.notes.any { "No maps found" in it }, layout.notes.toString())
    // None of the named ones there: the files that look like one, and a note that says so
    val found = readPack(
      zip("manifest.json" to """{"name": "Meadow"}""", "scripts/init.lua" to """Tracker:AddMaps("maps/gone.json")""", "maps/maps.jsonc" to maps),
    ).layout("", null)
    assertEquals(listOf("Overworld", "Cave"), found.maps.map { it.name })
    assertTrue(found.notes.any { "taken by their content instead, maps/maps.jsonc" in it }, found.notes.toString())
  }

  @Test
  fun `numbers written as strings are numbers, and a place's map is found in other case where it is the only one`() {
    val layout = readPack(
      zip(
        "manifest.json" to """{"name": "Meadow"}""",
        "maps.jsonc" to """[{"name": "Overworld", "img": "images/overworld.png", "location_size": "24", "location_border_thickness": " 3 "}, {"name": "Cave", "img": "images/cave.png"}]""",
        "locations.jsonc" to """
          [
            {"name": "Old Well", "sections": [{"name": "Bucket", "item_count": "2"}], "map_locations": [{"map": "Overworld", "x": "100", "y": "50", "size": "30"}]},
            {"name": "Pool", "sections": [{"name": "Fish"}], "map_locations": [{"map": "cave", "x": 7.6, "y": "8"}]},
            {"name": "Nowhere", "sections": [{"name": "Chest"}], "map_locations": [{"map": "Overworld", "x": "left", "y": 1}]}
          ]
        """.trimIndent(),
      ),
    ).layout("", mapOf("Bucket" to 1L, "Fish" to 2L, "Chest" to 3L))
    assertEquals(24, layout.maps[0].size)
    assertEquals(3, layout.maps[0].border)
    assertEquals(listOf(PackPlace("Old Well", "", 100, 50, 30, listOf("Bucket"))), layout.maps[0].places)
    assertEquals(listOf(PackPlace("Pool", "", 8, 8, 16, listOf("Fish"))), layout.maps[1].places)
    // A string that is no number: no place
    assertEquals(2, layout.placed)
    assertTrue(layout.notes.none { "doesn't have" in it }, layout.notes.toString())
  }

  private val world = """
    [
      {
        "name": "Overworld",
        "children": [
          {"name": "Old Well", "sections": [{"name": "Bucket"}], "map_locations": [{"map": "Overworld", "x": 100, "y": 50}]},
          {"name": "Hollow Oak", "sections": [{"name": "Chest"}], "map_locations": [{"map": "Overworld", "x": 30, "y": 40, "size": 12}]}
        ]
      },
      {
        "name": "Cave",
        "children": [
          {"name": "Hollow Oak", "sections": [{"name": "Chest"}], "map_locations": [{"map": "Cave", "x": 5, "y": 6}]},
          {"name": "Pool", "sections": [{"name": "Fish"}], "map_locations": [{"map": "Cave", "x": 7, "y": 8}]}
        ]
      },
      {"name": "Bucket Room", "parent": "@Overworld/Old Well", "sections": [{"name": "Rope"}], "map_locations": [{"map": "Overworld", "x": 101, "y": 51}]},
      {"name": "Signpost", "sections": [{"ref": "Cave/Pool/Fish"}, {"ref": "Nowhere/Thing"}], "map_locations": [{"map": "Overworld", "x": 2, "y": 3}]}
    ]
  """.trimIndent()

  private fun meadow(lua: String) = readPack(
    zip("manifest.json" to """{"name": "Meadow"}""", "maps/maps.json" to maps, "locations/world.json" to world, "scripts/ids.lua" to lua),
  )

  @Test
  fun `an ID table named Locations MAPPING is read as Ship of Harkinian's pack names it`() {
    val table = idTable(
      """
      Locations.MAPPING = {
      	--[1] = {{"@Links Pocket"}},
      	[2] = {{"@Deku Tree/Boss Room/Queen Gohma"}},
      	[3] = {{"@Dodongo's Cavern/Boss Room/King Dodongo"}},
      }
      """.trimIndent(),
    )!!
    assertEquals(listOf(2L to listOf("@Deku Tree/Boss Room/Queen Gohma"), 3L to listOf("@Dodongo's Cavern/Boss Room/King Dodongo")), table.entries)
    assertEquals(0, table.skipped)
    // Items.MAPPING is no location table
    assertEquals(null, idTable("""Items.MAPPING = { [1] = {{"kokiri_sword", "toggle"}} }"""))
  }

  @Test
  fun `the pack's ID table links sections to the game's locations by ID`() {
    val lua = """
      -- The made-up IDs
      LOCATION_MAPPING = {
        [7001] = {"@Overworld/Old Well/Bucket"},
        [7002] = {"@Hollow Oak/Chest", "@Cave/Hollow Oak/Chest"},
        [BASE + 3] = {"@Cave/Pool/Fish"},
        [7004] = {"@Oak/Chest"},
        [0x1B5D] = {{"@Old Well/Bucket Room/Rope"}},
        [9999] = {"@Overworld/Old Well/Bucket"},
      }
    """.trimIndent()
    val table = idTable(lua)!!
    assertEquals(listOf(7001L, 7002L, 7004L, 7005L, 9999L), table.entries.map { it.first })
    assertEquals(listOf("@Hollow Oak/Chest", "@Cave/Hollow Oak/Chest"), table.entries[1].second)
    assertEquals(1, table.skipped)
    val layout = meadow(lua).layout(
      "", mapOf("Well Bucket" to 7001L, "Cave Oak Chest" to 7002L, "Rope Room" to 7005L, "Fish" to 7003L, "Lost" to 7004L),
    )
    val overworld = layout.maps[0].places.associateBy { it.name }
    val cave = layout.maps[1].places.associateBy { it.name }
    assertEquals(listOf("Well Bucket"), overworld.getValue("Old Well").checks)
    // Ambiguous for "Hollow Oak/Chest": only the one named in full got it; the overworld's found nothing by its name
    assertEquals(listOf("Cave Oak Chest"), cave.getValue("Hollow Oak").checks)
    assertTrue("Hollow Oak" !in overworld)
    // Under its parent ("parent"), not where its file has it
    assertEquals("Overworld/Old Well", overworld.getValue("Bucket Room").area)
    assertEquals(listOf("Rope Room"), overworld.getValue("Bucket Room").checks)
    assertTrue(layout.notes.any { "5 entries; 1 IDs not of the game, 2 sections not found or not one alone, 1 lines skipped" in it }, layout.notes.toString())
    // What names no section alone, and why
    assertEquals(listOf("@Hollow Oak/Chest: 2 locations of that path", "@Oak/Chest: no such location"), layout.idUnresolved)
    assertEquals(3, layout.idResolved)
    assertTrue(layout.notes.any { "for example: @Hollow Oak/Chest (2 locations of that path); @Oak/Chest (no such location)" in it }, layout.notes.toString())
  }

  @Test
  fun `an ID table's keys by a name the Lua assigns a number, plus or minus a number`() {
    val ids = """
      LOCATION_MAPPING = {
        [BASE_ID + 1] = {{"@Overworld/Old Well/Bucket"}, "toggle"},
        -- Two IDs of one section: two checks of it
        [3 + BASE_ID] = {{"@Cave/Pool/Fish"}, "progressive"},
        [ BASE_ID+4 ] = {{"@Cave/Pool/Fish"}, "progressive"},
        [HEX_BASE - 0x10] = {"@Old Well/Bucket Room/Rope"},
        [HEX_BASE] = {
          {{"@Cave/Hollow Oak/Chest", "toggle"}},
          {"lever", "toggle"},
        },
        [TWICE + 1] = {{"@Overworld/Old Well/Bucket"}, "toggle"},
        [COMPUTED] = {{"@Overworld/Old Well/Bucket"}, "toggle"},
        [NOWHERE + 2] = {{"@Overworld/Old Well/Bucket"}, "toggle"},
        [TWICE + 3] = {{"@Overworld/Old Well/Bucket"}, "toggle"},
      }
    """.trimIndent()
    val pack = readPack(
      zip(
        "manifest.json" to manifest, "maps/maps.json" to maps, "locations/world.json" to world,
        "scripts/ids.lua" to ids,
        "scripts/base.lua" to "BASE_ID = 7000\nlocal HEX_BASE = 0x1B58 -- the same\nTWICE = 1\nlocal settings = {\n  NOWHERE = 5,\n}",
        "scripts/more.lua" to "BASE_ID = 7000;\nTWICE = 2\nCOMPUTED = BASE_ID + 9\nif ready then NOWHERE = 4 end",
        // Another variant's: not the full one's
        "items/scripts/base.lua" to "BASE_ID = 1",
      ),
    )
    val constants = luaConstants(pack.texts.filterKeys { !it.startsWith("items/") && it.endsWith(".lua") }.values)
    assertEquals(mapOf("BASE_ID" to 7000L, "HEX_BASE" to 7000L), constants.numbers)
    assertEquals("assigned other than a number", constants.why("COMPUTED"))
    assertEquals("assigned 2 different numbers", constants.why("TWICE"))
    // A table's field (`NOWHERE = 5,`) and a name assigned within a line aren't the Lua's names
    assertEquals("never assigned a number", constants.why("NOWHERE"))
    val table = pack.idTables("full").single()
    assertEquals(
      listOf(
        7001L to listOf("@Overworld/Old Well/Bucket"), 7003L to listOf("@Cave/Pool/Fish"), 7004L to listOf("@Cave/Pool/Fish"),
        6984L to listOf("@Old Well/Bucket Room/Rope"), 7000L to listOf("@Cave/Hollow Oak/Chest"),
      ),
      table.entries,
    )
    // The keys by a name without a number: their lines skipped, each name once
    assertEquals(4, table.skipped)
    assertEquals(listOf("TWICE", "COMPUTED", "NOWHERE"), table.unresolved.keys.toList())
    // Without the numbers, nothing but the skipped lines
    assertEquals(9, idTable(ids)!!.skipped)
    val layout = pack.layout(
      "full", mapOf("Well Bucket" to 7001L, "First Fish" to 7003L, "Second Fish" to 7004L, "Rope Room" to 6984L, "Cave Oak Chest" to 7000L),
    )
    val cave = layout.maps[1].places.associateBy { it.name }
    assertEquals(listOf("First Fish", "Second Fish"), cave.getValue("Pool").checks)
    assertEquals(listOf("Cave Oak Chest"), cave.getValue("Hollow Oak").checks)
    assertEquals(listOf("Rope Room"), layout.maps[0].places.single { it.name == "Bucket Room" }.checks)
    assertEquals(5, layout.placed)
    // Each section once among those without a check: Bucket, the two Chests, Fish, Rope all have one but the overworld's Chest
    assertEquals(1, layout.unmatched)
    assertEquals(
      listOf("TWICE: assigned 2 different numbers", "COMPUTED: assigned other than a number", "NOWHERE: never assigned a number"),
      layout.idNames,
    )
    assertTrue(
      layout.notes.any {
        "5 entries; 0 IDs not of the game, 0 sections not found or not one alone, 4 lines skipped (keys by a name without a number: " +
          "TWICE, assigned 2 different numbers; COMPUTED, assigned other than a number; NOWHERE, never assigned a number)" in it
      },
      layout.notes.toString(),
    )
  }

  @Test
  fun `an ID table entry's end is found with braces nested and in strings`() {
    val table = idTable(
      """
      LOCATION_MAPPING = {
        [1] = {{"@Old Well/Bucket", "{toggle}"}, {{"@Cave/Pool/Fish"}}, "}"},
        [2] = {
          {"@Hollow Oak/Chest"},
        },
        [3] = "@Old Well/Bucket",
        [4] = {{"lever", "toggle"}},
      }
      """.trimIndent(),
    )!!
    assertEquals(
      listOf(1L to listOf("@Old Well/Bucket", "@Cave/Pool/Fish"), 2L to listOf("@Hollow Oak/Chest"), 3L to listOf("@Old Well/Bucket")),
      table.entries,
    )
    // The entry without an `@` string
    assertEquals(1, table.skipped)
  }

  @Test
  fun `a location without a name is one, as PopTracker has it, and a path names the location of that ID first`() {
    val locations = """
      [
        {
          "name": "Valley",
          "sections": [{"name": "Gold"}, {"name": "Silver"}],
          "map_locations": [{"map": "Overworld", "x": 1, "y": 1}],
          "children": [
            // A place for one of the valley's sections, without a name of its own
            {"sections": [{"ref": "Valley/Gold"}], "map_locations": [{"map": "Cave", "x": 5, "y": 6}]},
            {"name": "", "sections": [{"ref": "Valley/Silver"}], "map_locations": [{"map": "Cave", "x": 7, "y": 8}]}
          ]
        },
        // A second Valley, below the overworld: "Valley" is the first one's ID, so it names that one (as in PopTracker)
        {"name": "Overworld", "children": [{"name": "Valley", "sections": [{"ref": "Valley/Gold"}], "map_locations": [{"map": "Overworld", "x": 9, "y": 9}]}]}
      ]
    """.trimIndent()
    val layout = readPack(
      zip(
        "manifest.json" to """{"name": "Meadow"}""", "maps.json" to maps, "locations.json" to locations,
        "ids.lua" to """LOCATION_MAPPING = { [1] = {"@Valley/Gold"}, [2] = {"@Valley/Silver"} }""",
      ),
    ).layout("", mapOf("Gold" to 1L, "Silver" to 2L))
    assertEquals(5, layout.locationsRead)
    assertEquals(listOf(PackPlace("", "Valley", 5, 6, 16, listOf("Gold")), PackPlace("", "Valley", 7, 8, 16, listOf("Silver"))), layout.maps[1].places)
    assertEquals(
      listOf(PackPlace("Valley", "", 1, 1, 20, listOf("Gold", "Silver")), PackPlace("Valley", "Overworld", 9, 9, 20, listOf("Gold"))),
      layout.maps[0].places,
    )
    assertEquals(2, layout.placed)
    assertEquals(2, layout.idResolved)
    assertTrue(layout.notes.none { "without a name" in it }, layout.notes.toString())
    // Its ID as PopTracker's: its parent's and `/`; a ref is no section of its own
    assertEquals(listOf("@Valley/Gold", "@Valley/Silver"), layout.sections.map { it.code })
  }

  @Test
  fun `each matched check names its section as PopTracker does, the ID table's first, a ref's target, else by name`() {
    val locations = """
      [
        {"name": "Valley", "sections": [{"name": "Gold"}, {"name": "Silver"}], "map_locations": [{"map": "Overworld", "x": 1, "y": 1}],
          "children": [{"name": "Shrine", "sections": [{"ref": "Valley/Gold"}], "map_locations": [{"map": "Cave", "x": 2, "y": 2}]}]},
        {"name": "Bucket", "sections": [{}], "map_locations": [{"map": "Overworld", "x": 3, "y": 3}]},
        {"name": "Mill", "sections": [{"name": "Flour"}], "map_locations": [{"map": "Overworld", "x": 4, "y": 4}]}
      ]
    """.trimIndent()
    val layout = readPack(
      zip(
        "manifest.json" to """{"name": "Meadow"}""", "maps.json" to maps, "locations.json" to locations,
        // One location for two sections: the first counts
        "ids.lua" to """LOCATION_MAPPING = { [1] = {"@Valley/Silver", "@Valley/Gold"} }""",
      ),
    ).layout("", mapOf("Treasure" to 1L, "Bucket" to 2L, "Flour" to 3L, "Elsewhere" to 4L))
    assertEquals(mapOf("Treasure" to "@Valley/Silver", "Bucket" to "@Bucket/", "Flour" to "@Mill/Flour"), layout.checkSections)
    // The shrine (a ref to the valley's gold) shows what the valley's gold stands for: the same location, the same section
    assertEquals(listOf("Treasure"), layout.maps[1].places.single().checks)
    assertTrue(layout.checkSections.values.all { code -> layout.sections.any { it.code == code } })
    // Without a game nothing is matched
    assertEquals(emptyMap(), readPack(zip("manifest.json" to """{"name": "Meadow"}""", "maps.json" to maps, "locations.json" to locations)).layout("", null).checkSections)
  }

  private val layouts = """
    {
      // the main view
      "tracker_default": {
        "type": "container",
        "content": {
          "type": "tabbed",
          "tabs": [
            {
              "title": "World",
              "content": {
                "type": "dock",
                "content": [
                  {"type": "group", "header": "Above", "content": {"type": "map", "maps": ["overworld"]}},
                  {
                    "type": "tabbed",
                    "tabs": [
                      {"title": "Underground", "content": {"type": "layout", "key": "cave_view"}},
                      {"title": "Items", "content": {"type": "itemgrid", "rows": [["lantern"]]}},
                    ],
                  },
                ],
              },
            },
            {"title": "Everything", "content": {"type": "array", "content": [{"type": "map"}, {"type": "map", "maps": ["Cave"]}]}},
            {"title": "Loop", "content": {"type": "layout", "key": "loop_a"}},
            {"title": "Elsewhere", "content": {"type": "map", "maps": ["Nowhere"]}},
          ],
        },
      },
      "cave_view": {"type": "array", "content": [{"type": "map", "maps": ["Cave", "Cave"]}]},
      "loop_a": {"type": "container", "content": [{"type": "layout", "key": "loop_b"}, {"type": "map", "maps": ["Cave"]}]},
      "loop_b": {"type": "layout", "key": "loop_a"},
    }
  """.trimIndent()

  @Test
  fun `the tabs of the layouts the Lua names, each with the maps shown below it`() {
    val layout = readPack(
      zip(
        "manifest.json" to """{"name": "Meadow"}""",
        "scripts/init.lua" to """
          Tracker:AddMaps("maps/maps.json")
          Tracker:AddLayouts("layouts/items.jsonc")
          Tracker:AddLayouts("layouts/tracker.jsonc")
          -- Tracker:AddLayouts("layouts/old.json")
        """.trimIndent(),
        "maps/maps.json" to maps,
        // Named first: its tab comes first, the same title's maps after it are added
        "layouts/items.jsonc" to """{"tracker_horizontal": {"type": "tabbed", "tabs": [{"title": "Underground", "content": {"type": "map", "maps": ["Overworld"]}}]}}""",
        "layouts/tracker.jsonc" to layouts,
        "layouts/old.json" to """{"tracker_default": {"type": "tabbed", "tabs": [{"title": "Old", "content": {"type": "map", "maps": ["Cave"]}}]}}""",
      ),
    ).layout("", null)
    // World: its own map (in other case) and its inner tab's; a map view of every map, a tab without a map or with
    // none of the variant's: not listed; the loop followed once
    assertEquals(
      listOf(PackTab("Underground", listOf("Overworld", "Cave")), PackTab("World", listOf("Overworld", "Cave")), PackTab("Loop", listOf("Cave"))),
      layout.tabs,
    )
  }

  @Test
  fun `layouts are found by their content too, a layout of a later file replaces one of its name`() {
    val layout = readPack(
      zip(
        "manifest.json" to """{"name": "Meadow"}""",
        "maps.jsonc" to maps,
        "layouts/a.jsonc" to """{"tracker_default": {"type": "tabbed", "tabs": [{"title": "Old", "content": {"type": "map", "maps": ["Cave"]}}]}}""",
        "layouts/b.json" to """{"tracker_default": {"type": "tabbed", "tabs": [{"title": "Map", "content": {"type": "map", "maps": ["CAVE"]}}]}}""",
        // An object that is no layouts file, and one of an older shape
        "settings.json" to """{"theme": {"colour": "green"}, "tabs": 2}""",
        "layouts/c.json" to """{"layouts": {"other": {"type": "tabbed", "tabs": [{"title": "Sky", "content": {"type": "map", "maps": ["Overworld"]}}]}}}""",
      ),
    ).layout("", null)
    assertEquals(listOf(PackTab("Map", listOf("Cave")), PackTab("Sky", listOf("Overworld"))), layout.tabs)
    // A variant without maps has no tabs to tell
    assertEquals(emptyList(), readPack(zip("manifest.json" to """{"name": "Meadow"}""", "layouts/b.json" to layouts)).layout("", null).tabs)
  }

  @Test
  fun `a section with ref stands for the section it names`() {
    val layout = meadow("").layout("", mapOf("Fish" to 1L))
    val signpost = layout.maps[0].places.single { it.name == "Signpost" }
    assertEquals(listOf("Fish"), signpost.checks)
    // The square's own place and size, the map's size where it gives none
    assertEquals(PackPlace("Signpost", "", 2, 3, 20, listOf("Fish")), signpost)
    assertEquals(PackPlace("Pool", "Cave", 7, 8, 16, listOf("Fish")), layout.maps[1].places.single())
    // A ref isn't a check of its own: of the five (Bucket, the two Chests, Fish, Rope) four found nothing
    assertEquals(4, layout.unmatched)
    assertEquals(1, layout.placed)
    assertEquals(1, layout.locations)
  }

  @Test
  fun `by name the section's own first, the location's where it is alone, then the location with the section`() {
    val locations = """
      [
        {"name": "Shrine", "sections": [{"name": "Offering"}], "map_locations": [{"map": "Overworld", "x": 1, "y": 1}]},
        {"name": "Lone Tree", "sections": [{"name": "Apple"}], "map_locations": [{"map": "Overworld", "x": 2, "y": 2}]},
        {"name": "Tower", "sections": [{"name": "Top"}, {"name": "Base"}], "map_locations": [{"map": "Overworld", "x": 3, "y": 3}]},
        {"name": "Mill", "sections": [{"name": "Sack"}], "map_locations": [{"map": "Overworld", "x": 4, "y": 4}]},
        {"name": "Gate", "sections": [{}, {"name": "Lock"}, {"name": "Banner", "hosted_item": "banner"}], "map_locations": [{"map": "Overworld", "x": 5, "y": 5}]},
        {"name": "Pond", "sections": [{"name": "Frog"}], "map_locations": [{"map": "Overworld", "x": 6, "y": 6}]}
      ]
    """.trimIndent()
    val names = listOf("Offering", "Shrine - Offering", "Lone Tree", "Tower", "Tower: Top", "Tower Base", "Mill - Sack", "Gate", "Gate - Lock", "Elsewhere")
    val layout = readPack(zip("manifest.json" to """{"name": "Meadow"}""", "maps.json" to maps, "locations.json" to locations))
      .layout("", names.withIndex().associate { (i, name) -> name to i.toLong() })
    val places = layout.maps[0].places.associate { it.name to it.checks }
    assertEquals(listOf("Offering"), places["Shrine"])
    assertEquals(listOf("Lone Tree"), places["Lone Tree"])
    assertEquals(listOf("Tower: Top", "Tower Base"), places["Tower"])
    assertEquals(listOf("Mill - Sack"), places["Mill"])
    // The only unnamed section: the location's name; a hosted item is no check
    assertEquals(listOf("Gate", "Gate - Lock"), places["Gate"])
    assertNull(places["Pond"])
    assertEquals(1, layout.unmatched)
    assertEquals(10, layout.locations)
    // Not "Shrine - Offering" (the section's own name came first), "Tower" (two sections) or "Elsewhere"
    assertEquals(7, layout.placed)
  }

  @Test
  fun `a zip that leads out, holds too much or isn't a pack is refused`() {
    fun refused(bytes: ByteArray) = assertFailsWith<TrackerPackProblem> { readPack(bytes) }.message.orEmpty()
    val ok = "manifest.json" to """{"name": "Meadow"}"""
    assertTrue("leads out" in refused(zip(ok, "../evil.json" to "[]")))
    assertTrue("leads out" in refused(zip(ok, "/etc/evil.json" to "[]")))
    assertTrue("leads out" in refused(zip(ok, "C:/evil.json" to "[]")))
    assertTrue("leads out" in refused(zip(ok, "maps\\..\\..\\evil.json" to "[]")))
    assertTrue("more than 5000 files" in refused(zip(ok, *Array(5000) { "f$it.txt" to "" })))
    assertTrue("no manifest.json" in refused(zip("maps.json" to maps)))
    assertTrue("no manifest.json" in refused(zip("a/b/manifest.json" to """{"name": "Deep"}""")))
    assertTrue("names no pack" in refused(zip("manifest.json" to """{"game_name": "Meadow Quest"}""")))
    assertTrue("names no pack" in refused(zip("manifest.json" to "not json")))
    assertTrue("no valid zip" in refused("not a zip".encodeToByteArray()))
    assertTrue("larger than 64 MB" in refused(ByteArray(MAX_PACK_BYTES.toInt() + 1)))
    // 512 MB unpacked: zeros pack small
    val big = ByteArrayOutputStream()
    ZipOutputStream(big).use { out ->
      out.putNextEntry(ZipEntry("manifest.json"))
      out.write("""{"name": "Meadow"}""".encodeToByteArray())
      out.putNextEntry(ZipEntry("images/huge.png"))
      val chunk = ByteArray(1024 * 1024)
      repeat(513) { out.write(chunk) }
      out.closeEntry()
    }
    assertTrue("unpacks to more than 512 MB" in refused(big.toByteArray()))
  }

  @Test
  fun `a JSON or Lua file over 8 MB isn't read, and says so`() {
    val pack = readPack(zip("manifest.json" to """{"name": "Meadow"}""", "huge.json" to "[" + " ".repeat(8 * 1024 * 1024) + "]"))
    assertTrue("huge.json" !in pack.texts)
    assertTrue(pack.notes.any { "huge.json" in it && "8 MB" in it }, pack.notes.toString())
  }

  @Test
  fun `an image's kind and size come from its header`() {
    assertEquals(ImageInfo("image/png", "png", 640, 480), imageInfo(png(640, 480)))
    val jpeg = bytes(
      0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 'J', 'F', 'I', 'F', 0, 1, 1, 0, 0, 1, 0, 1, 0, 0,
      0xFF, 0xC2, 0x00, 0x11, 0x08, 0x01, 0xE0, 0x02, 0x80, 0x03, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1,
    )
    assertEquals(ImageInfo("image/jpeg", "jpg", 640, 480), imageInfo(jpeg))
    assertEquals(ImageInfo("image/gif", "gif", 300, 200), imageInfo("GIF89a".encodeToByteArray() + bytes(0x2C, 0x01, 0xC8, 0x00, 0, 0, 0)))
    val vp8x = "RIFF".encodeToByteArray() + bytes(30, 0, 0, 0) + "WEBPVP8X".encodeToByteArray() + bytes(10, 0, 0, 0, 0, 0, 0, 0) +
      bytes(0x7F, 0x02, 0x00, 0xDF, 0x01, 0x00)
    assertEquals(ImageInfo("image/webp", "webp", 640, 480), imageInfo(vp8x))
    // Width - 1 (639) and height - 1 (479) in 14 bits each
    val bits = 639 or (479 shl 14)
    val vp8l = "RIFF".encodeToByteArray() + bytes(30, 0, 0, 0) + "WEBPVP8L".encodeToByteArray() + bytes(10, 0, 0, 0, 0x2F) +
      bytes(bits and 0xFF, (bits shr 8) and 0xFF, (bits shr 16) and 0xFF, (bits shr 24) and 0xFF)
    assertEquals(ImageInfo("image/webp", "webp", 640, 480), imageInfo(vp8l))
    val vp8 = "RIFF".encodeToByteArray() + bytes(30, 0, 0, 0) + "WEBPVP8 ".encodeToByteArray() + bytes(10, 0, 0, 0, 0, 0, 0) +
      bytes(0x9D, 0x01, 0x2A, 0x80, 0x02, 0xE0, 0x01)
    assertEquals(ImageInfo("image/webp", "webp", 640, 480), imageInfo(vp8))
    // Its name says nothing; neither do other bytes, a header cut short, or a size of nothing
    assertNull(imageInfo("<svg xmlns=\"http://www.w3.org/2000/svg\"/>".encodeToByteArray()))
    assertNull(imageInfo(png(640, 480).copyOf(18)))
    assertNull(imageInfo(png(0, 480)))
    assertNull(imageInfo(bytes(0xFF, 0xD8, 0xFF, 0xD9)))
  }

  @Test
  fun `a pack's path never leads out of it`() {
    assertEquals("images/map.png", packPath("./images\\map.png"))
    assertEquals("images/map.png", packPath("/images//map.png"))
    assertNull(packPath("../images/map.png"))
    assertNull(packPath("C:/map.png"))
    assertNull(packPath(""))
  }
}

/** A zip of [files] (text, or bytes), made in memory. */
internal fun zip(vararg files: Pair<String, Any>): ByteArray {
  val out = ByteArrayOutputStream()
  ZipOutputStream(out).use { zip ->
    for ((name, content) in files) {
      zip.putNextEntry(ZipEntry(name))
      zip.write(if (content is ByteArray) content else content.toString().encodeToByteArray())
      zip.closeEntry()
    }
  }
  return out.toByteArray()
}

/** A PNG's signature and IHDR of [width] × [height] (no pixels: only the header is read), then IEND. */
internal fun png(width: Int, height: Int): ByteArray =
  bytes(0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 'I', 'H', 'D', 'R') +
    int(width) + int(height) + bytes(8, 6, 0, 0, 0, 0x1F, 0x15, 0xC4, 0x89, 0, 0, 0, 0, 'I', 'E', 'N', 'D', 0xAE, 0x42, 0x60, 0x82)

private fun int(value: Int) = bytes(value ushr 24, (value ushr 16) and 0xFF, (value ushr 8) and 0xFF, value and 0xFF)

internal fun bytes(vararg values: Any): ByteArray =
  ByteArray(values.size) { (values[it] as? Char)?.code?.toByte() ?: (values[it] as Int).toByte() }
