package net.eratiem.randogeddon.shared.i18n

/** The new web app (`/next/`) while it is built beside the old one, page by page. */
interface NextTexts {
  /** What its pages say while they are not all there yet. */
  val building: String
}

internal object EnglishNext : NextTexts {
  override val building = "The new web app is being built."
}

internal object GermanNext : NextTexts {
  override val building = "Die neue Web-App entsteht gerade."
}
