package net.eratiem.randogeddon.shared.i18n

import net.eratiem.randogeddon.shared.PackLogicStatus

/** The overviews of a person and of a slot, opened from the dashboard. */
interface DialogTexts {
  fun personLine(slots: Int, checked: Int, total: Int, online: Boolean): String
  val played: String
  val goals: String
  val locked: String
  val hintPoints: String
  val slots: String
  /** A slot of the person: `12 / 340 · 2h 5m played · done 20:15`. */
  fun slotLine(checked: Int, total: Int, played: String, doneAt: String?): String
  fun openHints(name: String, n: Int): String
  val none: String
  /** `{location} · in {finder} · for {receiver}`. */
  val hintWhereFor: String
  fun connections(n: Int): String
  val noClientYet: String
  /** A connection: `seen playing 18:02 – 19:40`, `… – now`. */
  fun connection(implicit: Boolean, start: String, end: String?): String
  val recentActivity: String
  val nothingYet: String
  // The slot
  fun slotHeading(game: String, checked: Int, total: Int, percent: String): String
  val loading: String
  val sessions: String
  val status: String
  val online: String
  val offline: String
  fun receivedItems(n: Int): String
  val filter: String
  /** A long list's page: which of how many, and its arrows. */
  fun rangeOf(from: String, to: String, total: String): String
  val previousPage: String
  val nextPage: String
  /** After the item: `from Bob-HK · Crossroads`. */
  fun from(sender: String, location: String?): String
  fun remainingChecks(n: Int): String
  /** The slot panel's tabs, by key: checks, transported, connections (and map). */
  fun tab(key: String): String
  fun availableChecks(n: Int): String
  /** Its logic isn't known: not running for it (a seed from elsewhere, a race), or not yet. */
  val availableUnknown: String
  fun sentItems(n: Int): String
  /** A sent item's receiver and the location it was at. */
  fun to(receiver: String, location: String): String
  /** The map's filter that shows every location; [mapOpen] and [mapAvailable] are its states (and its other filters). */
  val mapAll: String
  val mapChecked: String
  val mapOpen: String
  val mapAvailable: String
  /** What a checked location held, and whom it went to. */
  fun mapFound(item: String, receiver: String): String
  /** A box of the map: how many of its locations are checked. */
  fun mapRegion(checked: Int, total: Int): String
  /** A region the slot's logic can't reach now (its box, the map's legend with how many there are). */
  val mapBlocked: String
  /** A lock panel of the map, under the item that opens what lies behind it (or [several]: one is enough); never where it is. */
  fun mapOpensWith(several: Boolean): String
  /** A panel of the generated map: how many connections besides the tree it has (drawn while the pointer is on it). */
  fun mapConnections(count: Int): String
  /** The generated map's button that draws every connection besides the tree at once. */
  val mapConnectionsToggle: String
  /** The map's size: up to the whole window, then to full screen, and back a step. */
  val mapToWindow: String
  val mapToFullScreen: String
  val mapSmaller: String
  /** No map known for the slot. */
  val mapNone: String
  /**
   * The Map tab's views, the tabs of the map's frame, and what each is (their tips): the map generated from the
   * session's logic, the game's map coloured by the session's logic, the game's map coloured by the pack's own logic.
   */
  val mapGenerated: String
  val mapMixed: String
  val mapPackView: String
  val mapGeneratedTip: String
  val mapMixedTip: String
  val mapPackViewTip: String
  /** The line under the map's frame: what the view shows (the generated map, the game's map by the session's logic). */
  val mapLineGenerated: String
  val mapLineMixed: String
  /** The pack's view while PopTracker reports now. */
  val mapLinePackLive: String
  /**
   * The pack's view while PopTracker doesn't report: its last known available checks, [why] ([mapPackWhy]); or none
   * known ([mapNotKnown]); the slot still locked, nothing available ([mapSlotLocked]).
   */
  fun mapLastKnown(why: String): String
  fun mapNotKnown(why: String): String
  val mapSlotLocked: String
  /**
   * Why the pack's own logic isn't live, after [mapLastKnown] or [mapNotKnown]: its last answer's [status]; `null`: no
   * answer, one failed ([answered]) or the first is still being asked for.
   */
  fun mapPackWhy(status: PackLogicStatus?, answered: Boolean): String
  /**
   * The state of the pack's own logic (PopTracker's), in one line: it runs, it is starting, or why it isn't there
   * ([PackLogicStatus]); the item grid's line where nothing of its items is known.
   */
  fun mapPackLogic(status: PackLogicStatus): String
  /**
   * A check's state by the pack's own logic beside reachable ([mapAvailable]) and not ([mapBlocked]): only out of the
   * game's order (a glitch, a trick), or to be looked at and not taken; in the legend, and after a check in a note.
   */
  val mapSequenceBreak: String
  val mapInspect: String
  val mapSequenceBreakNote: String
  val mapInspectNote: String
  /** The game's map's toggle beside its maps' choice: the map shown follows the one the pack shows; what it does. */
  val mapFollow: String
  val mapFollowTip: String
  /** The game's map's zoom: a step larger, a step smaller, back to the whole map; the toggle that keeps it whole. */
  val mapZoomIn: String
  val mapZoomOut: String
  val mapFit: String
  val mapAutoFit: String
  /** A map of the game's tracker pack whose image isn't there (none in the pack, or it doesn't load): its places listed. */
  val mapImageMissing: String
  /** The slot's checks no place of the game's maps stands for: how many, and how many of them are available now. */
  fun mapUnplaced(n: Int, available: Int): String
  /** After a long list of a place's checks cut short: how many more it has. */
  fun mapMore(n: Int): String
  /**
   * The tracker pack's item grid with the map: the switch between its two layouts, the pack's compact one (its
   * broadcast layout) and all the item grids of its main one.
   */
  val itemsCompact: String
  val itemsAll: String
  /** The grid's line while PopTracker doesn't run for the slot: the items as it reported them last, [ago] ("5m ago"). */
  fun itemsLastKnown(ago: String): String
  /** Nothing known of the items yet: PopTracker is starting for the slot, or doesn't run now (only with the game server). */
  val itemsStarting: String
  val itemsNotKnown: String
  /** The large map's button that shows or hides the item grid beside it. */
  val itemsToggle: String
  /** An item's note on the grid: how many it has, and of how many where the pack sets a most ([max]; -1: none). */
  fun itemCount(count: Int, max: Int): String
  val allDone: String
  /** A dialog's buttons at its top right: closes it, or goes back to the view it was opened from (a page too). */
  val close: String
  val back: String
}

/** *Your connection* on the dashboard: where to connect, the user's slots, their passwords and files. */
interface ConnectionTexts {
  val title: String
  fun loggedInAs(name: String): String
  val watching: String
  val support: String
  val sessionManager: String
  val server: String
  val watcherNote: String
  val supportNote: String
  val notPlaying: String
  val slotsAppear: String
  val slot: String
  val password: String
  val hide: String
  val show: String
  /** The heading of the slot's files. */
  val patchFiles: String
  val noPatchFiles: String
  /** A hosted slot in *Your connection*: for its players, and for its Session-Managers (who see its connection). */
  val hostedNote: String
  /** A slot still locked: nothing to connect until its key is found. */
  val lockedNote: String
  val hostedManagerNote: String
  val download: String
  /** How to use a slot's file (the ⓘ next to it). */
  val patchHowTo: String
  // Randogeddon Bridge
  val bridge: String
  /** The heading of the bridge's downloads, of [version]. */
  fun downloads(version: String): String
  /** The button for the builds' checksums (the file `SHA256SUMS`). */
  val checksums: String
  /** The buttons for the checksums' signature and the key it is checked with. */
  val signature: String
  val signingKey: String
  /** Under the signing key's fingerprint (from the web app's own build): a download's key must have it. */
  val fingerprintHint: String
  /** The bridge's ⓘ, in parts: what it is, what it does, how to use it, then starting it on each system. */
  val bridgeWhatTitle: String
  val bridgeWhat: String
  val bridgeDoesTitle: String
  val bridgeDoes: String
  val bridgeHowTitle: String
  val bridgeHow: String
  val bridgeWindows: String
  val bridgeMacos: String
  val bridgeLinux: String
  val makeKey: String
  /** Under a new key: shown once, works until [until]. */
  fun keyMade(until: String): String
  /** Folds the bridge away, or opens it again. */
  val foldBridge: String
  val openBridge: String
  /** The server copied as shown (host:port), its host, its port, or as a wss:// address. */
  val copyAsShown: String
  val copyHost: String
  val copyPort: String
  val copyWss: String
}

internal object EnglishDialogs : DialogTexts {
  override fun personLine(slots: Int, checked: Int, total: Int, online: Boolean) =
    "$slots ${if (slots == 1) "slot" else "slots"} · $checked / $total checks${if (online) " · online" else ""}"
  override val played = "Played"
  override val goals = "Goals"
  override val locked = "Locked"
  override val hintPoints = "Hint points"
  override val slots = "Slots"
  override fun slotLine(checked: Int, total: Int, played: String, doneAt: String?) =
    "$checked / $total · $played played${doneAt?.let { " · done $it" } ?: ""}"
  override fun openHints(name: String, n: Int) = "Open hints for $name ($n)"
  override val none = "None."
  override val hintWhereFor = "{location} · in {finder} · for {receiver}"
  override fun connections(n: Int) = "Connections ($n)"
  override val noClientYet = "No game client seen yet."
  override fun connection(implicit: Boolean, start: String, end: String?) =
    "${if (implicit) "seen playing " else ""}$start – ${end ?: "now"}"
  override val recentActivity = "Recent activity"
  override val nothingYet = "Nothing yet."
  override fun slotHeading(game: String, checked: Int, total: Int, percent: String) = "$game · $checked / $total checks ($percent%)"
  override val loading = "Loading…"
  override val sessions = "Sessions"
  override val status = "Status"
  override val online = "online"
  override val offline = "offline"
  override fun receivedItems(n: Int) = "Received items ($n)"
  override val filter = "Filter…"
  override fun rangeOf(from: String, to: String, total: String) = "$from–$to of $total"
  override val previousPage = "Previous"
  override val nextPage = "Next"
  override fun from(sender: String, location: String?) = "  from $sender${location?.let { " · $it" } ?: ""}"
  override fun remainingChecks(n: Int) = "Remaining checks ($n)"
  override fun tab(key: String) = when (key) {
    "checks" -> "Checks"
    "transported" -> "Transported items"
    "connections" -> "Connections"
    "map" -> "Map"
    else -> key
  }
  override fun availableChecks(n: Int) = "Available now ($n)"
  override val availableUnknown = "Not known: the session's logic doesn't run for this slot."
  override fun sentItems(n: Int) = "Sent items ($n)"
  override fun to(receiver: String, location: String) = "  to $receiver · $location"
  override val mapAll = "All"
  override val mapChecked = "Checked"
  override val mapOpen = "Open"
  override val mapAvailable = "Available now"
  override fun mapFound(item: String, receiver: String) = "Held $item for $receiver"
  override fun mapRegion(checked: Int, total: Int) = if (total == 0) "No locations: a way through" else "$checked of $total checked"
  override val mapBlocked = "Not reachable yet"
  override fun mapOpensWith(several: Boolean) = if (several) "One of these opens what lies behind" else "Missing: opens what lies behind"
  override fun mapConnections(count: Int) =
    if (count == 1) "1 connection besides the tree: a click keeps it shown" else "$count connections besides the tree: a click keeps them shown"
  override val mapConnectionsToggle = "Show all connections besides the tree"
  override val mapToWindow = "Fill the window"
  override val mapToFullScreen = "Full screen"
  override val mapSmaller = "Smaller"
  override val mapNone =
    "No map yet: it comes from the session's logic while that runs (not for a seed from elsewhere or a race)."
  override val mapGenerated = "Generated"
  override val mapMixed = "Mixed"
  override val mapPackView = "Pack logic"
  override val mapGeneratedTip = "A map made from the session's logic: its regions and what connects them"
  override val mapMixedTip = "The game's map from its tracker pack, coloured by the session's logic"
  override val mapPackViewTip = "The game's map, coloured by the pack's own logic (PopTracker)"
  override val mapLineGenerated = "Made from the session's logic"
  override val mapLineMixed = "The game's map, coloured by the session's logic"
  override val mapLinePackLive = "The pack's own logic (PopTracker) · live"
  override fun mapLastKnown(why: String) = "As the pack last saw it: $why"
  override fun mapNotKnown(why: String) = "Nothing known from the pack yet: $why"
  override val mapSlotLocked = "This slot is still locked: nothing is available until its key is found"
  override fun mapPackWhy(status: PackLogicStatus?, answered: Boolean) = when (status) {
    null -> if (answered) "its logic didn't answer" else "asking its logic…"
    PackLogicStatus.RUNNING -> "its logic runs"
    PackLogicStatus.STARTING -> "its logic is starting"
    PackLogicStatus.NO_POPTRACKER -> "its logic isn't available on this server"
    PackLogicStatus.NO_PACK -> "this game has no tracker pack"
    PackLogicStatus.SERVER_NOT_RUNNING -> "the game server isn't running"
    PackLogicStatus.BUSY -> "its logic is busy for other slots"
    PackLogicStatus.FAILED -> "its logic didn't start, it is tried again in a minute"
    PackLogicStatus.GATEWAY_UNAVAILABLE -> "its logic can't be reached at the moment"
    PackLogicStatus.SLOT_LOCKED -> "this slot is still locked"
  }
  override fun mapPackLogic(status: PackLogicStatus) = when (status) {
    PackLogicStatus.RUNNING -> "The pack's own logic (PopTracker)"
    PackLogicStatus.STARTING -> "The pack's own logic is starting…"
    PackLogicStatus.NO_POPTRACKER -> "The pack's own logic isn't available on this server"
    PackLogicStatus.NO_PACK -> "This game has no tracker pack"
    PackLogicStatus.SERVER_NOT_RUNNING -> "The pack's own logic runs only while the game server does"
    PackLogicStatus.BUSY -> "The pack's own logic is busy for other slots: try again later"
    PackLogicStatus.FAILED -> "The pack's own logic didn't start: it is tried again in a minute"
    PackLogicStatus.GATEWAY_UNAVAILABLE -> "The pack's own logic can't be reached at the moment"
    PackLogicStatus.SLOT_LOCKED -> "This slot is still locked: the pack's own logic starts once its key is found"
  }
  override val mapSequenceBreak = "Sequence break"
  override val mapInspect = "Visible only"
  override val mapSequenceBreakNote = "sequence break"
  override val mapInspectNote = "visible only"
  override val mapFollow = "Follow"
  override val mapFollowTip =
    "Shows the map the pack switches to, as PopTracker does. A map picked by hand stays until the pack switches to another."
  override val mapZoomIn = "Zoom in"
  override val mapZoomOut = "Zoom out"
  override val mapFit = "Show the whole map (or double-click it)"
  override val mapAutoFit =
    "Auto-fit: the whole map stays in its frame when it changes size or another map is shown. Zooming or moving the map turns it off."
  override val mapImageMissing = "This map's image isn't available. Its places:"
  override fun mapUnplaced(n: Int, available: Int) =
    "Not on this map: $n ${if (n == 1) "check" else "checks"}${if (available > 0) " ($available available)" else ""}"
  override fun mapMore(n: Int) = "and $n more"
  override val itemsCompact = "Compact"
  override val itemsAll = "All"
  override fun itemsLastKnown(ago: String) = "As the pack's own tracker last saw it, $ago"
  override val itemsStarting = "The pack's own tracker is starting…"
  override val itemsNotKnown = "Not known yet: the pack's own tracker runs while the game server is awake"
  override val itemsToggle = "Show or hide the pack's items"
  override fun itemCount(count: Int, max: Int) = if (max >= 0) "$count of $max" else "$count"
  override val allDone = "All done!"
  override val close = "Close"
  override val back = "Back"
}

internal object GermanDialogs : DialogTexts {
  override fun personLine(slots: Int, checked: Int, total: Int, online: Boolean) =
    "$slots ${if (slots == 1) "Slot" else "Slots"} · $checked / $total Checks${if (online) " · online" else ""}"
  override val played = "Gespielt"
  override val goals = "Ziele"
  override val locked = "Gesperrt"
  override val hintPoints = "Hinweispunkte"
  override val slots = "Slots"
  override fun slotLine(checked: Int, total: Int, played: String, doneAt: String?) =
    "$checked / $total · $played gespielt${doneAt?.let { " · fertig $it" } ?: ""}"
  override fun openHints(name: String, n: Int) = "Offene Hinweise für $name ($n)"
  override val none = "Keine."
  override val hintWhereFor = "{location} · in {finder} · für {receiver}"
  override fun connections(n: Int) = "Verbindungen ($n)"
  override val noClientYet = "Noch kein Spiel-Client gesehen."
  override fun connection(implicit: Boolean, start: String, end: String?) =
    "${if (implicit) "beim Spielen gesehen " else ""}$start – ${end ?: "jetzt"}"
  override val recentActivity = "Letzte Aktivität"
  override val nothingYet = "Noch nichts."
  override fun slotHeading(game: String, checked: Int, total: Int, percent: String) = "$game · $checked / $total Checks ($percent %)"
  override val loading = "Lädt…"
  override val sessions = "Sessions"
  override val status = "Status"
  override val online = "online"
  override val offline = "offline"
  override fun receivedItems(n: Int) = "Erhaltene Items ($n)"
  override val filter = "Filtern…"
  override fun rangeOf(from: String, to: String, total: String) = "$from–$to von $total"
  override val previousPage = "Zurück"
  override val nextPage = "Weiter"
  override fun from(sender: String, location: String?) = "  von $sender${location?.let { " · $it" } ?: ""}"
  override fun remainingChecks(n: Int) = "Offene Checks ($n)"
  override fun tab(key: String) = when (key) {
    "checks" -> "Checks"
    "transported" -> "Transportierte Items"
    "connections" -> "Verbindungen"
    "map" -> "Karte"
    else -> key
  }
  override fun availableChecks(n: Int) = "Jetzt erreichbar ($n)"
  override val availableUnknown = "Nicht bekannt: Die Logik der Session läuft für diesen Slot nicht."
  override fun sentItems(n: Int) = "Gesendete Items ($n)"
  override fun to(receiver: String, location: String) = "  an $receiver · $location"
  override val mapAll = "Alle"
  override val mapChecked = "Gecheckt"
  override val mapOpen = "Offen"
  override val mapAvailable = "Jetzt erreichbar"
  override fun mapFound(item: String, receiver: String) = "Enthielt $item für $receiver"
  override fun mapRegion(checked: Int, total: Int) = if (total == 0) "Keine Orte: ein Durchgang" else "$checked von $total gecheckt"
  override val mapBlocked = "Noch nicht erreichbar"
  override fun mapOpensWith(several: Boolean) = if (several) "Eines davon öffnet, was dahinter liegt" else "Fehlt: öffnet, was dahinter liegt"
  override fun mapConnections(count: Int) =
    if (count == 1) "1 Verbindung neben dem Baum: Ein Klick hält sie sichtbar" else "$count Verbindungen neben dem Baum: Ein Klick hält sie sichtbar"
  override val mapConnectionsToggle = "Alle Verbindungen neben dem Baum zeigen"
  override val mapToWindow = "Fenster füllen"
  override val mapToFullScreen = "Vollbild"
  override val mapSmaller = "Kleiner"
  override val mapNone =
    "Noch keine Karte: Sie kommt von der Logik der Session, solange diese läuft (nicht bei einem Seed von anderswo oder einem Race)."
  override val mapGenerated = "Erzeugt"
  override val mapMixed = "Gemischt"
  override val mapPackView = "Pack-Logik"
  override val mapGeneratedTip = "Eine Karte aus der Logik der Session: ihre Regionen und was sie verbindet"
  override val mapMixedTip = "Die Karte des Spiels aus seinem Tracker-Pack, gefärbt nach der Logik der Session"
  override val mapPackViewTip = "Die Karte des Spiels, gefärbt nach der eigenen Logik des Packs (PopTracker)"
  override val mapLineGenerated = "Aus der Logik der Session erzeugt"
  override val mapLineMixed = "Die Karte des Spiels, gefärbt nach der Logik der Session"
  override val mapLinePackLive = "Die eigene Logik des Packs (PopTracker) · live"
  override fun mapLastKnown(why: String) = "So, wie das Pack es zuletzt sah: $why"
  override fun mapNotKnown(why: String) = "Vom Pack ist noch nichts bekannt: $why"
  override val mapSlotLocked = "Dieser Slot ist noch gesperrt: Nichts ist erreichbar, bis sein Schlüssel gefunden ist"
  override fun mapPackWhy(status: PackLogicStatus?, answered: Boolean) = when (status) {
    null -> if (answered) "seine Logik hat nicht geantwortet" else "seine Logik wird gefragt…"
    PackLogicStatus.RUNNING -> "seine Logik läuft"
    PackLogicStatus.STARTING -> "seine Logik startet"
    PackLogicStatus.NO_POPTRACKER -> "seine Logik gibt es auf diesem Server nicht"
    PackLogicStatus.NO_PACK -> "für dieses Spiel gibt es kein Tracker-Pack"
    PackLogicStatus.SERVER_NOT_RUNNING -> "der Spielserver läuft nicht"
    PackLogicStatus.BUSY -> "seine Logik ist für andere Slots belegt"
    PackLogicStatus.FAILED -> "seine Logik ist nicht gestartet, in einer Minute wird es neu versucht"
    PackLogicStatus.GATEWAY_UNAVAILABLE -> "seine Logik ist gerade nicht erreichbar"
    PackLogicStatus.SLOT_LOCKED -> "dieser Slot ist noch gesperrt"
  }
  override fun mapPackLogic(status: PackLogicStatus) = when (status) {
    PackLogicStatus.RUNNING -> "Die eigene Logik des Packs (PopTracker)"
    PackLogicStatus.STARTING -> "Die eigene Logik des Packs startet…"
    PackLogicStatus.NO_POPTRACKER -> "Die eigene Logik des Packs gibt es auf diesem Server nicht"
    PackLogicStatus.NO_PACK -> "Für dieses Spiel gibt es kein Tracker-Pack"
    PackLogicStatus.SERVER_NOT_RUNNING -> "Die eigene Logik des Packs läuft nur, solange der Spielserver läuft"
    PackLogicStatus.BUSY -> "Die eigene Logik des Packs ist für andere Slots belegt: später noch einmal versuchen"
    PackLogicStatus.FAILED -> "Die eigene Logik des Packs ist nicht gestartet: in einer Minute wird es neu versucht"
    PackLogicStatus.GATEWAY_UNAVAILABLE -> "Die eigene Logik des Packs ist gerade nicht erreichbar"
    PackLogicStatus.SLOT_LOCKED -> "Dieser Slot ist noch gesperrt: Die eigene Logik des Packs startet, sobald sein Schlüssel gefunden ist"
  }
  override val mapSequenceBreak = "Sequenzbruch"
  override val mapInspect = "Nur sichtbar"
  override val mapSequenceBreakNote = "Sequenzbruch"
  override val mapInspectNote = "nur sichtbar"
  override val mapFollow = "Folgen"
  override val mapFollowTip =
    "Zeigt die Karte, zu der das Pack wechselt, wie PopTracker. Eine von Hand gewählte Karte bleibt, bis das Pack zu einer anderen wechselt."
  override val mapZoomIn = "Vergrößern"
  override val mapZoomOut = "Verkleinern"
  override val mapFit = "Ganze Karte zeigen (oder doppelt hineinklicken)"
  override val mapAutoFit =
    "Automatisch einpassen: Die ganze Karte bleibt in ihrem Rahmen, wenn er seine Größe ändert oder eine andere Karte gezeigt wird. Zoomen oder Verschieben schaltet es aus."
  override val mapImageMissing = "Das Bild dieser Karte ist nicht verfügbar. Ihre Orte:"
  override fun mapUnplaced(n: Int, available: Int) =
    "Nicht auf dieser Karte: $n ${if (n == 1) "Check" else "Checks"}${if (available > 0) " ($available erreichbar)" else ""}"
  override fun mapMore(n: Int) = "und $n weitere"
  override val itemsCompact = "Kompakt"
  override val itemsAll = "Alle"
  override fun itemsLastKnown(ago: String) = "So, wie der eigene Tracker des Packs es zuletzt sah, $ago"
  override val itemsStarting = "Der eigene Tracker des Packs startet…"
  override val itemsNotKnown = "Noch nicht bekannt: Der eigene Tracker des Packs läuft, solange der Spielserver wach ist"
  override val itemsToggle = "Die Items des Packs zeigen oder verbergen"
  override fun itemCount(count: Int, max: Int) = if (max >= 0) "$count von $max" else "$count"
  override val allDone = "Alles erledigt!"
  override val close = "Schließen"
  override val back = "Zurück"
}

internal object EnglishConnection : ConnectionTexts {
  override val title = "Your connection"
  override fun loggedInAs(name: String) = "Logged in as $name"
  override val watching = "Watching"
  override val support = "Support"
  override val sessionManager = "Session-Manager"
  override val server = "Server"
  override val watcherNote = "You're watching this session: no slots; the spoiler log opens once it has finished."
  override val supportNote = "You support this session: you help its players below."
  override val notPlaying = "You don't play in this session."
  override val slotsAppear = "Your slots appear here once the seed is running."
  override val slot = "Slot"
  override val password = "Password"
  override val hide = "Hide"
  override val show = "Show"
  override val patchFiles = "Patch files"
  override val noPatchFiles = "None for this slot: its game needs no patch."
  override val hostedNote = "This slot is hosted: its game runs as a server of its own. Join that server with your " +
    "game; its patch files are below."
  override val lockedNote = "This slot is still locked: it can connect once its key is found (the dashboard shows " +
    "where). Until then there is nothing to enter."
  override val hostedManagerNote = "This slot is hosted: its game runs as a server of its own, which the players join. " +
    "Set that server up with this connection."
  override val download = "Download"
  override val patchHowTo = "Your slot's file from the seed: a patch, or a mod for some games. A patch is opened " +
    "with the Archipelago Launcher (Open Patch) together with your own copy of the game (the ROM); the Launcher writes " +
    "the patched game next to it and can start it with its client. Mods go where the game's Archipelago guide says."
  override val bridge = "Randogeddon Bridge"
  override fun downloads(version: String) = "Downloads · $version"
  override val checksums = "Checksums"
  override val signature = "Signature"
  override val signingKey = "Key"
  override val fingerprintHint = "The fingerprint of the key that signs the bridge, built into this dashboard: check " +
    "a download only with a key that has exactly this one, else don't trust it."
  override val bridgeWhatTitle = "What it is"
  override val bridgeWhat = "A small app for your PC, for games whose client can't connect securely (TLS). Randogeddon " +
    "only lets secure connections in."
  override val bridgeDoesTitle = "What it does"
  override val bridgeDoes = "The game connects to localhost on your PC; the bridge takes it to the session securely and " +
    "fills in your slot's name and password, so nothing has to be typed in the game."
  override val bridgeHowTitle = "How to use it"
  override val bridgeHow = "Download it for your system and start it: its page opens in your browser. Create a key " +
    "here and paste it there. Pick the session and the slot, Open, and enter the address it shows (localhost:<port>) " +
    "in the game."
  override val bridgeWindows = "The app has no Windows code signature, so Windows asks first: More info, then Run anyway."
  override val bridgeMacos = "The app isn't notarised by Apple: right-click it, Open, then Open again. Or in the Terminal: " +
    "xattr -d com.apple.quarantine <file>"
  override val bridgeLinux = "Make it executable first: chmod +x <file>"
  override val makeKey = "Create key"
  override fun keyMade(until: String) =
    "Paste it into the bridge. It is shown only now and works until $until; you can end it under Your account."
  override val foldBridge = "Collapse"
  override val openBridge = "Expand"
  override val copyAsShown = "As shown"
  override val copyHost = "Host"
  override val copyPort = "Port"
  override val copyWss = "wss:// address"
}

internal object GermanConnection : ConnectionTexts {
  override val title = "Deine Verbindung"
  override fun loggedInAs(name: String) = "Angemeldet als $name"
  override val watching = "Zuschauer"
  override val support = "Support"
  override val sessionManager = "Session-Manager"
  override val server = "Server"
  override val watcherNote = "Du schaust bei dieser Session zu: keine Slots; das Spoiler-Log gibt es, sobald sie beendet ist."
  override val supportNote = "Du unterstützt diese Session: Du hilfst ihren Spielern unten."
  override val notPlaying = "Du spielst in dieser Session nicht mit."
  override val slotsAppear = "Deine Slots erscheinen hier, sobald der Seed läuft."
  override val slot = "Slot"
  override val password = "Passwort"
  override val hide = "Verbergen"
  override val show = "Zeigen"
  override val patchFiles = "Patch-Dateien"
  override val noPatchFiles = "Keine für diesen Slot: Sein Spiel braucht keinen Patch."
  override val hostedNote = "Dieser Slot wird gehostet: Sein Spiel läuft als eigener Server. Tritt diesem Server mit " +
    "deinem Spiel bei; seine Patch-Dateien stehen unten."
  override val lockedNote = "Dieser Slot ist noch gesperrt: Er kann sich verbinden, sobald sein Schlüssel gefunden ist " +
    "(das Dashboard zeigt, wo). Bis dahin gibt es nichts einzutragen."
  override val hostedManagerNote = "Dieser Slot wird gehostet: Sein Spiel läuft als eigener Server, dem die Spieler " +
    "beitreten. Richte diesen Server mit dieser Verbindung ein."
  override val download = "Herunterladen"
  override val patchHowTo = "Die Datei deines Slots aus dem Seed: ein Patch oder bei manchen Spielen eine Mod. Einen " +
    "Patch öffnest du mit dem Archipelago Launcher (Open Patch) zusammen mit deiner eigenen Kopie des Spiels (dem ROM); " +
    "der Launcher legt das gepatchte Spiel daneben und kann es mit seinem Client starten. Mods kommen dorthin, wo es " +
    "die Archipelago-Anleitung des Spiels sagt."
  override val bridge = "Randogeddon Bridge"
  override fun downloads(version: String) = "Downloads · $version"
  override val checksums = "Prüfsummen"
  override val signature = "Signatur"
  override val signingKey = "Schlüssel"
  override val fingerprintHint = "Der Fingerabdruck des Schlüssels, der die Bridge signiert, fest in dieses Dashboard " +
    "eingebaut: Prüfe einen Download nur mit einem Schlüssel, der genau diesen hat, sonst vertraue ihm nicht."
  override val bridgeWhatTitle = "Was sie ist"
  override val bridgeWhat = "Eine kleine App für deinen PC, für Spiele, deren Client sich nicht sicher (TLS) verbinden " +
    "kann. Randogeddon lässt nur sichere Verbindungen herein."
  override val bridgeDoesTitle = "Was sie tut"
  override val bridgeDoes = "Das Spiel verbindet sich mit localhost auf deinem PC; die Bridge bringt es sicher zur Session " +
    "und trägt Name und Passwort deines Slots ein; im Spiel musst du nichts eingeben."
  override val bridgeHowTitle = "So nutzt du sie"
  override val bridgeHow = "Lade sie für dein System herunter und starte sie: Ihre Seite öffnet sich im Browser. Erstelle " +
    "hier einen Schlüssel und füge ihn dort ein. Wähle Session und Slot, Öffnen, und gib die gezeigte Adresse " +
    "(localhost:<Port>) im Spiel ein."
  override val bridgeWindows = "Die App hat keine Windows-Signatur, deshalb fragt Windows erst nach: Weitere Informationen, dann Trotzdem " +
    "ausführen."
  override val bridgeMacos = "Die App ist nicht von Apple beglaubigt: Rechtsklick, Öffnen, dann noch einmal Öffnen. Oder im Terminal: " +
    "xattr -d com.apple.quarantine <Datei>"
  override val bridgeLinux = "Erst ausführbar machen: chmod +x <Datei>"
  override val makeKey = "Schlüssel erstellen"
  override fun keyMade(until: String) =
    "Füge ihn in die Bridge ein. Er wird nur jetzt gezeigt und gilt bis $until; beenden kannst du ihn unter Dein Konto."
  override val foldBridge = "Einklappen"
  override val openBridge = "Aufklappen"
  override val copyAsShown = "Wie angezeigt"
  override val copyHost = "Host"
  override val copyPort = "Port"
  override val copyWss = "wss://-Adresse"
}
