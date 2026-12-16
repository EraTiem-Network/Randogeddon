package net.eratiem.randogeddon.shared.i18n

/** The new web app (`/next/`) while it is built beside the old one, page by page. */
interface NextTexts {
  /** The line at the top of the panel, which shows how things stand but changes nothing yet. */
  val panelReadOnly: String
  /** Its button: the old app's panel at the same session. */
  val openOldPanel: String
}

internal object EnglishNext : NextTexts {
  override val panelReadOnly = "This panel shows how things stand: changes are still made in the old management panel."
  override val openOldPanel = "Open the old panel"
}

internal object GermanNext : NextTexts {
  override val panelReadOnly = "Diese Verwaltung zeigt, wie es steht: Ändern kannst du noch in der alten."
  override val openOldPanel = "Alte Verwaltung öffnen"
}
