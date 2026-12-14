package net.eratiem.randogeddon.shared.i18n

import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.PlayerStatus

/** A session's dashboard: the overview tiles, the players and their slots, the hints. */
interface DashboardTexts {
  /** A Session-Manager of the session can't act for it at the moment. */
  val managerUnavailable: String
  val serverAsleep: String
  // The overview
  val overview: String
  val finished: String
  val slotsFinished: String
  val slots: String
  val everyoneOnline: String
  val items: String
  fun itemsOf(progression: String, traps: String): String
  val links: String
  fun linksOf(deaths: String, traps: String): String
  /** The tooltips of the Overview's pills (an icon and a number each): best one word. */
  val tipProgression: String
  val tipTraps: String
  val tipDeaths: String
  val tipOpen: String
  /** The game server's state in the Session tile, and how long it ran for this seed. */
  val serverOn: String
  val serverOff: String
  val tipUptime: String
  val unlocked: String
  val slotsOpened: String
  val hints: String
  fun notFoundYet(n: Int): String
  val playTime: String
  val allSlotsTogether: String
  val session: String
  /** Below the session's age: the game server's running time. */
  fun serverTime(duration: String, running: Boolean): String
  fun madeOn(date: String): String
  // The players
  val players: String
  fun playersSubtitle(players: Int, slots: Int): String
  val sortPlayer: String
  val sortProgress: String
  val sortActivity: String
  val waitingForServer: String
  fun deleted(name: String): String
  fun account(id: String, deleted: Boolean): String
  fun connections(n: Int): String
  /**
   * The tooltips of the players' pills (an icon and a number each): a person's slots done of all, locked, finishable,
   * play time; progression received and sent; the checks available now; deaths and traps it passed on (DeathLink,
   * TrapLink).
   */
  val tipDone: String
  val tipLocked: String
  val tipFinishable: String
  val tipPlayed: String
  val tipReceived: String
  val tipSent: String
  fun status(status: PlayerStatus): String
  /** Beside a slot's state: how long ago its last check was. */
  fun lastCheck(ago: String): String
  fun slot(name: String): String
  /** The two bars: checks in its own world, and those of them that hold a progression item. */
  val checksBar: String
  val progressionChecksBar: String
  /** Progression received, and sent to others (counts only: no totals for the players). */
  /** The checks a slot can make now (its logic's count), as a pill; its tooltip, and while the logic doesn't run. */
  val availableTip: String
  val availableLastKnown: String
  /**
   * The same pill where the count comes from the slot's tracker pack (PopTracker runs for it; the map mark at the
   * number): its tooltip while PopTracker reports, the last known count while it doesn't, and for several slots
   * together of which at least one is counted so.
   */
  val availablePackTip: String
  val availablePackLastKnown: String
  val availablePackSome: String
  /**
   * The slot panel's switch of which logic counts its available checks, where both know them (the tracker pack's and
   * the session's): its label, its two ways, and its tip.
   */
  val availableBy: String
  val availableByPack: String
  val availableByOurs: String
  val availableByTip: String
  /**
   * A slot whose goal is in reach with what it has now (its logic says so), as a pill before its state: its tooltip, and
   * while the logic doesn't run.
   */
  val finishableTip: String
  val finishableLastKnown: String
  /**
   * A slot whose logic couldn't be rebuilt exactly as its seed was made (its numbers are still shown): the available
   * pill's tip, and the banner above its checks and its map in its panel; [reason]: the logic's own words (for several
   * slots, one line each, by name).
   */
  /** A blank [reason] (for whoever may not read it) leaves out the logic's words. */
  fun availableMismatch(reason: String): String
  /** As [availableMismatch] for a count from the slot's tracker pack: only the checks it has no place for may be wrong. */
  fun availableMismatchPack(reason: String): String
  fun mismatchBanner(reason: String): String
  /** The session's logic in the top panel: its name, and its state as the tooltip. */
  val logic: String
  fun logicTip(status: LogicStatus): String
  /** The top panel's pills: what it is and its state, `Game server: live`, `Logic: running`. */
  fun statusPill(what: String, state: String): String
  val gameServer: String
  val pillLive: String
  val pillAsleep: String
  val pillOffline: String
  val pillReconnecting: String
  /** The logic's state in a word, for its pill. */
  fun logicShort(status: LogicStatus): String
  fun unlockedBy(name: String): String
  /** Added to it when the key's location was checked by a cheat. */
  val byServer: String
  fun keyHinted(where: String): String
  /** Where a hinted key is: `Crossroads (in Bob-HK)`. */
  fun hintPlace(location: String, slot: String): String
  /** Where a key hinted by its slot alone is: `somewhere in Bob-HK's world`. */
  fun hintWorld(slot: String): String
  fun waitingForKey(key: String): String
  fun points(n: Int): String
  val hintsFree: String
  fun hintsForPoints(hints: Int, points: Int): String
  // The hints
  fun hintsSubtitle(open: Int, total: Int): String
  val allPlayers: String
  val allSlots: String
  val hintNotFound: String
  val hintAllStates: String
  val hintFound: String
  val hintPriority: String
  val hintAvoid: String
  val hintNoPriority: String
  val hintUnmarked: String
  val noHintsYet: String
  val noHintsMatch: String
  /** The ⓘ on the hints' state: what it is, and each state (the pill's words) with what it means. */
  val hintStateTip: String
  val hintOpenMeaning: String
  val hintPriorityMeaning: String
  val hintNoPriorityMeaning: String
  val hintAvoidMeaning: String
  val hintFoundMeaning: String
  val columnFor: String
  val columnItem: String
  val columnCheck: String
  val columnInSlot: String
  /** A hint in one line, e.g. on a phone: `{receiver}'s {item}`. */
  val hintItem: String
  /** `{location} · in {finder}`. */
  val hintWhere: String
  /** A hint that names only the slot, in place of its location: `somewhere in {finder}'s world`. */
  val hintSomewhere: String
  /** Likewise in a person's open hints: `somewhere in {finder}'s world · for {receiver}`. */
  val hintSomewhereFor: String
  val pillFound: String
  val pillPriority: String
  val pillAvoid: String
  val pillNoPriority: String
  val pillOpen: String
}

/**
 * The live feed. Its lines are templates: `{name}` marks where a name goes (in its own style), so each language puts
 * them where its grammar wants them; every language has the same marks in a line (checked by a test).
 */
interface FeedTexts {
  val title: String
  val newestFirst: String
  val everyone: String
  val nothingYet: String
  val allEvents: String
  val progression: String
  val items: String
  val keysAndGoals: String
  val hints: String
  val connectionsAndChat: String
  val placeRight: String
  val placeLeft: String
  val placeBelow: String
  /** `{sender} found their {item}`. */
  val foundOwn: String
  /** `{sender} sent {item} to {receiver}`. */
  val sent: String
  val cheat: String
  /** `{sender} found the key: {slot} is unlocked!` */
  val unlocked: String
  val aSlot: String
  /** `{item} for {receiver}, handed out for the key to {slot}`: what a Lockageddon key hands out when it is found. */
  val handedOut: String
  val hint: String
  /** `{receiver}'s {item} is at {location} in {finder}`. */
  val hintLine: String
  /** A hint that names only the slot: `{receiver}'s {item} is somewhere in {finder}'s world`. */
  val hintSomewhereLine: String
  val found: String
  /** `{player} completed their goal!` */
  val goal: String
  /** `{player} released their remaining items`. */
  val released: String
  /** `{player} collected their items`. */
  val collected: String
  /** `{player} joined`. */
  val joined: String
  /** `{player} left`. */
  val left: String
  /** After an item a client took with `!getitem`. */
  val cheatMark: String
  val links: String
  /** `{player} died`, after the link's name. */
  val died: String
  /** `{player} set off {item}`, after the link's name. */
  val trapped: String
  val trappedSome: String
  val someone: String
  val nothingFound: String
  fun eventsOf(from: String, to: String, total: String): String
  val newer: String
  val older: String
  /** The feed's pin (kept on every view), and its floating window's fold. */
  val pin: String
  val unpin: String
  val fold: String
  val unfold: String
  /** The top panel's button that shows the feed on the dashboard, and the feed's own that hides it. */
  val show: String
  val hide: String
}

/** Under the top card while a session finishes, and once it has. */
interface FinishTexts {
  val ended: String
  val paused: String
  /** `Ended 14 Nov 2026, 18:21. This is how it ended; the spoiler log shows the whole seed.` */
  fun finishedAt(ended: Boolean, date: String): String
  val everySlotDone: String
  /** [left] as `m:ss`. */
  fun endsIn(left: String): String
  val spoilerLog: String
  val endNow: String
  val tip: String
}

internal object EnglishDashboard : DashboardTexts {
  override val managerUnavailable =
    "A Session-Manager of this session is unavailable right now. For help with managing it, contact an Administrator."
  override val serverAsleep =
    "The game server sleeps: nobody has played for a while. It starts by itself as soon as a player connects."
  override val overview = "Overview"
  override val finished = "Finished"
  override val slotsFinished = "slots done"
  override val slots = "Slots"
  override val everyoneOnline = "online now"
  override val items = "Items"
  override fun itemsOf(progression: String, traps: String) = "$progression progression · $traps traps"
  override val links = "Links"
  override fun linksOf(deaths: String, traps: String) = "$deaths deaths · $traps traps"
  override val tipProgression = "Progression"
  override val tipTraps = "Traps"
  override val tipDeaths = "Deaths"
  override val serverOn = "Running"
  override val serverOff = "Stopped"
  override val tipUptime = "Uptime"
  override val tipOpen = "Open"
  override val unlocked = "Unlocked"
  override val slotsOpened = "slots opened"
  override val hints = "Hints"
  override fun notFoundYet(n: Int) = "$n not found yet"
  override val playTime = "Play time"
  override val allSlotsTogether = "all slots together"
  override val session = "Session"
  override fun serverTime(duration: String, running: Boolean) =
    if (running) "game server running · $duration" else "game server ran $duration"
  override fun madeOn(date: String) = "made on $date"
  override val players = "Players"
  override fun playersSubtitle(players: Int, slots: Int) =
    "$players ${if (players == 1) "player" else "players"} · $slots ${if (slots == 1) "slot" else "slots"}"
  override val sortPlayer = "Sort: player"
  override val sortProgress = "Sort: progress"
  override val sortActivity = "Sort: last activity"
  override val waitingForServer = "Waiting for the server…"
  override fun deleted(name: String) = "$name (deleted)"
  override fun account(id: String, deleted: Boolean) = "Account $id${if (deleted) " (deleted)" else ""}"
  override fun connections(n: Int) = "$n connections"
  override val tipDone = "Done"
  override val tipLocked = "Locked"
  override val tipFinishable = "Finishable"
  override val tipPlayed = "Played"
  override val tipReceived = "Received"
  override val tipSent = "Sent"
  override fun status(status: PlayerStatus) = when (status) {
    PlayerStatus.NOT_STARTED -> "not started"
    PlayerStatus.IDLE -> "idle"
    PlayerStatus.LOCKED -> "locked"
    PlayerStatus.ONLINE -> "online"
    PlayerStatus.GOAL -> "goal"
    PlayerStatus.RELEASED -> "released"
    PlayerStatus.COMPLETE -> "complete"
  }
  override fun lastCheck(ago: String) = "last check $ago"
  override fun slot(name: String) = "Slot: $name"
  override val checksBar = "Checks"
  override val progressionChecksBar = "Progression checks"
  override val availableTip = "Available"
  override val availableLastKnown =
    "Available, the last known count: the logic isn't running. It starts with the game server; the counts come once it runs completely."
  override val availablePackTip =
    "Available, by the tracker pack's logic (PopTracker). The checks the pack has no place for are counted by Randogeddon's logic."
  override val availablePackLastKnown =
    "Available, the last known count by the tracker pack's logic: PopTracker runs only while the game server does."
  override val availablePackSome =
    "Available, together: some of these slots are counted by their tracker pack's logic (PopTracker), which runs only " +
      "while the game server does."
  override val availableBy = "Available by"
  override val availableByPack = "Pack"
  override val availableByOurs = "Ours"
  override val availableByTip =
    "Which logic counts this slot's available checks: its tracker pack's own (PopTracker) or the session's. " +
      "For everyone who sees this slot."
  override val finishableTip = "Finishable: its goal is in reach with what it has now"
  override val finishableLastKnown =
    "Finishable, as last known: the logic isn't running. It starts with the game server; this is told anew once it runs completely."
  override fun availableMismatch(reason: String) =
    "Available, but this count and the map may be wrong: the logic couldn't rebuild this world exactly as the seed " +
      "was made." + (if (reason.isBlank()) "" else "\nThe logic says: $reason")
  override fun availableMismatchPack(reason: String) =
    "Available, but this count and the map may be wrong: the logic couldn't rebuild this world exactly as the seed " +
      "was made. This count comes from the tracker pack's logic: only the checks the pack has no place for may be wrong." +
      (if (reason.isBlank()) "" else "\nThe logic says: $reason")
  override fun mismatchBanner(reason: String) =
    "The available checks and the map of this slot may be wrong: the logic couldn't rebuild this world exactly as " +
      "the seed was made." + (if (reason.isBlank()) "" else " The logic says: $reason")
  override val logic = "Logic"
  override fun statusPill(what: String, state: String) = "$what: $state"
  override val gameServer = "Game server"
  override val pillLive = "live"
  override val pillAsleep = "asleep"
  override val pillOffline = "offline"
  override val pillReconnecting = "reconnecting…"
  override fun logicShort(status: LogicStatus) = when (status) {
    LogicStatus.STARTING -> "building"
    LogicStatus.RUNNING -> "running"
    LogicStatus.STOPPED -> "stopped"
    LogicStatus.FAILED -> "failed"
  }
  override fun logicTip(status: LogicStatus) = when (status) {
    LogicStatus.STARTING -> "The logic is being built: the available checks come once it runs completely"
    LogicStatus.RUNNING -> "The logic runs: it counts each slot's available checks"
    LogicStatus.STOPPED -> "The logic isn't running: the available checks are the last known ones. It starts with the game server."
    LogicStatus.FAILED -> "The logic couldn't be built: the available checks are the last known ones"
  }
  override fun unlockedBy(name: String) = "Unlocked by $name"
  override val byServer = "unlocked by the server"
  override fun keyHinted(where: String) = "Locked · key hinted: $where"
  override fun hintPlace(location: String, slot: String) = "$location (in $slot)"
  override fun hintWorld(slot: String) = "somewhere in $slot's world"
  override fun waitingForKey(key: String) = "Locked · waiting for $key"
  override fun points(n: Int) = "$n pts"
  override val hintsFree = "free hints"
  override fun hintsForPoints(hints: Int, points: Int) = "$hints ${if (hints == 1) "hint" else "hints"} · $points pts"
  override fun hintsSubtitle(open: Int, total: Int) = "$open open · $total total"
  override val allPlayers = "All players"
  override val allSlots = "All slots"
  override val hintNotFound = "Not found"
  override val hintAllStates = "All states"
  override val hintFound = "Found"
  override val hintPriority = "Priority"
  override val hintAvoid = "Avoid"
  override val hintNoPriority = "No priority"
  override val hintUnmarked = "Unmarked"
  override val noHintsYet = "No hints yet."
  override val noHintsMatch = "No hints match the filter."
  override val hintStateTip =
    "How things stand with the hinted item. Its player marks it in their game client; found comes by itself."
  override val hintOpenMeaning = "Not found yet, and its player hasn't marked it."
  override val hintPriorityMeaning = "Its player wants it soon."
  override val hintNoPriorityMeaning = "Its player doesn't need it soon."
  override val hintAvoidMeaning = "Its player doesn't need it: better leave that check for later."
  override val hintFoundMeaning = "The check is done: the item has arrived."
  override val columnFor = "For"
  override val columnItem = "Item"
  override val columnCheck = "Check"
  override val columnInSlot = "In slot"
  override val hintItem = "{receiver}'s {item}"
  override val hintWhere = "{location} · in {finder}"
  override val hintSomewhere = "somewhere in {finder}'s world"
  override val hintSomewhereFor = "somewhere in {finder}'s world · for {receiver}"
  override val pillFound = "found"
  override val pillPriority = "priority"
  override val pillAvoid = "avoid"
  override val pillNoPriority = "no priority"
  override val pillOpen = "open"
}

internal object GermanDashboard : DashboardTexts {
  override val managerUnavailable =
    "Ein Session-Manager dieser Session ist gerade nicht erreichbar. Für Hilfe beim Verwalten wende dich an einen Administrator."
  override val serverAsleep =
    "Der Spielserver schläft: Eine Weile hat niemand gespielt. Er startet von selbst, sobald sich jemand verbindet."
  override val overview = "Überblick"
  override val finished = "Fertig"
  override val slotsFinished = "Slots fertig"
  override val slots = "Slots"
  override val everyoneOnline = "jetzt online"
  override val items = "Items"
  override fun itemsOf(progression: String, traps: String) = "$progression Progression · $traps Fallen"
  override val links = "Links"
  override fun linksOf(deaths: String, traps: String) = "$deaths Tode · $traps Fallen"
  override val tipProgression = "Progression"
  override val tipTraps = "Fallen"
  override val tipDeaths = "Tode"
  override val serverOn = "Läuft"
  override val serverOff = "Gestoppt"
  override val tipUptime = "Laufzeit"
  override val tipOpen = "Offen"
  override val unlocked = "Entsperrt"
  override val slotsOpened = "Slots geöffnet"
  override val hints = "Hinweise"
  override fun notFoundYet(n: Int) = "$n noch nicht gefunden"
  override val playTime = "Spielzeit"
  override val allSlotsTogether = "alle Slots zusammen"
  override val session = "Session"
  override fun serverTime(duration: String, running: Boolean) =
    if (running) "Spielserver läuft · $duration" else "Spielserver lief $duration"
  override fun madeOn(date: String) = "erstellt am $date"
  override val players = "Spieler"
  override fun playersSubtitle(players: Int, slots: Int) = "$players Spieler · $slots ${if (slots == 1) "Slot" else "Slots"}"
  override val sortPlayer = "Sortieren: Spieler"
  override val sortProgress = "Sortieren: Fortschritt"
  override val sortActivity = "Sortieren: letzte Aktivität"
  override val waitingForServer = "Warte auf den Server…"
  override fun deleted(name: String) = "$name (gelöscht)"
  override fun account(id: String, deleted: Boolean) = "Konto $id${if (deleted) " (gelöscht)" else ""}"
  override fun connections(n: Int) = "$n Verbindungen"
  override val tipDone = "Fertig"
  override val tipLocked = "Gesperrt"
  override val tipFinishable = "Abschließbar"
  override val tipPlayed = "Gespielt"
  override val tipReceived = "Erhalten"
  override val tipSent = "Gesendet"
  override fun status(status: PlayerStatus) = when (status) {
    PlayerStatus.NOT_STARTED -> "nicht gestartet"
    PlayerStatus.IDLE -> "inaktiv"
    PlayerStatus.LOCKED -> "gesperrt"
    PlayerStatus.ONLINE -> "online"
    PlayerStatus.GOAL -> "Ziel"
    PlayerStatus.RELEASED -> "freigegeben"
    PlayerStatus.COMPLETE -> "komplett"
  }
  override fun lastCheck(ago: String) = "letzter Check $ago"
  override fun slot(name: String) = "Slot: $name"
  override val checksBar = "Checks"
  override val progressionChecksBar = "Progressions-Checks"
  override val availableTip = "Verfügbar"
  override val availableLastKnown =
    "Verfügbar, die zuletzt bekannte Zahl: Die Logik läuft nicht. Sie startet mit dem Spielserver; die Zahlen kommen, sobald sie vollständig läuft."
  override val availablePackTip =
    "Verfügbar, nach der Logik des Tracker-Packs (PopTracker). Die Checks, für die das Pack keinen Platz hat, zählt Randogeddons Logik."
  override val availablePackLastKnown =
    "Verfügbar, die zuletzt bekannte Zahl nach der Logik des Tracker-Packs: PopTracker läuft nur, solange der Spielserver läuft."
  override val availablePackSome =
    "Verfügbar, zusammen: Einige dieser Slots werden nach der Logik ihres Tracker-Packs gezählt (PopTracker), die nur " +
      "läuft, solange der Spielserver läuft."
  override val availableBy = "Verfügbar nach"
  override val availableByPack = "Pack"
  override val availableByOurs = "Unsere"
  override val availableByTip =
    "Welche Logik die verfügbaren Checks dieses Slots zählt: die eigene seines Tracker-Packs (PopTracker) oder die der " +
      "Session. Für alle, die diesen Slot sehen."
  override val finishableTip = "Abschließbar: Sein Ziel ist mit dem erreichbar, was er jetzt hat"
  override val finishableLastKnown =
    "Abschließbar, zuletzt bekannt: Die Logik läuft nicht. Sie startet mit dem Spielserver; das wird neu gesagt, sobald sie vollständig läuft."
  override fun availableMismatch(reason: String) =
    "Verfügbar, aber diese Zahl und die Karte können falsch sein: Die Logik konnte diese Welt nicht genau so " +
      "nachbauen, wie der Seed erstellt wurde." + (if (reason.isBlank()) "" else "\nDie Logik sagt: $reason")
  override fun availableMismatchPack(reason: String) =
    "Verfügbar, aber diese Zahl und die Karte können falsch sein: Die Logik konnte diese Welt nicht genau so " +
      "nachbauen, wie der Seed erstellt wurde. Diese Zahl kommt von der Logik des Tracker-Packs: Nur die Checks, für " +
      "die das Pack keinen Platz hat, können falsch sein." + (if (reason.isBlank()) "" else "\nDie Logik sagt: $reason")
  override fun mismatchBanner(reason: String) =
    "Die verfügbaren Checks und die Karte dieses Slots können falsch sein: Die Logik konnte diese Welt nicht genau " +
      "so nachbauen, wie der Seed erstellt wurde." + (if (reason.isBlank()) "" else " Die Logik sagt: $reason")
  override val logic = "Logik"
  override fun statusPill(what: String, state: String) = "$what: $state"
  override val gameServer = "Spielserver"
  override val pillLive = "live"
  override val pillAsleep = "schläft"
  override val pillOffline = "offline"
  override val pillReconnecting = "verbinde neu…"
  override fun logicShort(status: LogicStatus) = when (status) {
    LogicStatus.STARTING -> "wird aufgebaut"
    LogicStatus.RUNNING -> "läuft"
    LogicStatus.STOPPED -> "gestoppt"
    LogicStatus.FAILED -> "fehlgeschlagen"
  }
  override fun logicTip(status: LogicStatus) = when (status) {
    LogicStatus.STARTING -> "Die Logik wird aufgebaut: Die verfügbaren Checks kommen, sobald sie vollständig läuft"
    LogicStatus.RUNNING -> "Die Logik läuft: Sie zählt die verfügbaren Checks jedes Slots"
    LogicStatus.STOPPED -> "Die Logik läuft nicht: Die verfügbaren Checks sind die zuletzt bekannten. Sie startet mit dem Spielserver."
    LogicStatus.FAILED -> "Die Logik konnte nicht aufgebaut werden: Die verfügbaren Checks sind die zuletzt bekannten"
  }
  override fun unlockedBy(name: String) = "Entsperrt durch $name"
  override val byServer = "vom Server entsperrt"
  override fun keyHinted(where: String) = "Gesperrt · Schlüssel-Hinweis: $where"
  override fun hintPlace(location: String, slot: String) = "$location (in $slot)"
  override fun hintWorld(slot: String) = "irgendwo in der Welt von $slot"
  override fun waitingForKey(key: String) = "Gesperrt · wartet auf $key"
  override fun points(n: Int) = "$n Pkt."
  override val hintsFree = "Hinweise gratis"
  override fun hintsForPoints(hints: Int, points: Int) = "$hints ${if (hints == 1) "Hinweis" else "Hinweise"} · $points Pkt."
  override fun hintsSubtitle(open: Int, total: Int) = "$open offen · $total insgesamt"
  override val allPlayers = "Alle Spieler"
  override val allSlots = "Alle Slots"
  override val hintNotFound = "Nicht gefunden"
  override val hintAllStates = "Alle Zustände"
  override val hintFound = "Gefunden"
  override val hintPriority = "Priorität"
  override val hintAvoid = "Vermeiden"
  override val hintNoPriority = "Keine Priorität"
  override val hintUnmarked = "Nicht markiert"
  override val noHintsYet = "Noch keine Hinweise."
  override val noHintsMatch = "Kein Hinweis passt zum Filter."
  override val hintStateTip =
    "Wie es um das Item des Hinweises steht. Sein Spieler markiert es im Spiel-Client; gefunden kommt von selbst."
  override val hintOpenMeaning = "Noch nicht gefunden, und sein Spieler hat es nicht markiert."
  override val hintPriorityMeaning = "Sein Spieler will es bald."
  override val hintNoPriorityMeaning = "Sein Spieler braucht es nicht so bald."
  override val hintAvoidMeaning = "Sein Spieler braucht es nicht: Den Check besser auf später lassen."
  override val hintFoundMeaning = "Der Check ist erledigt: Das Item ist angekommen."
  override val columnFor = "Für"
  override val columnItem = "Item"
  override val columnCheck = "Check"
  override val columnInSlot = "In Slot"
  override val hintItem = "{item} von {receiver}"
  override val hintWhere = "{location} · in {finder}"
  override val hintSomewhere = "irgendwo in der Welt von {finder}"
  override val hintSomewhereFor = "irgendwo in der Welt von {finder} · für {receiver}"
  override val pillFound = "gefunden"
  override val pillPriority = "Priorität"
  override val pillAvoid = "vermeiden"
  override val pillNoPriority = "keine Priorität"
  override val pillOpen = "offen"
}

internal object EnglishFeed : FeedTexts {
  override val title = "Live feed"
  override val newestFirst = "newest first"
  override val everyone = "Everyone"
  override val nothingYet = "Nothing has happened yet."
  override val allEvents = "All events"
  override val progression = "Progression"
  override val items = "Items"
  override val keysAndGoals = "Keys & goals"
  override val hints = "Hints"
  override val connectionsAndChat = "Connections & chat"
  override val placeRight = "Right"
  override val placeLeft = "Left"
  override val placeBelow = "Below"
  override val foundOwn = "{sender} found their {item}"
  override val sent = "{sender} sent {item} to {receiver}"
  override val cheat = "Cheat: "
  override val unlocked = "{sender} found the key: {slot} is unlocked!"
  override val aSlot = "a slot"
  override val handedOut = "{item} for {receiver}, handed out for the key to {slot}"
  override val hint = "Hint: "
  override val hintLine = "{receiver}'s {item} is at {location} in {finder}"
  override val hintSomewhereLine = "{receiver}'s {item} is somewhere in {finder}'s world"
  override val found = " (found)"
  override val goal = "{player} completed their goal!"
  override val released = "{player} released their remaining items"
  override val collected = "{player} collected their items"
  override val joined = "{player} joined"
  override val left = "{player} left"
  override val cheatMark = " · cheat"
  override val links = "Links"
  override val died = "{player} died"
  override val trapped = "{player} set off {item}"
  override val trappedSome = "{player} set off a trap"
  override val someone = "Someone"
  override val nothingFound = "Nothing found."
  override fun eventsOf(from: String, to: String, total: String) = "Events $from–$to of $total"
  override val newer = "Newer events"
  override val older = "Older events"
  override val pin = "Pin: keep the feed on every view"
  override val unpin = "Unpin"
  override val fold = "Fold"
  override val unfold = "Unfold"
  override val show = "Show the live feed"
  override val hide = "Hide the live feed"
}

internal object GermanFeed : FeedTexts {
  override val title = "Live-Feed"
  override val newestFirst = "neueste zuerst"
  override val everyone = "Alle"
  override val nothingYet = "Bisher ist nichts passiert."
  override val allEvents = "Alle Ereignisse"
  override val progression = "Progression"
  override val items = "Items"
  override val keysAndGoals = "Schlüssel & Ziele"
  override val hints = "Hinweise"
  override val connectionsAndChat = "Verbindungen & Chat"
  override val placeRight = "Rechts"
  override val placeLeft = "Links"
  override val placeBelow = "Unten"
  override val foundOwn = "{sender} hat ein eigenes Item gefunden: {item}"
  override val sent = "{sender} hat {item} an {receiver} geschickt"
  override val cheat = "Cheat: "
  override val unlocked = "{sender} hat den Schlüssel gefunden: {slot} ist entsperrt!"
  override val aSlot = "ein Slot"
  override val handedOut = "{item} für {receiver}, herausgegeben für den Schlüssel zu {slot}"
  override val hint = "Hinweis: "
  override val hintLine = "{item} von {receiver} liegt bei {location} in {finder}"
  override val hintSomewhereLine = "{item} von {receiver} liegt irgendwo in der Welt von {finder}"
  override val found = " (gefunden)"
  override val goal = "{player} hat das Ziel erreicht!"
  override val released = "{player} hat die restlichen Items freigegeben"
  override val collected = "{player} hat die eigenen Items eingesammelt"
  override val joined = "{player} ist beigetreten"
  override val left = "{player} ist gegangen"
  override val cheatMark = " · Cheat"
  override val links = "Links"
  override val died = "{player} ist gestorben"
  override val trapped = "{player} hat {item} ausgelöst"
  override val trappedSome = "{player} hat eine Falle ausgelöst"
  override val someone = "Jemand"
  override val nothingFound = "Nichts gefunden."
  override fun eventsOf(from: String, to: String, total: String) = "Ereignisse $from–$to von $total"
  override val newer = "Neuere Ereignisse"
  override val older = "Ältere Ereignisse"
  override val pin = "Anheften: Feed in jeder Ansicht behalten"
  override val unpin = "Lösen"
  override val fold = "Einklappen"
  override val unfold = "Ausklappen"
  override val show = "Live-Feed zeigen"
  override val hide = "Live-Feed ausblenden"
}

internal object EnglishFinish : FinishTexts {
  override val ended = "The session has ended"
  override val paused = "The session is paused"
  override fun finishedAt(ended: Boolean, date: String) =
    "${if (ended) "Ended" else "Paused"} $date. ${if (ended) "This is how it ended" else "This is how far it got"}; " +
      "the spoiler log shows the whole seed."
  override val everySlotDone = "Every slot is done!"
  override fun endsIn(left: String) = "The session ends in $left; then the game server stops and the spoiler log is revealed."
  override val spoilerLog = "Spoiler log"
  override val endNow = "End now"
  override val tip =
    "A session ends 2 minutes after every slot has reached its goal or was released; its Session-Managers can also " +
      "pause or end it earlier. Then it is read-only: the game server stops, and its players see the spoiler log. " +
      "Unless it was completed (100 %), its Session-Managers can reopen it within 14 days."
}

internal object GermanFinish : FinishTexts {
  override val ended = "Die Session ist beendet"
  override val paused = "Die Session ist pausiert"
  override fun finishedAt(ended: Boolean, date: String) =
    "${if (ended) "Beendet" else "Pausiert"} $date. ${if (ended) "So ging sie aus" else "So weit kam sie"}; " +
      "das Spoiler-Log zeigt den ganzen Seed."
  override val everySlotDone = "Alle Slots sind fertig!"
  override fun endsIn(left: String) =
    "Die Session endet in $left; dann stoppt der Spielserver und das Spoiler-Log wird aufgedeckt."
  override val spoilerLog = "Spoiler-Log"
  override val endNow = "Jetzt beenden"
  override val tip =
    "Eine Session endet 2 Minuten, nachdem jeder Slot sein Ziel erreicht hat oder freigegeben wurde; ihre " +
      "Session-Manager können sie auch früher pausieren oder beenden. Danach ist sie nur noch lesbar: Der " +
      "Spielserver stoppt, und ihre Spieler sehen das Spoiler-Log. Wenn sie nicht komplett war (100 %), können ihre " +
      "Session-Manager sie innerhalb von 14 Tagen wieder öffnen."
}
