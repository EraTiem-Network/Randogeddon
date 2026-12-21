package net.eratiem.randogeddon.shared

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * The contract with the Elixir gateway (elixir/apps/gateway): each file in contract/gateway/ at the repository's root
 * is a sample of one model as [ApiJson] encodes it. Here each sample object is encoded and compared with its file, and
 * the file decoded back to it; the Elixir side reads each file into its model and writes it back
 * (elixir/apps/core/test/randogeddon/core/contract_test.exs). A model the gateway sends or takes gets its sample on both
 * sides.
 */
class GatewayContractTest {
  /** From this module's directory, as the other tests here read the repository's files. */
  private val folder = File("../contract/gateway")

  private class Sample<T>(val serializer: KSerializer<T>, val value: T)

  private val samples: Map<String, Sample<*>> = mapOf(
    "api_error.json" to Sample(ApiError.serializer(), ApiError("Not a session ID: Brave Otter")),
    "api_error_full.json" to Sample(
      ApiError.serializer(),
      ApiError("No session brave-otter", Problem.NO_SESSION, mapOf("id" to "brave-otter"), "MultiServer said: gone"),
    ),
    // GET /internal/versions: the Archipelago releases, newest first
    "versions.json" to Sample(ListSerializer(String.serializer()), listOf("0.6.10", "0.6.8", "0.6.2")),
    // POST /internal/sessions/{id}/generate and its answers
    "generate_request.json" to Sample(
      GenerateRequest.serializer(),
      GenerateRequest(
        yamls = listOf(UploadedYaml("Alice HK.yaml", "name: Alice-HK\ngame: Hollow Knight\n")),
        locked = listOf("Alice-HK"),
        earlyKeys = true,
        syncLocks = listOf(listOf("Bob", "Carol")),
        keys = KeyRange(1, 3),
        keysPerSlot = mapOf("Bob" to KeyRange(2)),
        apVersion = "0.6.8",
        games = listOf("Hollow Knight"),
        plando = setOf(PlandoModule.BOSSES, PlandoModule.ITEMS),
        skipBalancing = true,
      ),
    ),
    "generate_result.json" to Sample(
      GenerateResult.serializer(),
      GenerateResult(
        log = listOf("Traceback (most recent call last):", "Game appears as unbeatable"),
        suspects = listOf(
          Suspect("Celeste", "Archipelago 0.6.8 has no APWorld for it"),
          Suspect("Hollow Knight", "named in the error", "hk.apworld", "0.6.7"),
        ),
      ),
    ),
    "generate_result_seed.json" to Sample(
      GenerateResult.serializer(),
      GenerateResult(seedName = "12345", seedFile = "AP_12345.zip", log = listOf("Done. Enjoy. Total Time: 12.3")),
    ),
    // GET /internal/sessions/{id}/progress, a session's spoiler log in the listing, a log's lines
    "generation_progress.json" to Sample(
      GenerationProgress.serializer(),
      GenerationProgress(GenerationStage.FILLING, 40, 97),
    ),
    "spoiler_progress.json" to Sample(SpoilerProgress.serializer(), SpoilerProgress(2, running = 3, cpu = 98)),
    "log_lines.json" to Sample(
      LogLines.serializer(),
      LogLines(listOf(LogLine(41, 1766217600000, "Creating MultiWorld.")), 41),
    ),
    // POST /internal/seeds, POST /internal/sessions/{id}/seed
    "seed_upload.json" to Sample(
      SeedUpload.serializer(),
      SeedUpload("AP_12345.zip", "UEsFBgAAAAAAAAAAAAAAAAAAAAAAAA==", "0.6.8"),
    ),
    "seed_install.json" to Sample(SeedInstall.serializer(), SeedInstall("0123456789abcdef0123456789abcdef")),
    "seed_info.json" to Sample(
      SeedInfo.serializer(),
      SeedInfo(
        "0123456789abcdef0123456789abcdef", "12345", "0.6.8", "0.6.8", listOf(SeedSlot("Alice", "APQuest")),
        spoiler = true, files = 1,
      ),
    ),
  )

  @Test
  fun `every fixture has its sample and every sample its fixture`() {
    assertTrue(folder.isDirectory, "No folder ${folder.absolutePath}")
    val files = folder.listFiles { _, name -> name.endsWith(".json") }.orEmpty().map { it.name }.toSet()
    assertEquals(
      samples.keys + apworldSamples.keys + trackerPackSamples.keys + logicSamples.keys + popTrackerSamples.keys +
        minecraftSamples.keys + sessionSamples.keys,
      files,
    )
  }

  @Test
  fun `each sample encodes as its fixture and the fixture decodes as the sample`() {
    for ((name, sample) in samples) compare(name, sample)
  }

  private fun <T> compare(name: String, sample: Sample<T>) {
    val text = folder.resolve(name).readText()
    assertEquals(ApiJson.parseToJsonElement(text), ApiJson.encodeToJsonElement(sample.serializer, sample.value), name)
    assertEquals(sample.value, ApiJson.decodeFromString(sample.serializer, text), name)
  }

  private val icon = GameIcon(
    "Celeste", "0123456789abcdef0123456789abcdef.png", "image/png", 128, 96, 5120, "0123456789abcdef0123456789abcdef",
    1766217600000,
  )

  /**
   * 0.26.7: the APWorld library's and the game icons' samples (apworld*, archipelago*, game_icon*); the first test
   * above counts them once [samples] takes these too.
   */
  private val apworldSamples: Map<String, Sample<*>> = mapOf(
    // GET /internal/archipelago
    "archipelago_info.json" to Sample(
      ArchipelagoInfo.serializer(),
      ArchipelagoInfo(
        listOf(
          ReleaseInfo(
            "0.6.8",
            listOf(
              GameInfo("Celeste", GameSource.UPLOADED, "celeste.apworld", "worlds.celeste"),
              GameInfo("Hollow Knight", GameSource.BUNDLED, module = "worlds.hk"),
              GameInfo("Yacht Dice", GameSource.MANUAL, "yacht.apworld"),
            ),
            listOf(FailedLoad("broken", "cannot import")),
          ),
          ReleaseInfo("0.6.7", error = "Listing the games failed: ModuleNotFoundError: No module named 'yaml'"),
        ),
        listOf(
          ApworldFile("celeste.apworld", "0.6.8", GameSource.UPLOADED, "0.6.7", 123456, "Celeste", "1.2.0", "0.6.7"),
          ApworldFile("yacht.apworld", "0.6.8", GameSource.MANUAL, size = 2048),
        ),
      ),
    ),
    // POST /internal/apworlds, /internal/apworlds/try, /internal/apworlds/remove and their answers
    "apworld_upload.json" to Sample(
      ApworldUpload.serializer(),
      ApworldUpload("0.6.8", listOf(ApworldUploadFile("celeste.apworld", "UEsFBgAAAAAAAAAAAAAAAAAAAAAAAA==")), true),
    ),
    "apworld_results.json" to Sample(
      ApworldResults.serializer(),
      ApworldResults(
        listOf(
          ApworldResult("celeste.apworld", listOf("Celeste")),
          ApworldResult("broken.apworld", error = "cannot import"),
          ApworldResult(
            "yacht_new.apworld",
            conflict = ApworldConflict(game = "Yacht Dice", otherFile = "yacht.apworld"),
          ),
          ApworldResult("hk2.apworld", conflict = ApworldConflict(sameFile = true)),
        ),
      ),
    ),
    "apworld_result.json" to Sample(ApworldResult.serializer(), ApworldResult("yacht.apworld", listOf("Yacht Dice"))),
    "apworld_removal.json" to Sample(
      ApworldRemoval.serializer(),
      ApworldRemoval("0.6.8", listOf("celeste.apworld", "yacht.apworld")),
    ),
    "apworld_try.json" to Sample(ApworldTry.serializer(), ApworldTry("0.6.8", "0.6.7", "yacht.apworld")),
    // GET and POST /internal/gameicons, POST /internal/gameicons/remove
    "game_icon_index.json" to Sample(GameIconIndex.serializer(), GameIconIndex(listOf(icon))),
    "game_icon_upload.json" to Sample(GameIconUpload.serializer(), GameIconUpload("Celeste", "iVBORw0KGgo=")),
    "game_icon_removal.json" to Sample(GameIconRemoval.serializer(), GameIconRemoval("Celeste")),
    "game_icon_result.json" to Sample(
      GameIconResult.serializer(),
      GameIconResult(listOf(icon), "It is no PNG, JPEG, GIF or WebP image"),
    ),
  )

  @Test
  fun `the APWorld library and game icon samples encode as their fixtures and decode back`() {
    val prefixes = listOf("apworld", "archipelago", "game_icon")
    val files = folder.listFiles { _, name -> name.endsWith(".json") && prefixes.any { name.startsWith(it) } }
      .orEmpty().map { it.name }.toSet()
    assertEquals(apworldSamples.keys, files)
    for ((name, sample) in apworldSamples) compare(name, sample)
  }

  private val trackerPack = TrackerPackInfo(
    "celeste_tracker-1.2.0", "Celeste Tracker", "celeste", "1.2.0",
    listOf(TrackerPackVariant("", "Map Tracker", listOf("ap"), 2), TrackerPackVariant("items_only", "Items Only")),
    "Celeste", "", true, "Celeste", "Celeste", 2, 1, 120, 95, 3,
    listOf("Map Summit: its image images/summit.webp can't be read"), 2048000, 1766217600000, 12, 30,
  )

  /**
   * 0.26.7: the tracker packs' samples (tracker_pack*); the first test above counts them once [samples] takes these
   * too.
   */
  private val trackerPackSamples: Map<String, Sample<*>> = mapOf(
    // GET /internal/trackerpacks (and the answer of PUT and DELETE /internal/trackerpacks/{pack})
    "tracker_pack_list.json" to Sample(
      TrackerPackList.serializer(),
      TrackerPackList(
        listOf(trackerPack, TrackerPackInfo("pack", "Untitled")),
        listOf("Celeste", "Hollow Knight"),
        "0.6.8",
      ),
    ),
    // POST /internal/trackerpacks and its answer, PUT /internal/trackerpacks/{pack}
    "tracker_pack_upload.json" to Sample(
      TrackerPackUpload.serializer(),
      TrackerPackUpload("celeste_tracker.zip", "UEsFBgAAAAAAAAAAAAAAAAAAAAAAAA==", true),
    ),
    "tracker_pack_result.json" to Sample(
      TrackerPackResult.serializer(),
      TrackerPackResult(
        "celeste_tracker.zip",
        error = "it has no manifest.json (at its top or in its one folder): no PopTracker pack",
        conflict = TrackerPackInfo("celeste_tracker-1.2.0", "Celeste Tracker", size = 1024, uploadedAt = 1766217600000),
      ),
    ),
    "tracker_pack_setting.json" to Sample(
      TrackerPackSetting.serializer(),
      TrackerPackSetting("Celeste", "items_only", true),
    ),
    // A pack's pack.json, which the tracker reads
    "tracker_pack_prepared.json" to Sample(
      PreparedPack.serializer(),
      PreparedPack(
        "celeste_tracker-1.2.0", "Celeste Tracker", "celeste", "celeste_tracker", "1.2.0",
        listOf(TrackerPackVariant("", "Map Tracker", listOf("ap"), 2)), "Celeste", "", true, "Celeste",
        listOf(
          PreparedMap(
            "Forsaken City", "maps/0-0123456789abcdef.png", "image/png", "0123456789abcdef", 1024, 768, 16, 1,
            listOf(PackPlace("Strawberry 1", "Forsaken City", 120, 80, 24, listOf("Forsaken City - Strawberry 1"))),
          ),
          PreparedMap("Summit", size = 16),
        ),
        120, 95, 3, listOf("Map Summit: its image images/summit.webp can't be read"), 2048000, 1766217600000, 5,
        listOf(PackTab("Forsaken City", listOf("Forsaken City"))),
        mapOf("Forsaken City - Strawberry 1" to "@Forsaken City/Strawberry 1/"),
        PackItems(
          all = PackItemNode(
            PackNodeKind.COLUMN,
            listOf(
              PackItemNode(PackNodeKind.GRID, rows = listOf(listOf(0, -1, 1)), margin = listOf(5, 5, 5, 5)),
              PackItemNode(PackNodeKind.ITEM, item = 2, width = 48, height = 48, imageH = 1, imageV = 1),
            ),
            title = "Items",
          ),
          items = listOf(
            PackItem(
              "dash", "Dash", "progressive", stages = listOf("", "Two Dashes"), imageWidth = 32, imageHeight = 32,
            ),
            PackItem(
              "strawberry", "Strawberries", "consumable", allowDisabled = false, max = 175, overlayAlign = -1,
              overlaySize = 9, overlayBackground = "#000000",
            ),
            PackItem("unknown"),
          ),
          sheets = listOf(
            PackSheet("items/0-fedcba9876543210.png", hash = "fedcba9876543210", width = 64, height = 32),
          ),
          sprites = mapOf("images/dash.png" to PackSprite(0, 0, 0, 32, 32, 32, 32)),
          disabled = listOf("grey", "dim"),
        ),
      ),
    ),
  )

  @Test
  fun `the tracker pack samples encode as their fixtures and decode back`() {
    val files = folder.listFiles { _, name -> name.endsWith(".json") && name.startsWith("tracker_pack") }
      .orEmpty().map { it.name }.toSet()
    assertEquals(trackerPackSamples.keys, files)
    for ((name, sample) in trackerPackSamples) compare(name, sample)
  }

  // 0.26.8: the logic's questions and answers (POST /internal/sessions/{id}/logic/available, /blocked, /blocked-item)
  // and its progress in the session listing
  private val logicSlots = listOf(AvailableSlot(1, listOf(5L), emptyList()), AvailableSlot(2, emptyList(), listOf(21L)))

  private val logicSamples: Map<String, Sample<*>> = mapOf(
    "logic_progress.json" to Sample(
      LogicProgress.serializer(),
      LogicProgress(LogicStatus.FAILED, 1766217600000, "it wasn't built within 30 min"),
    ),
    "logic_available_request.json" to Sample(
      AvailableRequest.serializer(),
      AvailableRequest(
        listOf(AvailableSlot(1, listOf(100L, 101L), listOf(10L)), AvailableSlot(2, emptyList(), emptyList())),
        maps = listOf(1),
        locks = LocksFound(9, listOf(77L)),
      ),
    ),
    "logic_available_answer.json" to Sample(
      AvailableAnswer.serializer(),
      AvailableAnswer(
        available = mapOf(1 to 2, 2 to null),
        locations = mapOf(1 to listOf(11L, 12L)),
        maps = mapOf(
          1 to SlotMap(
            listOf(MapRegion("Menu"), MapRegion("Forsaken City", listOf(10L, 11L)), MapRegion("Summit", listOf(12L))),
            listOf(listOf(0, 1), listOf(1, 2)),
          ),
        ),
        regions = mapOf(1 to listOf(0, 1)),
        needs = mapOf(1 to mapOf(2 to listOf(100L, 101L))),
        mismatches = mapOf(2 to "Chest B: not reachable in sphere 1"),
        finishable = mapOf(1 to false),
      ),
    ),
    "logic_blocked_request.json" to Sample(
      BlockedRequest.serializer(),
      BlockedRequest(logicSlots, 1, 10, LocksFound(9, listOf(77L)), depth = 3, most = 2, full = true),
    ),
    "logic_blocked_check.json" to Sample(
      BlockedCheck.serializer(),
      BlockedCheck(
        1, 10, BlockedState.BLOCKED, BlockedBy.ANY,
        needs = listOf(
          BlockedItem(
            100, 1,
            at = listOf(
              BlockedCheck(2, 20, BlockedState.REACHABLE, ref = 2),
              BlockedCheck(1, 10, BlockedState.BLOCKED, ref = 1, again = true),
              BlockedCheck(3, 30, BlockedState.UNKNOWN, note = BlockedNote.DEPTH),
            ),
            copies = 3,
          ),
        ),
        more = 1,
        enough = false,
        ref = 1,
      ),
    ),
    "logic_blocked_item_request.json" to Sample(
      BlockedItemRequest.serializer(),
      BlockedItemRequest(logicSlots.take(1), 1, 100),
    ),
    "logic_blocked_item_found.json" to Sample(
      BlockedItemFound.serializer(),
      BlockedItemFound(BlockedItem(100, 1, listOf(BlockedCheck(2, 20, BlockedState.REACHABLE)), 1), placed = 2),
    ),
  )

  @Test
  fun `the logic samples encode as their fixtures and decode back`() {
    val files = folder.listFiles { _, name -> name.endsWith(".json") && name.startsWith("logic_") }
      .orEmpty().map { it.name }.toSet()
    assertEquals(logicSamples.keys, files)
    for ((name, sample) in logicSamples) compare(name, sample)
  }

  // 0.26.9: PopTracker's report of a slot (GET /internal/sessions/{id}/poptracker/{slot})
  private val popTrackerSamples: Map<String, Sample<*>> = mapOf(
    "poptracker_report.json" to Sample(
      PopTrackerReport.serializer(),
      PopTrackerReport(
        PackLogicStatus.RUNNING,
        "meadow_pack-1.2.0",
        mapOf(
          "@Old Well/Bucket" to PopTrackerSection(6, 1),
          "@Kokiri Forest/Shop/" to PopTrackerSection(5, visible = false),
        ),
        listOf("Overworld", "Cave \"East\""),
        1766217600000,
        items = mapOf(
          "lamp" to PackItemState("images/lamp.png", "toggle", active = true, badgeColor = "#ff0"),
          "key \"small\"" to PackItemState("images/key.png:@disabled,grey", "consumable", count = 3, badge = "3"),
        ),
        itemsAt = 1766217599000,
      ),
    ),
    "poptracker_report_busy.json" to Sample(
      PopTrackerReport.serializer(),
      PopTrackerReport(PackLogicStatus.BUSY, "meadow_pack-1.2.0"),
    ),
  )

  @Test
  fun `the PopTracker samples encode as their fixtures and decode back`() {
    val files = folder.listFiles { _, name -> name.endsWith(".json") && name.startsWith("poptracker_") }
      .orEmpty().map { it.name }.toSet()
    assertEquals(popTrackerSamples.keys, files)
    for ((name, sample) in popTrackerSamples) compare(name, sample)
  }

  // 0.26.10: the Minecraft Dig slots' servers (GET /internal/sessions/{id}/minecraft) and their logs (its /log)
  private val minecraftSamples: Map<String, Sample<*>> = mapOf(
    "minecraft_servers.json" to Sample(
      MinecraftServers.serializer(),
      MinecraftServers(
        listOf(
          MinecraftServerView("Erin-Dig", MinecraftStatus.RUNNING, 1766217600000, listOf("Erin"), direct = true),
          MinecraftServerView(
            "Bob-Dig",
            MinecraftStatus.ASLEEP,
            problem = "Mojang's EULA isn't accepted (the operator's MINECRAFT_EULA)",
          ),
        ),
        hosting = true,
      ),
    ),
    "minecraft_logs.json" to Sample(
      MinecraftLogs.serializer(),
      MinecraftLogs(
        mapOf(
          "Erin-Dig" to LogLines(
            listOf(LogLine(3, 1766217600000, "[Server thread/INFO] [minecraft/DedicatedServer]: Done (12.3s)!")),
            3,
          ),
          "Bob-Dig" to LogLines(emptyList(), 0),
        ),
      ),
    ),
  )

  @Test
  fun `the Minecraft samples encode as their fixtures and decode back`() {
    val files = folder.listFiles { _, name -> name.endsWith(".json") && name.startsWith("minecraft_") }
      .orEmpty().map { it.name }.toSet()
    assertEquals(minecraftSamples.keys, files)
    for ((name, sample) in minecraftSamples) compare(name, sample)
  }

  // 0.26.13: the sessions' game servers (GET /internal/sessions, a state alone: GET /internal/sessions/{id}/server),
  // their slots' files (its /files) and a console line (POST /internal/sessions/{id}/server/command)
  private val sessionSamples: Map<String, Sample<*>> = mapOf(
    "session_servers.json" to Sample(
      SessionServers.serializer(),
      SessionServers(
        listOf(
          SessionServer(
            "brave-otter",
            GameServerState(GameServerStatus.RUNNING, "AP_12345.zip", 1766217600000, 1, 2),
            40001,
            SpoilerProgress(2, running = 3, cpu = 98),
            LogicProgress(LogicStatus.RUNNING, 1766217600000),
            "0123456789abcdef",
          ),
          SessionServer("quiet-fox", GameServerState(GameServerStatus.IDLE)),
        ),
      ),
    ),
    "session_server_state.json" to Sample(
      GameServerState.serializer(),
      GameServerState(GameServerStatus.FAILED, "AP_12345.zip", lastExitCode = SAVE_UNREADABLE_EXIT),
    ),
    "slot_files.json" to Sample(
      SlotFiles.serializer(),
      SlotFiles(listOf(SlotFile("AP_12345_P1_Alice.apz", 1, 1234), SlotFile("AP_12345_P2_Bob.aplttp", 2))),
    ),
    "command_request.json" to Sample(CommandRequest.serializer(), CommandRequest("/players")),
  )

  @Test
  fun `the session samples encode as their fixtures and decode back`() {
    val prefixes = listOf("session_server", "slot_files", "command_request")
    val files = folder.listFiles { _, name -> name.endsWith(".json") && prefixes.any { name.startsWith(it) } }
      .orEmpty().map { it.name }.toSet()
    assertEquals(sessionSamples.keys, files)
    for ((name, sample) in sessionSamples) compare(name, sample)
  }
}
