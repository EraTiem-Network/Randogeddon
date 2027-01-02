// A session's dashboard, its live feed and its finish banner
import type { LogicStatus, PlayerStatus } from '../codes.ts';

/** A session's dashboard: the overview tiles, the players and their slots, the hints. */
export const englishDashboard = {
  /** A Session-Manager of the session can't act for it at the moment. */
  managerUnavailable:
    'A Session-Manager of this session is unavailable right now. For help with managing it, contact an ' +
    'Administrator.',
  serverAsleep:
    'The game server sleeps: nobody has played for a while. It starts by itself as soon as a player connects.',
  // The overview
  overview: 'Overview',
  finished: 'Finished',
  slotsFinished: 'slots done',
  slots: 'Slots',
  everyoneOnline: 'online now',
  items: 'Items',
  itemsOf(progression: string, traps: string): string {
    return `${progression} progression · ${traps} traps`;
  },
  links: 'Links',
  linksOf(deaths: string, traps: string): string {
    return `${deaths} deaths · ${traps} traps`;
  },
  /** The tooltips of the Overview's pills (an icon and a number each): best one word. */
  tipTraps: 'Traps',
  tipDeaths: 'Deaths',
  /** The game server's state in the Session tile, and how long it ran for this seed. */
  serverOn: 'Running',
  serverOff: 'Stopped',
  tipUptime: 'Uptime',
  tipOpen: 'Open',
  unlocked: 'Unlocked',
  slotsOpened: 'slots opened',
  hints: 'Hints',
  notFoundYet(n: number): string {
    return `${n} not found yet`;
  },
  playTime: 'Play time',
  allSlotsTogether: 'all slots together',
  session: 'Session',
  /** Below the session's age: the game server's running time. */
  serverTime(duration: string, running: boolean): string {
    return running ? `game server running · ${duration}` : `game server ran ${duration}`;
  },
  madeOn(date: string): string {
    return `made on ${date}`;
  },
  // The players
  players: 'Players',
  playersSubtitle(players: number, slots: number): string {
    return `${players} ${players === 1 ? 'player' : 'players'} · ${slots} ${slots === 1 ? 'slot' : 'slots'}`;
  },
  sortPlayer: 'Sort: player',
  sortSlot: 'Sort: slot',
  sortProgress: 'Sort: player progress',
  sortSlotProgress: 'Sort: slot progress',
  sortActivity: 'Sort: last activity',
  pinMe: 'Show me first',
  unpinMe: 'Stop showing me first',
  waitingForServer: 'Waiting for the server…',
  deleted(name: string): string {
    return `${name} (deleted)`;
  },
  account(id: string, deleted: boolean): string {
    return `Account ${id}${deleted ? ' (deleted)' : ''}`;
  },
  connections(n: number): string {
    return `${n} connections`;
  },
  /**
   * The tooltips of the players' pills (an icon and a number each): a person's slots done of all, locked, finishable,
   * play time; items received and sent, all and progression; the checks available now; deaths and traps it passed on (DeathLink,
   * TrapLink).
   */
  tipDone: 'Done',
  tipLocked: 'Locked',
  tipFinishable: 'Finishable',
  tipPlayed: 'Played',
  tipReceived: 'Received',
  tipProgressionReceived: 'Progression received',
  tipSent: 'Sent',
  tipProgressionSent: 'Progression sent',
  status(status: PlayerStatus): string {
    switch (status) {
      case 'not_started':
        return 'not started';
      case 'idle':
        return 'idle';
      case 'locked':
        return 'locked';
      case 'online':
        return 'online';
      case 'goal':
        return 'goal';
      case 'released':
        return 'released';
      case 'complete':
        return 'complete';
    }
  },
  lastCheck(ago: string): string {
    return `last check ${ago}`;
  },
  /** When its (or a person's) last game client left. */
  lastOnline(ago: string): string {
    return `last online ${ago}`;
  },
  slot(name: string): string {
    return `Slot: ${name}`;
  },
  /** The two bars: checks in its own world, and those of them that hold a progression item. */
  checksBar: 'Checks',
  progressionChecksBar: 'Progression checks',
  /** Progression received, and sent to others (counts only: no totals for the players). */
  /** The checks a slot can make now (its logic's count), as a pill; its tooltip, and while the logic doesn't run. */
  availableTip: 'Available',
  availableLastKnown:
    "Available, the last known count: the logic isn't running. It starts with the game server; the counts come " +
    'once it runs completely.',
  /**
   * The same pill where the count comes from the slot's tracker pack (PopTracker runs for it; the map mark at the
   * number): its tooltip while PopTracker reports, the last known count while it doesn't, and for several slots
   * together of which at least one is counted so.
   */
  availablePackTip:
    "Available, by the tracker pack's logic (PopTracker). The checks the pack has no place for are counted by " +
    "Randogeddon's logic.",
  availablePackLastKnown:
    "Available, the last known count by the tracker pack's logic: PopTracker runs only while the game server " +
    'does.',
  availablePackSome:
    "Available, together: some of these slots are counted by their tracker pack's logic (PopTracker), which " +
    'runs only while the game server does.',
  /**
   * The slot panel's switch of which logic counts its available checks, where both know them (the tracker pack's and
   * the session's): its label, its two ways, and its tip.
   */
  availableBy: 'Available by',
  availableByPack: 'Pack',
  availableByOurs: 'Ours',
  availableByTip:
    "Which logic counts this slot's available checks: its tracker pack's own (PopTracker) or the session's. For " +
    'everyone who sees this slot.',
  /**
   * A slot whose goal is in reach with what it has now (its logic says so), as a pill before its state: its tooltip,
   * and while the logic doesn't run.
   */
  finishableTip: 'Finishable: its goal is in reach with what it has now',
  finishableLastKnown:
    "Finishable, as last known: the logic isn't running. It starts with the game server; this is told anew once " +
    'it runs completely.',
  /**
   * A slot whose logic couldn't be rebuilt exactly as its seed was made (its numbers are still shown): the available
   * pill's tip, and the banner above its checks and its map in its panel; `reason`: the logic's own words (for several
   * slots, one line each, by name).
   */
  /** A blank `reason` (for whoever may not read it) leaves out the logic's words. */
  availableMismatch(reason: string): string {
    return "Available, but this count and the map may be wrong: the logic couldn't rebuild this world exactly " +
      'as the seed was made.' +
      (reason.trim() === '' ? '' : `\nThe logic says: ${reason}`);
  },
  /**
   * As `availableMismatch` for a count from the slot's tracker pack: only the checks it has no place for may be wrong.
   */
  availableMismatchPack(reason: string): string {
    return "Available, but this count and the map may be wrong: the logic couldn't rebuild this world exactly " +
      "as the seed was made. This count comes from the tracker pack's logic: only the checks the pack has " +
      'no place for may be wrong.' +
      (reason.trim() === '' ? '' : `\nThe logic says: ${reason}`);
  },
  mismatchBanner(reason: string): string {
    return "The available checks and the map of this slot may be wrong: the logic couldn't rebuild this world " +
      'exactly as the seed was made.' +
      (reason.trim() === '' ? '' : ` The logic says: ${reason}`);
  },
  /** The session's logic in the top panel: its name, and its state as the tooltip. */
  logic: 'Logic',
  /** The top panel's pills: what it is and its state, `Game server: live`, `Logic: running`. */
  statusPill(what: string, state: string): string {
    return `${what}: ${state}`;
  },
  gameServer: 'Game server',
  pillLive: 'live',
  pillAsleep: 'asleep',
  pillOffline: 'offline',
  pillReconnecting: 'reconnecting…',
  /** The logic's state in a word, for its pill. */
  logicShort(status: LogicStatus): string {
    switch (status) {
      case 'starting':
        return 'building';
      case 'running':
        return 'running';
      case 'stopped':
        return 'stopped';
      case 'failed':
        return 'failed';
    }
  },
  logicTip(status: LogicStatus): string {
    switch (status) {
      case 'starting':
        return 'The logic is being built: the available checks come once it runs completely';
      case 'running':
        return "The logic runs: it counts each slot's available checks";
      case 'stopped':
        return "The logic isn't running: the available checks are the last known ones. It starts with the game server.";
      case 'failed':
        return "The logic couldn't be built: the available checks are the last known ones";
    }
  },
  unlockedBy(name: string): string {
    return `Unlocked by ${name}`;
  },
  /** Added to it when the key's location was checked by a cheat. */
  byServer: 'unlocked by the server',
  keyHinted(where: string): string {
    return `Locked · key hinted: ${where}`;
  },
  /** Where a hinted key is: `Crossroads (in Bob-HK)`. */
  hintPlace(location: string, slot: string): string {
    return `${location} (in ${slot})`;
  },
  /** Where a key hinted by its slot alone is: `somewhere in Bob-HK's world`. */
  hintWorld(slot: string): string {
    return `somewhere in ${slot}'s world`;
  },
  waitingForKey(key: string): string {
    return `Locked · waiting for ${key}`;
  },
  points(n: number): string {
    return `${n} pts`;
  },
  hintsFree: 'free hints',
  hintsForPoints(hints: number, points: number): string {
    return `${hints} ${hints === 1 ? 'hint' : 'hints'} · ${points} pts`;
  },
  // The hints
  hintsSubtitle(open: number, total: number): string {
    return `${open} open · ${total} total`;
  },
  allPlayers: 'All players',
  allSlots: 'All slots',
  hintNotFound: 'Not found',
  hintAllStates: 'All states',
  hintFound: 'Found',
  hintPriority: 'Priority',
  hintAvoid: 'Avoid',
  hintNoPriority: 'No priority',
  hintUnmarked: 'Unmarked',
  noHintsYet: 'No hints yet.',
  // A player's own hints
  pickHint: 'Pick a hint',
  ownHintsNote:
    'Pick an item of one of your slots: everyone learns which slot holds it, but not where. A hint is free again ' +
    'once its item is found.',
  ownHintsUsed(open: number, max: number): string {
    return `${open} of ${max} hints open`;
  },
  ownHintSlot: 'For which slot',
  ownHintItem: 'Pick an item…',
  ownHintKey: 'its key (the slot is still locked)',
  ownHintsNoSlot: 'None of your slots needs anything any more.',
  ownHintsAllOpen: 'All your hints are open: one of their items has to be found first.',
  ownHintsNothingLeft: "Everything for this slot is found or hinted already.",
  ownHintsUnknown: "It isn't known yet where this slot's items are. Try again once the game server has been running.",
  noHintsMatch: 'No hints match the filter.',
  /** The ⓘ on the hints' state: what it is, and each state (the pill's words) with what it means. */
  hintStateTip:
    'How things stand with the hinted item. Its player marks it in their game client; found comes by itself.',
  hintOpenMeaning: "Not found yet, and its player hasn't marked it.",
  hintPriorityMeaning: 'Its player wants it soon.',
  hintNoPriorityMeaning: "Its player doesn't need it soon.",
  hintAvoidMeaning: "Its player doesn't need it: better leave that check for later.",
  hintFoundMeaning: 'The check is done: the item has arrived.',
  columnFor: 'For',
  columnItem: 'Item',
  columnCheck: 'Check',
  columnInSlot: 'In slot',
  /** A hint in one line, e.g. on a phone: `{receiver}'s {item}`. */
  hintItem: "{receiver}'s {item}",
  /** `{location} · in {finder}`. */
  hintWhere: '{location} · in {finder}',
  /** A hint that names only the slot, in place of its location: `somewhere in {finder}'s world`. */
  hintSomewhere: "somewhere in {finder}'s world",
  /** Likewise in a person's open hints: `somewhere in {finder}'s world · for {receiver}`. */
  hintSomewhereFor: "somewhere in {finder}'s world · for {receiver}",
  pillFound: 'found',
  pillPriority: 'priority',
  pillAvoid: 'avoid',
  pillNoPriority: 'no priority',
  pillOpen: 'open',
};

export type DashboardTexts = typeof englishDashboard;

export const germanDashboard: DashboardTexts = {
  managerUnavailable:
    'Ein Session-Manager dieser Session ist gerade nicht erreichbar. Für Hilfe beim Verwalten wende dich an ' +
    'einen Administrator.',
  serverAsleep:
    'Der Spielserver schläft: Eine Weile hat niemand gespielt. Er startet von selbst, sobald sich jemand ' +
    'verbindet.',
  overview: 'Überblick',
  finished: 'Fertig',
  slotsFinished: 'Slots fertig',
  slots: 'Slots',
  everyoneOnline: 'jetzt online',
  items: 'Items',
  itemsOf(progression: string, traps: string): string {
    return `${progression} Progression · ${traps} Fallen`;
  },
  links: 'Links',
  linksOf(deaths: string, traps: string): string {
    return `${deaths} Tode · ${traps} Fallen`;
  },
  tipTraps: 'Fallen',
  tipDeaths: 'Tode',
  serverOn: 'Läuft',
  serverOff: 'Gestoppt',
  tipUptime: 'Laufzeit',
  tipOpen: 'Offen',
  unlocked: 'Entsperrt',
  slotsOpened: 'Slots geöffnet',
  hints: 'Hinweise',
  notFoundYet(n: number): string {
    return `${n} noch nicht gefunden`;
  },
  playTime: 'Spielzeit',
  allSlotsTogether: 'alle Slots zusammen',
  session: 'Session',
  serverTime(duration: string, running: boolean): string {
    return running ? `Spielserver läuft · ${duration}` : `Spielserver lief ${duration}`;
  },
  madeOn(date: string): string {
    return `erstellt am ${date}`;
  },
  players: 'Spieler',
  playersSubtitle(players: number, slots: number): string {
    return `${players} Spieler · ${slots} ${slots === 1 ? 'Slot' : 'Slots'}`;
  },
  sortPlayer: 'Sortieren: Spieler',
  sortSlot: 'Sortieren: Slot',
  sortProgress: 'Sortieren: Spielerfortschritt',
  sortSlotProgress: 'Sortieren: Slotfortschritt',
  sortActivity: 'Sortieren: letzte Aktivität',
  pinMe: 'Mich zuerst zeigen',
  unpinMe: 'Mich nicht mehr zuerst zeigen',
  waitingForServer: 'Warte auf den Server…',
  deleted(name: string): string {
    return `${name} (gelöscht)`;
  },
  account(id: string, deleted: boolean): string {
    return `Konto ${id}${deleted ? ' (gelöscht)' : ''}`;
  },
  connections(n: number): string {
    return `${n} Verbindungen`;
  },
  tipDone: 'Fertig',
  tipLocked: 'Gesperrt',
  tipFinishable: 'Abschließbar',
  tipPlayed: 'Gespielt',
  tipReceived: 'Erhalten',
  tipProgressionReceived: 'Progression erhalten',
  tipSent: 'Gesendet',
  tipProgressionSent: 'Progression gesendet',
  status(status: PlayerStatus): string {
    switch (status) {
      case 'not_started':
        return 'nicht gestartet';
      case 'idle':
        return 'inaktiv';
      case 'locked':
        return 'gesperrt';
      case 'online':
        return 'online';
      case 'goal':
        return 'Ziel';
      case 'released':
        return 'freigegeben';
      case 'complete':
        return 'komplett';
    }
  },
  lastCheck(ago: string): string {
    return `letzter Check ${ago}`;
  },
  lastOnline(ago: string): string {
    return `zuletzt online ${ago}`;
  },
  slot(name: string): string {
    return `Slot: ${name}`;
  },
  checksBar: 'Checks',
  progressionChecksBar: 'Progressions-Checks',
  availableTip: 'Verfügbar',
  availableLastKnown:
    'Verfügbar, die zuletzt bekannte Zahl: Die Logik läuft nicht. Sie startet mit dem Spielserver; die Zahlen ' +
    'kommen, sobald sie vollständig läuft.',
  availablePackTip:
    'Verfügbar, nach der Logik des Tracker-Packs (PopTracker). Die Checks, für die das Pack keinen Platz hat, ' +
    'zählt Randogeddons Logik.',
  availablePackLastKnown:
    'Verfügbar, die zuletzt bekannte Zahl nach der Logik des Tracker-Packs: PopTracker läuft nur, solange der ' +
    'Spielserver läuft.',
  availablePackSome:
    'Verfügbar, zusammen: Einige dieser Slots werden nach der Logik ihres Tracker-Packs gezählt (PopTracker), ' +
    'die nur läuft, solange der Spielserver läuft.',
  availableBy: 'Verfügbar nach',
  availableByPack: 'Pack',
  availableByOurs: 'Unsere',
  availableByTip:
    'Welche Logik die verfügbaren Checks dieses Slots zählt: die eigene seines Tracker-Packs (PopTracker) oder ' +
    'die der Session. Für alle, die diesen Slot sehen.',
  finishableTip: 'Abschließbar: Sein Ziel ist mit dem erreichbar, was er jetzt hat',
  finishableLastKnown:
    'Abschließbar, zuletzt bekannt: Die Logik läuft nicht. Sie startet mit dem Spielserver; das wird neu ' +
    'gesagt, sobald sie vollständig läuft.',
  availableMismatch(reason: string): string {
    return 'Verfügbar, aber diese Zahl und die Karte können falsch sein: Die Logik konnte diese Welt nicht ' +
      'genau so nachbauen, wie der Seed erstellt wurde.' +
      (reason.trim() === '' ? '' : `\nDie Logik sagt: ${reason}`);
  },
  availableMismatchPack(reason: string): string {
    return 'Verfügbar, aber diese Zahl und die Karte können falsch sein: Die Logik konnte diese Welt nicht ' +
      'genau so nachbauen, wie der Seed erstellt wurde. Diese Zahl kommt von der Logik des Tracker-Packs: ' +
      'Nur die Checks, für die das Pack keinen Platz hat, können falsch sein.' +
      (reason.trim() === '' ? '' : `\nDie Logik sagt: ${reason}`);
  },
  mismatchBanner(reason: string): string {
    return 'Die verfügbaren Checks und die Karte dieses Slots können falsch sein: Die Logik konnte diese Welt ' +
      'nicht genau so nachbauen, wie der Seed erstellt wurde.' +
      (reason.trim() === '' ? '' : ` Die Logik sagt: ${reason}`);
  },
  logic: 'Logik',
  statusPill(what: string, state: string): string {
    return `${what}: ${state}`;
  },
  gameServer: 'Spielserver',
  pillLive: 'live',
  pillAsleep: 'schläft',
  pillOffline: 'offline',
  pillReconnecting: 'verbinde neu…',
  logicShort(status: LogicStatus): string {
    switch (status) {
      case 'starting':
        return 'wird aufgebaut';
      case 'running':
        return 'läuft';
      case 'stopped':
        return 'gestoppt';
      case 'failed':
        return 'fehlgeschlagen';
    }
  },
  logicTip(status: LogicStatus): string {
    switch (status) {
      case 'starting':
        return 'Die Logik wird aufgebaut: Die verfügbaren Checks kommen, sobald sie vollständig läuft';
      case 'running':
        return 'Die Logik läuft: Sie zählt die verfügbaren Checks jedes Slots';
      case 'stopped':
        return 'Die Logik läuft nicht: Die verfügbaren Checks sind die zuletzt bekannten. Sie startet mit dem ' +
          'Spielserver.';
      case 'failed':
        return 'Die Logik konnte nicht aufgebaut werden: Die verfügbaren Checks sind die zuletzt bekannten';
    }
  },
  unlockedBy(name: string): string {
    return `Entsperrt durch ${name}`;
  },
  byServer: 'vom Server entsperrt',
  keyHinted(where: string): string {
    return `Gesperrt · Schlüssel-Hinweis: ${where}`;
  },
  hintPlace(location: string, slot: string): string {
    return `${location} (in ${slot})`;
  },
  hintWorld(slot: string): string {
    return `irgendwo in der Welt von ${slot}`;
  },
  waitingForKey(key: string): string {
    return `Gesperrt · wartet auf ${key}`;
  },
  points(n: number): string {
    return `${n} Pkt.`;
  },
  hintsFree: 'Hinweise gratis',
  hintsForPoints(hints: number, points: number): string {
    return `${hints} ${hints === 1 ? 'Hinweis' : 'Hinweise'} · ${points} Pkt.`;
  },
  hintsSubtitle(open: number, total: number): string {
    return `${open} offen · ${total} insgesamt`;
  },
  allPlayers: 'Alle Spieler',
  allSlots: 'Alle Slots',
  hintNotFound: 'Nicht gefunden',
  hintAllStates: 'Alle Zustände',
  hintFound: 'Gefunden',
  hintPriority: 'Priorität',
  hintAvoid: 'Vermeiden',
  hintNoPriority: 'Keine Priorität',
  hintUnmarked: 'Nicht markiert',
  noHintsYet: 'Noch keine Hinweise.',
  pickHint: 'Hinweis aussuchen',
  ownHintsNote:
    'Such dir ein Item für einen deiner Slots aus: Alle erfahren, in welchem Slot es liegt, aber nicht, wo genau. ' +
    'Sobald das Item gefunden ist, wird der Hinweis wieder frei.',
  ownHintsUsed(open: number, max: number): string {
    return `${open} von ${max} Hinweisen offen`;
  },
  ownHintSlot: 'Für welchen Slot',
  ownHintItem: 'Item auswählen…',
  ownHintKey: 'sein Schlüssel (der Slot ist noch gesperrt)',
  ownHintsNoSlot: 'Keiner deiner Slots braucht noch etwas.',
  ownHintsAllOpen: 'Alle deine Hinweise sind offen: Erst muss eins der Items gefunden werden.',
  ownHintsNothingLeft: 'Für diesen Slot ist schon alles gefunden oder als Hinweis bekannt.',
  ownHintsUnknown:
    'Wo die Items dieses Slots liegen, ist noch nicht bekannt. Versuch es noch einmal, sobald der Spielserver lief.',
  noHintsMatch: 'Kein Hinweis passt zum Filter.',
  hintStateTip:
    'Wie es um das Item des Hinweises steht. Sein Spieler markiert es im Spiel-Client; gefunden kommt von ' +
    'selbst.',
  hintOpenMeaning: 'Noch nicht gefunden, und sein Spieler hat es nicht markiert.',
  hintPriorityMeaning: 'Sein Spieler will es bald.',
  hintNoPriorityMeaning: 'Sein Spieler braucht es nicht so bald.',
  hintAvoidMeaning: 'Sein Spieler braucht es nicht: Den Check besser auf später lassen.',
  hintFoundMeaning: 'Der Check ist erledigt: Das Item ist angekommen.',
  columnFor: 'Für',
  columnItem: 'Item',
  columnCheck: 'Check',
  columnInSlot: 'In Slot',
  hintItem: '{item} von {receiver}',
  hintWhere: '{location} · in {finder}',
  hintSomewhere: 'irgendwo in der Welt von {finder}',
  hintSomewhereFor: 'irgendwo in der Welt von {finder} · für {receiver}',
  pillFound: 'gefunden',
  pillPriority: 'Priorität',
  pillAvoid: 'vermeiden',
  pillNoPriority: 'keine Priorität',
  pillOpen: 'offen',
};

/**
 * The live feed. Its lines are templates: `{name}` marks where a name goes (in its own style), so each language puts
 * them where its grammar wants them; every language has the same marks in a line (checked by a test).
 */
export const englishFeed = {
  title: 'Live feed',
  newestFirst: 'newest first',
  everyone: 'Everyone',
  nothingYet: 'Nothing has happened yet.',
  allEvents: 'All events',
  progression: 'Progression',
  items: 'Items',
  keysAndGoals: 'Keys & goals',
  hints: 'Hints',
  connectionsAndChat: 'Connections & chat',
  placeRight: 'Right',
  placeLeft: 'Left',
  placeBelow: 'Below',
  /** `{sender} found their {item}`. */
  foundOwn: '{sender} found their {item}',
  /** `{sender} sent {item} to {receiver}`. */
  sent: '{sender} sent {item} to {receiver}',
  cheat: 'Cheat: ',
  /** `{sender} found the key: {slot} is unlocked!` */
  unlocked: '{sender} found the key: {slot} is unlocked!',
  aSlot: 'a slot',
  /** `{item} for {receiver}, handed out for the key to {slot}`: what a Lockageddon key hands out when it is found. */
  handedOut: '{item} for {receiver}, handed out for the key to {slot}',
  hint: 'Hint: ',
  /** `{receiver}'s {item} is at {location} in {finder}`. */
  hintLine: "{receiver}'s {item} is at {location} in {finder}",
  /** A hint that names only the slot: `{receiver}'s {item} is somewhere in {finder}'s world`. */
  hintSomewhereLine: "{receiver}'s {item} is somewhere in {finder}'s world",
  found: ' (found)',
  /** `{player} completed their goal!` */
  goal: '{player} completed their goal!',
  /** A release that came with the goal: `{player} completed their goal and released their remaining items!` */
  goalReleased: '{player} completed their goal and released their remaining items!',
  /** `{player} released their remaining items`. */
  released: '{player} released their remaining items',
  /** `{player} collected their items`. */
  collected: '{player} collected their items',
  /** `{player} joined`. */
  joined: '{player} joined',
  /** `{player} left`. */
  left: '{player} left',
  /** After an item a client took with `!getitem`. */
  cheatMark: ' · cheat',
  links: 'Links',
  /** `{player} died`, after the link's name. */
  died: '{player} died',
  /** `{player} set off {item}`, after the link's name. */
  trapped: '{player} set off {item}',
  trappedSome: '{player} set off a trap',
  someone: 'Someone',
  nothingFound: 'Nothing found.',
  eventsOf(from: string, to: string, total: string): string {
    return `Events ${from}–${to} of ${total}`;
  },
  newer: 'Newer events',
  older: 'Older events',
  /** The feed's pin (kept on every view), and its floating window's fold. */
  pin: 'Pin: keep the feed on every view',
  unpin: 'Unpin',
  fold: 'Fold',
  unfold: 'Unfold',
  /** The top panel's button that shows the feed on the dashboard, and the feed's own that hides it. */
  show: 'Show the live feed',
  hide: 'Hide the live feed',
};

export type FeedTexts = typeof englishFeed;

export const germanFeed: FeedTexts = {
  title: 'Live-Feed',
  newestFirst: 'neueste zuerst',
  everyone: 'Alle',
  nothingYet: 'Bisher ist nichts passiert.',
  allEvents: 'Alle Ereignisse',
  progression: 'Progression',
  items: 'Items',
  keysAndGoals: 'Schlüssel & Ziele',
  hints: 'Hinweise',
  connectionsAndChat: 'Verbindungen & Chat',
  placeRight: 'Rechts',
  placeLeft: 'Links',
  placeBelow: 'Unten',
  foundOwn: '{sender} hat ein eigenes Item gefunden: {item}',
  sent: '{sender} hat {item} an {receiver} geschickt',
  cheat: 'Cheat: ',
  unlocked: '{sender} hat den Schlüssel gefunden: {slot} ist entsperrt!',
  aSlot: 'ein Slot',
  handedOut: '{item} für {receiver}, herausgegeben für den Schlüssel zu {slot}',
  hint: 'Hinweis: ',
  hintLine: '{item} von {receiver} liegt bei {location} in {finder}',
  hintSomewhereLine: '{item} von {receiver} liegt irgendwo in der Welt von {finder}',
  found: ' (gefunden)',
  goal: '{player} hat das Ziel erreicht!',
  goalReleased: '{player} hat das Ziel erreicht und die restlichen Items freigegeben!',
  released: '{player} hat die restlichen Items freigegeben',
  collected: '{player} hat die eigenen Items eingesammelt',
  joined: '{player} ist beigetreten',
  left: '{player} ist gegangen',
  cheatMark: ' · Cheat',
  links: 'Links',
  died: '{player} ist gestorben',
  trapped: '{player} hat {item} ausgelöst',
  trappedSome: '{player} hat eine Falle ausgelöst',
  someone: 'Jemand',
  nothingFound: 'Nichts gefunden.',
  eventsOf(from: string, to: string, total: string): string {
    return `Ereignisse ${from}–${to} von ${total}`;
  },
  newer: 'Neuere Ereignisse',
  older: 'Ältere Ereignisse',
  pin: 'Anheften: Feed in jeder Ansicht behalten',
  unpin: 'Lösen',
  fold: 'Einklappen',
  unfold: 'Ausklappen',
  show: 'Live-Feed zeigen',
  hide: 'Live-Feed ausblenden',
};

/** Under the top card while a session finishes, and once it has. */
export const englishFinish = {
  ended: 'The session has ended',
  paused: 'The session is paused',
  /** `Ended 14 Nov 2026, 18:21. This is how it ended; the spoiler log shows the whole seed.` */
  finishedAt(ended: boolean, date: string): string {
    return (ended ? 'Ended' : 'Paused') +
      ` ${date}. ` +
      (ended ? 'This is how it ended' : 'This is how far it got') +
      '; the spoiler log shows the whole seed.';
  },
  everySlotDone: 'Every slot is done!',
  /** `left` as `m:ss`. */
  endsIn(left: string): string {
    return `The session ends in ${left}; then the game server stops and the spoiler log is revealed.`;
  },
  spoilerLog: 'Spoiler log',
  endNow: 'End now',
  /** The buttons that play the session again, and its finishing animation. */
  replay: 'Replay',
  animation: 'Finale',
  /** The finishing animation. */
  survived: 'Randogeddon survived',
  watchReplay: 'Watch the replay',
  factDays: (n: number): string => (n === 1 ? 'day' : 'days'),
  factChecks: 'checks',
  factSlots: (n: number): string => (n === 1 ? 'slot done' : 'slots done'),
  factHours: (n: number): string => (n === 1 ? 'hour played' : 'hours played'),
  factDeaths: (n: number): string => (n === 1 ? 'shared death' : 'shared deaths'),
  tip:
    'A session ends 2 minutes after every slot has reached its goal or was released; its Session-Managers can ' +
    'also pause or end it earlier. Then it is read-only: the game server stops, and its players see the spoiler ' +
    'log. Unless it was completed (100 %), its Session-Managers can reopen it within 14 days.',
};

export type FinishTexts = typeof englishFinish;

export const germanFinish: FinishTexts = {
  ended: 'Die Session ist beendet',
  paused: 'Die Session ist pausiert',
  finishedAt(ended: boolean, date: string): string {
    return (ended ? 'Beendet' : 'Pausiert') +
      ` ${date}. ` +
      (ended ? 'So ging sie aus' : 'So weit kam sie') +
      '; das Spoiler-Log zeigt den ganzen Seed.';
  },
  everySlotDone: 'Alle Slots sind fertig!',
  endsIn(left: string): string {
    return `Die Session endet in ${left}; dann stoppt der Spielserver und das Spoiler-Log wird aufgedeckt.`;
  },
  spoilerLog: 'Spoiler-Log',
  endNow: 'Jetzt beenden',
  replay: 'Replay',
  animation: 'Finale',
  survived: 'Randogeddon überstanden',
  watchReplay: 'Replay ansehen',
  factDays: (n: number): string => (n === 1 ? 'Tag' : 'Tage'),
  factChecks: 'Checks',
  factSlots: (n: number): string => (n === 1 ? 'Slot fertig' : 'Slots fertig'),
  factHours: (n: number): string => (n === 1 ? 'Stunde gespielt' : 'Stunden gespielt'),
  factDeaths: (n: number): string => (n === 1 ? 'geteilter Tod' : 'geteilte Tode'),
  tip:
    'Eine Session endet 2 Minuten, nachdem jeder Slot sein Ziel erreicht hat oder freigegeben wurde; ihre ' +
    'Session-Manager können sie auch früher pausieren oder beenden. Danach ist sie nur noch lesbar: Der ' +
    'Spielserver stoppt, und ihre Spieler sehen das Spoiler-Log. Wenn sie nicht komplett war (100 %), können ' +
    'ihre Session-Manager sie innerhalb von 14 Tagen wieder öffnen.',
};
