package net.eratiem.randogeddon.gateway

import java.nio.file.Files
import java.nio.file.Path
import java.util.Base64
import kotlin.io.path.createDirectories
import kotlin.io.path.createFile
import kotlin.io.path.writeText
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TimeSource
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import net.eratiem.randogeddon.database.SlotPasswordStore
import net.eratiem.randogeddon.shared.GameServerStatus
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.TrackerPackSetting
import net.eratiem.randogeddon.shared.TrackerPackUpload
import org.junit.Assume.assumeFalse

/**
 * What the gateway answers for a slot's PopTracker: game servers with a shell script as MultiServer (as SessionsTest
 * has them), a made-up pack, and a stand-in PopTracker.
 */
class PopTrackerReportsTest {
  private val scope = CoroutineScope(SupervisorJob())

  @AfterTest
  fun tearDown() {
    scope.cancel()
  }

  private val room = """
    {"seed_name": "111", "slots": [
      {"slot": 1, "name": "Alice-HK", "game": "Meadow Quest", "type": 1},
      {"slot": 2, "name": "Bob-Yacht", "game": "Lantern Run", "type": 1},
      {"slot": 3, "name": "Everyone", "game": "Meadow Quest", "type": 2}
    ]}
  """.trimIndent()

  @Test
  fun `a room's slots are read by their number, a player's only`() {
    val file = Files.createTempDirectory("room").resolve("room.json")
    file.writeText(room)
    val read = RoomJson(file)
    assertEquals(RoomSlot(1, "Alice-HK", "Meadow Quest", 1), read.slot(1))
    assertEquals("Lantern Run", read.slot(2)?.game)
    // A group, a number it doesn't have
    assertNull(read.slot(3))
    assertNull(read.slot(9))
    assertNull(RoomJson(file.resolveSibling("none.json")).slot(1))
  }

  private class Fixture(val sessions: Sessions, val trackers: PopTrackers, val reports: PopTrackerReports, val started: MutableList<List<String>>)

  /** [lines]: what the stand-in PopTracker prints, again and again until it is ended; none: it prints nothing. */
  private fun fixture(enabled: Boolean = true, lines: List<String> = emptyList()): Fixture {
    assumeFalse("needs sh", System.getProperty("os.name").startsWith("Windows"))
    val data: Path = Files.createTempDirectory("data")
    val fake = data.resolve("fake.sh")
    fake.writeText("echo \"server listening on ${'$'}1\"\nwhile read line; do [ \"${'$'}line\" = \"/exit\" ] && exit 0; done\n")
    val dir = data.resolve("sessions/brave-otter").createDirectories()
    dir.resolve("AP_brave-otter.zip").createFile()
    dir.resolve("room.json").writeText(room)
    val started = mutableListOf<List<String>>()
    val standIn = data.resolve("poptracker.sh")
    standIn.writeText("while true; do printf '%s\\n' " + lines.joinToString(" ") { "'" + it.replace("'", "'\\''") + "'" } + "; sleep 0.05; done\n")
    val trackers = PopTrackers(PopTrackerConfig(if (enabled) "/opt/poptracker/poptracker" else ""), data.resolve("poptracker/homes")) { command, _ ->
      started += command
      if (lines.isEmpty()) ProcessBuilder("sleep", "30").start() else ProcessBuilder("sh", standIn.toString()).redirectErrorStream(true).start()
    }
    val sessions = Sessions(
      SessionDirs(data), { 0 },
      create = { id, sessionDir, _, port ->
        GameServer(
          GameServerConfig(
            dataDir = sessionDir,
            launch = { Launch(listOf("sh", fake.toString(), port().toString()), roomPassword = "room-$id") },
            // As the gateway has it: a game server's end (a sleep too) ends its PopTrackers
            onEnded = { trackers.stopSession(id) },
            seedPoll = 50.milliseconds, backoff = 50.milliseconds, stopTimeout = 2.seconds,
          ),
          scope,
        )
      },
      passwords = { SlotPasswordCache(SlotPasswordStore(error("no database")), it) },
    )
    val packs = TrackerPacks(
      data.resolve("trackerpacks"),
      games = { PackGames("0.6.8", listOf("Lantern Run", "Meadow Quest")) },
      locations = { mapOf("Bucket" to 1L) },
    )
    val zip = zip(
      "manifest.json" to """{"name": "Meadow Map Pack", "game_name": "Meadow Quest", "package_uid": "meadow", "package_version": "1"}""",
      "scripts/init.lua" to """Tracker:AddMaps("maps.json") Tracker:AddLocations("world.json")""",
      "maps.json" to """[{"name": "Overworld", "img": "overworld.png"}]""",
      "world.json" to """[{"name": "Old Well", "sections": [{"name": "Bucket"}], "map_locations": [{"map": "Overworld", "x": 1, "y": 2}]}]""",
      "overworld.png" to png(8, 8),
    )
    runBlocking {
      val id = packs.upload(TrackerPackUpload("meadow.zip", Base64.getEncoder().encodeToString(zip))).pack!!.id
      packs.set(id, TrackerPackSetting("Meadow Quest", null, inUse = true))
    }
    return Fixture(sessions, trackers, PopTrackerReports(sessions, packs, trackers, data.resolve("poptracker/packs")), started)
  }

  private suspend fun Sessions.await(id: String, status: GameServerStatus) = withTimeout(5.seconds) {
    while (get(id)?.server?.state?.status != status) delay(20.milliseconds)
  }

  @Test
  fun `only while the game server runs, never waking it, and ended when it sleeps`() = runBlocking {
    val f = fixture()
    f.sessions.sleepAll()
    // Asleep: nothing started, and it sleeps on
    assertEquals(PackLogicStatus.SERVER_NOT_RUNNING, f.reports.report("brave-otter", 1)?.status)
    assertEquals(GameServerStatus.IDLE, f.sessions.get("brave-otter")?.server?.state?.status)
    assertTrue(f.started.isEmpty())
    // No such session or player's slot; a game without a pack
    assertNull(f.reports.report("quiet-fox", 1))
    assertNull(f.reports.report("brave-otter", 3))
    assertEquals(PackLogicStatus.NO_PACK, f.reports.report("brave-otter", 2)?.status)
    // It runs: PopTracker starts for the slot, on the pack's copy, as its slot
    assertTrue(f.sessions.wake("brave-otter"))
    val report = f.reports.report("brave-otter", 1)
    assertEquals(PackLogicStatus.STARTING, report?.status)
    assertEquals("meadow-1", report?.pack)
    assertEquals(1, f.started.size)
    val command = f.started.single()
    assertEquals("Alice-HK", command[command.indexOf("--ap-slot") + 1])
    assertTrue(command.last().endsWith("meadow-1~~r$PACK_READER~c$RUN_COPY"), command.last())
    assertEquals(1, f.trackers.running)
    // Nobody plays: it goes to sleep with PopTracker running, and PopTracker ends with it
    assertEquals(0, f.sessions.get("brave-otter")?.players)
    f.sessions.get("brave-otter")!!.idleSince = TimeSource.Monotonic.markNow() - 60.minutes
    assertEquals(listOf("brave-otter"), f.sessions.sweep(30) { SleepRules() })
    assertEquals(0, f.trackers.running)
    assertEquals(PackLogicStatus.SERVER_NOT_RUNNING, f.reports.report("brave-otter", 1)?.status)
    assertEquals(1, f.started.size)
    f.sessions.stopAll()
  }

  @Test
  fun `the items' states come with a running PopTracker's report only`() = runBlocking<Unit> {
    val f = fixture(
      lines = listOf(
        """RG-STATE {"@Old Well/Bucket":[6,1,1]}""",
        """RG-ITEMS {"lamp":["toggle",1,0,0,"images/lamp.png","","#0f0"],"made":["custom",0,0,0,"images/made.png:@disabled","2",""]}""",
      ),
    )
    f.sessions.sleepAll()
    assertTrue(f.sessions.wake("brave-otter"))
    // Starting (not connected yet): none, though it printed them
    val starting = f.reports.report("brave-otter", 1)
    assertEquals(PackLogicStatus.STARTING, starting?.status)
    delay(300.milliseconds)
    assertEquals(emptyMap(), f.reports.report("brave-otter", 1)?.items)
    assertNull(f.reports.report("brave-otter", 1)?.itemsAt)
    // Connected and reported since: running, with the items' states and when they came
    val command = f.started.single()
    val secret = command[command.indexOf("--ap-host") + 1].substringAfterLast('/')
    assertNotNull(f.trackers.enter(secret))
    f.trackers.connected(secret)
    val running = withTimeout(5.seconds) {
      var report = f.reports.report("brave-otter", 1)
      while (report?.status != PackLogicStatus.RUNNING) {
        delay(50.milliseconds)
        report = f.reports.report("brave-otter", 1)
      }
      report
    }
    assertEquals(
      mapOf(
        "lamp" to PackItemState("images/lamp.png", "toggle", active = true, badgeColor = "#0f0"),
        "made" to PackItemState("images/made.png:@disabled", "custom", badge = "2"),
      ),
      running?.items,
    )
    assertNotNull(running?.itemsAt)
    // Its game server sleeps: PopTracker ends, and nothing of its items is given
    f.sessions.sleepAll()
    val asleep = f.reports.report("brave-otter", 1)
    assertEquals(PackLogicStatus.SERVER_NOT_RUNNING, asleep?.status)
    assertEquals(emptyMap(), asleep?.items)
    assertNull(asleep?.itemsAt)
    f.sessions.stopAll()
  }

  @Test
  fun `a gateway without PopTracker says so`() = runBlocking {
    val f = fixture(enabled = false)
    f.sessions.sleepAll()
    assertEquals(PackLogicStatus.NO_POPTRACKER, f.reports.report("brave-otter", 1)?.status)
    f.sessions.stopAll()
  }
}
