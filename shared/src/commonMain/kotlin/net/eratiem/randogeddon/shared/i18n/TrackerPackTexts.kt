package net.eratiem.randogeddon.shared.i18n

/** The panel's tracker packs: PopTracker packs for the games' maps, their upload, game, variant, use and deletion. */
interface TrackerPackTexts {
  val title: String
  val subtitle: String
  val tip: String
  val upload: String
  fun uploading(file: String): String
  /** An upload's pill while it isn't done: it is checked, or waits for the answer to replace. */
  val pillChecking: String
  val pillAsking: String
  fun added(name: String): String
  fun notAdded(file: String, error: String): String
  /** An upload of a pack (and version) that is there already. */
  fun replaces(name: String): String
  val replace: String
  val skip: String
  fun skipped(file: String): String
  val clearOutcome: String
  val listing: String
  val noneYet: String
  /** A pack's name and version, as one line. */
  fun named(name: String, version: String?): String
  val game: String
  val chooseGame: String
  /** Next to the game the pack names itself for, until it is confirmed. */
  val suggested: String
  fun suggestedTip(gameName: String): String
  /** The pack names a game that isn't installed, or none. */
  fun notInstalled(gameName: String): String
  val namesNoGame: String
  val variant: String
  /** How many of the game's [all] checks the pack has a place for. */
  fun places(placed: Int, all: Int): String
  fun placesTip(unmatched: Int): String
  /** The game's checks couldn't be counted (its locations weren't read: the notes say why). */
  val notCounted: String
  fun maps(n: Int, images: Int): String
  /** How many item cells its item grid has in its compact layout and in all of its main one (only those above 0). */
  fun itemGrid(compact: Int, all: Int): String
  val inUse: String
  val inUseTip: String
  fun notes(n: Int): String
  val delete: String
  fun deleteQuestion(name: String): String
  val yesDelete: String
  /** While a pack is prepared again (its game or variant changed) or deleted. */
  fun working(name: String): String
  fun gamesOf(release: String): String
}

internal object EnglishTrackerPacks : TrackerPackTexts {
  override val title = "Tracker packs"
  override val subtitle = "the games' own maps, from PopTracker packs"
  override val tip = "A tracker pack is a PopTracker pack (a zip) for one game: its maps and where its locations are " +
    "on them. A slot of that game then shows those maps, coloured by Randogeddon's own logic: of a pack only its maps " +
    "and places are used, never its own logic or scripts. Packs are the games' own material, made by others: upload " +
    "only one you may use. A pack is used once its game is set and it is switched on, one per game."
  override val upload = "upload pack"
  override fun uploading(file: String) = "Uploading $file…"
  override val pillChecking = "Uploading, and the gateway reads it"
  override val pillAsking = "Waiting for your answer above"
  override fun added(name: String) = "$name added: set its game and switch it on below"
  override fun notAdded(file: String, error: String) = "$file wasn't added: $error"
  override fun replaces(name: String) = "$name is here already. Replace it? It is out of use then until you switch it on again."
  override val replace = "Replace"
  override val skip = "Skip"
  override fun skipped(file: String) = "$file was skipped; nothing changed"
  override val clearOutcome = "Clear"
  override val listing = "Listing the tracker packs and the games…"
  override val noneYet = "None yet: upload a game's PopTracker pack (a zip) to show its maps."
  override fun named(name: String, version: String?) = if (version == null) name else "$name $version"
  override val game = "Game"
  override val chooseGame = "choose a game"
  override val suggested = "suggested"
  override fun suggestedTip(gameName: String) =
    "The pack calls itself a pack for $gameName: that game is chosen until you confirm it (switching the pack on does) or choose another."
  override fun notInstalled(gameName: String) = "The pack names $gameName, which the gateway doesn't have: choose its game."
  override val namesNoGame = "The pack names no game: choose its game."
  override val variant = "Variant"
  override fun places(placed: Int, all: Int) = "places $placed of $all checks"
  override fun placesTip(unmatched: Int) =
    "How many of the game's checks are on its maps; the others are listed beside the map as not on it. " +
      if (unmatched == 0) "Every check of the pack found its location." else "$unmatched of the pack's checks found no location of the game."
  override val notCounted = "checks not counted (see the notes)"
  override fun maps(n: Int, images: Int) = when {
    n == 1 && images == 1 -> "1 map"
    images == n -> "$n maps"
    else -> "$n maps, $images with an image"
  }
  override fun itemGrid(compact: Int, all: Int): String {
    val items = { n: Int -> if (n == 1) "1 item" else "$n items" }
    return "Item grid: " + when {
      compact > 0 && all > 0 -> "${items(compact)} in the compact layout, $all in all"
      compact > 0 -> "${items(compact)} in the compact layout"
      else -> "${items(all)} in all"
    }
  }
  override val inUse = "in use"
  override val inUseTip = "Its maps are shown for its game's slots. Switching it on confirms its game, and switches off " +
    "another pack of that game."
  override fun notes(n: Int) = if (n == 1) "1 note" else "$n notes"
  override val delete = "delete"
  override fun deleteQuestion(name: String) = "Delete $name? Its game's slots show no map of it then."
  override val yesDelete = "Yes, delete"
  override fun working(name: String) = "$name is prepared…"
  override fun gamesOf(release: String) = "the games of Archipelago $release"
}

internal object GermanTrackerPacks : TrackerPackTexts {
  override val title = "Tracker-Packs"
  override val subtitle = "die eigenen Karten der Spiele, aus PopTracker-Packs"
  override val tip = "Ein Tracker-Pack ist ein PopTracker-Pack (ein Zip) für ein Spiel: seine Karten und wo seine Orte " +
    "darauf liegen. Ein Slot dieses Spiels zeigt dann diese Karten, gefärbt nach Randogeddons eigener Logik: Von einem " +
    "Pack werden nur seine Karten und Orte genutzt, nie seine eigene Logik oder seine Skripte. Packs sind Material der " +
    "Spiele, von anderen gemacht: Lade nur eines hoch, das du nutzen darfst. Ein Pack wird genutzt, sobald sein Spiel " +
    "gesetzt und es eingeschaltet ist, eines je Spiel."
  override val upload = "Pack hochladen"
  override fun uploading(file: String) = "Lade $file hoch…"
  override val pillChecking = "Wird hochgeladen, das Gateway liest es"
  override val pillAsking = "Wartet auf deine Antwort oben"
  override fun added(name: String) = "$name hinzugefügt: Setze unten sein Spiel und schalte es ein"
  override fun notAdded(file: String, error: String) = "$file wurde nicht hinzugefügt: $error"
  override fun replaces(name: String) =
    "$name ist schon da. Ersetzen? Es ist dann nicht in Gebrauch, bis du es wieder einschaltest."
  override val replace = "Ersetzen"
  override val skip = "Überspringen"
  override fun skipped(file: String) = "$file wurde übersprungen; nichts geändert"
  override val clearOutcome = "Leeren"
  override val listing = "Die Tracker-Packs und die Spiele werden aufgelistet…"
  override val noneYet = "Noch keine: Lade das PopTracker-Pack (ein Zip) eines Spiels hoch, um seine Karten zu zeigen."
  override fun named(name: String, version: String?) = if (version == null) name else "$name $version"
  override val game = "Spiel"
  override val chooseGame = "Spiel wählen"
  override val suggested = "vorgeschlagen"
  override fun suggestedTip(gameName: String) =
    "Das Pack nennt sich ein Pack für $gameName: Dieses Spiel ist gewählt, bis du es bestätigst (das Einschalten tut das) oder ein anderes wählst."
  override fun notInstalled(gameName: String) = "Das Pack nennt $gameName, das das Gateway nicht hat: Wähle sein Spiel."
  override val namesNoGame = "Das Pack nennt kein Spiel: Wähle sein Spiel."
  override val variant = "Variante"
  override fun places(placed: Int, all: Int) = "zeigt $placed von $all Checks"
  override fun placesTip(unmatched: Int) =
    "Wie viele Checks des Spiels auf seinen Karten liegen; die übrigen stehen neben der Karte als nicht darauf. " +
      if (unmatched == 0) "Jeder Check des Packs hat seinen Ort gefunden." else "$unmatched Checks des Packs haben keinen Ort des Spiels gefunden."
  override val notCounted = "Checks nicht gezählt (siehe die Hinweise)"
  override fun maps(n: Int, images: Int) = when {
    n == 1 && images == 1 -> "1 Karte"
    images == n -> "$n Karten"
    else -> "$n Karten, $images mit Bild"
  }
  override fun itemGrid(compact: Int, all: Int): String {
    val items = { n: Int -> if (n == 1) "1 Item" else "$n Items" }
    return "Item-Raster: " + when {
      compact > 0 && all > 0 -> "${items(compact)} im kompakten Layout, $all insgesamt"
      compact > 0 -> "${items(compact)} im kompakten Layout"
      else -> "${items(all)} insgesamt"
    }
  }
  override val inUse = "in Gebrauch"
  override val inUseTip = "Seine Karten werden für die Slots seines Spiels gezeigt. Das Einschalten bestätigt sein Spiel und " +
    "schaltet ein anderes Pack dieses Spiels aus."
  override fun notes(n: Int) = if (n == 1) "1 Hinweis" else "$n Hinweise"
  override val delete = "löschen"
  override fun deleteQuestion(name: String) = "$name löschen? Die Slots seines Spiels zeigen dann keine Karte davon."
  override val yesDelete = "Ja, löschen"
  override fun working(name: String) = "$name wird vorbereitet…"
  override fun gamesOf(release: String) = "die Spiele von Archipelago $release"
}
