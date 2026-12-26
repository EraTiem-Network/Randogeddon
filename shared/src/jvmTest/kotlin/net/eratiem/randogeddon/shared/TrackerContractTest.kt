package net.eratiem.randogeddon.shared

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import net.eratiem.randogeddon.shared.i18n.Language
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * The contract with the Elixir tracker (elixir/apps/tracker) for the tracker's API: each file in contract/tracker/ at
 * the repository's root is a sample of one model as [ApiJson] encodes it. Here each sample object is encoded and
 * compared with its file, and the file decoded back to it; the Elixir side reads the requests' files as its routes
 * read them and writes the answers' as its routes write them
 * (elixir/apps/tracker/test/randogeddon/tracker/contract_test.exs). A model the tracker sends or takes gets its sample
 * on both sides, as its routes come over.
 */
class TrackerContractTest {
  /** From this module's directory, as the other tests here read the repository's files. */
  private val folder = File("../contract/tracker")

  private class Sample<T>(val serializer: KSerializer<T>, val value: T)

  private val pending = "pAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9"
  private val password = "a long and quiet harbour at dawn"
  private val ada = "0b3c7f8e-5a1d-4c2b-9e6f-1a2b3c4d5e6f"
  private val bob = "7d1e2f3a-4b5c-4d6e-8f70-8192a3b4c5d6"
  private val cleo = "3c4d5e6f-7a8b-4c9d-8e0f-1a2b3c4d5e6f"

  private val samples: Map<String, Sample<*>> = mapOf(
    // The login: POST /api/login, its next step, POST /api/login/code, GET /api/login/options
    "login_request.json" to Sample(LoginRequest.serializer(), LoginRequest("Ada", password)),
    "login_step.json" to Sample(LoginStep.serializer(), LoginStep(LoginNext.CODE, pending)),
    "code_request.json" to Sample(CodeRequest.serializer(), CodeRequest("123456", pending)),
    "login_options.json" to Sample(LoginOptions.serializer(), LoginOptions("Authentik", passwordReset = true)),
    "login_options_plain.json" to Sample(LoginOptions.serializer(), LoginOptions()),
    // GET /api/me (and /bridge/me)
    "me.json" to Sample(
      Me.serializer(),
      Me(
        name = "Ada", administrator = true, manages = listOf("brave-otter"), language = Language.DE,
        theme = Theme.OCEAN, themeMode = ThemeMode.DARK, font = "original", fontScope = FontScope.ALL,
        createsSessions = true, timeZone = "Europe/Berlin",
      ),
    ),
    // GET /api/account
    "account_view.json" to Sample(
      AccountView.serializer(),
      AccountView(
        id = "0b3c7f8e-5a1d-4c2b-9e6f-1a2b3c4d5e6f", name = "Ada", email = "ada@example.org",
        pendingEmail = "ada@example.net", autoDelete = AutoDelete.MONTHS_6, deletesAt = 1782864000000,
        administrator = true, twoFactor = true, recoveryCodesLeft = 8, language = Language.DE, theme = Theme.OCEAN,
        themeMode = ThemeMode.DARK, font = "forest", fontScope = FontScope.HEADINGS,
      ),
    ),
    // Two-factor login: its setup and the recovery codes
    "totp_setup.json" to Sample(
      TotpSetup.serializer(),
      TotpSetup(
        "JBSWY3DPEHPK3PXP",
        "otpauth://totp/Randogeddon:Ada?secret=JBSWY3DPEHPK3PXP&issuer=Randogeddon&digits=6&period=30",
        "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 9 9\"><path d=\"M4,4h1v1h-1z\"/></svg>",
        listOf("1"),
      ),
    ),
    "recovery_code_list.json" to Sample(
      RecoveryCodeList.serializer(),
      RecoveryCodeList(listOf("abcd-efgh", "ijkm-npqr")),
    ),
    // An invitation: GET /api/invitations/{token}, POST /api/signup
    "invitation_info.json" to Sample(
      InvitationInfo.serializer(),
      InvitationInfo(true, "newbie@example.org", "Newbie"),
    ),
    "invitation_info_refused.json" to Sample(
      InvitationInfo.serializer(),
      InvitationInfo(
        false, problem = "This link was used already: log in with the name you chose", code = Problem.INVITATION_USED,
      ),
    ),
    "signup_request.json" to Sample(
      SignupRequest.serializer(),
      SignupRequest("iAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9", "Newbie", password, AutoDelete.YEAR_1),
    ),
    // A refusal, worded in the request's language
    "api_error_refusal.json" to Sample(
      ApiError.serializer(),
      ApiError("The name Ada is taken", Problem.NAME_TAKEN, mapOf("name" to "Ada")),
    ),
    "api_error_refusal_de.json" to Sample(
      ApiError.serializer(),
      ApiError("Zu viele falsche Versuche für dieses Konto: Warte ein paar Minuten", Problem.TOO_MANY_ATTEMPTS),
    ),
    // Randogeddon Bridge: a new key, a key listed, the downloads
    "bridge_key.json" to Sample(
      BridgeKey.serializer(),
      BridgeKey("rgb_AbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9", 1782864000000),
    ),
    "bridge_key_view.json" to Sample(
      BridgeKeyView.serializer(),
      BridgeKeyView("1a2b3c4d", 1766217600000, 1782864000000, 1766304000000),
    ),
    "bridge_downloads.json" to Sample(
      BridgeDownloads.serializer(),
      BridgeDownloads(
        "0.26.16",
        listOf(
          BridgeDownload("linux", "amd64", "randogeddon-bridge-0.26.16-linux-amd64", 9437184),
          BridgeDownload("windows", "amd64", "randogeddon-bridge-0.26.16-windows-amd64.exe", 9961472),
        ),
        signed = true,
      ),
    ),
    // GET /bridge/info: a font for the headings, without a bold of its own
    "bridge_info.json" to Sample(
      BridgeInfo.serializer(),
      BridgeInfo(
        "0.26.16", listOf(BridgeDownload("linux", "amd64", "randogeddon-bridge-0.26.16-linux-amd64", 9437184)),
        light = mapOf("background" to "#f5f4fa", "shadow" to "#2b22601a"),
        dark = mapOf("background" to "#07070c", "shadow" to "#00000066"),
        mode = ThemeMode.DARK, language = "de",
        font = BridgeFont("fonts/nes-regular.ttf", null, headingsOnly = true, scale = 0.75f), name = "Ada",
      ),
    ),
    // GET /api/admin/users: one account
    "admin_user.json" to Sample(
      AdminUser.serializer(),
      AdminUser(
        id = "7d1e2f3a-4b5c-4d6e-8f70-8192a3b4c5d6", name = "Bob", email = "bob@example.org",
        state = AccountState.ACTIVE, administrator = false, sessions = listOf("brave-otter"), createdAt = 1766217600000,
        block = AccountBlock(1766304000000, 1766390400000, "Spoilers in the chat", "Ada"), sessionLimit = 2,
        sessionsRunning = 1, autoDelete = AutoDelete.YEAR_1, deletesAt = 1797753600000, password = true,
        singleSignOn = false, twoFactor = true, language = "en",
      ),
    ),
    // A session's people: GET /api/sessions/{id}/people (and .../watchers), one person, the requests that give,
    // change and add a part, the accounts to pick and someone invited
    "session_people.json" to Sample(
      SessionPeople.serializer(),
      SessionPeople(
        listOf(
          SessionPerson(ada, "Ada", SessionRole.MANAGER, listOf("Ada-HK")),
          SessionPerson(cleo, "Cleo", SessionRole.WATCHER, deleted = true),
          SessionPerson(bob, "Bob", SessionRole.PLAYER, listOf("Bob-SM64", "Couch-Coop")),
        ),
        you = ada,
      ),
    ),
    "session_person.json" to Sample(SessionPerson.serializer(), SessionPerson(cleo, "Cleo", SessionRole.SUPPORT)),
    "add_person_request.json" to Sample(
      AddPersonRequest.serializer(),
      AddPersonRequest(SessionRole.WATCHER, email = "cleo@example.org", suggestedName = "Cleo"),
    ),
    "role_request.json" to Sample(RoleRequest.serializer(), RoleRequest(SessionRole.SUPPORT)),
    "watcher_request.json" to Sample(WatcherRequest.serializer(), WatcherRequest(userId = bob)),
    "user_ref.json" to Sample(UserRef.serializer(), UserRef(bob, "Bob")),
    "user_ref_invited.json" to Sample(UserRef.serializer(), UserRef(cleo, email = "cleo@example.org")),
    // A session's share link: on, just made (with its token, shown once), off
    "share_link_view.json" to Sample(ShareLinkView.serializer(), ShareLinkView(true, "Ada", 1766217600000)),
    "share_link_view_new.json" to Sample(
      ShareLinkView.serializer(),
      ShareLinkView(true, "Ada", 1766217600000, "sAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9"),
    ),
    "share_link_view_off.json" to Sample(ShareLinkView.serializer(), ShareLinkView()),
    // The dashboard: GET /api/sessions/{id}/state (and its stream), a slot's details: GET .../player/{slot}
    "summary.json" to Sample(Summary.serializer(), summary()),
    "player_detail.json" to Sample(PlayerDetail.serializer(), playerDetail()),
    // A finished session as it was when it finished: GET /api/sessions/{id}/archive (its slots' pack items never go
    // with it)
    "archived_session.json" to Sample(
      ArchivedSession.serializer(),
      ArchivedSession(summary(), listOf(playerDetail()), finishedBy = "Ada"),
    ),
    // A new session: what it can use, its YAMLs looked at, what the form sends (with a seed made elsewhere too)
    "new_session_view.json" to Sample(
      NewSessionView.serializer(),
      NewSessionView(
        listOf("0.6.8"), "brave-otter", listOf(UserRef(bob, "Bob")), left = 1, capacity = 8, running = 2,
        taken = listOf("calm-fox"),
      ),
    ),
    "inspect_request.json" to Sample(
      InspectRequest.serializer(),
      InspectRequest(listOf(yaml()), apVersion = "0.6.8", locks = true),
    ),
    "inspect_result.json" to Sample(InspectResult.serializer(), inspected()),
    "create_session_request.json" to Sample(CreateSessionRequest.serializer(), newSession()),
    "create_session_request_seed.json" to Sample(
      CreateSessionRequest.serializer(),
      CreateSessionRequest(
        "brave-otter", emptyList(), listOf(WorldPlan("Ada-Dig", hosted = true, direct = true, open = true)),
        seed = "0123456789abcdef0123456789abcdef",
      ),
    ),
    // Its creation in the background: under way, done, failed
    "creation.json" to Sample(
      Creation.serializer(),
      creation(CreationState.RUNNING).copy(progress = GenerationProgress(GenerationStage.FILLING, 38, 97)),
    ),
    "creation_done.json" to Sample(
      Creation.serializer(),
      creation(CreationState.DONE)
        .copy(created = CreateSessionResult("brave-otter", "12345678901234567890", listOf("Bob-SM64"))),
    ),
    "creation_failed.json" to Sample(
      Creation.serializer(),
      creation(CreationState.FAILED).copy(
        error = ApiError(
          "Generation failed: no world would start open. At least one world has to start open, " +
            "where the first keys can be found. Generate.py said:",
          Problem.GENERATION_ALL_LOCKED,
          detail = "Traceback (most recent call last):\nOptionError: no world would start open",
        ),
      ),
    ),
    // The lists of sessions: GET /api/sessions, /api/manage and /api/admin/sessions
    "session_entry.json" to Sample(
      SessionEntry.serializer(),
      SessionEntry(
        "brave-otter", "12345678901234567890", spoilerReady = false, title = "Friday Chaos",
        createdAt = 1766131200000, players = listOf("Ada", "Bob"), mySlots = listOf("Ada-HK"),
        myRole = SessionRole.MANAGER, slots = 2, percent = 25.0, checked = 1, total = 4, online = 1,
        server = GameServerState(
          GameServerStatus.RUNNING, "AP_12345678901234567890.archipelago", since = 1766217600000,
        ),
      ),
    ),
    "session_entry_finished.json" to Sample(SessionEntry.serializer(), finishedEntry()),
    "admin_overview.json" to Sample(
      AdminOverview.serializer(),
      AdminOverview(
        listOf(finishedEntry()), listOf("0.6.8"), listOf("Ada", "Bob"),
        listOf(UserRef(bob, "Bob"), UserRef(cleo, email = "cleo@example.org")), capacity = 8,
        suggestedId = "brave-otter", taken = listOf("calm-fox"), inUse = 1,
      ),
    ),
    // One session's management: GET /api/sessions/{id}/manage, its slots' players, its switches, its runs
    "admin_session_view.json" to Sample(AdminSessionView.serializer(), sessionView()),
    "slot_players_request.json" to Sample(
      SlotPlayersRequest.serializer(),
      SlotPlayersRequest(listOf(bob), hosted = true),
    ),
    "keep_request.json" to Sample(KeepRequest.serializer(), KeepRequest(true)),
    "keep_running_request.json" to Sample(KeepRunningRequest.serializer(), KeepRunningRequest(true)),
    "minecraft_direct_request.json" to Sample(MinecraftDirectRequest.serializer(), MinecraftDirectRequest(false)),
    "logic_view.json" to Sample(
      LogicView.serializer(),
      LogicView(LogicProgress(LogicStatus.FAILED, 1766217600000, "KeyError: 'Mothwing Cloak'")),
    ),
    "spoiler_run_view.json" to Sample(
      SpoilerRunView.serializer(),
      SpoilerRunView(SpoilerProgress(2, running = 3, cpu = 97)),
    ),
    "spoiler_run_view_complete.json" to Sample(SpoilerRunView.serializer(), SpoilerRunView()),
    // The admin panel: what runs, what applies to everyone
    "versions.json" to Sample(Versions.serializer(), Versions("0.26.20", "0.26.20", listOf("0.6.8", "0.6.2"))),
    "app_settings.json" to Sample(AppSettings.serializer(), AppSettings(sessionsPerUser = 2)),
    // The cheats: what there is to cheat for, what a slot can be given (or why the logic can't say what is available),
    // a hint by the slot's number, several locations at once
    "cheat_view.json" to Sample(CheatView.serializer(), cheatView()),
    "cheat_names.json" to Sample(
      CheatNames.serializer(),
      CheatNames(
        items = listOf("Geo", "Mothwing Cloak"), locations = listOf("Crossroads", "Greenpath"),
        incoming = listOf(IncomingCheck("Star 1", "Bob-SM64", "Mothwing Cloak")), placementsKnown = true,
        hintLocations = listOf("Greenpath"), hintItems = listOf("Geo", "Mothwing Cloak"),
        slotHintItems = listOf("Geo"), itemCopies = mapOf("Geo" to 12, "Mothwing Cloak" to 1),
        availableLocations = listOf("Crossroads"),
      ),
    ),
    "cheat_names_unknown.json" to Sample(
      CheatNames.serializer(),
      CheatNames(
        items = listOf("Geo"), locations = listOf("Crossroads"), hintLocations = listOf("Crossroads"),
        hintItems = listOf("Geo"), availableUnknown = AvailableUnknown.LOGIC_STARTING,
      ),
    ),
    "cheat_request.json" to Sample(
      CheatRequest.serializer(),
      CheatRequest(
        CheatAction.HINT, "Bobby", "Power Star", pick = HintPick.NEXT, detail = HintDetail.LOCATION, number = 2,
      ),
    ),
    "cheat_request_picks.json" to Sample(
      CheatRequest.serializer(),
      CheatRequest(
        CheatAction.LOCATION, "Ada-HK",
        picks = listOf(
          CheatPick("Crossroads"), CheatPick("Star 1", from = "Bob-SM64"),
          CheatPick("Star 2", count = 3, slot = "Bobby", number = 2),
        ),
      ),
    ),
    // The spoiler log: its playthrough, settings, a page of its placements, paths and lines, a search
    "spoiler.json" to Sample(
      Spoiler.serializer(),
      Spoiler(
        "12345678901234567890",
        listOf(
          Sphere(0, listOf("Lantern (Ada-HK)"), listOf(false)),
          Sphere(1, listOf("King's Pass (Ada-HK): Power Star (Bob-SM64)"), listOf(true)),
        ),
        lines = 4321, unreduced = true, pathsFrom = 4000, slots = listOf("Ada-HK", "Bob-SM64"), placements = 728,
      ),
    ),
    "spoiler_settings.json" to Sample(
      SpoilerSettings.serializer(),
      SpoilerSettings(
        listOf(SpoilerOption("Filling Algorithm", "balanced")),
        listOf(
          SpoilerSlot(1, "Ada-HK", "Hollow Knight", listOf(SpoilerOption("Death Link", "No"))),
          SpoilerSlot(2, "Bob-SM64"),
        ),
        listOf(SpoilerSection("Shop Prices", listOf("Sly_1 (Ada-HK): Geo (Ada-HK) costing 3 Geo"), more = true)),
      ),
    ),
    "spoiler_placements.json" to Sample(
      SpoilerPlacements.serializer(),
      SpoilerPlacements(
        728, 200,
        listOf(
          SpoilerPlacement("King's Pass", "Ada-HK", "Power Star", "Bob-SM64", checked = true),
          SpoilerPlacement("Star 1", "Bob-SM64", "Mothwing Cloak", "Ada-HK"),
        ),
      ),
    ),
    "spoiler_paths.json" to Sample(
      SpoilerPaths.serializer(),
      SpoilerPaths(1, 0, listOf(SpoilerPath("Star 1", "Bob-SM64", listOf("Menu", "Bob-omb Battlefield")))),
    ),
    "spoiler_lines.json" to Sample(
      SpoilerLines.serializer(),
      SpoilerLines(300, 4321, listOf("Locations:", "", "King's Pass (Ada-HK): Power Star (Bob-SM64)")),
    ),
    "spoiler_findings.json" to Sample(SpoilerFindings.serializer(), SpoilerFindings(listOf(302, 1200), more = true)),
    // The long lists by ranges: the feed's events (newest first), a slot's checks, what it sent and received
    "event_range.json" to Sample(EventRange.serializer(), EventRange(450, 200, summary().events.reversed())),
    "check_range.json" to Sample(CheckRange.serializer(), CheckRange(297, 290, listOf("Crossroads", "Greenpath"))),
    "sent_item_range.json" to Sample(
      SentItemRange.serializer(),
      SentItemRange(1, 0, playerDetail().sentItems),
    ),
    "received_item_range.json" to Sample(
      ReceivedItemRange.serializer(),
      ReceivedItemRange(2, 0, playerDetail().items.reversed()),
    ),
    // Which logic counts a slot's available checks: PUT .../player/{slot}/available-by
    "available_by_choice.json" to Sample(AvailableByChoice.serializer(), AvailableByChoice(AvailableBy.OURS)),
    // Where someone connects, with their slots (one still locked, a Minecraft server run here), and the slots' files
    "connection.json" to Sample(
      Connection.serializer(),
      Connection(
        "brave-otter.tracker.example:443",
        listOf(
          MySlot("Ada-HK", "Hollow Knight", "slot-password-of-ada"),
          MySlot("Bob-SM64", "Super Mario 64", "", locked = true),
          MySlot("Dig", "Minecraft Dig", "", hosted = true, tunnel = "tunnel-key-of-dig"),
        ),
      ),
    ),
    "slot_files.json" to Sample(
      SlotFiles.serializer(),
      SlotFiles(
        listOf(
          SlotFile("AP_7213_P2_Bob-SM64.apsm64ex", 2, 48213, "Bob-SM64", "Super Mario 64"),
          SlotFile("AP_7213_P9_Ghost.apbp", 9),
        ),
      ),
    ),
    // What blocks a check, where an item lies, the items' names, a full lookup still worked out:
    // GET .../manage/blocked, .../blocked/item, .../blocked/items
    "blocked_step.json" to Sample(BlockedStep.serializer(), blockedStep()),
    "blocked_item_step.json" to Sample(
      BlockedItemStep.serializer(),
      BlockedItemStep(
        1, "Ada-HK", "Hollow Knight",
        BlockedNeed(
          "Mothwing Cloak", 1, "Ada-HK",
          listOf(BlockedStep(2, "Bob-SM64", "Super Mario 64", "Star 1", BlockedState.REACHABLE)), copies = 1,
        ),
        placed = 2,
      ),
    ),
    "blocked_item_names.json" to Sample(
      BlockedItemNames.serializer(),
      BlockedItemNames(listOf("Geo", "Mothwing Cloak")),
    ),
    "blocked_working.json" to Sample(BlockedWorking.serializer(), BlockedWorking(75, 300)),
    // A slot's map from its game's tracker pack, and the pack's own logic (PopTracker running; none, the last known
    // items): GET .../player/{slot}/pack, .../pack/logic
    "slot_pack_map.json" to Sample(SlotPackMap.serializer(), slotPackMap()),
    "pack_logic.json" to Sample(
      PackLogic.serializer(),
      PackLogic(
        PackLogicStatus.RUNNING,
        mapOf("Crossroads" to PackLevel.REACHABLE, "Greenpath" to PackLevel.SEQUENCE_BREAK), listOf("Greenpath"),
        "Cave", 1766221260000, packItemStates(), 1766221200000,
      ),
    ),
    "pack_logic_stopped.json" to Sample(
      PackLogic.serializer(),
      PackLogic(PackLogicStatus.SERVER_NOT_RUNNING, items = packItemStates(), itemsAt = 1766221200000),
    ),
    // The games' icons: GET /api/gameicons, and the Administrators' list without the gateway
    "game_icon_refs.json" to Sample(
      ListSerializer(GameIconRef.serializer()),
      listOf(GameIconRef("Hollow Knight", "api/gameicons/0123456789abcdef0123456789abcdef")),
    ),
    "game_icon_admin_list.json" to Sample(
      GameIconAdminList.serializer(),
      GameIconAdminList(
        listOf(
          GameIcon(
            "Hollow Knight", "0123456789abcdef0123456789abcdef.png", "image/png", 16, 16, 512,
            "0123456789abcdef0123456789abcdef", 1766217600000,
          ),
        ),
        listOf("Super Mario 64"), "The gateway can't be reached",
      ),
    ),
  )

  /**
   * Ada's Greenpath waits for her cloak: one copy at a check of Bob's not followed further, one at a check followed on
   * elsewhere in the answer; without the checks' names.
   */
  private fun blockedStep() = BlockedStep(
    1, "Ada-HK", "Hollow Knight", "Greenpath", BlockedState.BLOCKED, BlockedBy.ANY,
    listOf(
      BlockedNeed(
        "Mothwing Cloak", 1, "Ada-HK",
        listOf(
          BlockedStep(
            2, "Bob-SM64", "Super Mario 64", state = BlockedState.UNKNOWN, note = BlockedNote.DEPTH, ref = 2,
          ),
          BlockedStep(1, "Ada-HK", "Hollow Knight", state = BlockedState.REACHABLE, ref = 3, again = true),
        ),
        copies = 3,
      ),
    ),
    more = 1, enough = false, ref = 1,
  )

  /** A slot with two checks, one on the map; its second map has no image, its grid one item and a blank cell. */
  private fun slotPackMap() = SlotPackMap(
    "Hallownest Map Pack", "1.2.0",
    listOf(
      PackMapView(
        "Overworld", "api/sessions/brave-otter/player/1/pack/maps/0", 64, 48, 20, 2,
        listOf(PackPlace("Old Well", "Overworld", 10, 20, 20, listOf("Crossroads"))),
      ),
      PackMapView("Cave", null, null, null, 16, 0, emptyList()),
    ),
    unplaced = listOf("Greenpath"),
    items = PackItems(
      compact = PackItemNode(PackNodeKind.GRID, rows = listOf(listOf(0, -1))),
      items = listOf(PackItem("cloak", "Mothwing Cloak", "toggle")),
      sheets = listOf(
        PackSheet(
          "api/sessions/brave-otter/player/1/pack/items/0", hash = "fedcba9876543210", width = 32, height = 32,
        ),
      ),
      sprites = mapOf("images/cloak.png" to PackSprite(0, 0, 0, 32, 32, 64, 64)),
    ),
  )

  private fun packItemStates() = mapOf("cloak" to PackItemState("images/cloak.png", "toggle", active = true))

  /** Two cheats, one for two locations and one without a value; two locked slots, one whose key's place isn't known. */
  private fun cheatView() = CheatView(
    slots = listOf("Ada-HK", "Bob-SM64"), cheatHints = true, available = true,
    log = listOf(
      CheatLogEntry(
        1766221320000, "Ada (Session-Manager)", CheatAction.LOCATION, "Ada-HK, Bob-SM64",
        "Ada-HK · Crossroads, Bob-SM64 · Star 1", 2, listOf("Ada-HK · Crossroads", "Bob-SM64 · Star 1"),
      ),
      CheatLogEntry(1766221260000, "Cleo", CheatAction.RELEASE, "Bob-SM64"),
    ),
    locked = listOf(
      LockedSlot("Bob-SM64", "Lockageddon Key 1", "Crossroads", "Ada-HK"),
      LockedSlot("Dig", "Lockageddon Key 2"),
    ),
  )

  private fun yaml() = UploadedYaml("ada-hk.yaml", "name: Ada-HK\ngame: Hollow Knight\n")

  /** Two slots found, a game the release lacks, a file that is no player YAML. */
  private fun inspected() = InspectResult(
    listOf(
      YamlWorld("ada-hk.yaml", "Ada-HK", "Hollow Knight"), YamlWorld("bob.yaml", "Bob-SM64", "Super Mario 64"),
    ),
    listOf(
      ApiError("notes.yaml: not a player YAML", Problem.YAML_NOT_PLAYER, mapOf("file" to "notes.yaml")),
      ApiError(
        "No APWorld for Super Mario 64 in Archipelago 0.6.8: upload it under APWorlds", Problem.NO_APWORLD,
        mapOf("game" to "Super Mario 64", "version" to "0.6.8"),
      ),
    ),
    listOf("notes.yaml"),
  )

  /** Ada's world left to chance, Bob's in a SyncLock with keys of its own. */
  private fun newSession() = CreateSessionRequest(
    "brave-otter", listOf(yaml()),
    listOf(
      WorldPlan("Ada-HK", userIds = listOf(ada), random = true),
      WorldPlan("Bob-SM64", userIds = listOf(bob), locked = true, syncLock = 1, keys = KeyRange(1, 3)),
    ),
    SessionOptions(
      autoHints = false, hintCost = 5, earlyKeys = true, openSlots = 1, locksAccessibility = "minimal", keysMax = 2,
      plando = setOf(PlandoModule.BOSSES, PlandoModule.ITEMS),
    ),
    apVersion = "0.6.8",
  )

  private fun creation(state: CreationState) =
    Creation("brave-otter", state, creator = "Ada", startedAt = 1766217600000)

  private fun finishedEntry() = SessionEntry(
    "calm-fox", "98765432109876543210", title = "Friday Chaos", status = SessionStatus.PAUSED,
    createdAt = 1766131200000, finishedAt = 1766304000000, finishedBy = "Ada", players = listOf("Bob"), slots = 1,
    percent = 50.0, checked = 2, total = 4, reopenUntil = 1767513600000, deletesAt = 1774080000000,
  )

  /** Every slot is done: it finishes soon; one slot is hosted here, open to all. */
  private fun sessionView() = AdminSessionView(
    SessionInfo(
      "brave-otter", "12345678901234567890", "0.6.8", createdAt = 1766131200000, options = SessionOptions(),
      worlds = listOf(
        WorldPlan("Ada-HK", listOf("Ada"), listOf(ada)),
        WorldPlan("Dig", hosted = true, direct = true, open = true),
      ),
      finishesAt = 1766221320000, keepRunning = true, percent = 25.0, checked = 1, total = 4,
    ),
    listOf("0.6.8"), listOf("Ada", "Bob"), listOf(UserRef(bob, "Bob")),
  )

  /** Ada's world online, Bob's locked (its key hinted in Ada's), an item and a cheat in the feed, one hint. */
  private fun summary() = Summary(
    title = "Friday Chaos", sessionId = "brave-otter", connected = true,
    logic = LogicProgress(LogicStatus.RUNNING, since = 1766217600000), seedName = "12345678901234567890",
    serverVersion = "0.6.8", generatorVersion = "0.6.8", hintCost = 10, hintSettings = HintSettings(costPercent = 10),
    startedAt = 1766217600000, sessionTimeMs = 3600000, sessionRunningSince = 1766221200000,
    createdAt = 1766131200000, releaseMode = "auto", version = 42,
    totals = Totals(
      checked = 1, total = 4, percent = 25.0, players = 2, goals = 0, online = 1, locked = 1, lockable = 1,
      itemsSent = 1, progressionSent = 1,
    ),
    people = listOf(
      PersonSummary(
        "Ada", listOf(1), checked = 1, total = 3, percent = 33.3, goals = 0, online = true,
        lastActivity = 1766221260000, userId = ada,
      ),
    ),
    players = listOf(
      PlayerSummary(
        slot = 1, name = "Ada-HK", game = "Hollow Knight", checked = 1, total = 3, percent = 33.3,
        status = PlayerStatus.ONLINE, online = true, connections = 1, lastActivity = 1766221260000, itemsReceived = 0,
        itemsSent = 1, progressionReceived = 0, progressionChecks = 1, progressionChecked = 1, sent = 1, available = 2,
        availablePack = true, finishable = false, hintPoints = 10, hintCost = 1, person = "Ada",
        onlineSince = 1766221200000, firstCheckAt = 1766221260000, lastCheckAt = 1766221260000,
      ),
      PlayerSummary(
        slot = 2, name = "Bob-SM64", game = "Super Mario 64", checked = 0, total = 1, percent = 0.0,
        status = PlayerStatus.LOCKED, online = false, itemsReceived = 1, progressionReceived = 1,
        lock = LockInfo(
          "Bob-SM64 Key", false, hintedAt = "Crossroads (in Ada-HK)", hintLocation = "Crossroads", hintSlot = "Ada-HK",
        ),
      ),
    ),
    events = listOf(
      FeedEvent(
        7, 1766221260000, EventType.ITEM, sender = 1, receiver = 2, item = 100, location = 1000, flags = 1,
        senderName = "Ada-HK", receiverName = "Bob-SM64", itemName = "Power Star", locationName = "King's Pass",
      ),
      FeedEvent(
        8, 1766221320000, EventType.CHEAT, cheat = true, message = "Ada gave Bob-SM64 a Power Star",
        cheatAction = CheatAction.ITEM, cheatBy = "Ada", cheatRole = "manager", cheatSlot = "Bob-SM64",
        cheatValue = "Power Star",
      ),
    ),
    hints = listOf(
      HintView(
        receivingPlayer = 2, findingPlayer = 1, location = 1001, item = 101, found = false, itemFlags = 1,
        finderName = "Ada-HK", receiverName = "Bob-SM64", itemName = "Bob-SM64 Key", locationName = "Crossroads",
      ),
    ),
  )

  /**
   * A slot's details: what it received (from a world, from the server), what is left, its two logics' counts (the
   * pack's chosen), its connections (one cut), what it sent, its map with a blocked region.
   */
  private fun playerDetail() = PlayerDetail(
    slot = 1, name = "Ada-HK", game = "Hollow Knight",
    items = listOf(
      ReceivedItemView("Mothwing Cloak", "Bob-SM64", "Bob-omb Battlefield", 1),
      ReceivedItemView("Geo", "Server", "", 0),
    ),
    missing = listOf("Crossroads", "Greenpath"), checked = 1, total = 3, progressionReceived = 1,
    progressionChecks = 1, progressionChecked = 1, sent = 1, available = 2,
    availableLocations = listOf("Crossroads", "Greenpath"), availablePack = true,
    packAvailableLocations = listOf("Crossroads"), availableBy = AvailableBy.PACK, availableByChangeable = true,
    finishable = false,
    sessions = listOf(ConnectionSession(1766221200000, 1766224800000, cut = true), ConnectionSession(1766228400000)),
    hintPoints = 10, sentItems = listOf(SentItemView("Power Star", "Bob-SM64", "King's Pass", 1)),
    map = MapView(
      regions = listOf(MapRegionView("Menu"), MapRegionView("Crossroads", listOf("Crossroads", "Greenpath"))),
      links = listOf(listOf(0, 1)), blocked = listOf(1), needs = listOf(MapNeedView(1, "Mothwing Cloak")),
    ),
  )

  @Test
  fun `every fixture has its sample and every sample its fixture`() {
    assertTrue(folder.isDirectory, "No folder ${folder.absolutePath}")
    val files = folder.listFiles { _, name -> name.endsWith(".json") }.orEmpty().map { it.name }.toSet()
    assertEquals(samples.keys, files)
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
}
