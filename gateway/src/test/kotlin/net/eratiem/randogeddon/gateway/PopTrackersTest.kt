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
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackLogicStatus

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
  fun `the items' line gives each item's state by its code, an entry not as our Lua writes it left out`() {
    var state = PopTrackerState(emptyMap(), emptyList(), 0)
    assertNull(readPopTrackerLine("RG-ITEMS {not json", state, 2))
    assertNull(readPopTrackerLine("RG-ITEMS [1]", state, 2))
    state = readPopTrackerLine(
      "RG-ITEMS {" +
        """"lamp":["toggle",1,0,0,"images/lamp.png","","#ff0"],""" +
        """"sword":["progressive",0,2,0,"images/sword2.png:@disabled,grey","",""],""" +
        """"key \"small\"":["consumable",1,0,3,"images/key.png","3",""],""" +
        """"made":["custom",0,0,0,"images/made.png:overlay|images/x.png","Lv 2",""],""" +
        """"short":["toggle",1,0,0,"a.png",""],""" +
        """"text":["toggle","1",0,0,"a.png","",""],""" +
        """"half":["toggle",1,1.5,0,"a.png","",""],""" +
        """"bare":[toggle,1,0,0,"a.png","",""],""" +
        """"flag":["toggle",true,0,0,"a.png","",""],""" +
        """"none":null,"obj":{"a":1}}""",
      state, 5,
    )!!
    assertEquals(5, state.itemsAt)
    assertEquals(
      mapOf(
        "lamp" to PackItemState("images/lamp.png", "toggle", active = true, badgeColor = "#ff0"),
        "sword" to PackItemState("images/sword2.png:@disabled,grey", "progressive", stage = 2),
        "key \"small\"" to PackItemState("images/key.png", "consumable", active = true, count = 3, badge = "3"),
        "made" to PackItemState("images/made.png:overlay|images/x.png", "custom", badge = "Lv 2"),
      ),
      state.items,
    )
    // None found: an empty report, still one
    val none = readPopTrackerLine("RG-ITEMS {}", state, 9)!!
    assertEquals(emptyMap(), none.items)
    assertEquals(9, none.itemsAt)
  }

  @Test
  fun `the items' line cuts long texts and takes four thousand items at most`() {
    val state = PopTrackerState(emptyMap(), emptyList(), 0)
    val long = "x".repeat(1_000)
    val one = readPopTrackerLine("""RG-ITEMS {"a":["$long",1,0,0,"$long","$long","$long"]}""", state, 1)!!.items.getValue("a")
    assertEquals(PackItemState("x".repeat(400), "x".repeat(60), true, 0, 0, "x".repeat(60), "x".repeat(60)), one)
    val many = (1..4_500).joinToString(",", "{", "}") { """"c$it":["toggle",0,0,0,"i.png","",""]""" }
    val items = readPopTrackerLine("RG-ITEMS $many", state, 1)!!.items
    assertEquals(4_000, items.size)
    // The first ones, in the line's order
    assertTrue("c1" in items && "c4000" in items && "c4001" !in items)
  }

  @Test
  fun `the items' states stay through later state and tab lines, and the sections through an items' line`() {
    var state = PopTrackerState(emptyMap(), emptyList(), 0)
    state = readPopTrackerLine("""RG-STATE {"@A/B":[6,1,1]}""", state, 1)!!
    state = readPopTrackerLine("""RG-ITEMS {"lamp":["toggle",1,0,0,"lamp.png","",""]}""", state, 2)!!
    state = readPopTrackerLine("""RG-STATE {"@A/B":[7,0,1]}""", state, 3)!!
    state = readPopTrackerLine("""RG-TAB "Cave"""", state, 4)!!
    state = readPopTrackerLine("""Loading items from "items/items.json"...""", state, 5)!!
    assertNull(readPopTrackerLine("""Did not find object for code "lamp2".""", state, 6))
    assertEquals(mapOf("lamp" to PackItemState("lamp.png", "toggle", active = true)), state.items)
    assertEquals(2, state.itemsAt)
    assertEquals(mapOf("@A/B" to PopSection(7, 0, true)), state.sections)
    assertEquals(3, state.updated)
    // A later items' line puts its states in place of the last ones; the sections stay
    state = readPopTrackerLine("""RG-ITEMS {"lamp":["toggle",0,0,0,"lamp.png:@disabled","",""]}""", state, 7)!!
    assertEquals(mapOf("lamp" to PackItemState("lamp.png:@disabled", "toggle")), state.items)
    assertEquals(7, state.itemsAt)
    assertEquals(mapOf("@A/B" to PopSection(7, 0, true)), state.sections)
    assertEquals(listOf("Cave"), state.tabs)
  }

  @Test
  fun `the items' Lua names each code once, its strings escaped, empty ones left out`() {
    val lua = itemsLua(listOf("lamp", "", "key \"small\"", "back\\slash", "tab\there", "lamp", "Schlüssel"))
    assertTrue(
      "RG_ITEMS = {\n  \"lamp\",\n  \"key \\\"small\\\"\",\n  \"back\\\\slash\",\n  \"tab\\009here\",\n  \"Schlüssel\",\n}\n" in lua,
      lua,
    )
    assertEquals(MAX_ITEM_CODES, itemsLua((1..5_000).map { "c$it" }).lines().count { it.startsWith("  \"c") })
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
    runCopy(bytes, "Meadow/", "v", listOf(PackSection("@A/B", emptyList())), dest, items = listOf("lamp", "", "key \"small\""))
    assertEquals("-- the pack's", dest.resolve("scripts/rg_pack_init.lua").readText())
    assertEquals("-- the variant's", dest.resolve("v/scripts/rg_pack_init.lua").readText())
    assertTrue("rg_pack_init.lua" in dest.resolve("scripts/init.lua").readText())
    assertTrue("rg_items.lua" in dest.resolve("scripts/init.lua").readText())
    assertTrue("@A/B" in dest.resolve("v/scripts/rg_sections.lua").readText())
    // The items' codes beside the sections, in each folder with ours
    for (folder in listOf("scripts", "v/scripts")) {
      val items = dest.resolve("$folder/rg_items.lua").readText()
      assertTrue("RG_ITEMS = {\n  \"lamp\",\n  \"key \\\"small\\\"\",\n}\n" in items, items)
    }
    assertTrue(dest.resolve("maps/a.png").exists())
    assertFalse(dest.resolve("outside.txt").exists())
    assertFalse("versions_url" in dest.resolve("manifest.json").readText())
    // Made anew: what an earlier copy had is gone
    dest.resolve("stale.txt").writeText("old")
    runCopy(bytes, "Meadow", "", emptyList(), dest)
    assertFalse(dest.resolve("stale.txt").exists())
    assertEquals("-- the variant's", dest.resolve("v/scripts/init.lua").readText())
    // No items asked for: an empty list
    assertTrue("RG_ITEMS = {\n}\n" in dest.resolve("scripts/rg_items.lua").readText())
  }

  /**
   * Our Lua file leaves the global `Tracker` PopTracker's own object: with a table in its place (one that passed every
   * call on, to note the tab switches) PopTracker 0.36.0 read every section as not reachable (level 0), with or without
   * rules. The tests here run stand-in programs, not PopTracker, so only the file itself can be checked: nothing of it
   * assigns `Tracker` (outside comments), and the tab switches are still printed (only its UiHint is wrapped).
   */
  @Test
  fun `our Lua file never puts anything in place of PopTracker's Tracker, and still notes the tabs`() {
    val lua = requireNotNull(javaClass.getResourceAsStream("/poptracker/randogeddon.lua")).use { it.readBytes().toString(Charsets.UTF_8) }
    val code = lua.lines().map { it.substringBefore("--") }
    val assigned = Regex("""(?<![\w.:])Tracker\s*=(?!=)|_G\s*(\.\s*Tracker|\[\s*["']Tracker["']\s*])\s*=(?!=)|rawset\s*\(\s*_G""")
    val found = code.withIndex().filter { (_, line) -> assigned.containsMatchIn(line) }
    assertTrue(found.isEmpty(), "Tracker assigned at line(s) ${found.map { it.index + 1 }}")
    assertTrue(code.any { "print(\"RG-TAB \"" in it }, "no RG-TAB line")
    assertTrue(code.any { "UiHint" in it }, "UiHint isn't wrapped")
  }

  /**
   * Reading a property a PopTracker 0.36.0 item doesn't have prints the item's name on PopTracker's output: our Lua file
   * reads the items' properties through `read(item, …)` only, and only those that every item of its kind has.
   */
  @Test
  fun `our Lua file reads only the items' properties PopTracker has, and prints the items' line`() {
    val lua = requireNotNull(javaClass.getResourceAsStream("/poptracker/randogeddon.lua")).use { it.readBytes().toString(Charsets.UTF_8) }
    val code = lua.lines().joinToString("\n") { it.substringBefore("--") }
    val read = Regex("""read\(item, "(\w+)"\)""").findAll(code).map { it.groupValues[1] }.toSet()
    assertEquals(setOf("Type", "Active", "CurrentStage", "AcquiredCount", "Icon", "IconMods", "BadgeText", "BadgeTextColor"), read)
    assertFalse(Regex("""\bitem\s*\.\s*\w|\bitem\s*\[""").containsMatchIn(code), "an item's property read past read()")
    assertTrue("print(\"RG-ITEMS \"" in code, "no RG-ITEMS line")
    assertTrue("LoadScript(\"scripts/rg_items.lua\")" in code, "rg_items.lua isn't loaded")
  }

  @Test
  fun `the tabs a pack switches to come in bursts, the last one kept in its order`() {
    var state = PopTrackerState(emptyMap(), emptyList(), 0)
    state = readPopTrackerLine("""RG-TAB "Upstairs"""", state, 1_000)!!
    // Nested tabs one after another: one burst
    state = readPopTrackerLine("""RG-TAB "Attic"""", state, 1_100)!!
    state = readPopTrackerLine("""RG-TAB "Attic \"East\""""", state, 1_900)!!
    assertEquals(listOf("Upstairs", "Attic", "Attic \"East\""), state.tabs)
    // Later on: a burst of its own
    state = readPopTrackerLine("""RG-TAB "Cellar"""", state, 3_500)!!
    assertEquals(listOf("Cellar"), state.tabs)
    assertEquals(3_500, state.tabAt)
    // Not a string: nothing
    assertNull(readPopTrackerLine("RG-TAB 7", state, 3_600))
    assertNull(readPopTrackerLine("RG-TAB {", state, 3_600))
    // A state line keeps the tabs
    assertEquals(listOf("Cellar"), readPopTrackerLine("""RG-STATE {"@A/B":[6,1,1]}""", state, 4_000)!!.tabs)
  }

  /** A stand-in PopTracker: a shell script printing what PopTracker would, again and again, until it is ended. */
  private fun standIn(vararg lines: String): (List<String>, Path) -> Process = { _, _ ->
    val script = Files.createTempFile(dir, "pt", ".sh")
    script.writeText("while true; do printf '%s\\n' " + lines.joinToString(" ") { "'" + it.replace("'", "'\\''") + "'" } + "; sleep 0.05; done\n")
    ProcessBuilder("sh", script.toString()).redirectErrorStream(true).start()
  }

  private fun waitFor(what: () -> Boolean) {
    repeat(100) {
      if (what()) return
      Thread.sleep(50)
    }
  }

  /** The run's key in [command]: the last part of its entry's address. */
  private fun secretOf(command: List<String>): String = command[command.indexOf("--ap-host") + 1].substringAfterLast('/')

  private val launch = PopTrackerLaunch("s", "Link", "meadow-1", dir.resolve("pack"), "v", "1")

  private class Fixture(val trackers: PopTrackers, val started: MutableList<List<String>>, var now: Long)

  private fun fixture(atOnce: Int = 2, start: ((List<String>, Path) -> Process)? = null): Fixture {
    val started = mutableListOf<List<String>>()
    lateinit var fixture: Fixture
    val lines = start ?: standIn("""RG-STATE {"@A/B":[6,1,1]}""", """RG-TAB "Cave"""")
    val trackers = PopTrackers(
      PopTrackerConfig("/opt/poptracker/poptracker", atOnce = atOnce, idleMillis = 600_000), dir.resolve("homes"), { fixture.now },
      entryUrl = { "ws://127.0.0.1:40999/poptracker/$it" },
    ) { command, home ->
      started += command
      assertTrue(home.resolve(".config/PopTracker/PopTracker.json").readText().contains("\"check_for_updates\": false"))
      lines(command, home)
    }
    fixture = Fixture(trackers, started, 1_000L)
    return fixture
  }

  @Test
  fun `a slot's PopTracker starts once, runs once it connected and reported, and its key lets in one connection`() {
    val f = fixture()
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
    assertEquals(1, f.started.size)
    val command = f.started[0]
    val secret = secretOf(command)
    assertEquals(
      listOf("/opt/poptracker/poptracker", "--pack-variant", "v", "--ap-host", "ws://127.0.0.1:40999/poptracker/$secret", "--ap-slot", "Link", dir.resolve("pack").toString()),
      command,
    )
    // No password on its command line, a key of its own
    assertTrue(command.none { "password" in it }, "$command")
    assertTrue(secret.length >= 40, secret)
    // Reported, but not connected yet: starting
    Thread.sleep(200)
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
    // A wrong key gets no slot; its own once, not twice
    assertNull(f.trackers.enter("not-a-key"))
    assertEquals(PopTrackerSlot("s/1", "s", "Link"), f.trackers.enter(secret))
    assertNull(f.trackers.enter(secret))
    f.now += 10
    f.trackers.connected(secret)
    f.now += 10
    var view: PopTrackerView? = null
    waitFor { f.trackers.view("s/1", launch).also { view = it }.status == PackLogicStatus.RUNNING }
    assertEquals(PackLogicStatus.RUNNING, view?.status)
    assertEquals(mapOf("@A/B" to PopSection(6, 1, true)), assertNotNull(view?.state).sections)
    assertEquals("Cave", view?.state?.tabs?.last())
    assertEquals("meadow-1", view?.pack)
    assertEquals(1, f.started.size)
    // Its connection ends: so does the run, and its key with it; the next look starts it anew, with another key
    f.trackers.left(secret)
    assertEquals(0, f.trackers.running)
    assertNull(f.trackers.enter(secret))
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
    assertEquals(2, f.started.size)
    assertTrue(secretOf(f.started[1]) != secret)
    f.trackers.stopAll()
  }

  @Test
  fun `another preparation of the pack starts it anew, and a session's end ends its PopTrackers`() {
    val f = fixture(atOnce = 4)
    f.trackers.view("s/1", launch)
    f.trackers.view("s/2", launch.copy(slot = "Zelda"))
    f.trackers.view("t/1", launch.copy(session = "t"))
    assertEquals(3, f.started.size)
    f.trackers.view("s/1", launch.copy(stamp = "2"))
    assertEquals(4, f.started.size)
    assertEquals(3, f.trackers.running)
    // The game server of s sleeps: its two end, t's runs on; their keys are gone
    f.trackers.stopSession("s")
    assertEquals(1, f.trackers.running)
    assertNull(f.trackers.enter(secretOf(f.started[3])))
    assertNotNull(f.trackers.enter(secretOf(f.started[2])))
    f.trackers.stopAll()
  }

  @Test
  fun `at the cap the one looked at least recently stops, but not one looked at lately`() {
    val f = fixture(atOnce = 2)
    f.trackers.view("s/1", launch)
    f.now += 10
    f.trackers.view("s/2", launch.copy(slot = "Zelda"))
    f.now += 10
    // Both looked at within the last half minute: no room
    assertEquals(PackLogicStatus.BUSY, f.trackers.view("s/3", launch.copy(slot = "Impa")).status)
    assertEquals(2, f.started.size)
    f.now += BUSY_MILLIS
    f.trackers.view("s/2", launch.copy(slot = "Zelda"))
    // s/1 wasn't looked at since: it makes room
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/3", launch.copy(slot = "Impa")).status)
    assertEquals(3, f.started.size)
    assertEquals(2, f.trackers.running)
    // Not looked at for the idle time: ended
    f.now += 600_001
    f.trackers.stopIdle()
    assertEquals(0, f.trackers.running)
  }

  @Test
  fun `a background question never stops another run, at the cap it is busy and starts nothing`() {
    val f = fixture(atOnce = 2)
    f.trackers.view("s/1", launch)
    f.trackers.view("s/2", launch.copy(slot = "Zelda"))
    // Long after any viewer: still nothing stopped for the background
    f.now += BUSY_MILLIS * 10
    assertEquals(PackLogicStatus.BUSY, f.trackers.view("s/3", launch.copy(slot = "Impa"), background = true).status)
    assertEquals(2, f.started.size)
    assertNotNull(f.trackers.enter(secretOf(f.started[0])))
    assertNotNull(f.trackers.enter(secretOf(f.started[1])))
    f.trackers.stopAll()
  }

  @Test
  fun `a viewer at the cap stops one only the background asked for first, then the one viewed longest ago, never one viewed lately`() {
    val f = fixture(atOnce = 3)
    f.trackers.view("s/1", launch, background = true)
    f.now += 10
    f.trackers.view("s/2", launch.copy(slot = "Zelda"))
    f.now += 10
    f.trackers.view("s/3", launch.copy(slot = "Impa"))
    f.now += 10
    assertEquals(3, f.started.size)
    // s/1 was asked for by the background just now, but no viewer ever asked for it: it makes room
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/4", launch.copy(slot = "Saria")).status)
    assertEquals(4, f.started.size)
    assertNull(f.trackers.enter(secretOf(f.started[0])))
    // Each of the three viewed within the last half minute: no room
    f.now += 10
    assertEquals(PackLogicStatus.BUSY, f.trackers.view("s/5", launch.copy(slot = "Ruto")).status)
    assertEquals(4, f.started.size)
    // Later: s/3 and s/4 viewed again, s/2 only asked for by the background (that doesn't keep it)
    f.now += BUSY_MILLIS
    f.trackers.view("s/3", launch.copy(slot = "Impa"))
    f.trackers.view("s/4", launch.copy(slot = "Saria"))
    f.trackers.view("s/2", launch.copy(slot = "Zelda"), background = true)
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/5", launch.copy(slot = "Ruto")).status)
    assertEquals(5, f.started.size)
    assertNull(f.trackers.enter(secretOf(f.started[1])))
    assertNotNull(f.trackers.enter(secretOf(f.started[2])))
    assertEquals(3, f.trackers.running)
    f.trackers.stopAll()
  }

  @Test
  fun `the background starts none while two are still starting, a viewer's question starts at once`() {
    val f = fixture(atOnce = 8)
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch, background = true).status)
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/2", launch.copy(slot = "Zelda"), background = true).status)
    assertEquals(2, f.started.size)
    // Two starting: the third waits (starting, but nothing started)
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/3", launch.copy(slot = "Impa"), background = true).status)
    assertEquals(2, f.started.size)
    // A viewer's starts at once
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/3", launch.copy(slot = "Impa")).status)
    assertEquals(3, f.started.size)
    // s/1 connects and reports: two still starting (s/2, s/3), the background's s/4 still waits
    val first = secretOf(f.started[0])
    f.trackers.enter(first)
    f.now += 10
    f.trackers.connected(first)
    waitFor { f.trackers.view("s/1", launch, background = true).status == PackLogicStatus.RUNNING }
    assertEquals(PackLogicStatus.RUNNING, f.trackers.view("s/1", launch, background = true).status)
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/4", launch.copy(slot = "Saria"), background = true).status)
    assertEquals(3, f.started.size)
    // s/2 too: one starting, s/4 starts
    val second = secretOf(f.started[1])
    f.trackers.enter(second)
    f.now += 10
    f.trackers.connected(second)
    waitFor { f.trackers.view("s/2", launch.copy(slot = "Zelda"), background = true).status == PackLogicStatus.RUNNING }
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/4", launch.copy(slot = "Saria"), background = true).status)
    assertEquals(4, f.started.size)
    f.trackers.stopAll()
  }

  @Test
  fun `the idle time counts from the later of a viewer's and the background's question`() {
    val f = fixture(atOnce = 2)
    f.trackers.view("s/1", launch)
    f.trackers.view("s/2", launch.copy(slot = "Zelda"), background = true)
    // s/1 runs (a run still starting after a minute would fail instead)
    val secret = secretOf(f.started[0])
    f.trackers.enter(secret)
    f.now += 10
    f.trackers.connected(secret)
    waitFor { f.trackers.view("s/1", launch, background = true).status == PackLogicStatus.RUNNING }
    f.now += 500_000
    // The background goes on asking for s/1: it stays past its viewer's idle time
    assertEquals(PackLogicStatus.RUNNING, f.trackers.view("s/1", launch, background = true).status)
    f.now += 100_001
    f.trackers.stopIdle()
    assertEquals(1, f.trackers.running)
    assertNull(f.trackers.enter(secretOf(f.started[1])))
    // Nobody asks any more: it ends too
    f.now += 500_000
    f.trackers.stopIdle()
    assertEquals(0, f.trackers.running)
  }

  @Test
  fun `one that ends by itself or doesn't connect in time failed, and is tried again a minute later`() {
    // Ends at once
    val quitting = fixture(start = { _, _ -> ProcessBuilder("sh", "-c", "exit 3").start() })
    quitting.trackers.view("s/1", launch)
    Thread.sleep(300)
    assertEquals(PackLogicStatus.FAILED, quitting.trackers.view("s/1", launch).status)
    assertEquals(PackLogicStatus.FAILED, quitting.trackers.view("s/1", launch).status)
    assertEquals(1, quitting.started.size)
    quitting.now += RETRY_MILLIS
    assertEquals(PackLogicStatus.STARTING, quitting.trackers.view("s/1", launch).status)
    assertEquals(2, quitting.started.size)

    // Doesn't connect
    val silent = fixture()
    silent.trackers.view("s/1", launch)
    silent.now += START_MILLIS + 1
    assertEquals(PackLogicStatus.FAILED, silent.trackers.view("s/1", launch).status)
    assertEquals(0, silent.trackers.running)

    // Refused by the game server
    val refused = fixture()
    refused.trackers.view("s/1", launch)
    val secret = secretOf(refused.started[0])
    refused.trackers.enter(secret)
    refused.trackers.refused(secret, "InvalidSlot")
    assertEquals(PackLogicStatus.FAILED, refused.trackers.view("s/1", launch).status)

    // One that can't be started at all
    val broken = fixture(start = { _, _ -> error("no such program") })
    assertEquals(PackLogicStatus.FAILED, broken.trackers.view("s/1", launch).status)
  }

  @Test
  fun `without a program nothing is started`() {
    val trackers = PopTrackers(PopTrackerConfig(""), dir) { _, _ -> error("not to be started") }
    assertFalse(trackers.enabled)
    assertEquals(PackLogicStatus.NO_POPTRACKER, trackers.view("s/1", launch).status)
  }
}
