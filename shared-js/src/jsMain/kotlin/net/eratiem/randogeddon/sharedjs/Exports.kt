@file:JsExport

package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.RandogeddonVersion
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeMode
import net.eratiem.randogeddon.shared.fontOf
import net.eratiem.randogeddon.shared.i18n.Language
import net.eratiem.randogeddon.shared.i18n.texts as textsOf

/*
 * What the web app calls: plain values only. Enums go in and out as their codes (a theme's `ocean`, a mode's `dark`),
 * numbers as numbers (no Long: JavaScript would get a BigInt), lists as arrays.
 */

/** This build's version (root build.gradle.kts). */
const val version: String = RandogeddonVersion.VERSION

/** A theme as the web app shows it. */
class ThemeInfo internal constructor(theme: Theme) {
  /** Its code: `data-theme`, and what `ap-theme` stores. */
  val id: String = theme.cssId
  /** `own`, `nintendo`, `playstation`, `xbox` or `steam`. */
  val group: String = theme.group.name.lowercase()
  val nameEn: String = textsOf(Language.EN).account.theme(theme)
  val nameDe: String = textsOf(Language.DE).account.theme(theme)
  /** Its font's family (the default theme: the original's), as fonts.css and themes.css name it. */
  val fontFamily: String = fontOf(theme)?.family ?: ORIGINAL_FONT_FAMILY
  /** A font for headings only (unless the account says otherwise). */
  val fontDisplay: Boolean = fontOf(theme)?.display ?: false
  /** How large its font is drawn against the original at the same size. */
  val fontScale: Double = (fontOf(theme)?.scale ?: 1f).toDouble()
  /** Whether its font has a bold of its own (else the browser makes one). */
  val fontBold: Boolean = fontOf(theme)?.bold ?: true
}

private val THEMES: Array<ThemeInfo> by lazy { Theme.entries.map(::ThemeInfo).toTypedArray() }

/** Every theme, in the order they are offered in. */
fun themes(): Array<ThemeInfo> = THEMES

/** The theme's id the page falls back to. */
fun defaultTheme(): String = Theme.DEFAULT.cssId

/** The mode after [mode] on the mode button: light, dark, automatic, light, … (unknown: the default's next). */
fun nextMode(mode: String): String = (ThemeMode.of(mode) ?: ThemeMode.DEFAULT).next.code

/** The texts of [lang] (`en`, `de`; a browser's `de-AT` too); a language Randogeddon doesn't speak: English. */
fun texts(lang: String): TextsJs = (Language.of(lang) ?: Language.DEFAULT).let { language ->
  TEXTS.getOrPut(language) { TextsJs(textsOf(language)) }
}

private val TEXTS = mutableMapOf<Language, TextsJs>()
