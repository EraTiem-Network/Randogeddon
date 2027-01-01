// The dashboard's dialogs (a person, a slot, its maps) and *Your connection*
import type { PackLogicStatus } from '../codes.ts';

/** The overviews of a person and of a slot, opened from the dashboard. */
export const englishDialogs = {
  personLine(slots: number, checked: number, total: number, seen: string | null): string {
    return `${slots} ${slots === 1 ? 'slot' : 'slots'} · ${checked} / ${total} checks${seen === null ? '' : ` · ${seen}`}`;
  },
  played: 'Played',
  goals: 'Goals',
  locked: 'Locked',
  hintPoints: 'Hint points',
  slots: 'Slots',
  /** A slot of the person: `12 / 340 · 2h 5m played · done 20:15`. */
  slotLine(checked: number, total: number, played: string, doneAt: string | null): string {
    return `${checked} / ${total} · ${played} played${doneAt !== null ? ` · done ${doneAt}` : ''}`;
  },
  openHints(name: string, n: number): string {
    return `Open hints for ${name} (${n})`;
  },
  none: 'None.',
  /** `{location} · in {finder} · for {receiver}`. */
  hintWhereFor: '{location} · in {finder} · for {receiver}',
  connections(n: number): string {
    return `Connections (${n})`;
  },
  noClientYet: 'No game client seen yet.',
  /** A connection: `seen playing 18:02 – 19:40`, `… – now`. */
  connection(implicit: boolean, start: string, end: string | null): string {
    return `${implicit ? 'seen playing ' : ''}${start} – ${end ?? 'now'}`;
  },
  recentActivity: 'Recent activity',
  nothingYet: 'Nothing yet.',
  /** The slot's (`percent`: its checks and its goal; `null`: not known). */
  slotHeading(game: string, checked: number, total: number, percent: string | null): string {
    return `${game} · ${checked} / ${total} checks${percent === null ? '' : ` · ${percent}%`}`;
  },
  loading: 'Loading…',
  sessions: 'Sessions',
  status: 'Status',
  online: 'online',
  offline: 'offline',
  receivedItems(n: number): string {
    return `Received items (${n})`;
  },
  filter: 'Filter…',
  /** A long list's page: which of how many, and its arrows. */
  rangeOf(from: string, to: string, total: string): string {
    return `${from}–${to} of ${total}`;
  },
  previousPage: 'Previous',
  nextPage: 'Next',
  /** After the item: `from Bob-HK · Crossroads`. */
  from(sender: string, location: string | null): string {
    return `  from ${sender}${location !== null ? ` · ${location}` : ''}`;
  },
  remainingChecks(n: number): string {
    return `Remaining checks (${n})`;
  },
  /** The slot panel's tabs: their group's name, and each by its key. */
  parts: 'This slot',
  tab(key: string): string {
    switch (key) {
      case 'checks':
        return 'Checks';
      case 'transported':
        return 'Transported items';
      case 'connections':
        return 'Connections';
      case 'map':
        return 'Map';
      default:
        return key;
    }
  },
  availableChecks(n: number): string {
    return `Available now (${n})`;
  },
  /** Its logic isn't known: not running for it (a seed from elsewhere, a race), or not yet. */
  availableUnknown: "Not known: the session's logic doesn't run for this slot.",
  sentItems(n: number): string {
    return `Sent items (${n})`;
  },
  /** A sent item's receiver and the location it was at. */
  to(receiver: string, location: string): string {
    return `  to ${receiver} · ${location}`;
  },
  /**
   * The map's filter that shows every location; `mapOpen` and `mapAvailable` are its states (and its other filters).
   */
  mapAll: 'All',
  mapChecked: 'Checked',
  mapOpen: 'Open',
  mapAvailable: 'Available now',
  /** What a checked location held, and whom it went to. */
  mapFound(item: string, receiver: string): string {
    return `Held ${item} for ${receiver}`;
  },
  /** A box of the map: how many of its locations are checked. */
  mapRegion(checked: number, total: number): string {
    return total === 0 ? 'No locations: a way through' : `${checked} of ${total} checked`;
  },
  /** A region the slot's logic can't reach now (its box, the map's legend with how many there are). */
  mapBlocked: 'Not reachable yet',
  /**
   * A lock panel of the map, under the item that opens what lies behind it (or `several`: one is enough); never where
   * it is.
   */
  mapOpensWith(several: boolean): string {
    return several ? 'One of these opens what lies behind' : 'Missing: opens what lies behind';
  },
  /** A panel of the generated map: how many connections besides the tree it has (drawn while the pointer is on it). */
  mapConnections(count: number): string {
    return count === 1
      ? '1 connection besides the tree: a click keeps it shown'
      : `${count} connections besides the tree: a click keeps them shown`;
  },
  /** The generated map's button that draws every connection besides the tree at once. */
  mapConnectionsToggle: 'Show all connections besides the tree',
  /** The map's size: up to the whole window, then to full screen, and back a step. */
  mapToWindow: 'Fill the window',
  mapToFullScreen: 'Full screen',
  mapSmaller: 'Smaller',
  /** No map known for the slot. */
  mapNone: "No map yet: it comes from the session's logic while that runs (not for a seed from elsewhere or a race).",
  /**
   * The Map tab's views, the tabs of the map's frame, and what each is (their tips): the map generated from the
   * session's logic, the game's map coloured by the session's logic, the game's map coloured by the pack's own logic.
   */
  mapGenerated: 'Generated',
  mapMixed: 'Mixed',
  mapPackView: 'Pack logic',
  mapGeneratedTip: "A map made from the session's logic: its regions and what connects them",
  mapMixedTip: "The game's map from its tracker pack, coloured by the session's logic",
  mapPackViewTip: "The game's map, coloured by the pack's own logic (PopTracker)",
  /**
   * The line under the map's frame: what the view shows (the generated map, the game's map by the session's logic).
   */
  mapLineGenerated: "Made from the session's logic",
  mapLineMixed: "The game's map, coloured by the session's logic",
  /** The pack's view while PopTracker reports now. */
  mapLinePackLive: "The pack's own logic (PopTracker) · live",
  /**
   * The pack's view while PopTracker doesn't report: its last known available checks, `why` (`mapPackWhy`); or none
   * known (`mapNotKnown`); the slot still locked, nothing available (`mapSlotLocked`).
   */
  mapLastKnown(why: string): string {
    return `As the pack last saw it: ${why}`;
  },
  mapNotKnown(why: string): string {
    return `Nothing known from the pack yet: ${why}`;
  },
  mapSlotLocked: 'This slot is still locked: nothing is available until its key is found',
  /** The pack can't connect to Archipelago: its maps are coloured by the session's logic instead. */
  mapNoAutotracking: "This pack doesn't follow Archipelago: coloured by the session's logic",
  /**
   * Why the pack's own logic isn't live, after `mapLastKnown` or `mapNotKnown`: its last answer's `status`; `null`: no
   * answer, one failed (`answered`) or the first is still being asked for.
   */
  mapPackWhy(status: PackLogicStatus | null, answered: boolean): string {
    switch (status) {
      default:
        return answered ? "its logic didn't answer" : 'asking its logic…';
      case 'RUNNING':
        return 'its logic runs';
      case 'STARTING':
        return 'its logic is starting';
      case 'NO_POPTRACKER':
        return "its logic isn't available on this server";
      case 'NO_PACK':
        return 'this game has no tracker pack';
      case 'SERVER_NOT_RUNNING':
        return "the game server isn't running";
      case 'BUSY':
        return 'its logic is busy for other slots';
      case 'FAILED':
        return "its logic didn't start, it is tried again in a minute";
      case 'GATEWAY_UNAVAILABLE':
        return "its logic can't be reached at the moment";
      case 'SLOT_LOCKED':
        return 'this slot is still locked';
      case 'NO_AUTOTRACKING':
        return "it doesn't follow Archipelago";
    }
  },
  /**
   * The state of the pack's own logic (PopTracker's), in one line: it runs, it is starting, or why it isn't there
   * (`PackLogicStatus`); the item grid's line where nothing of its items is known.
   */
  mapPackLogic(status: PackLogicStatus): string {
    switch (status) {
      case 'RUNNING':
        return "The pack's own logic (PopTracker)";
      case 'STARTING':
        return "The pack's own logic is starting…";
      case 'NO_POPTRACKER':
        return "The pack's own logic isn't available on this server";
      case 'NO_PACK':
        return 'This game has no tracker pack';
      case 'SERVER_NOT_RUNNING':
      default:
        return "The pack's own logic runs only while the game server does";
      case 'BUSY':
        return "The pack's own logic is busy for other slots: try again later";
      case 'FAILED':
        return "The pack's own logic didn't start: it is tried again in a minute";
      case 'GATEWAY_UNAVAILABLE':
        return "The pack's own logic can't be reached at the moment";
      case 'SLOT_LOCKED':
        return "This slot is still locked: the pack's own logic starts once its key is found";
      case 'NO_AUTOTRACKING':
        return "This pack doesn't follow Archipelago, so its items aren't known";
    }
  },
  /**
   * A check's state by the pack's own logic beside reachable (`mapAvailable`) and not (`mapBlocked`): only out of the
   * game's order (a glitch, a trick), or to be looked at and not taken; in the legend, and after a check in a note.
   */
  mapSequenceBreak: 'Sequence break',
  mapInspect: 'Visible only',
  mapSequenceBreakNote: 'sequence break',
  mapInspectNote: 'visible only',
  /** The game's map's toggle beside its maps' choice: the map shown follows the one the pack shows; what it does. */
  mapFollow: 'Follow',
  mapFollowTip:
    'Shows the map the pack switches to, as PopTracker does. A map picked by hand stays until the pack switches ' +
    'to another.',
  /** The game's map's zoom: a step larger, a step smaller, back to the whole map; the toggle that keeps it whole. */
  mapZoomIn: 'Zoom in',
  mapZoomOut: 'Zoom out',
  mapFit: 'Show the whole map (or double-click it)',
  mapAutoFit:
    'Auto-fit: the whole map stays in its frame when it changes size or another map is shown. Zooming or moving ' +
    'the map turns it off.',
  /**
   * A map of the game's tracker pack whose image isn't there (none in the pack, or it doesn't load): its places listed.
   */
  mapImageMissing: "This map's image isn't available. Its places:",
  /** The slot's checks no place of the game's maps stands for: how many, and how many of them are available now. */
  mapUnplaced(n: number, available: number): string {
    return `Not on this map: ${n} ${n === 1 ? 'check' : 'checks'}${available > 0 ? ` (${available} available)` : ''}`;
  },
  /** After a long list of a place's checks cut short: how many more it has. */
  mapMore(n: number): string {
    return `and ${n} more`;
  },
  /**
   * The tracker pack's item grid with the map: the switch between its two layouts, the pack's compact one (its
   * broadcast layout) and all the item grids of its main one.
   */
  itemsCompact: 'Compact',
  itemsAll: 'All',
  /**
   * The grid's line while PopTracker doesn't run for the slot: the items as it reported them last, `ago` ("5m ago").
   */
  itemsLastKnown(ago: string): string {
    return `As the pack's own tracker last saw it, ${ago}`;
  },
  /**
   * Nothing known of the items yet: PopTracker is starting for the slot, or doesn't run now (only with the game
   * server).
   */
  itemsStarting: "The pack's own tracker is starting…",
  itemsNotKnown: "Not known yet: the pack's own tracker runs while the game server is awake",
  /** The large map's button that shows or hides the item grid beside it. */
  itemsToggle: "Show or hide the pack's items",
  /** An item's note on the grid: how many it has, and of how many where the pack sets a most (`max`; -1: none). */
  itemCount(count: number, max: number): string {
    return max >= 0 ? `${count} of ${max}` : `${count}`;
  },
  allDone: 'All done!',
  /** A dialog's buttons at its top right: closes it, or goes back to the view it was opened from (a page too). */
  close: 'Close',
  back: 'Back',
};

export type DialogTexts = typeof englishDialogs;

export const germanDialogs: DialogTexts = {
  personLine(slots: number, checked: number, total: number, seen: string | null): string {
    return `${slots} ${slots === 1 ? 'Slot' : 'Slots'} · ${checked} / ${total} Checks${seen === null ? '' : ` · ${seen}`}`;
  },
  played: 'Gespielt',
  goals: 'Ziele',
  locked: 'Gesperrt',
  hintPoints: 'Hinweispunkte',
  slots: 'Slots',
  slotLine(checked: number, total: number, played: string, doneAt: string | null): string {
    return `${checked} / ${total} · ${played} gespielt${doneAt !== null ? ` · fertig ${doneAt}` : ''}`;
  },
  openHints(name: string, n: number): string {
    return `Offene Hinweise für ${name} (${n})`;
  },
  none: 'Keine.',
  hintWhereFor: '{location} · in {finder} · für {receiver}',
  connections(n: number): string {
    return `Verbindungen (${n})`;
  },
  noClientYet: 'Noch kein Spiel-Client gesehen.',
  connection(implicit: boolean, start: string, end: string | null): string {
    return `${implicit ? 'beim Spielen gesehen ' : ''}${start} – ${end ?? 'jetzt'}`;
  },
  recentActivity: 'Letzte Aktivität',
  nothingYet: 'Noch nichts.',
  slotHeading(game: string, checked: number, total: number, percent: string | null): string {
    return `${game} · ${checked} / ${total} Checks${percent === null ? '' : ` · ${percent} %`}`;
  },
  loading: 'Lädt…',
  sessions: 'Sessions',
  status: 'Status',
  online: 'online',
  offline: 'offline',
  receivedItems(n: number): string {
    return `Erhaltene Items (${n})`;
  },
  filter: 'Filtern…',
  rangeOf(from: string, to: string, total: string): string {
    return `${from}–${to} von ${total}`;
  },
  previousPage: 'Zurück',
  nextPage: 'Weiter',
  from(sender: string, location: string | null): string {
    return `  von ${sender}${location !== null ? ` · ${location}` : ''}`;
  },
  remainingChecks(n: number): string {
    return `Offene Checks (${n})`;
  },
  parts: 'Dieser Slot',
  tab(key: string): string {
    switch (key) {
      case 'checks':
        return 'Checks';
      case 'transported':
        return 'Transportierte Items';
      case 'connections':
        return 'Verbindungen';
      case 'map':
        return 'Karte';
      default:
        return key;
    }
  },
  availableChecks(n: number): string {
    return `Jetzt erreichbar (${n})`;
  },
  availableUnknown: 'Nicht bekannt: Die Logik der Session läuft für diesen Slot nicht.',
  sentItems(n: number): string {
    return `Gesendete Items (${n})`;
  },
  to(receiver: string, location: string): string {
    return `  an ${receiver} · ${location}`;
  },
  mapAll: 'Alle',
  mapChecked: 'Gecheckt',
  mapOpen: 'Offen',
  mapAvailable: 'Jetzt erreichbar',
  mapFound(item: string, receiver: string): string {
    return `Enthielt ${item} für ${receiver}`;
  },
  mapRegion(checked: number, total: number): string {
    return total === 0 ? 'Keine Orte: ein Durchgang' : `${checked} von ${total} gecheckt`;
  },
  mapBlocked: 'Noch nicht erreichbar',
  mapOpensWith(several: boolean): string {
    return several ? 'Eines davon öffnet, was dahinter liegt' : 'Fehlt: öffnet, was dahinter liegt';
  },
  mapConnections(count: number): string {
    return count === 1
      ? '1 Verbindung neben dem Baum: Ein Klick hält sie sichtbar'
      : `${count} Verbindungen neben dem Baum: Ein Klick hält sie sichtbar`;
  },
  mapConnectionsToggle: 'Alle Verbindungen neben dem Baum zeigen',
  mapToWindow: 'Fenster füllen',
  mapToFullScreen: 'Vollbild',
  mapSmaller: 'Kleiner',
  mapNone:
    'Noch keine Karte: Sie kommt von der Logik der Session, solange diese läuft (nicht bei einem Seed von ' +
    'anderswo oder einem Race).',
  mapGenerated: 'Erzeugt',
  mapMixed: 'Gemischt',
  mapPackView: 'Pack-Logik',
  mapGeneratedTip: 'Eine Karte aus der Logik der Session: ihre Regionen und was sie verbindet',
  mapMixedTip: 'Die Karte des Spiels aus seinem Tracker-Pack, gefärbt nach der Logik der Session',
  mapPackViewTip: 'Die Karte des Spiels, gefärbt nach der eigenen Logik des Packs (PopTracker)',
  mapLineGenerated: 'Aus der Logik der Session erzeugt',
  mapLineMixed: 'Die Karte des Spiels, gefärbt nach der Logik der Session',
  mapLinePackLive: 'Die eigene Logik des Packs (PopTracker) · live',
  mapLastKnown(why: string): string {
    return `So, wie das Pack es zuletzt sah: ${why}`;
  },
  mapNotKnown(why: string): string {
    return `Vom Pack ist noch nichts bekannt: ${why}`;
  },
  mapSlotLocked: 'Dieser Slot ist noch gesperrt: Nichts ist erreichbar, bis sein Schlüssel gefunden ist',
  mapNoAutotracking: 'Dieses Pack folgt Archipelago nicht: gefärbt nach der Logik der Session',
  mapPackWhy(status: PackLogicStatus | null, answered: boolean): string {
    switch (status) {
      default:
        return answered ? 'seine Logik hat nicht geantwortet' : 'seine Logik wird gefragt…';
      case 'RUNNING':
        return 'seine Logik läuft';
      case 'STARTING':
        return 'seine Logik startet';
      case 'NO_POPTRACKER':
        return 'seine Logik gibt es auf diesem Server nicht';
      case 'NO_PACK':
        return 'für dieses Spiel gibt es kein Tracker-Pack';
      case 'SERVER_NOT_RUNNING':
        return 'der Spielserver läuft nicht';
      case 'BUSY':
        return 'seine Logik ist für andere Slots belegt';
      case 'FAILED':
        return 'seine Logik ist nicht gestartet, in einer Minute wird es neu versucht';
      case 'GATEWAY_UNAVAILABLE':
        return 'seine Logik ist gerade nicht erreichbar';
      case 'SLOT_LOCKED':
        return 'dieser Slot ist noch gesperrt';
      case 'NO_AUTOTRACKING':
        return 'es folgt Archipelago nicht';
    }
  },
  mapPackLogic(status: PackLogicStatus): string {
    switch (status) {
      case 'RUNNING':
        return 'Die eigene Logik des Packs (PopTracker)';
      case 'STARTING':
        return 'Die eigene Logik des Packs startet…';
      case 'NO_POPTRACKER':
        return 'Die eigene Logik des Packs gibt es auf diesem Server nicht';
      case 'NO_PACK':
        return 'Für dieses Spiel gibt es kein Tracker-Pack';
      case 'SERVER_NOT_RUNNING':
      default:
        return 'Die eigene Logik des Packs läuft nur, solange der Spielserver läuft';
      case 'BUSY':
        return 'Die eigene Logik des Packs ist für andere Slots belegt: später noch einmal versuchen';
      case 'FAILED':
        return 'Die eigene Logik des Packs ist nicht gestartet: in einer Minute wird es neu versucht';
      case 'GATEWAY_UNAVAILABLE':
        return 'Die eigene Logik des Packs ist gerade nicht erreichbar';
      case 'SLOT_LOCKED':
        return 'Dieser Slot ist noch gesperrt: Die eigene Logik des Packs startet, sobald sein Schlüssel gefunden ist';
      case 'NO_AUTOTRACKING':
        return 'Dieses Pack folgt Archipelago nicht, deshalb sind seine Items nicht bekannt';
    }
  },
  mapSequenceBreak: 'Sequenzbruch',
  mapInspect: 'Nur sichtbar',
  mapSequenceBreakNote: 'Sequenzbruch',
  mapInspectNote: 'nur sichtbar',
  mapFollow: 'Folgen',
  mapFollowTip:
    'Zeigt die Karte, zu der das Pack wechselt, wie PopTracker. Eine von Hand gewählte Karte bleibt, bis das ' +
    'Pack zu einer anderen wechselt.',
  mapZoomIn: 'Vergrößern',
  mapZoomOut: 'Verkleinern',
  mapFit: 'Ganze Karte zeigen (oder doppelt hineinklicken)',
  mapAutoFit:
    'Automatisch einpassen: Die ganze Karte bleibt in ihrem Rahmen, wenn er seine Größe ändert oder eine andere ' +
    'Karte gezeigt wird. Zoomen oder Verschieben schaltet es aus.',
  mapImageMissing: 'Das Bild dieser Karte ist nicht verfügbar. Ihre Orte:',
  mapUnplaced(n: number, available: number): string {
    return `Nicht auf dieser Karte: ${n} ` +
      (n === 1 ? 'Check' : 'Checks') +
      (available > 0 ? ` (${available} erreichbar)` : '');
  },
  mapMore(n: number): string {
    return `und ${n} weitere`;
  },
  itemsCompact: 'Kompakt',
  itemsAll: 'Alle',
  itemsLastKnown(ago: string): string {
    return `So, wie der eigene Tracker des Packs es zuletzt sah, ${ago}`;
  },
  itemsStarting: 'Der eigene Tracker des Packs startet…',
  itemsNotKnown: 'Noch nicht bekannt: Der eigene Tracker des Packs läuft, solange der Spielserver wach ist',
  itemsToggle: 'Die Items des Packs zeigen oder verbergen',
  itemCount(count: number, max: number): string {
    return max >= 0 ? `${count} von ${max}` : `${count}`;
  },
  allDone: 'Alles erledigt!',
  close: 'Schließen',
  back: 'Zurück',
};

/** *Your connection* on the dashboard: where to connect, the user's slots, their passwords and files. */
export const englishConnection = {
  title: 'Your connection',
  loggedInAs(name: string): string {
    return `Logged in as ${name}`;
  },
  watching: 'Watching',
  support: 'Support',
  sessionManager: 'Session-Manager',
  server: 'Server',
  watcherNote: "You're watching this session: no slots; the spoiler log opens once it has finished.",
  supportNote: 'You support this session: you help its players below.',
  notPlaying: "You don't play in this session.",
  slotsAppear: 'Your slots appear here once the seed is running.',
  slot: 'Slot',
  password: 'Password',
  hide: 'Hide',
  show: 'Show',
  /** The heading of the slot's files. */
  patchFiles: 'Patch files',
  noPatchFiles: 'None for this slot: its game needs no patch.',
  /** A hosted slot in *Your connection*: for its players, and for its Session-Managers (who see its connection). */
  hostedNote:
    'This slot is hosted: its game runs as a server of its own. Join that server with your game; its patch ' +
    'files are below.',
  /** A slot still locked: nothing to connect until its key is found. */
  lockedNote:
    'This slot is still locked: it can connect once its key is found (the dashboard shows where). Until then ' +
    'there is nothing to enter.',
  hostedManagerNote:
    'This slot is hosted: its game runs as a server of its own, which the players join. Set that server up with ' +
    'this connection.',
  download: 'Download',
  /** How to use a slot's file (the ⓘ next to it). */
  patchHowTo:
    "Your slot's file from the seed: a patch, or a mod for some games. A patch is opened with the Archipelago " +
    'Launcher (Open Patch) together with your own copy of the game (the ROM); the Launcher writes the patched ' +
    "game next to it and can start it with its client. Mods go where the game's Archipelago guide says.",
  // Randogeddon Bridge
  bridge: 'Randogeddon Bridge',
  /** The heading of the bridge's downloads, of `version`. */
  downloads(version: string): string {
    return `Downloads · ${version}`;
  },
  /** The button for the builds' checksums (the file `SHA256SUMS`). */
  checksums: 'Checksums',
  /** The buttons for the checksums' signature and the key it is checked with. */
  signature: 'Signature',
  signingKey: 'Key',
  /** Under the signing key's fingerprint (from the web app's own build): a download's key must have it. */
  fingerprintHint:
    'The fingerprint of the key that signs the bridge, built into this dashboard: check a download only with a ' +
    "key that has exactly this one, else don't trust it.",
  /** The bridge's ⓘ, in parts: what it is, what it does, how to use it, then starting it on each system. */
  bridgeWhatTitle: 'What it is',
  bridgeWhat:
    "A small app for your PC, for games whose client can't connect securely (TLS). Randogeddon only lets secure " +
    'connections in.',
  bridgeDoesTitle: 'What it does',
  bridgeDoes:
    'The game connects to localhost on your PC; the bridge takes it to the session securely and fills in your ' +
    "slot's name and password, so nothing has to be typed in the game.",
  bridgeHowTitle: 'How to use it',
  bridgeHow:
    'Download it for your system and start it: its page opens in your browser. Create a key here and paste it ' +
    'there. Pick the session and the slot, Open, and enter the address it shows (localhost:<port>) in the game.',
  bridgeWindows: 'The app has no Windows code signature, so Windows asks first: More info, then Run anyway.',
  bridgeMacos:
    "The app isn't notarised by Apple: right-click it, Open, then Open again. Or in the Terminal: xattr -d " +
    'com.apple.quarantine <file>',
  bridgeLinux: 'Make it executable first: chmod +x <file>',
  makeKey: 'Create key',
  /** Under a new key: shown once, works until `until`. */
  keyMade(until: string): string {
    return `Paste it into the bridge. It is shown only now and works until ${until}; you can end it under Your ` +
      'account.';
  },
  /** Folds the bridge away, or opens it again. */
  foldBridge: 'Collapse',
  openBridge: 'Expand',
  /** The server copied as shown (host:port), its host, its port, or as a wss:// address. */
  copyAsShown: 'As shown',
  copyHost: 'Host',
  copyPort: 'Port',
  copyWss: 'wss:// address',
};

export type ConnectionTexts = typeof englishConnection;

export const germanConnection: ConnectionTexts = {
  title: 'Deine Verbindung',
  loggedInAs(name: string): string {
    return `Angemeldet als ${name}`;
  },
  watching: 'Zuschauer',
  support: 'Support',
  sessionManager: 'Session-Manager',
  server: 'Server',
  watcherNote: 'Du schaust bei dieser Session zu: keine Slots; das Spoiler-Log gibt es, sobald sie beendet ist.',
  supportNote: 'Du unterstützt diese Session: Du hilfst ihren Spielern unten.',
  notPlaying: 'Du spielst in dieser Session nicht mit.',
  slotsAppear: 'Deine Slots erscheinen hier, sobald der Seed läuft.',
  slot: 'Slot',
  password: 'Passwort',
  hide: 'Verbergen',
  show: 'Zeigen',
  patchFiles: 'Patch-Dateien',
  noPatchFiles: 'Keine für diesen Slot: Sein Spiel braucht keinen Patch.',
  hostedNote:
    'Dieser Slot wird gehostet: Sein Spiel läuft als eigener Server. Tritt diesem Server mit deinem Spiel bei; ' +
    'seine Patch-Dateien stehen unten.',
  lockedNote:
    'Dieser Slot ist noch gesperrt: Er kann sich verbinden, sobald sein Schlüssel gefunden ist (das Dashboard ' +
    'zeigt, wo). Bis dahin gibt es nichts einzutragen.',
  hostedManagerNote:
    'Dieser Slot wird gehostet: Sein Spiel läuft als eigener Server, dem die Spieler beitreten. Richte diesen ' +
    'Server mit dieser Verbindung ein.',
  download: 'Herunterladen',
  patchHowTo:
    'Die Datei deines Slots aus dem Seed: ein Patch oder bei manchen Spielen eine Mod. Einen Patch öffnest du ' +
    'mit dem Archipelago Launcher (Open Patch) zusammen mit deiner eigenen Kopie des Spiels (dem ROM); der ' +
    'Launcher legt das gepatchte Spiel daneben und kann es mit seinem Client starten. Mods kommen dorthin, wo ' +
    'es die Archipelago-Anleitung des Spiels sagt.',
  bridge: 'Randogeddon Bridge',
  downloads(version: string): string {
    return `Downloads · ${version}`;
  },
  checksums: 'Prüfsummen',
  signature: 'Signatur',
  signingKey: 'Schlüssel',
  fingerprintHint:
    'Der Fingerabdruck des Schlüssels, der die Bridge signiert, fest in dieses Dashboard eingebaut: Prüfe einen ' +
    'Download nur mit einem Schlüssel, der genau diesen hat, sonst vertraue ihm nicht.',
  bridgeWhatTitle: 'Was sie ist',
  bridgeWhat:
    'Eine kleine App für deinen PC, für Spiele, deren Client sich nicht sicher (TLS) verbinden kann. ' +
    'Randogeddon lässt nur sichere Verbindungen herein.',
  bridgeDoesTitle: 'Was sie tut',
  bridgeDoes:
    'Das Spiel verbindet sich mit localhost auf deinem PC; die Bridge bringt es sicher zur Session und trägt ' +
    'Name und Passwort deines Slots ein; im Spiel musst du nichts eingeben.',
  bridgeHowTitle: 'So nutzt du sie',
  bridgeHow:
    'Lade sie für dein System herunter und starte sie: Ihre Seite öffnet sich im Browser. Erstelle hier einen ' +
    'Schlüssel und füge ihn dort ein. Wähle Session und Slot, Öffnen, und gib die gezeigte Adresse ' +
    '(localhost:<Port>) im Spiel ein.',
  bridgeWindows:
    'Die App hat keine Windows-Signatur, deshalb fragt Windows erst nach: Weitere Informationen, dann Trotzdem ' +
    'ausführen.',
  bridgeMacos:
    'Die App ist nicht von Apple beglaubigt: Rechtsklick, Öffnen, dann noch einmal Öffnen. Oder im Terminal: ' +
    'xattr -d com.apple.quarantine <Datei>',
  bridgeLinux: 'Erst ausführbar machen: chmod +x <Datei>',
  makeKey: 'Schlüssel erstellen',
  keyMade(until: string): string {
    return `Füge ihn in die Bridge ein. Er wird nur jetzt gezeigt und gilt bis ${until}; beenden kannst du ihn ` +
      'unter Dein Konto.';
  },
  foldBridge: 'Einklappen',
  openBridge: 'Aufklappen',
  copyAsShown: 'Wie angezeigt',
  copyHost: 'Host',
  copyPort: 'Port',
  copyWss: 'wss://-Adresse',
};
