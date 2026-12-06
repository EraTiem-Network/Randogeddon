package net.eratiem.randogeddon.gateway

import java.nio.file.Files
import java.nio.file.Path
import java.util.Collections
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

  /** As three of ten packs on the running server: their manifests kept their update check through the copy. */
  @Test
  fun `the run copy drops the update check also from a manifest with a byte order mark`() {
    val bytes = zip(
      "Meadow/manifest.json" to "\uFEFF" +
        """{"name": "Meadow", "package_uid": "meadow", "versions_url": "https://example.invalid/v.json", /* a note */}""",
      "Meadow/scripts/init.lua" to "-- the pack's",
    )
    val dest = dir.resolve("bom")
    runCopy(bytes, "Meadow/", "", emptyList(), dest)
    val manifest = dest.resolve("manifest.json").readText()
    assertFalse("versions_url" in manifest, manifest)
    assertEquals("""{"name":"Meadow","package_uid":"meadow"}""", manifest)
    assertEquals("-- the pack's", dest.resolve("scripts/rg_pack_init.lua").readText())
  }

  @Test
  fun `PopTracker is started without certificates, and they reach its process`() {
    val home = dir.resolve("home")
    val environment = popTrackerEnvironment(home)
    assertEquals(NO_CERTIFICATES, environment["SSL_CERT_FILE"])
    assertEquals(NO_CERTIFICATES, environment["SSL_CERT_DIR"])
    assertFalse(Path.of(NO_CERTIFICATES).exists())
    assertEquals(home.toString(), environment["HOME"])
    assertEquals("dummy", environment["SDL_VIDEODRIVER"])
    assertEquals("dummy", environment["SDL_AUDIODRIVER"])
    // Past startProcess's filter of the gateway's environment, as PopTracker is started (here as the gateway's user)
    val process = startProcess(
      listOf("sh", "-c", "printf '%s|%s|%s' \"\$SSL_CERT_FILE\" \"\$SSL_CERT_DIR\" \"\$SDL_VIDEODRIVER\""), null,
      extra = environment, user = null,
    )
    val out = process.inputStream.bufferedReader().use { it.readText() }
    process.waitFor()
    assertEquals("$NO_CERTIFICATES|$NO_CERTIFICATES|dummy", out)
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

  /** A stand-in PopTracker: how [fixture]'s are started, its runs' commands ([started]), its clock, its warnings. */
  private class Fixture(
    val trackers: PopTrackers, val started: MutableList<List<String>>, var now: Long, val warnings: MutableList<String>,
  )

  private fun fixture(atOnce: Int = 2, start: ((List<String>, Path) -> Process)? = null): Fixture {
    val started = mutableListOf<List<String>>()
    val warnings = Collections.synchronizedList(mutableListOf<String>())
    lateinit var fixture: Fixture
    val lines = start ?: standIn("""RG-STATE {"@A/B":[6,1,1]}""", """RG-TAB "Cave"""")
    val trackers = PopTrackers(
      PopTrackerConfig("/opt/poptracker/poptracker", atOnce = atOnce, idleMillis = 600_000), dir.resolve("homes"), { fixture.now },
      entryUrl = { "ws://127.0.0.1:40999/poptracker/$it" }, warn = { warnings += it },
    ) { command, home ->
      started += command
      assertTrue(home.resolve(".config/PopTracker/PopTracker.json").readText().contains("\"check_for_updates\": false"))
      lines(command, home)
    }
    fixture = Fixture(trackers, started, 1_000L, warnings)
    return fixture
  }

  /** [f]'s last run let in, connected, and reporting (its stand-in's state lines read since); its key. */
  private fun connect(f: Fixture, key: String = "s/1", launch: PopTrackerLaunch = this.launch): String {
    val secret = secretOf(f.started.last())
    assertNotNull(f.trackers.enter(secret))
    f.trackers.connected(secret)
    waitFor { f.trackers.view(key, launch).status == PackLogicStatus.RUNNING }
    assertEquals(PackLogicStatus.RUNNING, f.trackers.view(key, launch).status)
    return secret
  }

  /**
   * [f]'s clock moved on by [millis], a minute at a time, with [key]'s running stand-in's state lines read at each step
   * (asked for by a viewer, or by the [background]): it keeps reporting through.
   */
  private fun pass(f: Fixture, millis: Long, key: String = "s/1", launch: PopTrackerLaunch = this.launch, background: Boolean = false) {
    var left = millis
    while (left > 0) {
      val step = minOf(left, 60_000L)
      f.now += step
      left -= step
      waitFor { f.trackers.view(key, launch, background).state?.updated == f.now }
      assertEquals(f.now, f.trackers.view(key, launch, background).state?.updated)
    }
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
    // Its connection ends with its game server gone (not its failure): so does the run, and its key with it; the next
    // look starts it anew, with another key
    f.trackers.left(secret, null)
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
    // The background goes on asking for s/1 (and it goes on reporting): it stays past its viewer's idle time
    pass(f, 500_000, background = true)
    assertEquals(PackLogicStatus.RUNNING, f.trackers.view("s/1", launch, background = true).status)
    f.now += 100_001
    f.trackers.stopIdle()
    assertEquals(1, f.trackers.running)
    assertNull(f.trackers.enter(secretOf(f.started[1])))
    // Nobody asks any more: it ends too, as idle, not as failed
    f.now += 500_000
    f.trackers.stopIdle()
    assertEquals(0, f.trackers.running)
    assertTrue(f.warnings.isEmpty(), "${f.warnings}")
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
  fun `the wait after failures in a row doubles from a minute up to half an hour`() {
    assertEquals(listOf(60_000L, 120_000L, 240_000L, 480_000L, 960_000L, 1_800_000L, 1_800_000L), (1..7).map(::retryWait))
    assertEquals(RETRY_CAP_MILLIS, retryWait(1_000))
  }

  /** The last failure line of [f]'s log. */
  private fun lastFailure(f: Fixture): String = f.warnings.toList().last { " failed (failure " in it }

  /** The loop seen on the running server: started, connected, its connection ended 44 s later, again and again. */
  @Test
  fun `a connection that ends by itself again and again waits longer each time, for a viewer too`() {
    val f = fixture()
    for ((n, wait) in listOf(60_000L, 120_000L, 240_000L, 480_000L, 960_000L, 1_800_000L, 1_800_000L).withIndex()) {
      assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
      assertEquals(n + 1, f.started.size)
      val secret = secretOf(f.started.last())
      assertNotNull(f.trackers.enter(secret))
      f.now += 2_000
      f.trackers.connected(secret)
      f.now += 44_000
      f.trackers.left(secret, "its connection ended (Ping timeout)")
      assertEquals(0, f.trackers.running)
      assertEquals(
        "PopTracker for s/1 failed (failure ${n + 1} in a row): its connection ended (Ping timeout); " +
          "tried again in ${wait / 1000} s at the earliest",
        lastFailure(f),
      )
      // Nothing starts while it waits: not for a viewer, not for the background, nor at the idle sweep
      f.now += wait - 1
      f.trackers.stopIdle()
      assertEquals(PackLogicStatus.FAILED, f.trackers.view("s/1", launch).status)
      assertEquals(PackLogicStatus.FAILED, f.trackers.view("s/1", launch, background = true).status)
      assertEquals(n + 1, f.started.size)
      f.now += 1
    }
    assertEquals(7, f.warnings.count { " failed (failure " in it })
    f.trackers.stopAll()
  }

  @Test
  fun `a run that reported for ten minutes ends its slot's failures in a row, a shorter one doesn't`() {
    val f = fixture()
    // Two failures in a row
    repeat(2) { n ->
      f.trackers.view("s/1", launch)
      f.trackers.left(secretOf(f.started.last()), "it closed its connection")
      f.now += retryWait(n + 1)
    }
    // Nine minutes of reports, then its connection ends: the third in a row
    f.trackers.view("s/1", launch)
    var secret = connect(f)
    pass(f, WORKED_MILLIS - 60_000)
    f.trackers.left(secret, "its connection ended (Ping timeout)")
    assertTrue("failure 3 in a row" in lastFailure(f) && "tried again in 240 s" in lastFailure(f), lastFailure(f))
    // Ten minutes of reports: its failure is the first in a row
    f.now += retryWait(3)
    f.trackers.view("s/1", launch)
    secret = connect(f)
    pass(f, WORKED_MILLIS)
    f.trackers.left(secret, "its connection ended (Ping timeout)")
    assertTrue("failure 1 in a row" in lastFailure(f) && "tried again in 60 s" in lastFailure(f), lastFailure(f))
    // One more, then one that worked and was stopped on purpose: the next failure is the first in a row again
    f.now += retryWait(1)
    f.trackers.view("s/1", launch)
    f.trackers.left(secretOf(f.started.last()), "it closed its connection")
    assertTrue("failure 2 in a row" in lastFailure(f), lastFailure(f))
    f.now += retryWait(2)
    f.trackers.view("s/1", launch)
    connect(f)
    pass(f, WORKED_MILLIS)
    f.trackers.stop("s/1")
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
    f.trackers.left(secretOf(f.started.last()), "it closed its connection")
    assertTrue("failure 1 in a row" in lastFailure(f), lastFailure(f))
    f.trackers.stopAll()
  }

  @Test
  fun `a run the gateway ends itself, or whose game server went away, didn't fail`() {
    val f = fixture(atOnce = 1)
    fun last() = secretOf(f.started.last())
    // Stopped, its connection's end coming after
    f.trackers.view("s/1", launch)
    var secret = last()
    f.trackers.stop("s/1")
    f.trackers.left(secret, "its connection ended (EOF)")
    // Its game server went away, as the entry found
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
    f.trackers.left(last(), null)
    // Its session's runs ended (the game server ended or sleeps), the connection's end from the game server coming after
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
    secret = last()
    f.trackers.stopSession("s")
    f.trackers.left(secret, "the game server closed the connection")
    // Another launch for the slot
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
    secret = last()
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch.copy(variant = "w")).status)
    f.trackers.left(secret, "it closed its connection")
    // Room made at the cap for another slot
    secret = last()
    f.now += BUSY_MILLIS
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/2", launch.copy(slot = "Zelda")).status)
    f.trackers.left(secret, "it closed its connection")
    // Not asked for any more
    secret = last()
    f.now += 600_001
    f.trackers.stopIdle()
    f.trackers.left(secret, "it closed its connection")
    assertEquals(0, f.trackers.running)
    // The gateway's stop
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
    secret = last()
    f.trackers.stopAll()
    f.trackers.left(secret, "it closed its connection")
    assertTrue(f.warnings.isEmpty(), "${f.warnings}")
    assertEquals(7, f.started.size)
    // Nothing waits
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
    assertEquals(8, f.started.size)
    f.trackers.stopAll()
  }

  @Test
  fun `another pack, variant or preparation for the slot starts at once, the failures before not counted`() {
    val f = fixture()
    repeat(2) { n ->
      f.trackers.view("s/1", launch)
      f.trackers.left(secretOf(f.started.last()), "it closed its connection")
      if (n == 0) f.now += retryWait(1)
    }
    assertEquals(PackLogicStatus.FAILED, f.trackers.view("s/1", launch).status)
    // Another variant while it waits: started at once, and its own failure is its first
    val other = launch.copy(variant = "w")
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", other).status)
    assertEquals(3, f.started.size)
    f.trackers.left(secretOf(f.started.last()), "it closed its connection")
    assertTrue("failure 1 in a row" in lastFailure(f), lastFailure(f))
    // The variant before again, while the other one waits: at once, its failures before forgotten
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
    f.trackers.left(secretOf(f.started.last()), "it closed its connection")
    assertTrue("failure 1 in a row" in lastFailure(f), lastFailure(f))
    // Another preparation of the pack
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch.copy(stamp = "2")).status)
    assertEquals(5, f.started.size)
    f.trackers.stopAll()
  }

  @Test
  fun `a slot's failures in a row are forgotten an hour after the last one, not before`() {
    val f = fixture()
    f.trackers.view("s/1", launch)
    f.trackers.left(secretOf(f.started.last()), "it closed its connection")
    f.now += FAILURES_KEPT_MILLIS
    f.trackers.stopIdle()
    f.trackers.view("s/1", launch)
    f.trackers.left(secretOf(f.started.last()), "it closed its connection")
    assertTrue("failure 2 in a row" in lastFailure(f), lastFailure(f))
    f.now += FAILURES_KEPT_MILLIS + 1
    f.trackers.stopIdle()
    f.trackers.view("s/1", launch)
    f.trackers.left(secretOf(f.started.last()), "it closed its connection")
    assertTrue("failure 1 in a row" in lastFailure(f), lastFailure(f))
    f.trackers.stopAll()
  }

  /** A stand-in that reports until [quiet] exists, then writes one line more and nothing after, running on (it hangs). */
  private fun hanging(quiet: Path): (List<String>, Path) -> Process = { _, _ ->
    val script = Files.createTempFile(dir, "pt", ".sh")
    script.writeText(
      "while [ ! -e '$quiet' ]; do printf '%s\\n' 'RG-STATE {\"@A/B\":[6,1,1]}'; sleep 0.05; done\n" +
        "echo 'Lua: still busy'\nexec sleep 60\n",
    )
    ProcessBuilder("sh", script.toString()).redirectErrorStream(true).start()
  }

  @Test
  fun `a run that reported and then fell silent for two minutes failed, at the next look or the idle sweep`() {
    val quiet = dir.resolve("quiet")
    val f = fixture(start = hanging(quiet))
    f.trackers.view("s/1", launch)
    connect(f)
    quiet.writeText("")
    Thread.sleep(300)
    // Two minutes after its last report: still running, with that report
    f.now += STALE_MILLIS
    assertEquals(PackLogicStatus.RUNNING, f.trackers.view("s/1", launch).status)
    f.now += 1
    assertEquals(PackLogicStatus.FAILED, f.trackers.view("s/1", launch).status)
    assertEquals(0, f.trackers.running)
    assertTrue("failed (failure 1 in a row): no report for 120 s;" in f.warnings.first(), "${f.warnings}")
    assertTrue("PopTracker for s/1 wrote: Lua: still busy" in f.warnings, "${f.warnings}")

    val quieter = dir.resolve("quieter")
    val g = fixture(start = hanging(quieter))
    g.trackers.view("s/1", launch)
    connect(g)
    quieter.writeText("")
    Thread.sleep(300)
    g.now += STALE_MILLIS + 1
    g.trackers.stopIdle()
    assertEquals(0, g.trackers.running)
    assertTrue("no report for 120 s" in g.warnings.first(), "${g.warnings}")
    assertEquals(PackLogicStatus.FAILED, g.trackers.view("s/1", launch).status)
  }

  @Test
  fun `a run's output keeps its last forty other lines, cut and without its key, and counts ours`() {
    val secret = "Zq3-x_9".repeat(6) + "A"
    val output = PopTrackerOutput(secret)
    val written = mutableListOf<String>()
    fun write(line: String) {
      written += line
      output.add(line)
    }
    write("""RG-STATE {"@A/B":[6,1,1]}""")
    write("RG-ITEMS {}")
    write("RG-ITEMS {}")
    write("""RG-TAB "Cave"""")
    write("""Loading locations from "locations/cave.json"...""")
    for (i in 1..50) write("line $i")
    write("--ap-host ws://127.0.0.1:40999/poptracker/$secret --ap-slot Link")
    write("x".repeat(1_000))
    write("bell\u0007 and escape\u001b[31m red")
    val report = output.report("s/1")
    assertEquals(
      "PopTracker for s/1 wrote ${written.size} lines (${written.sumOf { it.length + 1L }} characters): 1 RG-STATE, 2 RG-ITEMS, " +
        "1 RG-TAB, ${written.size - 4} others; the last 40 of those others:",
      report.first(),
    )
    assertEquals(
      (14..50).map { "line $it" } +
        listOf("--ap-host ws://127.0.0.1:40999/poptracker/*** --ap-slot Link", "x".repeat(300) + "…", "bell? and escape?[31m red"),
      report.drop(1).map { it.removePrefix("PopTracker for s/1 wrote: ") },
    )
    assertTrue(report.drop(1).all { it.startsWith("PopTracker for s/1 wrote: ") })
    assertTrue(report.none { secret in it })
    // The key wherever it starts within the kept part, also across the cut; one starting past the cut isn't kept at all
    assertEquals("p".repeat(290) + "***…", keptLine("p".repeat(290) + secret + "tail".repeat(50), secret))
    assertEquals("p".repeat(299) + "***…", keptLine("p".repeat(299) + secret + "t", secret))
    assertEquals("p".repeat(300) + "…", keptLine("p".repeat(300) + secret, secret))
    assertEquals("a *** b ***", keptLine("a $secret b $secret", secret))
    assertEquals("short", keptLine("short", secret))
    // Nothing written: the counts alone
    assertEquals(
      listOf("PopTracker for s/2 wrote 0 lines (0 characters): 0 RG-STATE, 0 RG-ITEMS, 0 RG-TAB, 0 others"),
      PopTrackerOutput(secret).report("s/2"),
    )
  }

  @Test
  fun `a failed run's last lines go to the log without its key, a run ended on purpose logs nothing`() {
    // PopTracker printing the address it connects to, with the run's key in it
    val f = fixture(
      start = { command, _ ->
        val script = Files.createTempFile(dir, "pt", ".sh")
        script.writeText(
          "echo \"Connecting to \$1\"\n" +
            "while true; do printf '%s\\n' 'RG-STATE {}' 'Error in scripts/logic.lua:12: attempt to index a nil value'; sleep 0.05; done\n",
        )
        ProcessBuilder("sh", script.toString(), command[command.indexOf("--ap-host") + 1]).redirectErrorStream(true).start()
      },
    )
    f.trackers.view("s/1", launch)
    Thread.sleep(300)
    f.trackers.stop("s/1")
    assertTrue(f.warnings.isEmpty(), "${f.warnings}")
    f.trackers.view("s/1", launch)
    val secret = secretOf(f.started.last())
    Thread.sleep(300)
    f.trackers.left(secret, "it closed its connection ($secret)")
    val log = f.warnings.toList()
    assertEquals(
      "PopTracker for s/1 failed (failure 1 in a row): it closed its connection (***); tried again in 60 s at the earliest",
      log[0],
    )
    assertTrue(Regex("""PopTracker for s/1 wrote \d+ lines \(\d+ characters\): [1-9]\d* RG-STATE, 0 RG-ITEMS, 0 RG-TAB, [1-9]\d* others; .*""").matches(log[1]), log[1])
    assertEquals("PopTracker for s/1 wrote: Connecting to ws://127.0.0.1:40999/poptracker/***", log[2])
    assertTrue(log.drop(3).all { it == "PopTracker for s/1 wrote: Error in scripts/logic.lua:12: attempt to index a nil value" }, "$log")
    assertTrue(log.none { secret in it }, "$log")
  }

  /**
   * As PopTracker 0.36.0 asked on the running server about a pack's update, without a dialog program and with its input
   * closed: the question again and again, at once (80 million lines in two minutes there).
   */
  @Test
  fun `a run that asks a question on its console is ended at once and counted with its last lines`() {
    var process: Process? = null
    val f = fixture(
      start = { _, _ ->
        val script = Files.createTempFile(dir, "pt", ".sh")
        script.writeText(
          "printf '%s\\n' 'RG-STATE {\"@A/B\":[6,1,1]}' 'A pack update to version 2.0.0 is available.' " +
            "'Download from https://example.invalid/meadow.zip ?'\n" +
            "while true; do printf 'y/n: \\n\\n'; done\n",
        )
        ProcessBuilder("sh", script.toString()).redirectErrorStream(true).start().also { process = it }
      },
    )
    assertEquals(PackLogicStatus.STARTING, f.trackers.view("s/1", launch).status)
    // Counted by its reading thread, without a look
    waitFor { f.warnings.any { " failed (failure " in it } }
    assertEquals(
      "PopTracker for s/1 failed (failure 1 in a row): it asked a question on its console (nobody answers there); " +
        "tried again in 60 s at the earliest",
      lastFailure(f),
    )
    waitFor { process?.isAlive == false }
    assertFalse(assertNotNull(process).isAlive)
    assertEquals(0, f.trackers.running)
    // Read up to its question and no further; its last lines hold the question's text
    val log = f.warnings.toList()
    assertTrue(log[1].startsWith("PopTracker for s/1 wrote 4 lines ("), log[1])
    assertTrue(": 1 RG-STATE, 0 RG-ITEMS, 0 RG-TAB, 3 others; " in log[1], log[1])
    assertEquals(
      listOf("A pack update to version 2.0.0 is available.", "Download from https://example.invalid/meadow.zip ?", "y/n: ")
        .map { "PopTracker for s/1 wrote: $it" },
      log.drop(2),
    )
    // It waits as any other failure does
    assertEquals(PackLogicStatus.FAILED, f.trackers.view("s/1", launch).status)
    assertEquals(1, f.started.size)
  }

  @Test
  fun `a line that holds a console question among other text is none, and its run runs on`() {
    assertTrue(asksOnConsole("y/n: "))
    assertTrue(asksOnConsole("y/n:"))
    assertTrue(asksOnConsole("  [O]kay/[C]ancel: "))
    assertTrue(asksOnConsole("[Y]es/[N]o/[C]ancel: "))
    assertFalse(asksOnConsole("Overwrite the save? y/n: "))
    assertFalse(asksOnConsole("y/n"))
    assertFalse(asksOnConsole("y/n: yes"))
    assertFalse(asksOnConsole("Y/N:"))
    assertFalse(asksOnConsole(""))
    assertFalse(asksOnConsole(" ".repeat(60) + "y/n: "))
    val f = fixture(
      start = standIn("""RG-STATE {"@A/B":[6,1,1]}""", "Lua: answer y/n: in the pack's settings", "y/n", "Choose (y/n:)"),
    )
    f.trackers.view("s/1", launch)
    connect(f)
    pass(f, 60_000)
    assertEquals(PackLogicStatus.RUNNING, f.trackers.view("s/1", launch).status)
    assertTrue(f.warnings.isEmpty(), "${f.warnings}")
    f.trackers.stopAll()
  }

  @Test
  fun `without a program nothing is started`() {
    val trackers = PopTrackers(PopTrackerConfig(""), dir) { _, _ -> error("not to be started") }
    assertFalse(trackers.enabled)
    assertEquals(PackLogicStatus.NO_POPTRACKER, trackers.view("s/1", launch).status)
  }
}
