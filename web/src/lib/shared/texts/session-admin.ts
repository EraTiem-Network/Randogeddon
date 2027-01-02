// The Session-Management panel and a new session
import type {
  BlockedBy,
  BlockedNote,
  BlockedState,
  GameServerStatus,
  GenerationStage,
  GenerationStep,
  LogicStatus,
  MinecraftStatus,
  PlandoModule,
} from '../codes.ts';
import type { HintMode } from '../manage/new-session.ts';

/** A session in the panel: its state and actions, its players, the past sessions, a new session's form. */
export const englishSessionAdmin = {
  // State and control
  stateAndControl: 'State and control',
  deleted: 'Deleted.',
  deployedWithCli: 'deployed with the CLI',
  created(date: string): string {
    return `created ${date}`;
  },
  pointHints(cost: number): string {
    return `point hints (${cost} %)`;
  },
  ownHints(count: number): string {
    return `own hints (${count} at a time)`;
  },
  automaticHints: 'automatic hints',
  releaseMode(mode: string): string {
    return `release ${mode}`;
  },
  sessionsRunning(running: number, inUse: number, capacity: number): string {
    return `${running} ` +
      (running === 1 ? 'session' : 'sessions') +
      ' running · ' +
      (capacity === 0 ? `${inUse} game servers in use (no limit)` : `${inUse} of ${capacity} game servers in use`) +
      " (a sleeping or finished session doesn't take one)";
  },
  server(status: GameServerStatus): string {
    switch (status) {
      case 'running':
        return 'server running';
      case 'starting':
        return 'server starting';
      case 'crashed':
        return 'server crashed';
      case 'failed':
        return 'server gave up';
      case 'idle':
        return 'server asleep';
      case 'stopped':
      default:
        return 'server stopped';
      case 'no_seed':
        return 'no seed';
    }
  },
  /**
   * In place of `server`'s failed one: it stays stopped because its save can't be read
   * (`GameServerState.saveUnreadable`).
   */
  serverSaveUnreadable: "server stopped (save can't be read)",
  autoDeletionDisabled: 'auto-deletion disabled',
  deletedAutomaticallyOn(date: string): string {
    return `deleted automatically on ${date}`;
  },
  // Its players
  patchFiles: 'Patch files',
  patchFilesSubtitle(files: number): string {
    return `${files} ${files === 1 ? 'file' : 'files'} from the seed`;
  },
  noPatchFiles: 'The seed brings no files to download.',
  filesTip: "Players download their own under Your connection; this lists every slot's.",
  slotNumber(n: number): string {
    return `slot ${n}`;
  },
  // The switch
  noneRunning: 'none of yours',
  /** The panel without a running session of this login's, below the switch. */
  nothingRunning: 'No session that you manage or support is running right now.',
  pickOne: 'pick one…',
  newSession: 'New session',
  // Past sessions
  pastSessions: 'Past sessions',
  pastSubtitle: 'will be deleted automatically, unless deletion was disabled',
  noneYet: 'None yet.',
  finishedOn(date: string, by: string | null): string {
    return `finished ${date}${by !== null ? ` by ${by}` : ''}`;
  },
  reopen: 'Reopen',
  enableAutoDeletion: 'Enable auto-deletion',
  disableAutoDeletion: 'Disable auto-deletion',
  keepRunning: 'Keep running without players',
  keepRunningTip:
    "Its game server doesn't go to sleep when nobody plays (else it stops after the time set under Users, and " +
    'starts again when a player connects). For a game that only connects now and then.',
  delete: 'Delete',
  confirmDeleteFinished: 'Delete it for good? Its seed, save and history are removed; the accounts stay.',
  confirmDeleteKept:
    'Delete it? With its auto-deletion disabled, its seed and save stay on the server; its history is removed. ' +
    'The accounts stay.',
  yesDelete: 'Yes, delete',
  confirmEnable: 'Enable its auto-deletion again? Its time counts from now.',
  confirmDisable: 'Disable its auto-deletion? It stays until it is deleted by hand.',
  yesEnable: 'Yes, enable',
  yesDisable: 'Yes, disable',
  createdLabel: 'Created',
  finishedLabel: 'Finished',
  /** When it finished: `14 Nov 2026, 18:21 by Alice`, or `not yet, when every slot was done`. */
  finishedValue(date: string | null, by: string | null): string {
    return `${date ?? 'not yet'}${by !== null ? ` by ${by}` : ', when every slot was done'}`;
  },
  reopenLabel: 'Reopen',
  reopenNotPossible: 'not possible, it was completed',
  reopenPossibleUntil(date: string): string {
    return `possible until ${date}`;
  },
  reopenNoLonger: 'no longer possible',
  deletionLabel: 'Deletion',
  notAutomatic: 'not automatic',
  playersHeading: 'PLAYERS',
  nobodyWasNamed: 'Nobody was named for its slots.',
  // A new session
  taken: 'Taken',
  /** `capacity`: how many game servers may run at once; 0: no limit. */
  newSessionSubtitle(capacity: number): string {
    return capacity === 0 ? 'as many run at once as are started' : `up to ${capacity} game servers run at once`;
  },
  everyServerInUse: 'Every game server is in use: finish or stop a session first.',
  atLimit: 'You have as many running sessions of your own as you may: finish one first.',
  mayCreate(n: number): string {
    return `You may create ${n} more running ${n === 1 ? 'session' : 'sessions'}.`;
  },
  sessionId: 'Session ID',
  // The current session's line
  finishedSentence(complete: boolean, date: string): string {
    return `${complete ? 'Ended' : 'Paused'} ${date}.`;
  },
  completedNoReopen: "It was completed, so it can't be reopened.",
  reopenUntilSentence(date: string): string {
    return `It can be reopened until ${date}.`;
  },
  pausedTooLong: 'It was paused more than 14 days ago and can no longer be reopened.',
  onceNewer(deletion: string): string {
    return `Once a newer session exists: ${deletion}.`;
  },
  endsByItselfAt(time: string): string {
    return `Every slot is done: it ends by itself at ${time}.`;
  },
  confirmEnd: "End it? The game server stops for good; a completed session can't be reopened.",
  confirmPause: 'Pause it? The game server stops; it can be reopened within 14 days.',
  yesEnd: 'Yes, end it',
  yesPause: 'Yes, pause it',
  confirmSpoiler: 'A full spoiler: where every item of the running session is. Show it?',
  showIt: 'Show it',
  confirmDeleteRunning:
    'Delete it for good? The game server stops; its seed, save and history are removed; the accounts stay.',
  endSession: 'End session',
  pauseSession: 'Pause session',
  deleteSession: 'Delete session',
  dashboard: 'Dashboard',
  spoilerLog: 'Spoiler log…',
  // The form
  stepYamls: '1. The YAMLs, one per slot',
  addYamls: 'Add YAMLs…',
  clearAll: 'Clear all',
  removeAll(n: number): string {
    return `Remove all ${n} YAMLs? The players and locks chosen so far go too.`;
  },
  removeFile(file: string): string {
    return `Remove ${file}?`;
  },
  notAdded(problem: string): string {
    return `Not added: ${problem}`;
  },
  stepPlayers: '2. Who plays which slot',
  playersHint:
    'One slot per YAML. A slot can have several players (they play it together). Someone without an account is ' +
    'invited by e-mail.',
  /** The checkbox that turns the locks on. */
  locks: 'Use locks',
  /** The bar: how many slots start open in all at least. */
  startOpen: 'At least open at the start',
  openOf(open: number, n: number): string {
    return `${open} of ${n} slots`;
  },
  /** The number of slots that start open is picked by chance within the bar's range. */
  openByChance: 'Pick that number by chance',
  locksBalancing: "Locks' progression balancing",
  locksAccessibility: "Locks' accessibility",
  /** The SyncLock drop-down's entries: none, and `SyncLock n`. */
  syncLockNone: 'No SyncLock',
  syncLockName(n: number): string {
    return `SyncLock ${n}`;
  },
  /** The form's refusal: SyncLock `n` has a single slot. */
  syncLockAlone(n: number): string {
    return `SyncLock ${n} has only one slot: give it a second one or take it out.`;
  },
  keysLeast: 'Keys per locked slot, at least',
  keysMost: 'at most',
  /** A slot's own number of keys: the entry that uses the session's. */
  keysDefault: 'Keys: as set above',
  keysOfSlot: 'Keys',
  stepOptions: '3. Options',
  hintMode: 'Hints',
  hintModes: { points: 'For points', picks: 'Own picks', none: 'None' } as Record<HintMode, string>,
  hintPicks: 'Hints at a time',
  hintPicksNeedSpoiler: 'Own picks need the spoiler log, which this session has none of: choose another kind of hints.',
  automaticHintsCheck: 'Automatic hints',
  keysEarly: 'Keys early',
  cheatHints: 'Cheat hints',
  plando: 'Plando',
  /** The row of the generation's other settings (balancing, race mode). */
  generation: 'Generation',
  plandoModule(module: PlandoModule): string {
    switch (module) {
      case 'bosses':
        return 'bosses';
      case 'connections':
        return 'connections';
      case 'texts':
        return 'texts';
      case 'items':
        return 'items';
    }
  },
  skipBalancing: 'No progression balancing',
  raceMode: 'Race mode',
  hintCost: 'Hint cost %',
  pointsPerCheck: 'Points per check',
  release: 'Release',
  collect: 'Collect',
  remaining: 'Remaining',
  archipelago: 'Archipelago',
  archipelagoVersion(version: string): string {
    return `Archipelago ${version}`;
  },
  gameVersions: 'APWorld versions',
  /** An APWorld may name no version (`null`). */
  newestVersion(version: string | null): string {
    return version === null ? 'newest' : `${version} (newest)`;
  },
  releaseAndCollect: 'Release and collect',
  /** What is set of a group of options, in the line of its folded row. */
  summarySlots(n: number): string {
    return n === 1 ? '1 slot' : `${n} slots`;
  },
  summaryNoLocks: 'no locks',
  summaryLocks: 'with locks',
  summaryLocksOpen(open: string): string {
    return `locks, at least ${open} open at the start`;
  },
  summaryHintCost(cost: number, points: number): string {
    return `${cost} % a hint, ${points} ${points === 1 ? 'point' : 'points'} a check`;
  },
  summaryHintPicks(n: number): string {
    return `${n} at a time`;
  },
  summaryNoPlando: 'no Plando',
  summaryOlder(n: number): string {
    return n === 1 ? '1 older APWorld' : `${n} older APWorlds`;
  },
  generating: 'Generating…',
  generateAndStart: 'Generate and start',
  generatesSeed: 'Archipelago generates the seed; that can take a minute.',
  generatesInBackground: 'It goes on without this page: you can close it, and find it here again until it is done.',
  generationTime(time: string): string {
    return `running for ${time}`;
  },
  spoilerSection: 'Spoiler log',
  spoilerSectionSubtitle: 'completed in the background, after the seed',
  spoilerLevel(level: number): string {
    switch (level) {
      case 1:
        return "Level 1 of 3: the seed's spoiler log, without the playthrough";
      case 2:
        return "Level 2 of 3: with the playthrough (its tab in the spoiler log, a hint's next copy)";
      default:
        return `Level ${level} of 3: complete`;
    }
  },
  spoilerWorking(level: number): string {
    return level === 2
      ? 'working out the playthrough (level 2)'
      : `working out the paths to every item (level ${level})`;
  },
  spoilerWaiting: "waiting for its turn (a new session's generation goes first)",
  spoilerPaused: "paused: a new session's generation goes first; it goes on after, where it was",
  spoilerStopped(level: number, why: string): string {
    return `Stays at level ${level}: ${why}`;
  },
  spoilerRetry: 'Try again',
  /** The session's logic: its state, built again, its log (Administrators). */
  logicSection: 'Logic',
  logicSectionSubtitle: "counts each slot's available checks",
  logicState(status: LogicStatus, problem: string | null): string {
    switch (status) {
      case 'starting':
        return "Being built: the seed's worlds generated again up to the fill (seconds, for a big seed a minute)";
      case 'running':
        return 'Running: it counts what each slot can check now, whenever its items or checks change';
      case 'stopped':
        return 'Not running: it starts with the game server and stays as long again after it sleeps';
      case 'failed':
        return `Couldn't be built: ${problem ?? 'see its log'}`;
    }
  },
  logicRebuild: 'Build again',
  /**
   * Its `n` slots whose logic couldn't be rebuilt exactly as the seed was made: what that means (their numbers are
   * shown, but may be wrong), above one line for each, its name and the logic's reason.
   */
  logicMismatches(n: number): string {
    return (
        n === 1
          ? "The available checks and the map of 1 slot may be wrong: its logic couldn't be rebuilt "
          : `The available checks and the maps of ${n} slots may be wrong: their logic couldn't be rebuilt `
      ) +
      'exactly as the seed was made. They are shown with a warning. Why, as the logic says:';
  },
  /**
   * What blocks a check (since 0.24.13): the section, its pickers, the tick for the checks' names, the button, the
   * question before a session's first lookup, the line while it asks, and when the session's logic doesn't run.
   */
  blockedSection: 'Blocked check',
  blockedSectionSubtitle: "what a check that can't be reached now waits for, across the slots",
  blockedTip:
    "Pick a slot and one of its open checks: the session's logic tells which items it waits for, which slots " +
    'they lie in, and what those wait for in turn, down to something a slot can do now. With Item, pick one of ' +
    "the slot's items instead: it tells where its copies still to come lie and what blocks those checks. Each " +
    'check is worked out once: where the chain comes to it again, it is followed where it came first. You get ' +
    'the nearest way; show every way adds the others, cut where the chain is deep enough, and resolve fully ' +
    'follows them all to their end. It answers only while the logic runs (while the game server is awake). ' +
    "Nothing goes to the live feed; the tracker's log notes who looked up what.",
  blockedSlot: 'Slot',
  blockedCheck: 'Check',
  blockedPickSlotFirst: 'Pick a slot first',
  blockedNoChecks: 'No open checks',
  blockedWithNames: "with the checks' names",
  blockedWithNamesTip: 'Names the check each item lies at, not only its slot: it tells more of the seed.',
  blockedAsk: 'What blocks it?',
  blockedConfirm: 'This tells where items of the running session lie. Show it?',
  blockedAsking: "Asking the session's logic: an answer may take up to half a minute…",
  blockedStop: 'Stop',
  blockedNotRunning: "The session's logic isn't running: it runs while the game server is awake.",
  /** The chain's lines: how the check asked about stands, after its name and slot. */
  blockedState(state: BlockedState): string {
    switch (state) {
      case 'CHECKED':
        return 'checked already';
      case 'REACHABLE':
        return 'reachable now';
      case 'BLOCKED':
        return 'not reachable';
      case 'UNKNOWN':
        return 'not worked out';
    }
  },
  /** Before an item: "needs", or of a check further down the chain "that check needs". */
  blockedNeeds(further: boolean): string {
    return further ? 'that check needs' : 'needs';
  },
  /** After the item, before the slot it lies in. */
  blockedLiesIn: 'lies in',
  /** After an item with several places (or none known): how many copies of it are still to come, its places below. */
  blockedCopies(n: number): string {
    switch (n) {
      case 0:
        return "where it lies isn't known";
      case 1:
        return '1 copy still to come:';
      default:
        return `${n} copies still to come:`;
    }
  },
  /**
   * What the items below are to the check above (`BlockedBy`); with `BlockedBy.ALL` `enough` `false`: more besides.
   */
  blockedHeading(by: BlockedBy, enough: boolean, further: boolean): string {
    const words = by === 'ANY'
      ? 'needs one of these (one is enough)'
      : by === 'ALL'
      ? enough ? 'needs all of these' : 'needs all of these, and more besides'
      : by === 'UNCLEAR'
      ? 'can be opened in several ways, none of them by one item alone'
      : 'is never reached, not even with every item still to come';
    return further ? `that check ${words}` : words;
  },
  blockedReachable(slot: string): string {
    return `${slot} can reach it now`;
  },
  blockedNotFollowed(note: BlockedNote): string {
    switch (note) {
      case 'DEPTH':
        return 'not followed further: the chain is deep enough here';
      case 'LOOP':
        return 'not followed: it is in the chain above already, the items wait for each other';
      case 'NO_LOGIC':
        return 'not followed: the logic has no answer for its slot';
      case 'SKIPPED':
        return 'not followed: another way is nearer';
      case 'TIME':
        return 'not followed: working it out took too long';
    }
  },
  blockedMore(n: number): string {
    return `+ ${n} more`;
  },
  /** The short form: the `n` other items any one of which would open it, and the item's `n` other places. */
  blockedOtherItems(n: number): string {
    return n === 1 ? '+ 1 other item would do as well' : `+ ${n} other items would do as well`;
  },
  blockedMorePlaces(n: number): string {
    return n === 1 ? '+ 1 more place' : `+ ${n} more places`;
  },
  /** The tick for the whole tree instead of the short form, and its tip. */
  blockedEveryWay: 'show every way',
  blockedEveryWayTip:
    'Every item that would do, and every place each one lies in, not only the nearest: the whole tree, which can ' +
    'be long and takes longer to work out.',
  blockedCut: "The chain goes on: the rest isn't shown.",
  /** The summary under the chain: how far `check` is, or how it stands, and with which slots the next steps are. */
  blockedAway(check: string, items: number, exact: boolean): string {
    return `${check} is ${exact ? '' : 'about '}${items} ${items === 1 ? 'item' : 'items'} away.`;
  },
  blockedNoWay(check: string): string {
    return `No way to ${check} can be told now.`;
  },
  blockedReachableNow(check: string, slot: string): string {
    return `${slot} can reach ${check} now.`;
  },
  blockedCheckedAlready(check: string): string {
    return `${check} is checked already.`;
  },
  /** `slots`: one, or several as prose with `blockedAnd`. */
  blockedNext(slots: string, several: boolean): string {
    return several ? `The next steps are with ${slots}.` : `The next step is with ${slots}.`;
  },
  blockedNothingNow: 'Nothing can be done for it now.',
  blockedAnd: 'and',
  /**
   * An item asked about instead of a check (since 0.24.14): the switch's word for it (and the field's label; the
   * check's is `blockedCheck`), the field's placeholder, a slot without items, the button.
   */
  blockedItem: 'Item',
  blockedPickItem: "Search the slot's items",
  blockedNoItems: 'No items',
  blockedAskItem: 'Where is it stuck?',
  /**
   * The item's line: how many copies of it are still to come, or that all are found, or that the seed has none of it
   * for the slot.
   */
  blockedItemCopies(n: number): string {
    return n === 1 ? '1 copy still to come' : `${n} copies still to come`;
  },
  blockedItemAllFound: 'every copy found already',
  blockedItemNotInSeed: 'not in this seed for this slot',
  /**
   * The summary under an item's chain: how far its nearest copy is (`items` 0: a slot can collect it now), or that the
   * seed has none of it for `slot`, or that every copy of it is found already.
   */
  blockedItemAway(item: string, items: number, exact: boolean): string {
    return items === 0
      ? `A copy of ${item} can be collected now.`
      : `${item} is ${exact ? '' : 'about '}${items} ${items === 1 ? 'item' : 'items'} away.`;
  },
  blockedItemNotPlaced(item: string, slot: string): string {
    return `${item} isn't in this seed for ${slot}.`;
  },
  blockedItemFoundAll(item: string, slot: string): string {
    return `Every copy of ${item} for ${slot} is found already.`;
  },
  /** The answer as a picture or as text: the switch's two words. */
  blockedPicture: 'Picture',
  blockedText: 'Text',
  /** What the picture shows and how it is moved; its button that shows it whole. */
  blockedPictureTip:
    "Each step of the chain is a column; a slot's checks sit together in its panel, the items between the " +
    'columns. Each check stands once: where several items lie at it, all their lines end at its box (many such ' +
    'lines are faint until their way is shown). Green: a slot can reach it now. The pointer on a check or an ' +
    'item shows its way; a click keeps it, a click on ' +
    'another shows that one instead, with Ctrl (or Command) a click adds it or takes it out, a click into empty ' +
    'space lets go. The kept checks can be released by the button beside this: each is checked by the cheat ' +
    'that checks a location. Drag to move the picture, the wheel zooms.',
  blockedFit: 'Show the whole picture',
  /** In the picture: where a box's lines part, one of the items is enough, or all are needed. */
  blockedOneOf: 'one of',
  blockedAllOf: 'all of',
  /** In the picture: a check whose name wasn't asked for. */
  blockedSomeCheck: 'a check',
  /** A box's third line, short: why it wasn't followed, no single item opens it, never reached, more besides. */
  blockedBoxNote(note: BlockedNote): string {
    switch (note) {
      case 'DEPTH':
        return 'the chain is deep enough here';
      case 'LOOP':
        return 'in the chain above already';
      case 'NO_LOGIC':
        return 'no logic for its slot';
      case 'SKIPPED':
        return 'another way is nearer';
      case 'TIME':
        return 'working it out took too long';
    }
  },
  blockedBoxUnclear: 'several ways, no single item',
  blockedBoxNever: 'never reached',
  blockedBoxMoreBesides: 'all of these and more besides',
  /**
   * Releasing the checks kept in the picture (since 0.24.17; since 0.24.18 in one cheat that checks locations): the
   * button with their count `n`, its label while they are released, the question before (`checks`: the first ones as
   * "slot · check", `blockedReleaseMore` after them; `support`: the session's support asks), its yes, and how it went:
   * all `n` released, or `n` not released with the server's `message` (the tracker refuses the whole cheat if one of
   * them can't be checked; the game server stopping on the way is said in the message).
   */
  blockedRelease(n: number): string {
    return n === 1 ? 'Release 1 check' : `Release ${n} checks`;
  },
  blockedReleasing: 'Releasing…',
  blockedReleaseConfirm(n: number, checks: string, support: boolean): string {
    return (n === 1 ? `Release 1 check: ${checks}. It counts` : `Release ${n} checks: ${checks}. Each counts`) +
      ' as checked, its item goes to whoever it belongs to; ' +
      (support ? 'your help as support' : 'a cheat') +
      ', logged with your name and shown in the live feed. Release ' +
      (n === 1 ? 'it' : 'them') +
      '?';
  },
  blockedReleaseMore(n: number): string {
    return `and ${n} more`;
  },
  blockedReleaseYes: 'Release',
  blockedReleased(n: number): string {
    return n === 1 ? 'Released: 1 check counts as checked.' : `Released: ${n} checks count as checked.`;
  },
  blockedReleaseRefused(n: number, message: string): string {
    return `Releasing ${n === 1 ? '1 check' : `${n} checks`} didn't go through: ${message}`;
  },
  /**
   * A lookup resolved fully (since 0.24.18): the tick and its tip, the line while the tracker works it out (`seconds`
   * it has been at it of at most `most`, as minutes and seconds), and in the text chain the line under a check the
   * chain comes to again (its chain stands where it came first).
   */
  blockedFull: 'resolve fully',
  blockedFullTip:
    'Follows every way to its end: no limit on how deep the chain goes, how many items a check names or how ' +
    "many places an item has. It can take up to 5 minutes, and the session's available checks aren't refreshed " +
    'meanwhile. It counts at the next lookup.',
  /** `ran`, `most`: how long it has run and may run at the most, as minutes and seconds ("1:20"). */
  blockedAskingFully(ran: string, most: string): string {
    return `Resolving it fully in the session's logic: ${ran} of at most ${most}…`;
  },
  blockedAgain: 'followed above',
  /**
   * The session's hosted Minecraft servers (Minecraft Dig): each one's state, start and stop, its log (Administrators).
   */
  minecraftSection: 'Minecraft',
  minecraftSectionSubtitle: "the Minecraft Dig slots' servers, reached through Randogeddon Bridge",
  /** `players`: who is on it, joined (empty: nobody). */
  minecraftState(status: MinecraftStatus, players: string): string {
    switch (status) {
      case 'asleep':
        return 'Asleep: it starts when a player joins through the bridge';
      case 'starting':
        return "Starting (about a minute; a player's join waits for it)";
      case 'running':
        return players === ''
          ? "Running, nobody on it: it sleeps after the game servers' idle time"
          : `Running: ${players} on it`;
      case 'crashed':
        return 'Ended on its own (see its log): it starts again when a player joins';
    }
  },
  minecraftNotHosted:
    "Not hosted here: the operator hasn't accepted Mojang's EULA (MINECRAFT_EULA) or hasn't set MINECRAFT_TOKEN",
  minecraftStart: 'Start',
  minecraftStop: 'Stop',
  /** A hosted slot whose server Randogeddon doesn't run: its Session-Managers run their own. */
  minecraftNotDirect: 'Not hosted here: its Session-Managers run its server themselves',
  /** Switched on by Administrators only, off by Session-Managers too. */
  minecraftHostHere: 'Host here',
  minecraftDontHost: "Don't host here",
  /** At creation: a hosted Minecraft Dig slot's server run here (Administrators only). */
  hostDirectly: 'its server here (through the bridge)',
  useSeed: 'Use a generated seed…',
  stepSeed: '1. The seed',
  seedChecking: 'Checking the seed…',
  seedFound(name: string, version: string, slots: number, files: number): string {
    return `Seed ${name}, generated with Archipelago ${version}: ${slots} slots, ${files} files for the players`;
  },
  seedNotes:
    'A seed generated elsewhere is used as it is: nothing is generated, and it has no locks. Its files for the ' +
    'players come from whoever generated it.',
  seedNoSpoiler: 'It brings no spoiler log, so the session has no spoiler page and no cheats that need one.',
  startWithSeed: 'Start with this seed',
  generationWorking: 'working',
  generationWorkingCpu(cpu: number): string {
    return `working · ${cpu} % CPU`;
  },
  generationWaitingTurn: 'waiting for its turn',
  generationQuiet(minutes: number): string {
    return `no response for ${minutes < 1 ? 'a minute' : `${minutes} min`}`;
  },
  cancelGeneration: 'Cancel',
  generationCancelled: 'The generation was cancelled; the ID is free again.',
  generationLog: "Generate.py's output, newest on top",
  downloadLog: 'Download the log',
  backToForm: 'Back to the form',
  generationStep(step: GenerationStep): string {
    switch (step) {
      case 'CHECK':
        return 'Check';
      case 'GENERATE':
        return 'Generate';
      case 'SET_UP':
        return 'Set up';
      case 'START':
        return 'Start';
    }
  },
  /** What the generation does now (its stage), for the bar while it runs. */
  generationStage(stage: GenerationStage): string {
    switch (stage) {
      case 'CHECKING':
        return 'Checking the YAMLs, players and locks…';
      case 'WAITING':
        return "Waiting for another session's generation to finish…";
      case 'STARTING':
        return 'Starting Archipelago…';
      case 'CREATING':
        return 'Creating the worlds…';
      case 'ITEMS':
        return 'Creating the items…';
      case 'RULES':
        return 'Working out the rules…';
      case 'PLANDO':
        return 'Placing the planned items…';
      case 'PREFILL':
        return "Placing the worlds' own items…";
      case 'FILLING':
        return 'Filling the items…';
      case 'BALANCING':
        return 'Balancing the progression…';
      case 'PREOUTPUT':
        return 'Getting ready to write…';
      case 'OUTPUT':
        return 'Writing the files…';
      case 'PLAYTHROUGH':
        return 'Working out the playthrough (in a big multiworld the longest part; Archipelago says nothing ' +
          'meanwhile)…';
      case 'ARCHIVE':
        return 'Packing the seed…';
      case 'DONE':
        return 'The seed is done…';
      case 'SAVING':
        return 'Setting up the slots, players and passwords…';
      case 'SERVER':
        return 'Starting the game server…';
    }
  },
  /** The slots that still need a player (or to be hosted) before generating. */
  slotsWithoutPlayer(slots: string): string {
    return `Every slot needs a player or must be hosted: ${slots}`;
  },
  addPlayer: 'Add a player…',
  addAnother: 'Add another…',
  inviting: 'Inviting…',
  inviteAddress(address: string): string {
    return `Invite ${address}`;
  },
  noAccountMatches: 'No account matches; type their e-mail address to invite them',
  /**
   * A slot's *Hosted* checkbox, what it means (its tip), the question before it clears the players, the slot's line.
   */
  hostedCheck: 'Hosted',
  hostedQuestion: 'Make this slot hosted? Its players are removed: its game runs as a server of its own.',
  /** A slot open to all of the session's players: its checkbox, its tip, what its row says instead of its players. */
  openCheck: 'Open to all',
  openTip:
    'Every player of the session plays it (its password for each). Hosted: every player gets it (its patch ' +
    "files, the bridge's tunnel), not its password.",
  openLine: 'Every player of the session plays it.',
  openHostedLine: "Every player of the session joins its game's server.",
  /** A hosted slot not open: the players named for it get it (its patch files, the bridge's tunnel). */
  hostedPlayersLine: "Only these players join its game's server (no password: they don't play it):",
  /** A running session's slots: who plays each, changed; taking someone off one asks once more. */
  slotSave: 'Save',
  slotLosesQuestion:
    'Someone loses this slot: it gets a new password, and whoever is connected to it is disconnected (its ' +
    'players connect again with the new one).',
  slotLosesYes: 'Yes, save',
  /** The heading before the slot's drop-down. */
  editSlot: 'Edit slot:',
  /** Making a running session's slot hosted, asked once more; no longer hosted, asked twice. */
  hostedOnQuestion:
    "Make this slot hosted? Its players no longer play it: they join its game's server, and it gets a new " +
    'password.',
  hostedOffQuestion(direct: boolean): string {
    return 'No longer hosted? Its players then play it themselves, with its password' +
      (direct ? ', and its Minecraft server here stops (its world stays).' : '.');
  },
  hostedOffSure: 'Sure? It is no longer hosted from now on.',
  yesNotHosted: 'Yes, not hosted',
  yesHosted: 'Yes, hosted',
  hostedLine: 'No players: the game runs as a server of its own, which they join with their games.',
  /** YAMLs whose games the release has no APWorld for (`files`: each with its games), then what to do. */
  missingApworlds(files: string, version: string): string {
    return `No slots yet for ${files}: Archipelago ${version} has no APWorld for their games. They appear once ` +
      'it does.';
  },
  uploadThem: 'Upload them under APWorlds.',
  askAdministrator: 'Ask an Administrator to upload them.',
  hostedTip:
    'A hosted slot: its game runs as a server of its own, which the players join with their games; nobody plays ' +
    'it from here. The Session-Managers see its connection, to set the server up; the players its patch files.',
  invitedName(name: string): string {
    return `${name} (invited)`;
  },
  sessionCreated: 'Session created; the game server is starting.',
  startLocked(slots: string): string {
    return `Start locked: ${slots}`;
  },
  done: 'Done',
  lockOpen: 'open',
  lockChance: 'random',
  lockLocked: 'locked',
  /** A picked file left out: larger than the `limit` (`8.0 MB`) the tracker takes for it, or unreadable. */
  fileTooLarge(file: string, limit: string): string {
    return `${file} wasn't added: it is larger than ${limit}.`;
  },
  fileUnreadable(file: string): string {
    return `${file} wasn't added: it couldn't be read (moved, deleted, or no permission to read it).`;
  },
  /** YAMLs picked that, with the ones chosen already, would be more than a new session's request may bring. */
  yamlsTooLarge(files: string, limit: string): string {
    return `${files} weren't added: together with the others the YAMLs would be larger than ${limit}, more than ` +
      'a session takes.';
  },
  /** The tracker no longer knows the generation the form waits for (it was restarted meanwhile). */
  generationLost:
    'The generation was lost: the tracker was restarted meanwhile and no longer knows it. Generate the session ' +
    'again.',
  /** The label of a chip's ×: a YAML's, a player's. */
  removeItem(name: string): string {
    return `Remove ${name}`;
  },
};

export type SessionAdminTexts = typeof englishSessionAdmin;

export const germanSessionAdmin: SessionAdminTexts = {
  stateAndControl: 'Zustand und Steuerung',
  deleted: 'Gelöscht.',
  deployedWithCli: 'mit der CLI bereitgestellt',
  created(date: string): string {
    return `erstellt ${date}`;
  },
  pointHints(cost: number): string {
    return `Punkte-Hinweise (${cost} %)`;
  },
  ownHints(count: number): string {
    return `eigene Hinweise (${count} gleichzeitig)`;
  },
  automaticHints: 'automatische Hinweise',
  releaseMode(mode: string): string {
    return `Release ${mode}`;
  },
  sessionsRunning(running: number, inUse: number, capacity: number): string {
    return `${running} ` +
      (running === 1 ? 'Session läuft' : 'Sessions laufen') +
      ' · ' +
      (capacity === 0 ? `${inUse} Spielserver belegt (ohne Grenze)` : `${inUse} von ${capacity} Spielservern belegt`) +
      ' (eine schlafende oder beendete Session belegt keinen)';
  },
  server(status: GameServerStatus): string {
    switch (status) {
      case 'running':
        return 'Server läuft';
      case 'starting':
        return 'Server startet';
      case 'crashed':
        return 'Server abgestürzt';
      case 'failed':
        return 'Server aufgegeben';
      case 'idle':
        return 'Server schläft';
      case 'stopped':
      default:
        return 'Server gestoppt';
      case 'no_seed':
        return 'kein Seed';
    }
  },
  serverSaveUnreadable: 'Server gestoppt (Spielstand nicht lesbar)',
  autoDeletionDisabled: 'automatisches Löschen aus',
  deletedAutomaticallyOn(date: string): string {
    return `wird am ${date} automatisch gelöscht`;
  },
  patchFiles: 'Patch-Dateien',
  patchFilesSubtitle(files: number): string {
    return `${files} ${files === 1 ? 'Datei' : 'Dateien'} aus dem Seed`;
  },
  noPatchFiles: 'Der Seed bringt keine Dateien zum Herunterladen mit.',
  filesTip: 'Spieler laden ihre eigenen unter Deine Verbindung herunter; hier stehen die aller Slots.',
  slotNumber(n: number): string {
    return `Slot ${n}`;
  },
  noneRunning: 'keine von dir',
  nothingRunning: 'Gerade läuft keine Session, die du verwaltest oder unterstützt.',
  pickOne: 'eine wählen…',
  newSession: 'Neue Session',
  pastSessions: 'Vergangene Sessions',
  pastSubtitle: 'werden automatisch gelöscht, sofern das Löschen nicht ausgeschaltet wurde',
  noneYet: 'Noch keine.',
  finishedOn(date: string, by: string | null): string {
    return `beendet ${date}${by !== null ? ` von ${by}` : ''}`;
  },
  reopen: 'Wieder öffnen',
  enableAutoDeletion: 'Automatisch löschen an',
  disableAutoDeletion: 'Automatisch löschen aus',
  keepRunning: 'Ohne Spieler weiterlaufen',
  keepRunningTip:
    'Ihr Spielserver schläft nicht ein, wenn niemand spielt (sonst stoppt er nach der unter Benutzer ' +
    'eingestellten Zeit und startet wieder, sobald sich jemand verbindet). Für ein Spiel, das sich nur ab und ' +
    'zu verbindet.',
  delete: 'Löschen',
  confirmDeleteFinished: 'Endgültig löschen? Ihr Seed, Spielstand und Verlauf werden entfernt; die Konten bleiben.',
  confirmDeleteKept:
    'Löschen? Weil ihr automatisches Löschen aus ist, bleiben ihr Seed und Spielstand auf dem Server; ihr Verlauf ' +
    'wird entfernt. Die Konten bleiben.',
  yesDelete: 'Ja, löschen',
  confirmEnable: 'Automatisches Löschen wieder einschalten? Die Zeit zählt ab jetzt.',
  confirmDisable: 'Automatisches Löschen ausschalten? Sie bleibt, bis sie von Hand gelöscht wird.',
  yesEnable: 'Ja, einschalten',
  yesDisable: 'Ja, ausschalten',
  createdLabel: 'Erstellt',
  finishedLabel: 'Beendet',
  finishedValue(date: string | null, by: string | null): string {
    return `${date ?? 'noch nicht'}${by !== null ? ` von ${by}` : ', als jeder Slot fertig war'}`;
  },
  reopenLabel: 'Wieder öffnen',
  reopenNotPossible: 'nicht möglich, sie war komplett',
  reopenPossibleUntil(date: string): string {
    return `möglich bis ${date}`;
  },
  reopenNoLonger: 'nicht mehr möglich',
  deletionLabel: 'Löschung',
  notAutomatic: 'nicht automatisch',
  playersHeading: 'SPIELER',
  nobodyWasNamed: 'Für die Slots war niemand eingetragen.',
  taken: 'Vergeben',
  newSessionSubtitle(capacity: number): string {
    return capacity === 0
      ? 'so viele laufen gleichzeitig, wie gestartet werden'
      : `bis zu ${capacity} Spielserver laufen gleichzeitig`;
  },
  everyServerInUse: 'Alle Spielserver sind belegt: Beende oder stoppe zuerst eine Session.',
  atLimit: 'Du hast so viele eigene laufende Sessions, wie du darfst: Beende zuerst eine.',
  mayCreate(n: number): string {
    return `Du darfst noch ${n} ${n === 1 ? 'laufende Session' : 'laufende Sessions'} erstellen.`;
  },
  sessionId: 'Session-ID',
  finishedSentence(complete: boolean, date: string): string {
    return `${complete ? 'Beendet' : 'Pausiert'} ${date}.`;
  },
  completedNoReopen: 'Sie war komplett und kann deshalb nicht wieder geöffnet werden.',
  reopenUntilSentence(date: string): string {
    return `Sie kann bis ${date} wieder geöffnet werden.`;
  },
  pausedTooLong: 'Sie wurde vor mehr als 14 Tagen pausiert und kann nicht mehr geöffnet werden.',
  onceNewer(deletion: string): string {
    return `Sobald es eine neuere Session gibt: ${deletion}.`;
  },
  endsByItselfAt(time: string): string {
    return `Alle Slots sind fertig: Sie endet um ${time} von selbst.`;
  },
  confirmEnd: 'Beenden? Der Spielserver stoppt endgültig; eine komplette Session kann nicht wieder geöffnet werden.',
  confirmPause: 'Pausieren? Der Spielserver stoppt; sie kann innerhalb von 14 Tagen wieder geöffnet werden.',
  yesEnd: 'Ja, beenden',
  yesPause: 'Ja, pausieren',
  confirmSpoiler: 'Ein voller Spoiler: wo jedes Item der laufenden Session liegt. Anzeigen?',
  showIt: 'Anzeigen',
  confirmDeleteRunning:
    'Endgültig löschen? Der Spielserver stoppt; ihr Seed, Spielstand und Verlauf werden entfernt; die Konten ' +
    'bleiben.',
  endSession: 'Session beenden',
  pauseSession: 'Session pausieren',
  deleteSession: 'Session löschen',
  dashboard: 'Dashboard',
  spoilerLog: 'Spoiler-Log…',
  stepYamls: '1. Die YAMLs, eine pro Slot',
  addYamls: 'YAMLs hinzufügen…',
  clearAll: 'Alle entfernen',
  removeAll(n: number): string {
    return `Alle ${n} YAMLs entfernen? Die bisher gewählten Spieler und Sperren gehen mit.`;
  },
  removeFile(file: string): string {
    return `${file} entfernen?`;
  },
  notAdded(problem: string): string {
    return `Nicht hinzugefügt: ${problem}`;
  },
  stepPlayers: '2. Wer spielt welchen Slot',
  playersHint:
    'Ein Slot pro YAML. Ein Slot kann mehrere Spieler haben (sie spielen ihn zusammen). Wer noch kein Konto ' +
    'hat, wird per E-Mail eingeladen.',
  locks: 'Sperren verwenden',
  startOpen: 'Mindestens offen am Start',
  openOf(open: number, n: number): string {
    return `${open} von ${n} Slots`;
  },
  openByChance: 'Diese Zahl zufällig wählen',
  locksBalancing: 'Progression Balancing der Sperren',
  locksAccessibility: 'Erreichbarkeit der Sperren',
  syncLockNone: 'Keine SyncLock',
  syncLockName(n: number): string {
    return `SyncLock ${n}`;
  },
  syncLockAlone(n: number): string {
    return `SyncLock ${n} hat nur einen Slot: gib ihr einen zweiten oder nimm sie heraus.`;
  },
  keysLeast: 'Schlüssel je gesperrtem Slot, mindestens',
  keysMost: 'höchstens',
  keysDefault: 'Schlüssel: wie oben',
  keysOfSlot: 'Schlüssel',
  stepOptions: '3. Optionen',
  hintMode: 'Hinweise',
  hintModes: { points: 'Für Punkte', picks: 'Selbst aussuchen', none: 'Keine' },
  hintPicks: 'Hinweise gleichzeitig',
  hintPicksNeedSpoiler:
    'Hinweise selbst auszusuchen braucht den Spoiler-Log, und diese Session hat keinen: Wähle eine andere Art.',
  automaticHintsCheck: 'Automatische Hinweise',
  keysEarly: 'Schlüssel früh',
  cheatHints: 'Cheat-Hinweise',
  plando: 'Plando',
  generation: 'Generierung',
  plandoModule(module: PlandoModule): string {
    switch (module) {
      case 'bosses':
        return 'Bosse';
      case 'connections':
        return 'Verbindungen';
      case 'texts':
        return 'Texte';
      case 'items':
        return 'Items';
    }
  },
  skipBalancing: 'Ohne Progression-Balancing',
  raceMode: 'Race-Modus',
  hintCost: 'Hinweiskosten %',
  pointsPerCheck: 'Punkte pro Check',
  release: 'Release',
  collect: 'Collect',
  remaining: 'Remaining',
  archipelago: 'Archipelago',
  archipelagoVersion(version: string): string {
    return `Archipelago ${version}`;
  },
  gameVersions: 'APWorld-Versionen',
  newestVersion(version: string | null): string {
    return version === null ? 'neueste' : `${version} (neueste)`;
  },
  releaseAndCollect: 'Release und Collect',
  summarySlots(n: number): string {
    return n === 1 ? '1 Slot' : `${n} Slots`;
  },
  summaryNoLocks: 'ohne Sperren',
  summaryLocks: 'mit Sperren',
  summaryLocksOpen(open: string): string {
    return `Sperren, am Start mindestens ${open} offen`;
  },
  summaryHintCost(cost: number, points: number): string {
    return `${cost} % pro Hinweis, ${points} ${points === 1 ? 'Punkt' : 'Punkte'} pro Check`;
  },
  summaryHintPicks(n: number): string {
    return `${n} gleichzeitig`;
  },
  summaryNoPlando: 'kein Plando',
  summaryOlder(n: number): string {
    return n === 1 ? '1 älteres APWorld' : `${n} ältere APWorlds`;
  },
  generating: 'Wird generiert…',
  generateAndStart: 'Generieren und starten',
  generatesSeed: 'Archipelago generiert den Seed; das kann eine Minute dauern.',
  generatesInBackground:
    'Es geht ohne diese Seite weiter: Du kannst sie schließen und findest es hier wieder, bis es fertig ist.',
  generationTime(time: string): string {
    return `läuft seit ${time}`;
  },
  spoilerSection: 'Spoiler-Log',
  spoilerSectionSubtitle: 'im Hintergrund vervollständigt, nach dem Seed',
  spoilerLevel(level: number): string {
    switch (level) {
      case 1:
        return 'Stufe 1 von 3: das Spoiler-Log des Seeds, ohne Lösungsweg';
      case 2:
        return 'Stufe 2 von 3: mit Lösungsweg (sein Tab im Spoiler-Log, die nächste Kopie eines Hinweises)';
      default:
        return `Stufe ${level} von 3: vollständig`;
    }
  },
  spoilerWorking(level: number): string {
    return level === 2 ? 'berechnet den Lösungsweg (Stufe 2)' : `berechnet die Wege zu jedem Item (Stufe ${level})`;
  },
  spoilerWaiting: 'wartet, bis es dran ist (die Generierung einer neuen Session geht vor)',
  spoilerPaused: 'pausiert: Die Generierung einer neuen Session geht vor; danach geht es dort weiter, wo es war',
  spoilerStopped(level: number, why: string): string {
    return `Bleibt auf Stufe ${level}: ${why}`;
  },
  spoilerRetry: 'Erneut versuchen',
  logicSection: 'Logik',
  logicSectionSubtitle: 'zählt die verfügbaren Checks jedes Slots',
  logicState(status: LogicStatus, problem: string | null): string {
    switch (status) {
      case 'starting':
        return 'Wird aufgebaut: Die Welten des Seeds werden bis vor dem Verteilen neu generiert (Sekunden, bei ' +
          'einem großen Seed eine Minute)';
      case 'running':
        return 'Läuft: Sie zählt, was jeder Slot jetzt checken kann, sobald sich seine Items oder Checks ändern';
      case 'stopped':
        return 'Läuft nicht: Sie startet mit dem Spielserver und bleibt noch einmal so lange, nachdem er schläft';
      case 'failed':
        return `Konnte nicht aufgebaut werden: ${problem ?? 'siehe ihr Log'}`;
    }
  },
  logicRebuild: 'Neu aufbauen',
  logicMismatches(n: number): string {
    return (
        n === 1
          ? 'Die verfügbaren Checks und die Karte von 1 Slot können falsch sein: Seine Logik konnte nicht '
          : `Die verfügbaren Checks und die Karten von ${n} Slots können falsch sein: Ihre Logik konnte nicht `
      ) +
      'genau so nachgebaut werden, wie der Seed erstellt wurde. Sie werden mit einer Warnung gezeigt. ' +
      'Warum, wie die Logik sagt:';
  },
  blockedSection: 'Blockierter Check',
  blockedSectionSubtitle: 'worauf ein Check wartet, der jetzt nicht erreichbar ist, über die Slots hinweg',
  blockedTip:
    'Wähle einen Slot und einen seiner offenen Checks: Die Logik der Session sagt, auf welche Items er wartet, ' +
    'in welchen Slots sie liegen und worauf diese wiederum warten, bis zu etwas, das ein Slot jetzt tun kann. ' +
    'Mit Item wählst du stattdessen eines der Items des Slots: Sie sagt, wo seine noch kommenden Exemplare ' +
    'liegen und was diese Checks blockiert. Jeder Check wird einmal ermittelt: Kommt die Kette wieder zu ihm, ' +
    'wird er dort verfolgt, wo er zuerst kam. Du bekommst den kürzesten Weg; alle Wege zeigen ergänzt die ' +
    'übrigen bis zu einer gewissen Tiefe, und vollständig auflösen verfolgt sie alle bis zu ihrem Ende. Sie ' +
    'antwortet nur, solange die Logik läuft (solange der Spielserver wach ist). Nichts davon kommt in den ' +
    'Live-Feed; das Log des Trackers hält fest, wer was nachgesehen hat.',
  blockedSlot: 'Slot',
  blockedCheck: 'Check',
  blockedPickSlotFirst: 'Wähle zuerst einen Slot',
  blockedNoChecks: 'Keine offenen Checks',
  blockedWithNames: 'mit den Namen der Checks',
  blockedWithNamesTip: 'Nennt den Check, an dem jedes Item liegt, nicht nur seinen Slot: Das verrät mehr vom Seed.',
  blockedAsk: 'Was blockiert ihn?',
  blockedConfirm: 'Das verrät, wo Items der laufenden Session liegen. Anzeigen?',
  blockedAsking: 'Die Logik der Session wird gefragt: Eine Antwort kann bis zu einer halben Minute dauern…',
  blockedStop: 'Stoppen',
  blockedNotRunning: 'Die Logik der Session läuft nicht: Sie läuft, solange der Spielserver wach ist.',
  blockedState(state: BlockedState): string {
    switch (state) {
      case 'CHECKED':
        return 'schon gecheckt';
      case 'REACHABLE':
        return 'jetzt erreichbar';
      case 'BLOCKED':
        return 'nicht erreichbar';
      case 'UNKNOWN':
        return 'nicht ermittelt';
    }
  },
  blockedNeeds(further: boolean): string {
    return further ? 'dieser Check braucht' : 'braucht';
  },
  blockedLiesIn: 'liegt in',
  blockedCopies(n: number): string {
    switch (n) {
      case 0:
        return 'wo es liegt, ist nicht bekannt';
      case 1:
        return '1 Exemplar kommt noch:';
      default:
        return `${n} Exemplare kommen noch:`;
    }
  },
  blockedHeading(by: BlockedBy, enough: boolean, further: boolean): string {
    const words = by === 'ANY'
      ? 'braucht eins davon (eins genügt)'
      : by === 'ALL'
      ? enough ? 'braucht alle davon' : 'braucht alle davon und noch mehr'
      : by === 'UNCLEAR'
      ? 'lässt sich auf mehreren Wegen öffnen, keiner davon mit nur einem Item'
      : 'wird nie erreicht, auch nicht mit allen Items, die noch kommen';
    return further ? `dieser Check ${words}` : words;
  },
  blockedReachable(slot: string): string {
    return `${slot} kann ihn jetzt erreichen`;
  },
  blockedNotFollowed(note: BlockedNote): string {
    switch (note) {
      case 'DEPTH':
        return 'nicht weiter verfolgt: Die Kette ist hier tief genug';
      case 'LOOP':
        return 'nicht verfolgt: Er steht schon weiter oben in der Kette, die Items warten aufeinander';
      case 'NO_LOGIC':
        return 'nicht verfolgt: Die Logik hat für seinen Slot keine Antwort';
      case 'SKIPPED':
        return 'nicht verfolgt: Ein anderer Weg ist kürzer';
      case 'TIME':
        return 'nicht verfolgt: Das Ermitteln hat zu lange gedauert';
    }
  },
  blockedMore(n: number): string {
    return `+ ${n} weitere`;
  },
  blockedOtherItems(n: number): string {
    return n === 1 ? '+ 1 weiteres Item würde es auch tun' : `+ ${n} weitere Items würden es auch tun`;
  },
  blockedMorePlaces(n: number): string {
    return n === 1 ? '+ 1 weiterer Ort' : `+ ${n} weitere Orte`;
  },
  blockedEveryWay: 'alle Wege zeigen',
  blockedEveryWayTip:
    'Jedes Item, das es auch täte, und jeder Ort, an dem es liegt, nicht nur der kürzeste Weg: der ganze Baum. ' +
    'Er kann lang werden, und ihn zu ermitteln dauert länger.',
  blockedCut: 'Die Kette geht weiter: Der Rest wird nicht gezeigt.',
  blockedAway(check: string, items: number, exact: boolean): string {
    return `${check} ist ${exact ? '' : 'etwa '}${items} ${items === 1 ? 'Item' : 'Items'} entfernt.`;
  },
  blockedNoWay(check: string): string {
    return `Ein Weg zu ${check} lässt sich jetzt nicht sagen.`;
  },
  blockedReachableNow(check: string, slot: string): string {
    return `${slot} kann ${check} jetzt erreichen.`;
  },
  blockedCheckedAlready(check: string): string {
    return `${check} ist schon gecheckt.`;
  },
  blockedNext(slots: string, several: boolean): string {
    return several ? `Die nächsten Schritte liegen bei ${slots}.` : `Der nächste Schritt liegt bei ${slots}.`;
  },
  blockedNothingNow: 'Jetzt lässt sich nichts dafür tun.',
  blockedAnd: 'und',
  blockedItem: 'Item',
  blockedPickItem: 'Items des Slots durchsuchen',
  blockedNoItems: 'Keine Items',
  blockedAskItem: 'Wo hängt es fest?',
  blockedItemCopies(n: number): string {
    return n === 1 ? '1 Exemplar kommt noch' : `${n} Exemplare kommen noch`;
  },
  blockedItemAllFound: 'alle Exemplare schon gefunden',
  blockedItemNotInSeed: 'in diesem Seed nicht für diesen Slot',
  blockedItemAway(item: string, items: number, exact: boolean): string {
    return items === 0
      ? `Ein Exemplar von ${item} lässt sich jetzt einsammeln.`
      : `${item} ist ${exact ? '' : 'etwa '}${items} ${items === 1 ? 'Item' : 'Items'} entfernt.`;
  },
  blockedItemNotPlaced(item: string, slot: string): string {
    return `${item} kommt in diesem Seed für ${slot} nicht vor.`;
  },
  blockedItemFoundAll(item: string, slot: string): string {
    return `Alle Exemplare von ${item} für ${slot} sind schon gefunden.`;
  },
  blockedPicture: 'Bild',
  blockedText: 'Text',
  blockedPictureTip:
    'Jeder Schritt der Kette ist eine Spalte; die Checks eines Slots stehen zusammen in seinem Kasten, die ' +
    'Items zwischen den Spalten. Jeder Check steht einmal im Bild: Liegen mehrere Items an ihm, enden alle ihre ' +
    'Linien bei ihm (viele solche Linien sind blass, bis ihr Weg gezeigt wird). Grün: Ein Slot kann ' +
    'ihn jetzt erreichen. Der Zeiger auf einem Check oder Item zeigt seinen ' +
    'Weg; ein Klick hält ihn fest, ein Klick auf einen anderen zeigt stattdessen diesen, mit Strg (oder ' +
    'Command) fügt ein Klick ihn hinzu oder nimmt ihn heraus, ein Klick ins Leere lässt los. Die festgehaltenen ' +
    'Checks lassen sich mit dem Knopf daneben freigeben: Jeder wird mit dem Cheat gecheckt, der einen Ort ' +
    'checkt. Ziehen verschiebt das Bild, das Mausrad zoomt.',
  blockedFit: 'Ganzes Bild zeigen',
  blockedOneOf: 'eins davon',
  blockedAllOf: 'alle davon',
  blockedSomeCheck: 'ein Check',
  blockedBoxNote(note: BlockedNote): string {
    switch (note) {
      case 'DEPTH':
        return 'die Kette ist hier tief genug';
      case 'LOOP':
        return 'steht schon weiter oben';
      case 'NO_LOGIC':
        return 'keine Logik für seinen Slot';
      case 'SKIPPED':
        return 'ein anderer Weg ist kürzer';
      case 'TIME':
        return 'das Ermitteln dauerte zu lange';
    }
  },
  blockedBoxUnclear: 'mehrere Wege, keins allein',
  blockedBoxNever: 'wird nie erreicht',
  blockedBoxMoreBesides: 'alle davon und noch mehr',
  blockedRelease(n: number): string {
    return n === 1 ? '1 Check freigeben' : `${n} Checks freigeben`;
  },
  blockedReleasing: 'Wird freigegeben…',
  blockedReleaseConfirm(n: number, checks: string, support: boolean): string {
    return (n === 1 ? `1 Check freigeben: ${checks}. Er gilt` : `${n} Checks freigeben: ${checks}. Jeder gilt`) +
      ' als gecheckt, sein Item geht an den, dem es gehört; ' +
      (support ? 'deine Hilfe als Support' : 'ein Cheat') +
      ', mit deinem Namen protokolliert und im Live-Feed gezeigt. Freigeben?';
  },
  blockedReleaseMore(n: number): string {
    return `und ${n} weitere`;
  },
  blockedReleaseYes: 'Freigeben',
  blockedReleased(n: number): string {
    return n === 1 ? 'Freigegeben: 1 Check gilt als gecheckt.' : `Freigegeben: ${n} Checks gelten als gecheckt.`;
  },
  blockedReleaseRefused(n: number, message: string): string {
    return `${n === 1 ? '1 Check freizugeben' : `${n} Checks freizugeben`} ging nicht: ${message}`;
  },
  blockedFull: 'vollständig auflösen',
  blockedFullTip:
    'Verfolgt jeden Weg bis zu seinem Ende: keine Grenze, wie tief die Kette geht, wie viele Items ein Check ' +
    'nennt oder an wie vielen Orten ein Item liegt. Das kann bis zu 5 Minuten dauern, und die verfügbaren ' +
    'Checks der Session werden solange nicht aufgefrischt. Es gilt beim nächsten Nachsehen.',
  blockedAskingFully(ran: string, most: string): string {
    return `Die Logik der Session löst es vollständig auf: ${ran} von höchstens ${most}…`;
  },
  blockedAgain: 'weiter oben verfolgt',
  minecraftSection: 'Minecraft',
  minecraftSectionSubtitle: 'die Server der Minecraft-Dig-Slots, erreichbar über Randogeddon Bridge',
  minecraftState(status: MinecraftStatus, players: string): string {
    switch (status) {
      case 'asleep':
        return 'Schläft: Er startet, wenn jemand über die Bridge beitritt';
      case 'starting':
        return 'Startet (etwa eine Minute; ein Beitritt wartet darauf)';
      case 'running':
        return players === ''
          ? 'Läuft, niemand darauf: Er schläft nach der Leerlaufzeit der Spielserver'
          : `Läuft: ${players} darauf`;
      case 'crashed':
        return 'Von selbst beendet (siehe sein Log): Er startet wieder, wenn jemand beitritt';
    }
  },
  minecraftNotHosted:
    'Hier nicht gehostet: Der Betreiber hat Mojangs EULA nicht akzeptiert (MINECRAFT_EULA) oder MINECRAFT_TOKEN ' +
    'nicht gesetzt',
  minecraftStart: 'Starten',
  minecraftStop: 'Stoppen',
  minecraftNotDirect: 'Nicht hier gehostet: Seine Session-Manager betreiben den Server selbst',
  minecraftHostHere: 'Hier hosten',
  minecraftDontHost: 'Nicht hier hosten',
  hostDirectly: 'sein Server hier (über die Bridge)',
  useSeed: 'Generierten Seed verwenden…',
  stepSeed: '1. Der Seed',
  seedChecking: 'Seed wird geprüft…',
  seedFound(name: string, version: string, slots: number, files: number): string {
    return `Seed ${name}, generiert mit Archipelago ${version}: ${slots} Slots, ${files} Dateien für die Spieler`;
  },
  seedNotes:
    'Ein woanders generierter Seed wird so verwendet, wie er ist: nichts wird generiert, und er hat keine ' +
    'Sperren. Seine Dateien für die Spieler stammen von dem, der ihn generiert hat.',
  seedNoSpoiler:
    'Er bringt kein Spoiler-Log mit, die Session hat also keine Spoiler-Seite und keine Cheats, die eins ' +
    'brauchen.',
  startWithSeed: 'Mit diesem Seed starten',
  generationWorking: 'arbeitet',
  generationWorkingCpu(cpu: number): string {
    return `arbeitet · ${cpu} % CPU`;
  },
  generationWaitingTurn: 'wartet, bis es dran ist',
  generationQuiet(minutes: number): string {
    return `keine Reaktion seit ${minutes < 1 ? 'einer Minute' : `${minutes} min`}`;
  },
  cancelGeneration: 'Abbrechen',
  generationCancelled: 'Die Generierung wurde abgebrochen; die ID ist wieder frei.',
  generationLog: 'Ausgabe von Generate.py, neueste oben',
  downloadLog: 'Log herunterladen',
  backToForm: 'Zurück zum Formular',
  generationStep(step: GenerationStep): string {
    switch (step) {
      case 'CHECK':
        return 'Prüfen';
      case 'GENERATE':
        return 'Generieren';
      case 'SET_UP':
        return 'Einrichten';
      case 'START':
        return 'Starten';
    }
  },
  generationStage(stage: GenerationStage): string {
    switch (stage) {
      case 'CHECKING':
        return 'Prüft YAMLs, Spieler und Sperren…';
      case 'WAITING':
        return 'Wartet, bis die Generierung einer anderen Session fertig ist…';
      case 'STARTING':
        return 'Startet Archipelago…';
      case 'CREATING':
        return 'Erstellt die Welten…';
      case 'ITEMS':
        return 'Erstellt die Items…';
      case 'RULES':
        return 'Berechnet die Regeln…';
      case 'PLANDO':
        return 'Platziert die geplanten Items…';
      case 'PREFILL':
        return 'Platziert die eigenen Items der Welten…';
      case 'FILLING':
        return 'Verteilt die Items…';
      case 'BALANCING':
        return 'Balanciert die Progression…';
      case 'PREOUTPUT':
        return 'Bereitet das Schreiben vor…';
      case 'OUTPUT':
        return 'Schreibt die Dateien…';
      case 'PLAYTHROUGH':
        return 'Berechnet den Lösungsweg (in einer großen Multiworld der längste Teil; Archipelago meldet ' +
          'währenddessen nichts)…';
      case 'ARCHIVE':
        return 'Packt den Seed…';
      case 'DONE':
        return 'Der Seed ist fertig…';
      case 'SAVING':
        return 'Richtet Slots, Spieler und Passwörter ein…';
      case 'SERVER':
        return 'Startet den Spielserver…';
    }
  },
  slotsWithoutPlayer(slots: string): string {
    return `Jeder Slot braucht einen Spieler oder muss gehostet sein: ${slots}`;
  },
  addPlayer: 'Spieler hinzufügen…',
  addAnother: 'Weiteren hinzufügen…',
  inviting: 'Wird eingeladen…',
  inviteAddress(address: string): string {
    return `${address} einladen`;
  },
  noAccountMatches: 'Kein Konto passt; gib die E-Mail-Adresse ein, um die Person einzuladen',
  hostedCheck: 'Gehostet',
  hostedQuestion: 'Diesen Slot hosten? Seine Spieler werden entfernt: Sein Spiel läuft als eigener Server.',
  openCheck: 'Für alle',
  openTip:
    'Jeder Spieler der Session spielt ihn (mit seinem Passwort). Gehostet: Jeder Spieler bekommt ihn (seine ' +
    'Patch-Dateien, den Tunnel der Bridge), nicht sein Passwort.',
  openLine: 'Jeder Spieler der Session spielt ihn.',
  openHostedLine: 'Jeder Spieler der Session tritt dem Server seines Spiels bei.',
  hostedPlayersLine: 'Nur diese Spieler treten dem Server seines Spiels bei (ohne Passwort: Sie spielen ihn nicht):',
  slotSave: 'Speichern',
  slotLosesQuestion:
    'Jemand verliert diesen Slot: Er bekommt ein neues Passwort, und wer mit ihm verbunden ist, wird getrennt ' +
    '(seine Spieler verbinden sich mit dem neuen wieder).',
  slotLosesYes: 'Ja, speichern',
  editSlot: 'Slot bearbeiten:',
  hostedOnQuestion:
    'Diesen Slot hosten? Seine Spieler spielen ihn dann nicht mehr: Sie treten dem Server seines Spiels bei, ' +
    'und er bekommt ein neues Passwort.',
  hostedOffQuestion(direct: boolean): string {
    return 'Nicht mehr hosten? Seine Spieler spielen ihn dann selbst, mit seinem Passwort' +
      (direct ? ', und sein Minecraft-Server hier stoppt (seine Welt bleibt).' : '.');
  },
  hostedOffSure: 'Sicher? Er ist ab jetzt nicht mehr gehostet.',
  yesNotHosted: 'Ja, nicht gehostet',
  yesHosted: 'Ja, hosten',
  hostedLine: 'Keine Spieler: Das Spiel läuft als eigener Server, dem sie mit ihren Spielen beitreten.',
  missingApworlds(files: string, version: string): string {
    return `Noch keine Slots für ${files}: Archipelago ${version} hat keine APWorld für ihre Spiele. Sie ` +
      'erscheinen, sobald es eine gibt.';
  },
  uploadThem: 'Lade sie unter APWorlds hoch.',
  askAdministrator: 'Bitte einen Administrator, sie hochzuladen.',
  hostedTip:
    'Ein gehosteter Slot: Sein Spiel läuft als eigener Server, dem die Spieler mit ihren Spielen beitreten; von ' +
    'hier spielt ihn niemand. Die Session-Manager sehen seine Verbindung, um den Server einzurichten; die ' +
    'Spieler seine Patch-Dateien.',
  invitedName(name: string): string {
    return `${name} (eingeladen)`;
  },
  sessionCreated: 'Session erstellt; der Spielserver startet.',
  startLocked(slots: string): string {
    return `Gesperrt am Start: ${slots}`;
  },
  done: 'Fertig',
  lockOpen: 'offen',
  lockChance: 'zufällig',
  lockLocked: 'gesperrt',
  fileTooLarge(file: string, limit: string): string {
    return `${file} wurde nicht hinzugefügt: Die Datei ist größer als ${limit}.`;
  },
  fileUnreadable(file: string): string {
    return `${file} wurde nicht hinzugefügt: Die Datei konnte nicht gelesen werden (verschoben, gelöscht oder ` +
      'ohne Leserecht).';
  },
  yamlsTooLarge(files: string, limit: string): string {
    return `${files} wurden nicht hinzugefügt: Zusammen mit den anderen wären die YAMLs größer als ${limit}, ` +
      'mehr als eine Session annimmt.';
  },
  generationLost:
    'Die Generierung ging verloren: Der Tracker wurde inzwischen neu gestartet und kennt sie nicht mehr. ' +
    'Generiere die Session noch einmal.',
  removeItem(name: string): string {
    return `${name} entfernen`;
  },
};
