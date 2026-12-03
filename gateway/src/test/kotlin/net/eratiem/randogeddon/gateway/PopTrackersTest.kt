package net.eratiem.randogeddon.gateway

import java.nio.file.Files
import java.nio.file.Path
import kotlin.io.path.exists
import kotlin.io.path.readText
import kotlin.io.path.writeText
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PopTrackersTest {
  private val dir: Path = Files.createTempDirectory("poptrackers")

  @Test
  fun `PopTracker's lines give the sections' states and the files it loaded`() {
    var state = PopTrackerState(emptyMap(), emptyList(), 0)
    state = readPopTrackerLine("""Loading locations from "locations/Kokiri Forest.json"...""", state, 1)!!
    assertNull(readPopTrackerLine("""Loading locations from "locations/Kokiri Forest.json"...""", state, 2))
    assertNull(readPopTrackerLine("update state of 83: \"Crateria\"", state, 2))
    assertNull(readPopTrackerLine("RG-STATE {not json", state, 2))
    state = readPopTrackerLine("""RG-STATE {"@Deku Tree/Boss Room/Queen Gohma":[6,1,1],"@Kokiri Forest/Shop/":[5,0,0],"@Bad/":[1]}""", state, 3)!!
    assertEquals(listOf("locations:locations/Kokiri Forest.json"), state.files)
    assertEquals(3, state.updated)
    assertEquals(
      mapOf("@Deku Tree/Boss Room/Queen Gohma" to PopSection(6, 1, true), "@Kokiri Forest/Shop/" to PopSection(5, 0, false)),
      state.sections,
    )
  }

  @Test
  fun `the sections' Lua names each section with its visibility rule sets, its strings escaped`() {
    val lua = sectionsLua(
      listOf(
        PackSection("@Well/Bucket", emptyList()),
        PackSection("@Shop \"Big\"/", listOf(listOf(listOf("bomb", "${'$'}has|a\\b")), listOf(listOf("x"), listOf("y:2")))),
      ),
    )
    assertTrue("""{"@Well/Bucket", {}},""" in lua, lua)
    assertTrue("""{"@Shop \"Big\"/", {{{"bomb", "${'$'}has|a\\b"}}, {{"x"}, {"y:2"}}}},""" in lua, lua)
  }

  @Test
  fun `the visibility rules are read as PopTracker writes them`() {
    val rules = PackJson.parseToJsonElement("""["a, b", ["c", " d "], "", 5]""")
    assertEquals(listOf(listOf("a", "b"), listOf("c", "d"), emptyList(), listOf("5")), rulesOf(rules))
    assertEquals(emptyList(), rulesOf(null))
  }

  @Test
  fun `the run copy puts our init before the pack's own and drops the update check`() {
    val bytes = zip(
      "Meadow/manifest.json" to """{"name": "Meadow", "versions_url": "https://example.invalid/v.json", "variants": {"v": {}}}""",
      "Meadow/scripts/init.lua" to "-- the pack's",
      "Meadow/v/scripts/init.lua" to "-- the variant's",
      "Meadow/maps/a.png" to "png",
      "Other/outside.txt" to "no",
    )
    val dest = dir.resolve("run")
    runCopy(bytes, "Meadow/", "v", listOf(PackSection("@A/B", emptyList())), dest)
    assertEquals("-- the pack's", dest.resolve("scripts/rg_pack_init.lua").readText())
    assertEquals("-- the variant's", dest.resolve("v/scripts/rg_pack_init.lua").readText())
    assertTrue("rg_pack_init.lua" in dest.resolve("scripts/init.lua").readText())
    assertTrue("@A/B" in dest.resolve("v/scripts/rg_sections.lua").readText())
    assertTrue(dest.resolve("maps/a.png").exists())
    assertFalse(dest.resolve("outside.txt").exists())
    assertFalse("versions_url" in dest.resolve("manifest.json").readText())
    // Made anew: what an earlier copy had is gone
    dest.resolve("stale.txt").writeText("old")
    runCopy(bytes, "Meadow", "", emptyList(), dest)
    assertFalse(dest.resolve("stale.txt").exists())
    assertEquals("-- the variant's", dest.resolve("v/scripts/init.lua").readText())
  }

  /** A stand-in PopTracker: a shell script printing what PopTracker would, then waiting. */
  private fun standIn(vararg lines: String): (List<String>, Path) -> Process = { _, _ ->
    val script = Files.createTempFile(dir, "pt", ".sh")
    script.writeText("printf '%s\\n' " + lines.joinToString(" ") { "'" + it.replace("'", "'\\''") + "'" } + "\nexec sleep 30\n")
    ProcessBuilder("sh", script.toString()).redirectErrorStream(true).start()
  }

  private fun waitFor(what: () -> Boolean) {
    repeat(100) {
      if (what()) return
      Thread.sleep(50)
    }
  }

  @Test
  fun `a slot's PopTracker is started once, read, kept to the cap and stopped when idle`() {
    var now = 1_000L
    val started = mutableListOf<List<String>>()
    val lines = standIn("""RG-STATE {"@A/B":[6,1,1]}""")
    val trackers = PopTrackers(PopTrackerConfig("/opt/poptracker/poptracker", atOnce = 2, idleMillis = 60_000), dir.resolve("homes"), { now }) { command, home ->
      started += command
      assertTrue(home.resolve(".config/PopTracker/PopTracker.json").readText().contains("\"check_for_updates\": false"))
      lines(command, home)
    }
    val launch = PopTrackerLaunch(dir.resolve("pack"), "v", "ws://127.0.0.1:40001", "Link")
    trackers.view("s/1", launch)
    var state: PopTrackerState? = null
    waitFor { trackers.view("s/1", launch).also { state = it } != null }
    assertEquals(mapOf("@A/B" to PopSection(6, 1, true)), assertNotNull(state).sections)
    assertEquals(1, started.size)
    assertEquals(
      listOf("/opt/poptracker/poptracker", "--pack-variant", "v", "--ap-host", "ws://127.0.0.1:40001", "--ap-slot", "Link", dir.resolve("pack").toString()),
      started[0],
    )
    // Another launch for the same slot starts it anew; two more slots: the one looked at least recently is stopped
    now += 10
    trackers.view("s/2", launch.copy(slot = "Zelda"))
    now += 10
    trackers.view("s/3", launch.copy(slot = "Impa"))
    assertEquals(3, started.size)
    assertEquals(2, trackers.running)
    now += 120_000
    trackers.stopIdle()
    assertEquals(0, trackers.running)
  }

  @Test
  fun `without a program nothing is started`() {
    val trackers = PopTrackers(PopTrackerConfig(""), dir) { _, _ -> error("not to be started") }
    assertFalse(trackers.enabled)
    assertNull(trackers.view("s/1", PopTrackerLaunch(dir, "", "ws://127.0.0.1:1", "Link")))
  }
}
