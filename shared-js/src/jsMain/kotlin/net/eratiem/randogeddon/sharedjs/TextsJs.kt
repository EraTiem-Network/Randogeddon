@file:JsExport

package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeGroup
import net.eratiem.randogeddon.shared.ThemeMode
import net.eratiem.randogeddon.shared.i18n.AccountTexts
import net.eratiem.randogeddon.shared.i18n.CommonTexts
import net.eratiem.randogeddon.shared.i18n.DialogTexts
import net.eratiem.randogeddon.shared.i18n.Language
import net.eratiem.randogeddon.shared.i18n.NextTexts
import net.eratiem.randogeddon.shared.i18n.Texts

/*
 * The texts for the web app, as shared's `Texts` has them: the same groups by the same names (`texts("de").common`,
 * `.account`, …) and in them the same members by the same names. A plain text is a string, a text with something in
 * it a function: enums by their code (`account.mode("dark")`), numbers as numbers, strings as they are.
 *
 * A group, or a member of one, comes here when a page of the new web app needs it (mirroring `Texts` 1:1, so the
 * pages read as the Kotlin did); until then it isn't exported, and the library stays small.
 */

/** One language's texts. */
class TextsJs internal constructor(texts: Texts) {
  /** `en` or `de`. */
  val language: String = texts.language.code
  val common: CommonTextsJs = CommonTextsJs(texts.common)
  val account: AccountTextsJs = AccountTextsJs(texts.account)
  val dialogs: DialogTextsJs = DialogTextsJs(texts.dialogs)
  val next: NextTextsJs = NextTextsJs(texts.next)
}

/** The dialogs (shared's `DialogTexts`): for now the button at a dialog's top right. */
class DialogTextsJs internal constructor(t: DialogTexts) {
  val close: String = t.close
}

/** The new web app while it is built (shared's `NextTexts`). */
class NextTextsJs internal constructor(t: NextTexts) {
  val building: String = t.building
}

/** Words used all over the app (shared's `CommonTexts`). */
class CommonTextsJs internal constructor(private val t: CommonTexts) {
  val save: String = t.save
  val cancel: String = t.cancel
  val copy: String = t.copy
  val copied: String = t.copied
  val search: String = t.search
  val nothingFound: String = t.nothingFound
  val logOut: String = t.logOut
  val allYourSessions: String = t.allYourSessions
  val yourSession: String = t.yourSession
  val serverUnreachable: String = t.serverUnreachable
  val unexpectedAnswer: String = t.unexpectedAnswer
  fun failed(status: Int): String = t.failed(status)
}

/** *Your account* (shared's `AccountTexts`): for now its language and appearance. */
class AccountTextsJs internal constructor(private val t: AccountTexts) {
  val title: String = t.title
  // The language
  val languageTitle: String = t.languageTitle
  val languageSubtitle: String = t.languageSubtitle
  /** The choice that follows the browser, which speaks [current] (`en`, `de`) now. */
  fun automatic(current: String): String = t.automatic(Language.of(current) ?: Language.DEFAULT)
  // The appearance
  val appearanceTitle: String = t.appearanceTitle
  val appearanceSubtitle: String = t.appearanceSubtitle
  /** A theme's name by its id. */
  fun theme(theme: String): String = t.theme(themeOf(theme))
  /** The heading over a group's theme cards: `own`, `nintendo`, `playstation`, `xbox`, `steam`. */
  fun themeGroup(group: String): String = t.themeGroup(
    requireNotNull(ThemeGroup.entries.firstOrNull { it.name.lowercase() == group }) { "No theme group $group" }
  )
  val themesNotice: String = t.themesNotice
  val modeLabel: String = t.modeLabel
  /** A mode's name: `light`, `dark`, `auto`. */
  fun mode(mode: String): String = t.mode(requireNotNull(ThemeMode.of(mode)) { "No mode $mode" })
  val fontLabel: String = t.fontLabel
  /** The theme's font ([family]; `null`: it has none of its own). */
  fun fontOfTheme(family: String?): String = t.fontOfTheme(family)
  val fontOriginal: String = t.fontOriginal
  fun fontOf(theme: String, family: String): String = t.fontOf(theme, family)
  val fontScopeLabel: String = t.fontScopeLabel
  val fontScopeAuto: String = t.fontScopeAuto
  val fontScopeAll: String = t.fontScopeAll
  val fontScopeHeadings: String = t.fontScopeHeadings
}

private fun themeOf(id: String): Theme = requireNotNull(Theme.of(id)) { "No theme $id" }
