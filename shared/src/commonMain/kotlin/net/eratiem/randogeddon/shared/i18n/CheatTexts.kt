package net.eratiem.randogeddon.shared.i18n

import net.eratiem.randogeddon.shared.AvailableUnknown
import net.eratiem.randogeddon.shared.CheatAction

/** Cheats and help (support's section), both in the panel. */
interface CheatTexts {
  fun action(action: CheatAction): String
  fun tip(action: CheatAction): String
  val support: String
  val cheats: String
  fun subtitle(support: Boolean): String
  val supportTip: String
  val cheatsTip: String
  val everyCheckDone: String
  val noSlots: String
  val onlyWhileRunning: String
  val slot: String
  val pickSlotFirst: String
  val noItems: String
  val noLocations: String
  val item: String
  val location: String
  val sending: String
  val send: String
  val cheat: String
  /** Check a location: one of the slot's own (its item goes out), or one of another world holding the slot's item. */
  val fromSlot: String
  val toSlot: String
  /** An item hint's copy: by chance, or the next one the playthrough needs. */
  val randomCopy: String
  val nextCopy: String
  val copyTip: String
  /** What an item or key hint names: only the slot whose world holds it, or its location there too; with what each means. */
  val onlySlot: String
  val slotAndLocation: String
  val detailTip: String
  val onlySlotMeaning: String
  val slotAndLocationMeaning: String
  /** A location of another world for the picker: `Mantis Claw · Crossroads (in Bob-SM64)`. */
  fun incoming(item: String, location: String, world: String): String
  val noIncoming: String
  val noPlacements: String
  /** The lock cheats: no locked slot; where its key lies (or that the spoiler log doesn't say). */
  val noLocked: String
  fun keyAt(location: String, world: String): String
  /** A key's location as the cheat's line names it: `Location (in World)`. */
  fun locationIn(location: String, world: String): String
  val keyUnknown: String
  /** After it was sent: `Done: gave Mantis Claw to Alice-HK`. */
  fun done(action: CheatAction, slot: String, value: String?): String
  /** After an item hint that names only the slot was sent: `Done: hinted Mantis Claw for Alice-HK, without its location`. */
  fun doneSlotOnly(slot: String, item: String): String
  /** After a key hint that names only the slot: `Done: hinted which world holds the key to Alice-HK, without its location`. */
  fun doneKeySlotOnly(slot: String): String
  fun logTitle(support: Boolean): String
  /** A cheat in the session's list: `18:21 · Bob: gave Mantis Claw to Alice-HK`. */
  fun logLine(time: String, by: String, action: CheatAction, slot: String, value: String?): String
  /** In the live feed: `Bob (support) gave Mantis Claw to Alice-HK`; [role] `manager`, `support` or none. */
  fun feedLine(by: String, role: String?, action: CheatAction, slot: String, value: String?): String
  /**
   * A cheat for several items or locations (since 0.24.18): the list's line over its ticks (how many rows are [picked],
   * tick every one the search shows, untick all), the button for [n] in all (copies counted), the question before it
   * ([named]: the first ones as they are logged, [more] after them; [support]: the session's support asks), and how it
   * went ([toSlot]: locations of other worlds checked for the slot).
   */
  fun picked(n: Int): String
  val allShown: String
  val none: String
  fun sendSeveral(action: CheatAction, n: Int): String
  fun more(n: Int): String
  fun confirmSeveral(action: CheatAction, slot: String, n: Int, named: String, support: Boolean): String
  fun doneSeveral(action: CheatAction, slot: String, n: Int, toSlot: Boolean): String
  /**
   * A cheat for several in the session's list and in the live feed: [value] names the first few, [n] how many in all:
   * `18:21 · Bob: checked locations in Alice-HK: A, B, C (12 in all)`; a click on it shows all of them or hides them.
   */
  fun logLineSeveral(time: String, by: String, action: CheatAction, slot: String, value: String?, n: Int): String
  fun feedLineSeveral(by: String, role: String?, action: CheatAction, slot: String, value: String?, n: Int): String
  fun showAll(n: Int): String
  val hideAll: String
  /**
   * Check a location (since 0.24.19): the list's switch to only the slot's locations reachable now ([availableTip] what
   * it does), why it can't be pressed ([availableUnknown]; `null`: a tracker of before says nothing), and the line of
   * a list with none reachable.
   */
  val available: String
  val availableTip: String
  fun availableUnknown(why: AvailableUnknown?): String
  val noneAvailable: String
}

internal object EnglishCheats : CheatTexts {
  override fun action(action: CheatAction) = when (action) {
    CheatAction.ITEM -> "Give an item"
    CheatAction.LOCATION -> "Check a location"
    CheatAction.RELEASE -> "Release"
    CheatAction.COLLECT -> "Collect"
    CheatAction.HINT -> "Hint an item"
    CheatAction.HINT_LOCATION -> "Hint a location"
    CheatAction.KEY_LOCATION -> "Check its key's location"
    CheatAction.KEY_HINT -> "Hint its key"
    CheatAction.UNLOCK -> "Unlock"
  }
  override fun tip(action: CheatAction) = when (action) {
    CheatAction.ITEM -> "The slot gets the item from the server, as if it was found."
    CheatAction.LOCATION -> "From the slot: its location counts as checked; its item goes to whoever it belongs to. " +
      "To the slot: a location of another world that holds the slot's item counts as checked; the slot gets it."
    CheatAction.RELEASE -> "The slot's remaining items are sent to their owners, as if it had released them."
    CheatAction.COLLECT -> "The slot gets its items that are still in other slots."
    CheatAction.HINT -> "A free hint: where the slot's item is."
    CheatAction.HINT_LOCATION -> "A free hint: what is at the slot's location."
    CheatAction.KEY_LOCATION -> "A locked slot: the location that holds its key is checked, as if its player found it. " +
      "The key opens the slot; the check counts for the world it is in."
    CheatAction.KEY_HINT -> "A locked slot: a free hint for its key: the world that holds it, or the location there too. Nothing is checked."
    CheatAction.UNLOCK -> "A locked slot: the location that holds its key is checked, so the key comes from that world " +
      "and the slot opens; its lock says the server unlocked it. The check counts for the world it is in."
  }
  override val support = "Support"
  override val cheats = "Cheats"
  override fun subtitle(support: Boolean) =
    (if (support) "you help as support: " else "") + "logged with your name and shown in the live feed"
  override val supportTip =
    "When a player is stuck: give an item, check a location or give a free hint. Everyone sees in the live feed who helped and how."
  override val cheatsTip =
    "For when something went wrong: a game bug, a missed item, someone having to drop out. Everyone sees in the live " +
      "feed who cheated what. Hints are only possible if the session was created with cheat hints."
  override val everyCheckDone = "Every check is done: nothing is left to cheat."
  override val noSlots = "No session with slots yet."
  override val onlyWhileRunning = "Only while the game server runs a session that isn't finished."
  override val slot = "Slot…"
  override val pickSlotFirst = "Pick a slot first"
  override val noItems = "No items"
  override val noLocations = "No open locations"
  override val item = "Item…"
  override val location = "Location…"
  override val sending = "Sending…"
  override val send = "Send"
  override val cheat = "Cheat"
  override val fromSlot = "From the slot"
  override val toSlot = "To the slot"
  override val randomCopy = "Random"
  override val nextCopy = "Next in playthrough"
  override val copyTip = "Which copy of the item the hint names (of those neither checked nor hinted): one by chance, " +
    "or the one the playthrough names first."
  override val onlySlot = "Only the slot"
  override val slotAndLocation = "Slot and location"
  override val detailTip = "What the hint tells: in whose world the item or key is, or its location there too."
  override val onlySlotMeaning = "Every connected client's chat gets: the item or key is somewhere in that slot's world. The " +
    "dashboard shows it without a location. A later hint with the location turns it into a full hint."
  override val slotAndLocationMeaning = "Archipelago's hint: the slot and the location there, for the two players."
  override fun incoming(item: String, location: String, world: String) = "$item · $location (in $world)"
  override val noIncoming = "None of its items is left in other worlds"
  override val noPlacements = "The spoiler log doesn't say where items are"
  override val noLocked = "No slot is locked"
  override fun keyAt(location: String, world: String) = "Its key is at $location (in $world)"
  override fun locationIn(location: String, world: String) = "$location (in $world)"
  override val keyUnknown = "The spoiler log doesn't say where its key is (or it was checked)"
  private fun what(action: CheatAction, slot: String, value: String?) = when (action) {
    CheatAction.ITEM -> "gave $value to $slot"
    CheatAction.LOCATION -> "checked $value in $slot"
    CheatAction.RELEASE -> "released $slot"
    CheatAction.COLLECT -> "collected for $slot"
    CheatAction.HINT -> "hinted $value for $slot"
    CheatAction.HINT_LOCATION -> "hinted what is at $value in $slot"
    CheatAction.KEY_LOCATION -> "checked the key to $slot at $value"
    CheatAction.KEY_HINT -> "hinted where the key to $slot is: $value"
    CheatAction.UNLOCK -> if (value != null) "unlocked $slot (its key at $value)" else "unlocked $slot"
  }
  override fun done(action: CheatAction, slot: String, value: String?) = "Done: ${what(action, slot, value)}"
  override fun doneSlotOnly(slot: String, item: String) = "Done: hinted $item for $slot, without its location"
  override fun doneKeySlotOnly(slot: String) = "Done: hinted which world holds the key to $slot, without its location"
  override fun logTitle(support: Boolean) = if (support) "Help and cheats of this session" else "Cheats of this session"
  override fun logLine(time: String, by: String, action: CheatAction, slot: String, value: String?) =
    "$time · $by: ${what(action, slot, value)}"
  private fun who(by: String, role: String?) = when (role) {
    "manager" -> "$by (Session-Manager)"
    "support" -> "$by (support)"
    else -> by
  }
  override fun feedLine(by: String, role: String?, action: CheatAction, slot: String, value: String?) =
    who(by, role) + " " + what(action, slot, value)
  override fun picked(n: Int) = "$n picked"
  override val allShown = "all shown"
  override val none = "none"
  override fun sendSeveral(action: CheatAction, n: Int) = when (action) {
    CheatAction.ITEM -> "Give $n items"
    CheatAction.LOCATION -> "Check $n locations"
    else -> "Cheat $n"
  }
  override fun more(n: Int) = "and $n more"
  override fun confirmSeveral(action: CheatAction, slot: String, n: Int, named: String, support: Boolean) =
    when (action) {
      CheatAction.ITEM -> "Give $n items to $slot: $named?"
      CheatAction.LOCATION -> "Check $n locations for $slot: $named?"
      else -> "Cheat $n for $slot: $named?"
    } + " One ${if (support) "help as support" else "cheat"}, logged with your name and shown in the live feed."
  override fun doneSeveral(action: CheatAction, slot: String, n: Int, toSlot: Boolean) = "Done: " + when (action) {
    CheatAction.ITEM -> "gave $n items to $slot"
    CheatAction.LOCATION -> if (toSlot) "checked $n locations of other worlds for $slot" else "checked $n locations in $slot"
    else -> "${what(action, slot, null)} ($n)"
  }
  // The first few named, how many in all: the names can't be counted reliably (one may hold a comma)
  private fun several(action: CheatAction, slot: String, value: String?, n: Int) = when (action) {
    CheatAction.ITEM -> "gave items to $slot"
    CheatAction.LOCATION -> "checked locations in $slot"
    else -> what(action, slot, null)
  } + (if (value != null) ": $value" else "") + " ($n in all)"
  override fun logLineSeveral(time: String, by: String, action: CheatAction, slot: String, value: String?, n: Int) =
    "$time · $by: ${several(action, slot, value, n)}"
  override fun feedLineSeveral(by: String, role: String?, action: CheatAction, slot: String, value: String?, n: Int) =
    who(by, role) + " " + several(action, slot, value, n)
  override fun showAll(n: Int) = "show all $n"
  override val hideAll = "hide"
  override val available = "available"
  override val availableTip = "Only the locations the logic reaches now, as the slot's available checks on the dashboard " +
    "count them. The search and \"all shown\" work inside these; picks the list hides stay picked."
  override fun availableUnknown(why: AvailableUnknown?) = when (why) {
    AvailableUnknown.NOT_RUNNING -> "Only while the game server runs: the logic says what is reachable with what the slot has now."
    AvailableUnknown.NO_LOGIC -> "No logic knows this slot's game (or this session has none): nothing says what is reachable."
    AvailableUnknown.LOGIC_STARTING -> "The logic is being built: what is reachable comes once it runs completely."
    AvailableUnknown.LOGIC_STOPPED -> "The logic isn't running: it starts with the game server."
    AvailableUnknown.LOGIC_FAILED -> "The logic couldn't be built: nothing says what is reachable."
    AvailableUnknown.NOT_YET -> "The logic hasn't counted this slot yet: try again in a moment."
    null -> "The logic can't say what is reachable for this slot now."
  }
  override val noneAvailable = "Nothing is reachable right now"
}

internal object GermanCheats : CheatTexts {
  override fun action(action: CheatAction) = when (action) {
    CheatAction.ITEM -> "Item geben"
    CheatAction.LOCATION -> "Ort checken"
    CheatAction.RELEASE -> "Freigeben"
    CheatAction.COLLECT -> "Einsammeln"
    CheatAction.HINT -> "Hinweis auf ein Item"
    CheatAction.HINT_LOCATION -> "Hinweis auf einen Ort"
    CheatAction.KEY_LOCATION -> "Ort seines Schlüssels checken"
    CheatAction.KEY_HINT -> "Hinweis auf seinen Schlüssel"
    CheatAction.UNLOCK -> "Entsperren"
  }
  override fun tip(action: CheatAction) = when (action) {
    CheatAction.ITEM -> "Der Slot bekommt das Item vom Server, als wäre es gefunden worden."
    CheatAction.LOCATION -> "Vom Slot: Sein Ort gilt als gecheckt, sein Item geht an den, dem es gehört. " +
      "Zum Slot: Ein Ort einer anderen Welt mit einem Item des Slots gilt als gecheckt, der Slot bekommt es."
    CheatAction.RELEASE -> "Die restlichen Items des Slots gehen an ihre Besitzer, als hätte er freigegeben."
    CheatAction.COLLECT -> "Der Slot bekommt seine Items, die noch in anderen Slots liegen."
    CheatAction.HINT -> "Ein Gratis-Hinweis: wo das Item des Slots liegt."
    CheatAction.HINT_LOCATION -> "Ein Gratis-Hinweis: was am Ort des Slots liegt."
    CheatAction.KEY_LOCATION -> "Ein gesperrter Slot: Der Ort, an dem sein Schlüssel liegt, wird gecheckt, als hätte ihn sein " +
      "Spieler gefunden. Der Schlüssel öffnet den Slot; der Check zählt für die Welt, in der er liegt."
    CheatAction.KEY_HINT -> "Ein gesperrter Slot: ein Hinweis auf seinen Schlüssel: die Welt, in der er liegt, oder auch der Ort dort. Nichts wird gecheckt."
    CheatAction.UNLOCK -> "Ein gesperrter Slot: Der Ort, an dem sein Schlüssel liegt, wird gecheckt; der Schlüssel kommt " +
      "aus dieser Welt, und der Slot öffnet sich. Seine Sperre sagt, dass der Server ihn entsperrt hat. Der Check zählt " +
      "für die Welt, in der er liegt."
  }
  override val support = "Support"
  override val cheats = "Cheats"
  override fun subtitle(support: Boolean) =
    (if (support) "du hilfst als Support: " else "") + "mit deinem Namen protokolliert und im Live-Feed gezeigt"
  override val supportTip =
    "Wenn ein Spieler feststeckt: ein Item geben, einen Ort checken oder einen Gratis-Hinweis. Alle sehen im " +
      "Live-Feed, wer wie geholfen hat."
  override val cheatsTip =
    "Für den Fall, dass etwas schiefging: ein Spielfehler, ein verpasstes Item, jemand muss aussteigen. Alle sehen im " +
      "Live-Feed, wer was gecheatet hat. Hinweise gehen nur, wenn die Session mit Cheat-Hinweisen erstellt wurde."
  override val everyCheckDone = "Alle Checks sind erledigt: Es gibt nichts mehr zu cheaten."
  override val noSlots = "Noch keine Session mit Slots."
  override val onlyWhileRunning = "Nur, während der Spielserver eine nicht beendete Session bereitstellt."
  override val slot = "Slot…"
  override val pickSlotFirst = "Wähle zuerst einen Slot"
  override val noItems = "Keine Items"
  override val noLocations = "Keine offenen Orte"
  override val item = "Item…"
  override val location = "Ort…"
  override val sending = "Wird gesendet…"
  override val send = "Senden"
  override val cheat = "Cheaten"
  override val fromSlot = "Vom Slot"
  override val toSlot = "Zum Slot"
  override val randomCopy = "Zufällig"
  override val nextCopy = "Nächstes im Lösungsweg"
  override val copyTip = "Welche Kopie des Items der Hinweis nennt (von denen, die weder gecheckt oder bereits darauf hingewiesen wurden)" +
    ": eine zufällige, oder die, die der Lösungsweg zuerst nennt."
  override val onlySlot = "Nur der Slot"
  override val slotAndLocation = "Slot und Ort"
  override val detailTip = "Was der Hinweis verrät: in wessen Welt das Item oder der Schlüssel liegt, oder auch den Ort dort."
  override val onlySlotMeaning = "Der Chat jedes verbundenen Clients bekommt: Das Item oder der Schlüssel liegt irgendwo in der Welt dieses " +
    "Slots. Das Dashboard zeigt den Hinweis ohne Ort. Ein späterer Hinweis mit dem Ort macht daraus einen vollen Hinweis."
  override val slotAndLocationMeaning = "Der Hinweis von Archipelago: der Slot und der Ort dort, für die beiden Spieler."
  override fun incoming(item: String, location: String, world: String) = "$item · $location (in $world)"
  override val noIncoming = "Keins seiner Items liegt noch in anderen Welten"
  override val noPlacements = "Das Spoiler-Log sagt nicht, wo die Items liegen"
  override val noLocked = "Kein Slot ist gesperrt"
  override fun keyAt(location: String, world: String) = "Sein Schlüssel liegt bei $location (in $world)"
  override fun locationIn(location: String, world: String) = "$location (in $world)"
  override val keyUnknown = "Das Spoiler-Log sagt nicht, wo sein Schlüssel liegt (oder er wurde gecheckt)"
  private fun what(action: CheatAction, slot: String, value: String?) = when (action) {
    CheatAction.ITEM -> "$slot hat $value bekommen"
    CheatAction.LOCATION -> "$value in $slot gecheckt"
    CheatAction.RELEASE -> "$slot freigegeben"
    CheatAction.COLLECT -> "für $slot eingesammelt"
    CheatAction.HINT -> "Hinweis auf $value für $slot"
    CheatAction.HINT_LOCATION -> "Hinweis, was bei $value in $slot liegt"
    CheatAction.KEY_LOCATION -> "Schlüssel zu $slot bei $value gecheckt"
    CheatAction.KEY_HINT -> "Hinweis, wo der Schlüssel zu $slot liegt: $value"
    CheatAction.UNLOCK -> if (value != null) "$slot entsperrt (sein Schlüssel bei $value)" else "$slot entsperrt"
  }
  override fun done(action: CheatAction, slot: String, value: String?) = "Erledigt: ${what(action, slot, value)}"
  override fun doneSlotOnly(slot: String, item: String) = "Erledigt: Hinweis auf $item für $slot, ohne seinen Ort"
  override fun doneKeySlotOnly(slot: String) = "Erledigt: Hinweis, in welcher Welt der Schlüssel zu $slot liegt, ohne seinen Ort"
  override fun logTitle(support: Boolean) = if (support) "Hilfe und Cheats dieser Session" else "Cheats dieser Session"
  override fun logLine(time: String, by: String, action: CheatAction, slot: String, value: String?) =
    "$time · $by: ${what(action, slot, value)}"
  private fun who(by: String, role: String?) = when (role) {
    "manager" -> "$by (Session-Manager)"
    "support" -> "$by (Support)"
    else -> by
  }
  override fun feedLine(by: String, role: String?, action: CheatAction, slot: String, value: String?) =
    who(by, role) + ": " + what(action, slot, value)
  override fun picked(n: Int) = "$n gewählt"
  override val allShown = "alle gezeigten"
  override val none = "keine"
  override fun sendSeveral(action: CheatAction, n: Int) = when (action) {
    CheatAction.ITEM -> "$n Items geben"
    CheatAction.LOCATION -> "$n Orte checken"
    else -> "$n cheaten"
  }
  override fun more(n: Int) = "und $n weitere"
  override fun confirmSeveral(action: CheatAction, slot: String, n: Int, named: String, support: Boolean) =
    when (action) {
      CheatAction.ITEM -> "$n Items an $slot geben: $named?"
      CheatAction.LOCATION -> "$n Orte für $slot checken: $named?"
      else -> "$n für $slot cheaten: $named?"
    } + " ${if (support) "Eine Hilfe als Support" else "Ein Cheat"}, mit deinem Namen protokolliert und im Live-Feed gezeigt."
  override fun doneSeveral(action: CheatAction, slot: String, n: Int, toSlot: Boolean) = "Erledigt: " + when (action) {
    CheatAction.ITEM -> "$slot hat $n Items bekommen"
    CheatAction.LOCATION -> if (toSlot) "$n Orte anderer Welten für $slot gecheckt" else "$n Orte in $slot gecheckt"
    else -> "${what(action, slot, null)} ($n)"
  }
  // The first few named, how many in all (as in English)
  private fun several(action: CheatAction, slot: String, value: String?, n: Int) = when (action) {
    CheatAction.ITEM -> "$slot hat Items bekommen"
    CheatAction.LOCATION -> "Orte in $slot gecheckt"
    else -> what(action, slot, null)
  } + (if (value != null) ": $value" else "") + " ($n insgesamt)"
  override fun logLineSeveral(time: String, by: String, action: CheatAction, slot: String, value: String?, n: Int) =
    "$time · $by: ${several(action, slot, value, n)}"
  override fun feedLineSeveral(by: String, role: String?, action: CheatAction, slot: String, value: String?, n: Int) =
    who(by, role) + ": " + several(action, slot, value, n)
  override fun showAll(n: Int) = "alle $n zeigen"
  override val hideAll = "ausblenden"
  override val available = "verfügbar"
  override val availableTip = "Nur die Orte, die die Logik jetzt erreicht, so wie sie die verfügbaren Checks des Slots im " +
    "Dashboard zählt. Die Suche und „alle gezeigten“ wirken innerhalb dieser; Gewählte, die die Liste ausblendet, bleiben gewählt."
  override fun availableUnknown(why: AvailableUnknown?) = when (why) {
    AvailableUnknown.NOT_RUNNING -> "Nur, während der Spielserver läuft: Die Logik sagt, was mit dem erreichbar ist, was der Slot jetzt hat."
    AvailableUnknown.NO_LOGIC -> "Keine Logik kennt das Spiel dieses Slots (oder diese Session hat keine): Nichts sagt, was erreichbar ist."
    AvailableUnknown.LOGIC_STARTING -> "Die Logik wird aufgebaut: Was erreichbar ist, kommt, sobald sie vollständig läuft."
    AvailableUnknown.LOGIC_STOPPED -> "Die Logik läuft nicht: Sie startet mit dem Spielserver."
    AvailableUnknown.LOGIC_FAILED -> "Die Logik konnte nicht aufgebaut werden: Nichts sagt, was erreichbar ist."
    AvailableUnknown.NOT_YET -> "Die Logik hat diesen Slot noch nicht gezählt: Versuch es gleich noch einmal."
    null -> "Die Logik kann für diesen Slot gerade nicht sagen, was erreichbar ist."
  }
  override val noneAvailable = "Jetzt ist nichts erreichbar"
}
