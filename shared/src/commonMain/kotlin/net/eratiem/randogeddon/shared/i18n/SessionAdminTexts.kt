package net.eratiem.randogeddon.shared.i18n

import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedNote
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.GameServerStatus
import net.eratiem.randogeddon.shared.GenerationStage
import net.eratiem.randogeddon.shared.GenerationStep
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.MinecraftStatus
import net.eratiem.randogeddon.shared.PlandoModule

/** A session in the panel: its state and actions, its players, the past sessions, a new session's form. */
interface SessionAdminTexts {
  // State and control
  val stateAndControl: String
  val deleted: String
  val deployedWithCli: String
  fun created(date: String): String
  fun pointHints(cost: Int): String
  val automaticHints: String
  fun releaseMode(mode: String): String
  fun sessionsRunning(running: Int, inUse: Int, capacity: Int): String
  fun server(status: GameServerStatus): String
  /** In place of [server]'s failed one: it stays stopped because its save can't be read (`GameServerState.saveUnreadable`). */
  val serverSaveUnreadable: String
  val autoDeletionDisabled: String
  fun deletedAutomaticallyOn(date: String): String
  // Its players
  val patchFiles: String
  fun patchFilesSubtitle(files: Int): String
  val noPatchFiles: String
  val filesTip: String
  fun slotNumber(n: Int): String
  // The switch
  val noneRunning: String
  /** The panel without a running session, below the switch. */
  val nothingRunning: String
  val pickOne: String
  val newSession: String
  // Past sessions
  val pastSessions: String
  val pastSubtitle: String
  val noneYet: String
  fun finishedOn(date: String, by: String?): String
  val reopen: String
  val enableAutoDeletion: String
  val disableAutoDeletion: String
  val keepRunning: String
  val keepRunningTip: String
  val delete: String
  val confirmDeleteFinished: String
  val yesDelete: String
  val confirmEnable: String
  val confirmDisable: String
  val yesEnable: String
  val yesDisable: String
  val createdLabel: String
  val finishedLabel: String
  /** When it finished: `14 Nov 2026, 18:21 by Alice`, or `not yet, when every slot was done`. */
  fun finishedValue(date: String?, by: String?): String
  val reopenLabel: String
  val reopenNotPossible: String
  fun reopenPossibleUntil(date: String): String
  val reopenNoLonger: String
  val deletionLabel: String
  val notAutomatic: String
  val playersHeading: String
  val nobodyWasNamed: String
  // A new session
  val taken: String
  /** [capacity]: how many game servers may run at once; 0: no limit. */
  fun newSessionSubtitle(capacity: Int): String
  val everyServerInUse: String
  val atLimit: String
  fun mayCreate(n: Int): String
  val sessionId: String
  // The current session's line
  fun finishedSentence(complete: Boolean, date: String): String
  val completedNoReopen: String
  fun reopenUntilSentence(date: String): String
  val pausedTooLong: String
  fun onceNewer(deletion: String): String
  fun endsByItselfAt(time: String): String
  val confirmEnd: String
  val confirmPause: String
  val yesEnd: String
  val yesPause: String
  val confirmSpoiler: String
  val showIt: String
  val confirmDeleteRunning: String
  val endSession: String
  val pauseSession: String
  val deleteSession: String
  val dashboard: String
  val spoilerLog: String
  // The form
  val stepYamls: String
  val addYamls: String
  val clearAll: String
  fun removeAll(n: Int): String
  fun removeFile(file: String): String
  fun notAdded(problem: String): String
  val stepPlayers: String
  val playersHint: String
  /** The checkbox that turns the locks on. */
  val locks: String
  /** The bar: how many slots start open in all at least. */
  val startOpen: String
  fun openOf(open: Int, n: Int): String
  /** The number of slots that start open is picked by chance within the bar's range. */
  val openByChance: String
  val locksBalancing: String
  val locksAccessibility: String
  /** The SyncLock drop-down's entries: none, and `SyncLock n`. */
  val syncLockNone: String
  fun syncLockName(n: Int): String
  /** The form's refusal: SyncLock [n] has a single slot. */
  fun syncLockAlone(n: Int): String
  val keysLeast: String
  val keysMost: String
  /** A slot's own number of keys: the entry that uses the session's. */
  val keysDefault: String
  val keysOfSlot: String
  val stepOptions: String
  val pointHintsCheck: String
  val automaticHintsCheck: String
  val keysEarly: String
  val cheatHints: String
  val plando: String
  /** The row of the generation's other settings (balancing, race mode). */
  val generation: String
  fun plandoModule(module: PlandoModule): String
  val skipBalancing: String
  val raceMode: String
  val hintCost: String
  val pointsPerCheck: String
  val release: String
  val collect: String
  val remaining: String
  val archipelago: String
  fun archipelagoVersion(version: String): String
  val generating: String
  val generateAndStart: String
  val generatesSeed: String
  val generatesInBackground: String
  val spoilerSection: String
  val spoilerSectionSubtitle: String
  fun spoilerLevel(level: Int): String
  fun spoilerWorking(level: Int): String
  val spoilerWaiting: String
  val spoilerPaused: String
  fun spoilerStopped(level: Int, why: String): String
  val spoilerRetry: String
  /** The session's logic: its state, built again, its log (Administrators). */
  val logicSection: String
  val logicSectionSubtitle: String
  fun logicState(status: LogicStatus, problem: String?): String
  val logicRebuild: String
  /**
   * Its [n] slots whose logic couldn't be rebuilt exactly as the seed was made: what that means (their numbers are
   * shown, but may be wrong), above one line for each, its name and the logic's reason.
   */
  fun logicMismatches(n: Int): String
  /**
   * What blocks a check (since 0.24.13): the section, its pickers, the tick for the checks' names, the button, the
   * question before a session's first lookup, the line while it asks, and when the session's logic doesn't run.
   */
  val blockedSection: String
  val blockedSectionSubtitle: String
  val blockedTip: String
  val blockedSlot: String
  val blockedCheck: String
  val blockedPickSlotFirst: String
  val blockedNoChecks: String
  val blockedWithNames: String
  val blockedWithNamesTip: String
  val blockedAsk: String
  val blockedConfirm: String
  val blockedAsking: String
  val blockedNotRunning: String
  /** The chain's lines: how the check asked about stands, after its name and slot. */
  fun blockedState(state: BlockedState): String
  /** Before an item: "needs", or of a check further down the chain "that check needs". */
  fun blockedNeeds(further: Boolean): String
  /** After the item, before the slot it lies in. */
  val blockedLiesIn: String
  /** After an item with several places (or none known): how many copies of it are still to come, its places below. */
  fun blockedCopies(n: Int): String
  /** What the items below are to the check above ([BlockedBy]); with [BlockedBy.ALL] [enough] `false`: more besides. */
  fun blockedHeading(by: BlockedBy, enough: Boolean, further: Boolean): String
  fun blockedReachable(slot: String): String
  fun blockedNotFollowed(note: BlockedNote): String
  fun blockedMore(n: Int): String
  /** The short form: the [n] other items any one of which would open it, and the item's [n] other places. */
  fun blockedOtherItems(n: Int): String
  fun blockedMorePlaces(n: Int): String
  /** The tick for the whole tree instead of the short form, and its tip. */
  val blockedEveryWay: String
  val blockedEveryWayTip: String
  val blockedCut: String
  /** The summary under the chain: how far [check] is, or how it stands, and with which slots the next steps are. */
  fun blockedAway(check: String, items: Int, exact: Boolean): String
  fun blockedNoWay(check: String): String
  fun blockedReachableNow(check: String, slot: String): String
  fun blockedCheckedAlready(check: String): String
  /** [slots]: one, or several as prose with [blockedAnd]. */
  fun blockedNext(slots: String, several: Boolean): String
  val blockedNothingNow: String
  val blockedAnd: String
  /**
   * An item asked about instead of a check (since 0.24.14): the switch's word for it (and the field's label; the
   * check's is [blockedCheck]), the field's placeholder, a slot without items, the button.
   */
  val blockedItem: String
  val blockedPickItem: String
  val blockedNoItems: String
  val blockedAskItem: String
  /** The item's line: how many copies of it are still to come, or that all are found, or that the seed has none of it for the slot. */
  fun blockedItemCopies(n: Int): String
  val blockedItemAllFound: String
  val blockedItemNotInSeed: String
  /**
   * The summary under an item's chain: how far its nearest copy is ([items] 0: a slot can collect it now), or that the
   * seed has none of it for [slot], or that every copy of it is found already.
   */
  fun blockedItemAway(item: String, items: Int, exact: Boolean): String
  fun blockedItemNotPlaced(item: String, slot: String): String
  fun blockedItemFoundAll(item: String, slot: String): String
  /** The answer as a picture or as text: the switch's two words. */
  val blockedPicture: String
  val blockedText: String
  /** What the picture shows and how it is moved; its button that shows it whole. */
  val blockedPictureTip: String
  val blockedFit: String
  /** In the picture: where a box's lines part, one of the items is enough, or all are needed. */
  val blockedOneOf: String
  val blockedAllOf: String
  /** In the picture: a check whose name wasn't asked for. */
  val blockedSomeCheck: String
  /** A box's third line, short: why it wasn't followed, no single item opens it, never reached, more besides. */
  fun blockedBoxNote(note: BlockedNote): String
  val blockedBoxUnclear: String
  val blockedBoxNever: String
  val blockedBoxMoreBesides: String
  /**
   * Releasing the checks kept in the picture (since 0.24.17; since 0.24.18 in one cheat that checks locations): the
   * button with their count [n], its label while they are released, the question before ([checks]: the first ones as
   * "slot · check", [blockedReleaseMore] after them; [support]: the session's support asks), its yes, and how it went:
   * all [n] released, or [n] not released with the server's [message] (the tracker refuses the whole cheat if one of them
   * can't be checked; the game server stopping on the way is said in the message).
   */
  fun blockedRelease(n: Int): String
  val blockedReleasing: String
  fun blockedReleaseConfirm(n: Int, checks: String, support: Boolean): String
  fun blockedReleaseMore(n: Int): String
  val blockedReleaseYes: String
  fun blockedReleased(n: Int): String
  fun blockedReleaseRefused(n: Int, message: String): String
  /**
   * A lookup resolved fully (since 0.24.18): the tick and its tip, the line while the tracker works it out ([seconds] it
   * has been at it of at most [most], as minutes and seconds), and in the text chain the line under a check the chain
   * comes to again (its chain stands where it came first).
   */
  val blockedFull: String
  val blockedFullTip: String
  /** [ran], [most]: how long it has run and may run at the most, as minutes and seconds ("1:20"). */
  fun blockedAskingFully(ran: String, most: String): String
  val blockedAgain: String
  /** The session's hosted Minecraft servers (Minecraft Dig): each one's state, start and stop, its log (Administrators). */
  val minecraftSection: String
  val minecraftSectionSubtitle: String
  /** [players]: who is on it, joined (empty: nobody). */
  fun minecraftState(status: MinecraftStatus, players: String): String
  val minecraftNotHosted: String
  val minecraftStart: String
  val minecraftStop: String
  /** A hosted slot whose server Randogeddon doesn't run: its Session-Managers run their own. */
  val minecraftNotDirect: String
  /** Switched on by Administrators only, off by Session-Managers too. */
  val minecraftHostHere: String
  val minecraftDontHost: String
  /** At creation: a hosted Minecraft Dig slot's server run here (Administrators only). */
  val hostDirectly: String
  val useSeed: String
  val stepSeed: String
  val seedChecking: String
  fun seedFound(name: String, version: String, slots: Int, files: Int): String
  val seedNotes: String
  val seedNoSpoiler: String
  val startWithSeed: String
  fun generationTime(time: String): String
  val generationWorking: String
  fun generationWorkingCpu(cpu: Int): String
  val generationWaitingTurn: String
  fun generationQuiet(minutes: Int): String
  val cancelGeneration: String
  val generationCancelled: String
  val generationLog: String
  val downloadLog: String
  val backToForm: String
  /** What the generation does now (its stage), for the bar while it runs. */
  fun generationStage(stage: GenerationStage): String
  fun generationStep(step: GenerationStep): String
  /** The slots that still need a player (or to be hosted) before generating. */
  fun slotsWithoutPlayer(slots: String): String
  val addPlayer: String
  val addAnother: String
  val inviting: String
  fun inviteAddress(address: String): String
  val noAccountMatches: String
  /** A slot's *Hosted* checkbox, what it means (its tip), the question before it clears the players, the slot's line. */
  val hostedCheck: String
  val hostedTip: String
  val hostedQuestion: String
  val yesHosted: String
  val hostedLine: String
  /** A slot open to all of the session's players: its checkbox, its tip, what its row says instead of its players. */
  val openCheck: String
  val openTip: String
  val openLine: String
  val openHostedLine: String
  /** A hosted slot not open: the players named for it get it (its patch files, the bridge's tunnel). */
  val hostedPlayersLine: String
  /** A running session's slots: who plays each, changed; taking someone off one asks once more. */
  val slotSave: String
  val slotLosesQuestion: String
  val slotLosesYes: String
  /** The heading before the slot's drop-down. */
  val editSlot: String
  /** Making a running session's slot hosted, asked once more; no longer hosted, asked twice. */
  val hostedOnQuestion: String
  fun hostedOffQuestion(direct: Boolean): String
  val hostedOffSure: String
  val yesNotHosted: String
  /** YAMLs whose games the release has no APWorld for ([files]: each with its games), then what to do. */
  fun missingApworlds(files: String, version: String): String
  val uploadThem: String
  val askAdministrator: String
  fun invitedName(name: String): String
  val sessionCreated: String
  fun startLocked(slots: String): String
  val done: String
  val lockOpen: String
  val lockChance: String
  val lockLocked: String
  /** A picked file left out: larger than the [limit] (`8.0 MB`) the tracker takes for it, or unreadable. */
  fun fileTooLarge(file: String, limit: String): String
  fun fileUnreadable(file: String): String
  /** YAMLs picked that, with the ones chosen already, would be more than a new session's request may bring. */
  fun yamlsTooLarge(files: String, limit: String): String
  /** The tracker no longer knows the generation the form waits for (it was restarted meanwhile). */
  val generationLost: String
  /** The label of a chip's ×: a YAML's, a player's. */
  fun removeItem(name: String): String
}

internal object EnglishSessionAdmin : SessionAdminTexts {
  override val stateAndControl = "State and control"
  override val deleted = "Deleted."
  override val deployedWithCli = "deployed with the CLI"
  override fun created(date: String) = "created $date"
  override fun pointHints(cost: Int) = "point hints ($cost %)"
  override val automaticHints = "automatic hints"
  override fun releaseMode(mode: String) = "release $mode"
  override fun sessionsRunning(running: Int, inUse: Int, capacity: Int) =
    "$running ${if (running == 1) "session" else "sessions"} running · " +
      (if (capacity == 0) "$inUse game servers in use (no limit)" else "$inUse of $capacity game servers in use") +
      " (a sleeping or finished session doesn't take one)"
  override fun server(status: GameServerStatus) = when (status) {
    GameServerStatus.RUNNING -> "server running"
    GameServerStatus.STARTING -> "server starting"
    GameServerStatus.CRASHED -> "server crashed"
    GameServerStatus.FAILED -> "server gave up"
    GameServerStatus.IDLE -> "server asleep"
    GameServerStatus.STOPPED -> "server stopped"
    GameServerStatus.NO_SEED -> "no seed"
  }
  override val serverSaveUnreadable = "server stopped (save can't be read)"
  override val autoDeletionDisabled = "auto-deletion disabled"
  override fun deletedAutomaticallyOn(date: String) = "deleted automatically on $date"
  override val patchFiles = "Patch files"
  override fun patchFilesSubtitle(files: Int) = "$files ${if (files == 1) "file" else "files"} from the seed"
  override val noPatchFiles = "The seed brings no files to download."
  override val filesTip = "Players download their own under Your connection; this lists every slot's."
  override fun slotNumber(n: Int) = "slot $n"
  override val noneRunning = "none running"
  override val nothingRunning = "No session is running right now."
  override val pickOne = "pick one…"
  override val newSession = "New session"
  override val pastSessions = "Past sessions"
  override val pastSubtitle = "will be deleted automatically, unless deletion was disabled"
  override val noneYet = "None yet."
  override fun finishedOn(date: String, by: String?) = "finished $date${by?.let { " by $it" } ?: ""}"
  override val reopen = "Reopen"
  override val enableAutoDeletion = "Enable auto-deletion"
  override val disableAutoDeletion = "Disable auto-deletion"
  override val keepRunning = "Keep running without players"
  override val keepRunningTip =
    "Its game server doesn't go to sleep when nobody plays (else it stops after the time set under Users, and starts " +
      "again when a player connects). For a game that only connects now and then."
  override val delete = "Delete"
  override val confirmDeleteFinished = "Delete it for good? Its seed, save and history are removed; the accounts stay."
  override val yesDelete = "Yes, delete"
  override val confirmEnable = "Enable its auto-deletion again? Its time counts from now."
  override val confirmDisable = "Disable its auto-deletion? It stays until it is deleted by hand."
  override val yesEnable = "Yes, enable"
  override val yesDisable = "Yes, disable"
  override val createdLabel = "Created"
  override val finishedLabel = "Finished"
  override fun finishedValue(date: String?, by: String?) =
    (date ?: "not yet") + (by?.let { " by $it" } ?: ", when every slot was done")
  override val reopenLabel = "Reopen"
  override val reopenNotPossible = "not possible, it was completed"
  override fun reopenPossibleUntil(date: String) = "possible until $date"
  override val reopenNoLonger = "no longer possible"
  override val deletionLabel = "Deletion"
  override val notAutomatic = "not automatic"
  override val playersHeading = "PLAYERS"
  override val nobodyWasNamed = "Nobody was named for its slots."
  override val taken = "Taken"
  override fun newSessionSubtitle(capacity: Int) =
    if (capacity == 0) "as many run at once as are started" else "up to $capacity game servers run at once"
  override val everyServerInUse = "Every game server is in use: finish or stop a session first."
  override val atLimit = "You have as many running sessions of your own as you may: finish one first."
  override fun mayCreate(n: Int) = "You may create $n more running ${if (n == 1) "session" else "sessions"}."
  override val sessionId = "Session ID"
  override fun finishedSentence(complete: Boolean, date: String) = "${if (complete) "Ended" else "Paused"} $date."
  override val completedNoReopen = "It was completed, so it can't be reopened."
  override fun reopenUntilSentence(date: String) = "It can be reopened until $date."
  override val pausedTooLong = "It was paused more than 14 days ago and can no longer be reopened."
  override fun onceNewer(deletion: String) = "Once a newer session exists: $deletion."
  override fun endsByItselfAt(time: String) = "Every slot is done: it ends by itself at $time."
  override val confirmEnd = "End it? The game server stops for good; a completed session can't be reopened."
  override val confirmPause = "Pause it? The game server stops; it can be reopened within 14 days."
  override val yesEnd = "Yes, end it"
  override val yesPause = "Yes, pause it"
  override val confirmSpoiler = "A full spoiler: where every item of the running session is. Show it?"
  override val showIt = "Show it"
  override val confirmDeleteRunning = "Delete it? The game server stops; the seed and its save go to data/old. The accounts stay."
  override val endSession = "End session"
  override val pauseSession = "Pause session"
  override val deleteSession = "Delete session"
  override val dashboard = "Dashboard"
  override val spoilerLog = "Spoiler log…"
  override val stepYamls = "1. The YAMLs, one per slot"
  override val addYamls = "Add YAMLs…"
  override val clearAll = "Clear all"
  override fun removeAll(n: Int) = "Remove all $n YAMLs? The players and locks chosen so far go too."
  override fun removeFile(file: String) = "Remove $file?"
  override fun notAdded(problem: String) = "Not added: $problem"
  override val stepPlayers = "2. Who plays which slot"
  override val playersHint =
    "One slot per YAML. A slot can have several players (they play it together). Someone without an account is " +
      "invited by e-mail."
  override val locks = "Use locks"
  override val startOpen = "At least open at the start"
  override fun openOf(open: Int, n: Int) = "$open of $n slots"
  override val openByChance = "Pick that number by chance"
  override val locksBalancing = "Locks' progression balancing"
  override val locksAccessibility = "Locks' accessibility"
  override val syncLockNone = "No SyncLock"
  override fun syncLockName(n: Int) = "SyncLock $n"
  override fun syncLockAlone(n: Int) = "SyncLock $n has only one slot: give it a second one or take it out."
  override val keysLeast = "Keys per locked slot, at least"
  override val keysMost = "at most"
  override val keysDefault = "Keys: as set above"
  override val keysOfSlot = "Keys"
  override val stepOptions = "3. Options"
  override val pointHintsCheck = "Point hints"
  override val automaticHintsCheck = "Automatic hints"
  override val keysEarly = "Keys early"
  override val cheatHints = "Cheat hints"
  override val plando = "Plando"
  override val generation = "Generation"
  override fun plandoModule(module: PlandoModule) = when (module) {
    PlandoModule.BOSSES -> "bosses"
    PlandoModule.CONNECTIONS -> "connections"
    PlandoModule.TEXTS -> "texts"
    PlandoModule.ITEMS -> "items"
  }
  override val skipBalancing = "No progression balancing"
  override val raceMode = "Race mode"
  override val hintCost = "Hint cost %"
  override val pointsPerCheck = "Points per check"
  override val release = "Release"
  override val collect = "Collect"
  override val remaining = "Remaining"
  override val archipelago = "Archipelago"
  override fun archipelagoVersion(version: String) = "Archipelago $version"
  override val generating = "Generating…"
  override val generateAndStart = "Generate and start"
  override val generatesSeed = "Archipelago generates the seed; that can take a minute."
  override val generatesInBackground =
    "It goes on without this page: you can close it, and find it here again until it is done."
  override fun generationTime(time: String) = "running for $time"
  override val spoilerSection = "Spoiler log"
  override val spoilerSectionSubtitle = "completed in the background, after the seed"
  override fun spoilerLevel(level: Int) = when (level) {
    1 -> "Level 1 of 3: the seed's spoiler log, without the playthrough"
    2 -> "Level 2 of 3: with the playthrough (its tab in the spoiler log, a hint's next copy)"
    else -> "Level $level of 3: complete"
  }
  override fun spoilerWorking(level: Int) =
    if (level == 2) "working out the playthrough (level 2)" else "working out the paths to every item (level $level)"
  override val spoilerWaiting = "waiting for its turn (a new session's generation goes first)"
  override val spoilerPaused = "paused: a new session's generation goes first; it goes on after, where it was"
  override fun spoilerStopped(level: Int, why: String) = "Stays at level $level: $why"
  override val spoilerRetry = "Try again"
  override val logicSection = "Logic"
  override val logicSectionSubtitle = "counts each slot's available checks"
  override fun logicState(status: LogicStatus, problem: String?) = when (status) {
    LogicStatus.STARTING -> "Being built: the seed's worlds generated again up to the fill (seconds, for a big seed a minute)"
    LogicStatus.RUNNING -> "Running: it counts what each slot can check now, whenever its items or checks change"
    LogicStatus.STOPPED -> "Not running: it starts with the game server and stays as long again after it sleeps"
    LogicStatus.FAILED -> "Couldn't be built: ${problem ?: "see its log"}"
  }
  override val logicRebuild = "Build again"
  override fun logicMismatches(n: Int) =
    (if (n == 1) "The available checks and the map of 1 slot may be wrong: its logic couldn't be rebuilt "
    else "The available checks and the maps of $n slots may be wrong: their logic couldn't be rebuilt ") +
      "exactly as the seed was made. They are shown with a warning. Why, as the logic says:"
  override val blockedSection = "Blocked check"
  override val blockedSectionSubtitle = "what a check that can't be reached now waits for, across the slots"
  override val blockedTip = "Pick a slot and one of its open checks: the session's logic tells which items it waits " +
    "for, which slots they lie in, and what those wait for in turn, down to something a slot can do now. With Item, " +
    "pick one of the slot's items instead: it tells where its copies still to come lie and what blocks those checks. " +
    "Each check is worked out once: where the chain comes to it again, it is followed where it came first. A long " +
    "chain is cut where it is deep enough; resolve fully follows every way to its end. It answers only while the " +
    "logic runs (while the game server is awake). Nothing goes to the live feed; the " +
    "tracker's log notes who looked up what."
  override val blockedSlot = "Slot"
  override val blockedCheck = "Check"
  override val blockedPickSlotFirst = "Pick a slot first"
  override val blockedNoChecks = "No open checks"
  override val blockedWithNames = "with the checks' names"
  override val blockedWithNamesTip = "Names the check each item lies at, not only its slot: it tells more of the seed."
  override val blockedAsk = "What blocks it?"
  override val blockedConfirm = "This tells where items of the running session lie. Show it?"
  override val blockedAsking = "Asking the session's logic: an answer may take up to half a minute…"
  override val blockedNotRunning = "The session's logic isn't running: it runs while the game server is awake."
  override fun blockedState(state: BlockedState) = when (state) {
    BlockedState.CHECKED -> "checked already"
    BlockedState.REACHABLE -> "reachable now"
    BlockedState.BLOCKED -> "not reachable"
    BlockedState.UNKNOWN -> "not worked out"
  }
  override fun blockedNeeds(further: Boolean) = if (further) "that check needs" else "needs"
  override val blockedLiesIn = "lies in"
  override fun blockedCopies(n: Int) = when (n) {
    0 -> "where it lies isn't known"
    1 -> "1 copy still to come:"
    else -> "$n copies still to come:"
  }
  override fun blockedHeading(by: BlockedBy, enough: Boolean, further: Boolean): String {
    val words = when (by) {
      BlockedBy.ANY -> "needs one of these (one is enough)"
      BlockedBy.ALL -> if (enough) "needs all of these" else "needs all of these, and more besides"
      BlockedBy.UNCLEAR -> "can be opened in several ways, none of them by one item alone"
      BlockedBy.NEVER -> "is never reached, not even with every item still to come"
    }
    return if (further) "that check $words" else words
  }
  override fun blockedReachable(slot: String) = "$slot can reach it now"
  override fun blockedNotFollowed(note: BlockedNote) = when (note) {
    BlockedNote.DEPTH -> "not followed further: the chain is deep enough here"
    BlockedNote.LOOP -> "not followed: it is in the chain above already, the items wait for each other"
    BlockedNote.NO_LOGIC -> "not followed: the logic has no answer for its slot"
    BlockedNote.TIME -> "not followed: working it out took too long"
  }
  override fun blockedMore(n: Int) = "+ $n more"
  override fun blockedOtherItems(n: Int) =
    if (n == 1) "+ 1 other item would do as well" else "+ $n other items would do as well"
  override fun blockedMorePlaces(n: Int) = if (n == 1) "+ 1 more place" else "+ $n more places"
  override val blockedEveryWay = "show every way"
  override val blockedEveryWayTip = "Every item that would do, and every place each one lies in, not only the first: " +
    "the whole tree, which can be long."
  override val blockedCut = "The chain goes on: the rest isn't shown."
  override fun blockedAway(check: String, items: Int, exact: Boolean) =
    "$check is ${if (exact) "" else "about "}$items ${if (items == 1) "item" else "items"} away."
  override fun blockedNoWay(check: String) = "No way to $check can be told now."
  override fun blockedReachableNow(check: String, slot: String) = "$slot can reach $check now."
  override fun blockedCheckedAlready(check: String) = "$check is checked already."
  override fun blockedNext(slots: String, several: Boolean) =
    if (several) "The next steps are with $slots." else "The next step is with $slots."
  override val blockedNothingNow = "Nothing can be done for it now."
  override val blockedAnd = "and"
  override val blockedItem = "Item"
  override val blockedPickItem = "Search the slot's items"
  override val blockedNoItems = "No items"
  override val blockedAskItem = "Where is it stuck?"
  override fun blockedItemCopies(n: Int) = if (n == 1) "1 copy still to come" else "$n copies still to come"
  override val blockedItemAllFound = "every copy found already"
  override val blockedItemNotInSeed = "not in this seed for this slot"
  override fun blockedItemAway(item: String, items: Int, exact: Boolean) =
    if (items == 0) "A copy of $item can be collected now."
    else "$item is ${if (exact) "" else "about "}$items ${if (items == 1) "item" else "items"} away."
  override fun blockedItemNotPlaced(item: String, slot: String) = "$item isn't in this seed for $slot."
  override fun blockedItemFoundAll(item: String, slot: String) = "Every copy of $item for $slot is found already."
  override val blockedPicture = "Picture"
  override val blockedText = "Text"
  override val blockedPictureTip = "Each step of the chain is a column; a slot's checks sit together in its panel, " +
    "the items between the columns. Each check stands once: where several items lie at it, all their lines end at " +
    "its box. Green: a slot can reach it now. The pointer on a check or an item shows its way; " +
    "a click keeps it, a click on another shows that one instead, with Ctrl (or Command) a click adds it or takes it " +
    "out, a click into empty space lets go. The kept checks can be released by the button beside this: each is checked " +
    "by the cheat that checks a location. Drag to move the picture, the wheel zooms."
  override val blockedFit = "Show the whole picture"
  override val blockedOneOf = "one of"
  override val blockedAllOf = "all of"
  override val blockedSomeCheck = "a check"
  override fun blockedBoxNote(note: BlockedNote) = when (note) {
    BlockedNote.DEPTH -> "the chain is deep enough here"
    BlockedNote.LOOP -> "in the chain above already"
    BlockedNote.NO_LOGIC -> "no logic for its slot"
    BlockedNote.TIME -> "working it out took too long"
  }
  override val blockedBoxUnclear = "several ways, no single item"
  override val blockedBoxNever = "never reached"
  override val blockedBoxMoreBesides = "all of these and more besides"
  override fun blockedRelease(n: Int) = if (n == 1) "Release 1 check" else "Release $n checks"
  override val blockedReleasing = "Releasing…"
  override fun blockedReleaseConfirm(n: Int, checks: String, support: Boolean) =
    (if (n == 1) "Release 1 check: $checks. It counts" else "Release $n checks: $checks. Each counts") +
      " as checked, its item goes to whoever it belongs to; ${if (support) "your help as support" else "a cheat"}, " +
      "logged with your name and shown in the live feed. Release ${if (n == 1) "it" else "them"}?"
  override fun blockedReleaseMore(n: Int) = "and $n more"
  override val blockedReleaseYes = "Release"
  override fun blockedReleased(n: Int) = if (n == 1) "Released: 1 check counts as checked." else "Released: $n checks count as checked."
  override fun blockedReleaseRefused(n: Int, message: String) =
    "Releasing ${if (n == 1) "1 check" else "$n checks"} didn't go through: $message"
  override val blockedFull = "resolve fully"
  override val blockedFullTip = "Follows every way to its end: no limit on how deep the chain goes, how many items a " +
    "check names or how many places an item has. It can take up to 5 minutes, and the session's available checks " +
    "aren't refreshed meanwhile. It counts at the next lookup."
  override fun blockedAskingFully(ran: String, most: String) =
    "Resolving it fully in the session's logic: $ran of at most $most…"
  override val blockedAgain = "followed above"
  override val minecraftSection = "Minecraft"
  override val minecraftSectionSubtitle = "the Minecraft Dig slots' servers, reached through Randogeddon Bridge"
  override fun minecraftState(status: MinecraftStatus, players: String) = when (status) {
    MinecraftStatus.ASLEEP -> "Asleep: it starts when a player joins through the bridge"
    MinecraftStatus.STARTING -> "Starting (about a minute; a player's join waits for it)"
    MinecraftStatus.RUNNING -> if (players.isEmpty()) "Running, nobody on it: it sleeps after the game servers' idle time"
      else "Running: $players on it"
    MinecraftStatus.CRASHED -> "Ended on its own (see its log): it starts again when a player joins"
  }
  override val minecraftNotHosted =
    "Not hosted here: the operator hasn't accepted Mojang's EULA (MINECRAFT_EULA) or hasn't set MINECRAFT_TOKEN"
  override val minecraftStart = "Start"
  override val minecraftStop = "Stop"
  override val minecraftNotDirect = "Not hosted here: its Session-Managers run its server themselves"
  override val minecraftHostHere = "Host here"
  override val minecraftDontHost = "Don't host here"
  override val hostDirectly = "its server here (through the bridge)"
  override val useSeed = "Use a generated seed…"
  override val stepSeed = "1. The seed"
  override val seedChecking = "Checking the seed…"
  override fun seedFound(name: String, version: String, slots: Int, files: Int) =
    "Seed $name, generated with Archipelago $version: $slots slots, $files files for the players"
  override val seedNotes = "A seed generated elsewhere is used as it is: nothing is generated, and it has no locks. " +
    "Its files for the players come from whoever generated it."
  override val seedNoSpoiler = "It brings no spoiler log, so the session has no spoiler page and no cheats that need one."
  override val startWithSeed = "Start with this seed"
  override val generationWorking = "working"
  override fun generationWorkingCpu(cpu: Int) = "working · $cpu % CPU"
  override val generationWaitingTurn = "waiting for its turn"
  override fun generationQuiet(minutes: Int) = "no response for ${if (minutes < 1) "a minute" else "$minutes min"}"
  override val cancelGeneration = "Cancel"
  override val generationCancelled = "The generation was cancelled; the ID is free again."
  override val generationLog = "Generate.py's output, newest on top"
  override val downloadLog = "Download the log"
  override val backToForm = "Back to the form"
  override fun generationStep(step: GenerationStep) = when (step) {
    GenerationStep.CHECK -> "Check"
    GenerationStep.GENERATE -> "Generate"
    GenerationStep.SET_UP -> "Set up"
    GenerationStep.START -> "Start"
  }
  override fun generationStage(stage: GenerationStage) = when (stage) {
    GenerationStage.CHECKING -> "Checking the YAMLs, players and locks…"
    GenerationStage.WAITING -> "Waiting for another session's generation to finish…"
    GenerationStage.STARTING -> "Starting Archipelago…"
    GenerationStage.CREATING -> "Creating the worlds…"
    GenerationStage.ITEMS -> "Creating the items…"
    GenerationStage.RULES -> "Working out the rules…"
    GenerationStage.PLANDO -> "Placing the planned items…"
    GenerationStage.PREFILL -> "Placing the worlds' own items…"
    GenerationStage.FILLING -> "Filling the items…"
    GenerationStage.BALANCING -> "Balancing the progression…"
    GenerationStage.PREOUTPUT -> "Getting ready to write…"
    GenerationStage.OUTPUT -> "Writing the files…"
    GenerationStage.PLAYTHROUGH -> "Working out the playthrough (in a big multiworld the longest part; Archipelago says nothing meanwhile)…"
    GenerationStage.ARCHIVE -> "Packing the seed…"
    GenerationStage.DONE -> "The seed is done…"
    GenerationStage.SAVING -> "Setting up the slots, players and passwords…"
    GenerationStage.SERVER -> "Starting the game server…"
  }
  override fun slotsWithoutPlayer(slots: String) = "Every slot needs a player or must be hosted: $slots"
  override val addPlayer = "Add a player…"
  override val addAnother = "Add another…"
  override val inviting = "Inviting…"
  override fun inviteAddress(address: String) = "Invite $address"
  override val noAccountMatches = "No account matches; type their e-mail address to invite them"
  override val hostedCheck = "Hosted"
  override val hostedQuestion = "Make this slot hosted? Its players are removed: its game runs as a server of its own."
  override val openCheck = "Open to all"
  override val openTip = "Every player of the session plays it (its password for each). Hosted: every player gets it " +
    "(its patch files, the bridge's tunnel), not its password."
  override val openLine = "Every player of the session plays it."
  override val openHostedLine = "Every player of the session joins its game's server."
  override val hostedPlayersLine = "Only these players join its game's server (no password: they don't play it):"
  override val slotSave = "Save"
  override val slotLosesQuestion = "Someone loses this slot: it gets a new password, and whoever is connected to it is " +
    "disconnected (its players connect again with the new one)."
  override val slotLosesYes = "Yes, save"
  override val editSlot = "Edit slot:"
  override val hostedOnQuestion = "Make this slot hosted? Its players no longer play it: they join its game's server, " +
    "and it gets a new password."
  override fun hostedOffQuestion(direct: Boolean) = "No longer hosted? Its players then play it themselves, with its " +
    "password" + (if (direct) ", and its Minecraft server here stops (its world stays)." else ".")
  override val hostedOffSure = "Sure? It is no longer hosted from now on."
  override val yesNotHosted = "Yes, not hosted"
  override val yesHosted = "Yes, hosted"
  override val hostedLine = "No players: the game runs as a server of its own, which they join with their games."
  override fun missingApworlds(files: String, version: String) =
    "No slots yet for $files: Archipelago $version has no APWorld for their games. They appear once it does."
  override val uploadThem = "Upload them under APWorlds."
  override val askAdministrator = "Ask an Administrator to upload them."
  override val hostedTip = "A hosted slot: its game runs as a server of its own, which the players join with their games; " +
    "nobody plays it from here. The Session-Managers see its connection, to set the server up; the players its patch files."
  override fun invitedName(name: String) = "$name (invited)"
  override val sessionCreated = "Session created; the game server is starting."
  override fun startLocked(slots: String) = "Start locked: $slots"
  override val done = "Done"
  override val lockOpen = "open"
  override val lockChance = "random"
  override val lockLocked = "locked"
  override fun fileTooLarge(file: String, limit: String) = "$file wasn't added: it is larger than $limit."
  override fun fileUnreadable(file: String) =
    "$file wasn't added: it couldn't be read (moved, deleted, or no permission to read it)."
  override fun yamlsTooLarge(files: String, limit: String) =
    "$files weren't added: together with the others the YAMLs would be larger than $limit, more than a session takes."
  override val generationLost =
    "The generation was lost: the tracker was restarted meanwhile and no longer knows it. Generate the session again."
  override fun removeItem(name: String) = "Remove $name"
}

internal object GermanSessionAdmin : SessionAdminTexts {
  override val stateAndControl = "Zustand und Steuerung"
  override val deleted = "Gelöscht."
  override val deployedWithCli = "mit der CLI bereitgestellt"
  override fun created(date: String) = "erstellt $date"
  override fun pointHints(cost: Int) = "Punkte-Hinweise ($cost %)"
  override val automaticHints = "automatische Hinweise"
  override fun releaseMode(mode: String) = "Release $mode"
  override fun sessionsRunning(running: Int, inUse: Int, capacity: Int) =
    "$running ${if (running == 1) "Session läuft" else "Sessions laufen"} · " +
      (if (capacity == 0) "$inUse Spielserver belegt (ohne Grenze)" else "$inUse von $capacity Spielservern belegt") +
      " (eine schlafende oder beendete Session belegt keinen)"
  override fun server(status: GameServerStatus) = when (status) {
    GameServerStatus.RUNNING -> "Server läuft"
    GameServerStatus.STARTING -> "Server startet"
    GameServerStatus.CRASHED -> "Server abgestürzt"
    GameServerStatus.FAILED -> "Server aufgegeben"
    GameServerStatus.IDLE -> "Server schläft"
    GameServerStatus.STOPPED -> "Server gestoppt"
    GameServerStatus.NO_SEED -> "kein Seed"
  }
  override val serverSaveUnreadable = "Server gestoppt (Spielstand nicht lesbar)"
  override val autoDeletionDisabled = "automatisches Löschen aus"
  override fun deletedAutomaticallyOn(date: String) = "wird am $date automatisch gelöscht"
  override val patchFiles = "Patch-Dateien"
  override fun patchFilesSubtitle(files: Int) = "$files ${if (files == 1) "Datei" else "Dateien"} aus dem Seed"
  override val noPatchFiles = "Der Seed bringt keine Dateien zum Herunterladen mit."
  override val filesTip = "Spieler laden ihre eigenen unter Deine Verbindung herunter; hier stehen die aller Slots."
  override fun slotNumber(n: Int) = "Slot $n"
  override val noneRunning = "keine läuft"
  override val nothingRunning = "Gerade läuft keine Session."
  override val pickOne = "eine wählen…"
  override val newSession = "Neue Session"
  override val pastSessions = "Vergangene Sessions"
  override val pastSubtitle = "werden automatisch gelöscht, sofern das Löschen nicht ausgeschaltet wurde"
  override val noneYet = "Noch keine."
  override fun finishedOn(date: String, by: String?) = "beendet $date${by?.let { " von $it" } ?: ""}"
  override val reopen = "Wieder öffnen"
  override val enableAutoDeletion = "Automatisch löschen an"
  override val disableAutoDeletion = "Automatisch löschen aus"
  override val keepRunning = "Ohne Spieler weiterlaufen"
  override val keepRunningTip =
    "Ihr Spielserver schläft nicht ein, wenn niemand spielt (sonst stoppt er nach der unter Benutzer eingestellten Zeit " +
      "und startet wieder, sobald sich jemand verbindet). Für ein Spiel, das sich nur ab und zu verbindet."
  override val delete = "Löschen"
  override val confirmDeleteFinished =
    "Endgültig löschen? Ihr Seed, Spielstand und Verlauf werden entfernt; die Konten bleiben."
  override val yesDelete = "Ja, löschen"
  override val confirmEnable = "Automatisches Löschen wieder einschalten? Die Zeit zählt ab jetzt."
  override val confirmDisable = "Automatisches Löschen ausschalten? Sie bleibt, bis sie von Hand gelöscht wird."
  override val yesEnable = "Ja, einschalten"
  override val yesDisable = "Ja, ausschalten"
  override val createdLabel = "Erstellt"
  override val finishedLabel = "Beendet"
  override fun finishedValue(date: String?, by: String?) =
    (date ?: "noch nicht") + (by?.let { " von $it" } ?: ", als jeder Slot fertig war")
  override val reopenLabel = "Wieder öffnen"
  override val reopenNotPossible = "nicht möglich, sie war komplett"
  override fun reopenPossibleUntil(date: String) = "möglich bis $date"
  override val reopenNoLonger = "nicht mehr möglich"
  override val deletionLabel = "Löschung"
  override val notAutomatic = "nicht automatisch"
  override val playersHeading = "SPIELER"
  override val nobodyWasNamed = "Für die Slots war niemand eingetragen."
  override val taken = "Vergeben"
  override fun newSessionSubtitle(capacity: Int) =
    if (capacity == 0) "so viele laufen gleichzeitig, wie gestartet werden" else "bis zu $capacity Spielserver laufen gleichzeitig"
  override val everyServerInUse = "Alle Spielserver sind belegt: Beende oder stoppe zuerst eine Session."
  override val atLimit = "Du hast so viele eigene laufende Sessions, wie du darfst: Beende zuerst eine."
  override fun mayCreate(n: Int) = "Du darfst noch $n ${if (n == 1) "laufende Session" else "laufende Sessions"} erstellen."
  override val sessionId = "Session-ID"
  override fun finishedSentence(complete: Boolean, date: String) = "${if (complete) "Beendet" else "Pausiert"} $date."
  override val completedNoReopen = "Sie war komplett und kann deshalb nicht wieder geöffnet werden."
  override fun reopenUntilSentence(date: String) = "Sie kann bis $date wieder geöffnet werden."
  override val pausedTooLong = "Sie wurde vor mehr als 14 Tagen pausiert und kann nicht mehr geöffnet werden."
  override fun onceNewer(deletion: String) = "Sobald es eine neuere Session gibt: $deletion."
  override fun endsByItselfAt(time: String) = "Alle Slots sind fertig: Sie endet um $time von selbst."
  override val confirmEnd =
    "Beenden? Der Spielserver stoppt endgültig; eine komplette Session kann nicht wieder geöffnet werden."
  override val confirmPause = "Pausieren? Der Spielserver stoppt; sie kann innerhalb von 14 Tagen wieder geöffnet werden."
  override val yesEnd = "Ja, beenden"
  override val yesPause = "Ja, pausieren"
  override val confirmSpoiler = "Ein voller Spoiler: wo jedes Item der laufenden Session liegt. Anzeigen?"
  override val showIt = "Anzeigen"
  override val confirmDeleteRunning =
    "Löschen? Der Spielserver stoppt; der Seed und sein Spielstand kommen nach data/old. Die Konten bleiben."
  override val endSession = "Session beenden"
  override val pauseSession = "Session pausieren"
  override val deleteSession = "Session löschen"
  override val dashboard = "Dashboard"
  override val spoilerLog = "Spoiler-Log…"
  override val stepYamls = "1. Die YAMLs, eine pro Slot"
  override val addYamls = "YAMLs hinzufügen…"
  override val clearAll = "Alle entfernen"
  override fun removeAll(n: Int) = "Alle $n YAMLs entfernen? Die bisher gewählten Spieler und Sperren gehen mit."
  override fun removeFile(file: String) = "$file entfernen?"
  override fun notAdded(problem: String) = "Nicht hinzugefügt: $problem"
  override val stepPlayers = "2. Wer spielt welchen Slot"
  override val playersHint =
    "Ein Slot pro YAML. Ein Slot kann mehrere Spieler haben (sie spielen ihn zusammen). Wer noch kein Konto hat, " +
      "wird per E-Mail eingeladen."
  override val locks = "Sperren verwenden"
  override val startOpen = "Mindestens offen am Start"
  override fun openOf(open: Int, n: Int) = "$open von $n Slots"
  override val openByChance = "Diese Zahl zufällig wählen"
  override val locksBalancing = "Progression Balancing der Sperren"
  override val locksAccessibility = "Erreichbarkeit der Sperren"
  override val syncLockNone = "Keine SyncLock"
  override fun syncLockName(n: Int) = "SyncLock $n"
  override fun syncLockAlone(n: Int) = "SyncLock $n hat nur einen Slot: gib ihr einen zweiten oder nimm sie heraus."
  override val keysLeast = "Schlüssel je gesperrtem Slot, mindestens"
  override val keysMost = "höchstens"
  override val keysDefault = "Schlüssel: wie oben"
  override val keysOfSlot = "Schlüssel"
  override val stepOptions = "3. Optionen"
  override val pointHintsCheck = "Punkte-Hinweise"
  override val automaticHintsCheck = "Automatische Hinweise"
  override val keysEarly = "Schlüssel früh"
  override val cheatHints = "Cheat-Hinweise"
  override val plando = "Plando"
  override val generation = "Generierung"
  override fun plandoModule(module: PlandoModule) = when (module) {
    PlandoModule.BOSSES -> "Bosse"
    PlandoModule.CONNECTIONS -> "Verbindungen"
    PlandoModule.TEXTS -> "Texte"
    PlandoModule.ITEMS -> "Items"
  }
  override val skipBalancing = "Ohne Progression-Balancing"
  override val raceMode = "Race-Modus"
  override val hintCost = "Hinweiskosten %"
  override val pointsPerCheck = "Punkte pro Check"
  override val release = "Release"
  override val collect = "Collect"
  override val remaining = "Remaining"
  override val archipelago = "Archipelago"
  override fun archipelagoVersion(version: String) = "Archipelago $version"
  override val generating = "Wird generiert…"
  override val generateAndStart = "Generieren und starten"
  override val generatesSeed = "Archipelago generiert den Seed; das kann eine Minute dauern."
  override val generatesInBackground =
    "Es geht ohne diese Seite weiter: Du kannst sie schließen und findest es hier wieder, bis es fertig ist."
  override fun generationTime(time: String) = "läuft seit $time"
  override val spoilerSection = "Spoiler-Log"
  override val spoilerSectionSubtitle = "im Hintergrund vervollständigt, nach dem Seed"
  override fun spoilerLevel(level: Int) = when (level) {
    1 -> "Stufe 1 von 3: das Spoiler-Log des Seeds, ohne Lösungsweg"
    2 -> "Stufe 2 von 3: mit Lösungsweg (sein Tab im Spoiler-Log, die nächste Kopie eines Hinweises)"
    else -> "Stufe $level von 3: vollständig"
  }
  override fun spoilerWorking(level: Int) =
    if (level == 2) "berechnet den Lösungsweg (Stufe 2)" else "berechnet die Wege zu jedem Item (Stufe $level)"
  override val spoilerWaiting = "wartet, bis es dran ist (die Generierung einer neuen Session geht vor)"
  override val spoilerPaused = "pausiert: Die Generierung einer neuen Session geht vor; danach geht es dort weiter, wo es war"
  override fun spoilerStopped(level: Int, why: String) = "Bleibt auf Stufe $level: $why"
  override val spoilerRetry = "Erneut versuchen"
  override val logicSection = "Logik"
  override val logicSectionSubtitle = "zählt die verfügbaren Checks jedes Slots"
  override fun logicState(status: LogicStatus, problem: String?) = when (status) {
    LogicStatus.STARTING -> "Wird aufgebaut: Die Welten des Seeds werden bis vor dem Verteilen neu generiert (Sekunden, bei einem großen Seed eine Minute)"
    LogicStatus.RUNNING -> "Läuft: Sie zählt, was jeder Slot jetzt checken kann, sobald sich seine Items oder Checks ändern"
    LogicStatus.STOPPED -> "Läuft nicht: Sie startet mit dem Spielserver und bleibt noch einmal so lange, nachdem er schläft"
    LogicStatus.FAILED -> "Konnte nicht aufgebaut werden: ${problem ?: "siehe ihr Log"}"
  }
  override val logicRebuild = "Neu aufbauen"
  override fun logicMismatches(n: Int) =
    (if (n == 1) "Die verfügbaren Checks und die Karte von 1 Slot können falsch sein: Seine Logik konnte nicht "
    else "Die verfügbaren Checks und die Karten von $n Slots können falsch sein: Ihre Logik konnte nicht ") +
      "genau so nachgebaut werden, wie der Seed erstellt wurde. Sie werden mit einer Warnung gezeigt. Warum, wie die " +
      "Logik sagt:"
  override val blockedSection = "Blockierter Check"
  override val blockedSectionSubtitle = "worauf ein Check wartet, der jetzt nicht erreichbar ist, über die Slots hinweg"
  override val blockedTip = "Wähle einen Slot und einen seiner offenen Checks: Die Logik der Session sagt, auf welche " +
    "Items er wartet, in welchen Slots sie liegen und worauf diese wiederum warten, bis zu etwas, das ein Slot jetzt " +
    "tun kann. Mit Item wählst du stattdessen eines der Items des Slots: Sie sagt, wo seine noch kommenden Exemplare " +
    "liegen und was diese Checks blockiert. Jeder Check wird einmal ermittelt: Kommt die Kette wieder zu ihm, wird er " +
    "dort verfolgt, wo er zuerst kam. Eine lange Kette wird abgeschnitten, wo sie tief genug ist; vollständig auflösen " +
    "verfolgt jeden Weg bis zu seinem Ende. Sie antwortet nur, solange die Logik läuft (solange der Spielserver wach " +
    "ist). Nichts davon kommt in den Live-Feed; das Log des Trackers hält fest, wer was nachgesehen hat."
  override val blockedSlot = "Slot"
  override val blockedCheck = "Check"
  override val blockedPickSlotFirst = "Wähle zuerst einen Slot"
  override val blockedNoChecks = "Keine offenen Checks"
  override val blockedWithNames = "mit den Namen der Checks"
  override val blockedWithNamesTip = "Nennt den Check, an dem jedes Item liegt, nicht nur seinen Slot: Das verrät mehr vom Seed."
  override val blockedAsk = "Was blockiert ihn?"
  override val blockedConfirm = "Das verrät, wo Items der laufenden Session liegen. Anzeigen?"
  override val blockedAsking = "Die Logik der Session wird gefragt: Eine Antwort kann bis zu einer halben Minute dauern…"
  override val blockedNotRunning = "Die Logik der Session läuft nicht: Sie läuft, solange der Spielserver wach ist."
  override fun blockedState(state: BlockedState) = when (state) {
    BlockedState.CHECKED -> "schon gecheckt"
    BlockedState.REACHABLE -> "jetzt erreichbar"
    BlockedState.BLOCKED -> "nicht erreichbar"
    BlockedState.UNKNOWN -> "nicht ermittelt"
  }
  override fun blockedNeeds(further: Boolean) = if (further) "dieser Check braucht" else "braucht"
  override val blockedLiesIn = "liegt in"
  override fun blockedCopies(n: Int) = when (n) {
    0 -> "wo es liegt, ist nicht bekannt"
    1 -> "1 Exemplar kommt noch:"
    else -> "$n Exemplare kommen noch:"
  }
  override fun blockedHeading(by: BlockedBy, enough: Boolean, further: Boolean): String {
    val words = when (by) {
      BlockedBy.ANY -> "braucht eins davon (eins genügt)"
      BlockedBy.ALL -> if (enough) "braucht alle davon" else "braucht alle davon und noch mehr"
      BlockedBy.UNCLEAR -> "lässt sich auf mehreren Wegen öffnen, keiner davon mit nur einem Item"
      BlockedBy.NEVER -> "wird nie erreicht, auch nicht mit allen Items, die noch kommen"
    }
    return if (further) "dieser Check $words" else words
  }
  override fun blockedReachable(slot: String) = "$slot kann ihn jetzt erreichen"
  override fun blockedNotFollowed(note: BlockedNote) = when (note) {
    BlockedNote.DEPTH -> "nicht weiter verfolgt: Die Kette ist hier tief genug"
    BlockedNote.LOOP -> "nicht verfolgt: Er steht schon weiter oben in der Kette, die Items warten aufeinander"
    BlockedNote.NO_LOGIC -> "nicht verfolgt: Die Logik hat für seinen Slot keine Antwort"
    BlockedNote.TIME -> "nicht verfolgt: Das Ermitteln hat zu lange gedauert"
  }
  override fun blockedMore(n: Int) = "+ $n weitere"
  override fun blockedOtherItems(n: Int) =
    if (n == 1) "+ 1 weiteres Item würde es auch tun" else "+ $n weitere Items würden es auch tun"
  override fun blockedMorePlaces(n: Int) = if (n == 1) "+ 1 weiterer Ort" else "+ $n weitere Orte"
  override val blockedEveryWay = "alle Wege zeigen"
  override val blockedEveryWayTip = "Jedes Item, das es auch täte, und jeder Ort, an dem es liegt, nicht nur der erste: " +
    "der ganze Baum, der lang werden kann."
  override val blockedCut = "Die Kette geht weiter: Der Rest wird nicht gezeigt."
  override fun blockedAway(check: String, items: Int, exact: Boolean) =
    "$check ist ${if (exact) "" else "etwa "}$items ${if (items == 1) "Item" else "Items"} entfernt."
  override fun blockedNoWay(check: String) = "Ein Weg zu $check lässt sich jetzt nicht sagen."
  override fun blockedReachableNow(check: String, slot: String) = "$slot kann $check jetzt erreichen."
  override fun blockedCheckedAlready(check: String) = "$check ist schon gecheckt."
  override fun blockedNext(slots: String, several: Boolean) =
    if (several) "Die nächsten Schritte liegen bei $slots." else "Der nächste Schritt liegt bei $slots."
  override val blockedNothingNow = "Jetzt lässt sich nichts dafür tun."
  override val blockedAnd = "und"
  override val blockedItem = "Item"
  override val blockedPickItem = "Items des Slots durchsuchen"
  override val blockedNoItems = "Keine Items"
  override val blockedAskItem = "Wo hängt es fest?"
  override fun blockedItemCopies(n: Int) = if (n == 1) "1 Exemplar kommt noch" else "$n Exemplare kommen noch"
  override val blockedItemAllFound = "alle Exemplare schon gefunden"
  override val blockedItemNotInSeed = "in diesem Seed nicht für diesen Slot"
  override fun blockedItemAway(item: String, items: Int, exact: Boolean) =
    if (items == 0) "Ein Exemplar von $item lässt sich jetzt einsammeln."
    else "$item ist ${if (exact) "" else "etwa "}$items ${if (items == 1) "Item" else "Items"} entfernt."
  override fun blockedItemNotPlaced(item: String, slot: String) = "$item kommt in diesem Seed für $slot nicht vor."
  override fun blockedItemFoundAll(item: String, slot: String) = "Alle Exemplare von $item für $slot sind schon gefunden."
  override val blockedPicture = "Bild"
  override val blockedText = "Text"
  override val blockedPictureTip = "Jeder Schritt der Kette ist eine Spalte; die Checks eines Slots stehen zusammen in " +
    "seinem Kasten, die Items zwischen den Spalten. Jeder Check steht einmal im Bild: Liegen mehrere Items an ihm, " +
    "enden alle ihre Linien bei ihm. Grün: Ein Slot kann ihn jetzt erreichen. Der Zeiger auf einem Check " +
    "oder Item zeigt seinen Weg; ein Klick hält ihn fest, ein Klick auf einen anderen zeigt stattdessen diesen, mit " +
    "Strg (oder Command) fügt ein Klick ihn hinzu oder nimmt ihn heraus, ein Klick ins Leere lässt los. Die " +
    "festgehaltenen Checks lassen sich mit dem Knopf daneben freigeben: Jeder wird mit dem Cheat gecheckt, der einen " +
    "Ort checkt. Ziehen verschiebt das Bild, das Mausrad zoomt."
  override val blockedFit = "Ganzes Bild zeigen"
  override val blockedOneOf = "eins davon"
  override val blockedAllOf = "alle davon"
  override val blockedSomeCheck = "ein Check"
  override fun blockedBoxNote(note: BlockedNote) = when (note) {
    BlockedNote.DEPTH -> "die Kette ist hier tief genug"
    BlockedNote.LOOP -> "steht schon weiter oben"
    BlockedNote.NO_LOGIC -> "keine Logik für seinen Slot"
    BlockedNote.TIME -> "das Ermitteln dauerte zu lange"
  }
  override val blockedBoxUnclear = "mehrere Wege, keins allein"
  override val blockedBoxNever = "wird nie erreicht"
  override val blockedBoxMoreBesides = "alle davon und noch mehr"
  override fun blockedRelease(n: Int) = if (n == 1) "1 Check freigeben" else "$n Checks freigeben"
  override val blockedReleasing = "Wird freigegeben…"
  override fun blockedReleaseConfirm(n: Int, checks: String, support: Boolean) =
    (if (n == 1) "1 Check freigeben: $checks. Er gilt" else "$n Checks freigeben: $checks. Jeder gilt") +
      " als gecheckt, sein Item geht an den, dem es gehört; ${if (support) "deine Hilfe als Support" else "ein Cheat"}, " +
      "mit deinem Namen protokolliert und im Live-Feed gezeigt. Freigeben?"
  override fun blockedReleaseMore(n: Int) = "und $n weitere"
  override val blockedReleaseYes = "Freigeben"
  override fun blockedReleased(n: Int) = if (n == 1) "Freigegeben: 1 Check gilt als gecheckt." else "Freigegeben: $n Checks gelten als gecheckt."
  override fun blockedReleaseRefused(n: Int, message: String) =
    "${if (n == 1) "1 Check freizugeben" else "$n Checks freizugeben"} ging nicht: $message"
  override val blockedFull = "vollständig auflösen"
  override val blockedFullTip = "Verfolgt jeden Weg bis zu seinem Ende: keine Grenze, wie tief die Kette geht, wie " +
    "viele Items ein Check nennt oder an wie vielen Orten ein Item liegt. Das kann bis zu 5 Minuten dauern, und die " +
    "verfügbaren Checks der Session werden solange nicht aufgefrischt. Es gilt beim nächsten Nachsehen."
  override fun blockedAskingFully(ran: String, most: String) =
    "Die Logik der Session löst es vollständig auf: $ran von höchstens $most…"
  override val blockedAgain = "weiter oben verfolgt"
  override val minecraftSection = "Minecraft"
  override val minecraftSectionSubtitle = "die Server der Minecraft-Dig-Slots, erreichbar über Randogeddon Bridge"
  override fun minecraftState(status: MinecraftStatus, players: String) = when (status) {
    MinecraftStatus.ASLEEP -> "Schläft: Er startet, wenn jemand über die Bridge beitritt"
    MinecraftStatus.STARTING -> "Startet (etwa eine Minute; ein Beitritt wartet darauf)"
    MinecraftStatus.RUNNING -> if (players.isEmpty()) "Läuft, niemand darauf: Er schläft nach der Leerlaufzeit der Spielserver"
      else "Läuft: $players darauf"
    MinecraftStatus.CRASHED -> "Von selbst beendet (siehe sein Log): Er startet wieder, wenn jemand beitritt"
  }
  override val minecraftNotHosted =
    "Hier nicht gehostet: Der Betreiber hat Mojangs EULA nicht akzeptiert (MINECRAFT_EULA) oder MINECRAFT_TOKEN nicht gesetzt"
  override val minecraftStart = "Starten"
  override val minecraftStop = "Stoppen"
  override val minecraftNotDirect = "Nicht hier gehostet: Seine Session-Manager betreiben den Server selbst"
  override val minecraftHostHere = "Hier hosten"
  override val minecraftDontHost = "Nicht hier hosten"
  override val hostDirectly = "sein Server hier (über die Bridge)"
  override val useSeed = "Generierten Seed verwenden…"
  override val stepSeed = "1. Der Seed"
  override val seedChecking = "Seed wird geprüft…"
  override fun seedFound(name: String, version: String, slots: Int, files: Int) =
    "Seed $name, generiert mit Archipelago $version: $slots Slots, $files Dateien für die Spieler"
  override val seedNotes = "Ein woanders generierter Seed wird so verwendet, wie er ist: nichts wird generiert, und er hat " +
    "keine Sperren. Seine Dateien für die Spieler stammen von dem, der ihn generiert hat."
  override val seedNoSpoiler = "Er bringt kein Spoiler-Log mit, die Session hat also keine Spoiler-Seite und keine Cheats, die eins brauchen."
  override val startWithSeed = "Mit diesem Seed starten"
  override val generationWorking = "arbeitet"
  override fun generationWorkingCpu(cpu: Int) = "arbeitet · $cpu % CPU"
  override val generationWaitingTurn = "wartet, bis es dran ist"
  override fun generationQuiet(minutes: Int) = "keine Reaktion seit ${if (minutes < 1) "einer Minute" else "$minutes min"}"
  override val cancelGeneration = "Abbrechen"
  override val generationCancelled = "Die Generierung wurde abgebrochen; die ID ist wieder frei."
  override val generationLog = "Ausgabe von Generate.py, neueste oben"
  override val downloadLog = "Log herunterladen"
  override val backToForm = "Zurück zum Formular"
  override fun generationStep(step: GenerationStep) = when (step) {
    GenerationStep.CHECK -> "Prüfen"
    GenerationStep.GENERATE -> "Generieren"
    GenerationStep.SET_UP -> "Einrichten"
    GenerationStep.START -> "Starten"
  }
  override fun generationStage(stage: GenerationStage) = when (stage) {
    GenerationStage.CHECKING -> "Prüft YAMLs, Spieler und Sperren…"
    GenerationStage.WAITING -> "Wartet, bis die Generierung einer anderen Session fertig ist…"
    GenerationStage.STARTING -> "Startet Archipelago…"
    GenerationStage.CREATING -> "Erstellt die Welten…"
    GenerationStage.ITEMS -> "Erstellt die Items…"
    GenerationStage.RULES -> "Berechnet die Regeln…"
    GenerationStage.PLANDO -> "Platziert die geplanten Items…"
    GenerationStage.PREFILL -> "Platziert die eigenen Items der Welten…"
    GenerationStage.FILLING -> "Verteilt die Items…"
    GenerationStage.BALANCING -> "Balanciert die Progression…"
    GenerationStage.PREOUTPUT -> "Bereitet das Schreiben vor…"
    GenerationStage.OUTPUT -> "Schreibt die Dateien…"
    GenerationStage.PLAYTHROUGH -> "Berechnet den Lösungsweg (in einer großen Multiworld der längste Teil; Archipelago meldet währenddessen nichts)…"
    GenerationStage.ARCHIVE -> "Packt den Seed…"
    GenerationStage.DONE -> "Der Seed ist fertig…"
    GenerationStage.SAVING -> "Richtet Slots, Spieler und Passwörter ein…"
    GenerationStage.SERVER -> "Startet den Spielserver…"
  }
  override fun slotsWithoutPlayer(slots: String) = "Jeder Slot braucht einen Spieler oder muss gehostet sein: $slots"
  override val addPlayer = "Spieler hinzufügen…"
  override val addAnother = "Weiteren hinzufügen…"
  override val inviting = "Wird eingeladen…"
  override fun inviteAddress(address: String) = "$address einladen"
  override val noAccountMatches = "Kein Konto passt; gib die E-Mail-Adresse ein, um die Person einzuladen"
  override val hostedCheck = "Gehostet"
  override val hostedQuestion = "Diesen Slot hosten? Seine Spieler werden entfernt: Sein Spiel läuft als eigener Server."
  override val openCheck = "Für alle"
  override val openTip = "Jeder Spieler der Session spielt ihn (mit seinem Passwort). Gehostet: Jeder Spieler bekommt ihn " +
    "(seine Patch-Dateien, den Tunnel der Bridge), nicht sein Passwort."
  override val openLine = "Jeder Spieler der Session spielt ihn."
  override val openHostedLine = "Jeder Spieler der Session tritt dem Server seines Spiels bei."
  override val hostedPlayersLine = "Nur diese Spieler treten dem Server seines Spiels bei (ohne Passwort: Sie spielen ihn nicht):"
  override val slotSave = "Speichern"
  override val slotLosesQuestion = "Jemand verliert diesen Slot: Er bekommt ein neues Passwort, und wer mit ihm verbunden " +
    "ist, wird getrennt (seine Spieler verbinden sich mit dem neuen wieder)."
  override val slotLosesYes = "Ja, speichern"
  override val editSlot = "Slot bearbeiten:"
  override val hostedOnQuestion = "Diesen Slot hosten? Seine Spieler spielen ihn dann nicht mehr: Sie treten dem Server " +
    "seines Spiels bei, und er bekommt ein neues Passwort."
  override fun hostedOffQuestion(direct: Boolean) = "Nicht mehr hosten? Seine Spieler spielen ihn dann selbst, mit seinem " +
    "Passwort" + (if (direct) ", und sein Minecraft-Server hier stoppt (seine Welt bleibt)." else ".")
  override val hostedOffSure = "Sicher? Er ist ab jetzt nicht mehr gehostet."
  override val yesNotHosted = "Ja, nicht gehostet"
  override val yesHosted = "Ja, hosten"
  override val hostedLine = "Keine Spieler: Das Spiel läuft als eigener Server, dem sie mit ihren Spielen beitreten."
  override fun missingApworlds(files: String, version: String) =
    "Noch keine Slots für $files: Archipelago $version hat keine APWorld für ihre Spiele. Sie erscheinen, " +
      "sobald es eine gibt."
  override val uploadThem = "Lade sie unter APWorlds hoch."
  override val askAdministrator = "Bitte einen Administrator, sie hochzuladen."
  override val hostedTip = "Ein gehosteter Slot: Sein Spiel läuft als eigener Server, dem die Spieler mit ihren Spielen " +
    "beitreten; von hier spielt ihn niemand. Die Session-Manager sehen seine Verbindung, um den Server einzurichten; die " +
    "Spieler seine Patch-Dateien."
  override fun invitedName(name: String) = "$name (eingeladen)"
  override val sessionCreated = "Session erstellt; der Spielserver startet."
  override fun startLocked(slots: String) = "Gesperrt am Start: $slots"
  override val done = "Fertig"
  override val lockOpen = "offen"
  override val lockChance = "zufällig"
  override val lockLocked = "gesperrt"
  override fun fileTooLarge(file: String, limit: String) = "$file wurde nicht hinzugefügt: Die Datei ist größer als $limit."
  override fun fileUnreadable(file: String) =
    "$file wurde nicht hinzugefügt: Die Datei konnte nicht gelesen werden (verschoben, gelöscht oder ohne Leserecht)."
  override fun yamlsTooLarge(files: String, limit: String) =
    "$files wurden nicht hinzugefügt: Zusammen mit den anderen wären die YAMLs größer als $limit, mehr als eine Session " +
      "annimmt."
  override val generationLost =
    "Die Generierung ging verloren: Der Tracker wurde inzwischen neu gestartet und kennt sie nicht mehr. Generiere die " +
      "Session noch einmal."
  override fun removeItem(name: String) = "$name entfernen"
}
