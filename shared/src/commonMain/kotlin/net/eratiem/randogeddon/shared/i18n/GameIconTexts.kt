package net.eratiem.randogeddon.shared.i18n

/** The panel's game icons: a picture per game in place of its initials, their upload, replacement and removal. */
interface GameIconTexts {
  val title: String
  val subtitle: String
  val tip: String
  /** Above the games of sessions that have no icon yet. */
  val missing: String
  val noneMissing: String
  val noneYet: String
  val listing: String
  /** A game typed in by hand (one that isn't in a session yet). */
  val otherGame: String
  val gameName: String
  val upload: String
  val replace: String
  val remove: String
  fun removeQuestion(game: String): String
  val yesRemove: String
  fun uploading(game: String): String
  fun added(game: String): String
  fun notAdded(game: String, error: String): String
  fun removed(game: String): String
  /** The browser couldn't read the picked picture as an image. */
  val notAnImage: String
  /** An icon's size in pixels and bytes. */
  fun sized(width: Int, height: Int, bytes: String): String
}

internal object EnglishGameIcons : GameIconTexts {
  override val title = "Game icons"
  override val subtitle = "a picture per game, in place of its initials"
  override val tip = "A game's icon is shown wherever the game is: in the slot rows, the dialogs, the feed and the game " +
    "picker; a game without one shows its initials. PNG, JPEG, GIF or WebP, up to 4 MB and 2048 pixels each way: it is " +
    "made 128 pixels on its longer side before it is uploaded. Icons are the games' own pictures: upload only one you " +
    "may use."
  override val missing = "Games of sessions without an icon"
  override val noneMissing = "Every game of the sessions has an icon."
  override val noneYet = "No icons yet: upload one for a game below."
  override val listing = "The icons are listed…"
  override val otherGame = "Another game"
  override val gameName = "The game's name, as the sessions have it"
  override val upload = "Upload"
  override val replace = "Replace"
  override val remove = "Remove"
  override fun removeQuestion(game: String) = "Remove the icon of $game? Its initials are shown again."
  override val yesRemove = "Yes, remove"
  override fun uploading(game: String) = "Uploading the icon of $game…"
  override fun added(game: String) = "The icon of $game is taken"
  override fun notAdded(game: String, error: String) = "The icon of $game was not taken: $error"
  override fun removed(game: String) = "The icon of $game is removed"
  override val notAnImage = "The browser can't read it as an image"
  override fun sized(width: Int, height: Int, bytes: String) = "$width × $height, $bytes"
}

internal object GermanGameIcons : GameIconTexts {
  override val title = "Spielsymbole"
  override val subtitle = "ein Bild je Spiel, statt seiner Initialen"
  override val tip = "Das Symbol eines Spiels steht überall, wo das Spiel steht: in den Slot-Zeilen, den Dialogen, dem " +
    "Verlauf und der Spielauswahl; ein Spiel ohne zeigt seine Initialen. PNG, JPEG, GIF oder WebP, bis 4 MB und 2048 " +
    "Pixel in jede Richtung: Vor dem Hochladen wird es auf 128 Pixel an seiner längeren Seite gebracht. Symbole sind " +
    "Bilder der Spiele: Lade nur eines hoch, das du nutzen darfst."
  override val missing = "Spiele der Sessions ohne Symbol"
  override val noneMissing = "Jedes Spiel der Sessions hat ein Symbol."
  override val noneYet = "Noch keine Symbole: Lade unten eines für ein Spiel hoch."
  override val listing = "Die Symbole werden aufgelistet…"
  override val otherGame = "Ein anderes Spiel"
  override val gameName = "Der Name des Spiels, wie die Sessions ihn haben"
  override val upload = "Hochladen"
  override val replace = "Ersetzen"
  override val remove = "Entfernen"
  override fun removeQuestion(game: String) = "Das Symbol von $game entfernen? Dann stehen wieder seine Initialen da."
  override val yesRemove = "Ja, entfernen"
  override fun uploading(game: String) = "Lade das Symbol von $game hoch…"
  override fun added(game: String) = "Das Symbol von $game ist übernommen"
  override fun notAdded(game: String, error: String) = "Das Symbol von $game wurde nicht übernommen: $error"
  override fun removed(game: String) = "Das Symbol von $game ist entfernt"
  override val notAnImage = "Der Browser kann es nicht als Bild lesen"
  override fun sized(width: Int, height: Int, bytes: String) = "$width × $height, $bytes"
}
