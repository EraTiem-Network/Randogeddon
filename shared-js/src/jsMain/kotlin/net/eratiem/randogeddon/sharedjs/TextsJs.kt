@file:JsExport

package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeGroup
import net.eratiem.randogeddon.shared.ThemeMode
import net.eratiem.randogeddon.shared.i18n.AccountTexts
import net.eratiem.randogeddon.shared.i18n.CommonTexts
import net.eratiem.randogeddon.shared.i18n.DashboardTexts
import net.eratiem.randogeddon.shared.i18n.DialogTexts
import net.eratiem.randogeddon.shared.i18n.FeedTexts
import net.eratiem.randogeddon.shared.i18n.FrameTexts
import net.eratiem.randogeddon.shared.i18n.Language
import net.eratiem.randogeddon.shared.i18n.NextTexts
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.WatchTexts
import net.eratiem.randogeddon.shared.i18n.age
import net.eratiem.randogeddon.shared.i18n.ago
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.i18n.duration
import net.eratiem.randogeddon.shared.i18n.number

/*
 * The texts for the web app, as shared's `Texts` has them: the same groups by the same names (`texts("de").common`,
 * `.account`, …) and in them the same members by the same names. A plain text is a string, a text with something in
 * it a function: enums by their code (`account.mode("dark")`), numbers as numbers, strings as they are.
 *
 * A group, or a member of one, comes here when a page of the new web app needs it (mirroring `Texts` 1:1, so the
 * pages read as the Kotlin did); until then it isn't exported, and the library stays small.
 */

/**
 * One language's texts; and its way of writing numbers, durations and times (shared's `Formatting.kt`, the old web
 * app's `clock` and `date`), times as epoch milliseconds.
 */
class TextsJs internal constructor(internal val texts: Texts) {
  /** `en` or `de`. */
  val language: String = texts.language.code
  val common: CommonTextsJs = CommonTextsJs(texts.common)
  val frame: FrameTextsJs = FrameTextsJs(texts.frame)
  val account: AccountTextsJs = AccountTextsJs(texts.account)
  val dashboard: DashboardTextsJs = DashboardTextsJs(texts.dashboard)
  val feed: FeedTextsJs = FeedTextsJs(texts.feed)
  val dialogs: DialogTextsJs = DialogTextsJs(texts.dialogs)
  val watch: WatchTextsJs = WatchTextsJs(texts.watch)
  val next: NextTextsJs = NextTextsJs(texts.next)

  /** `12,345` (`12.345` in German). */
  fun number(value: Int): String = texts.number(value)
  /** `12.3` (`12,3` in German): one decimal. */
  fun decimal(value: Double): String = texts.decimal(value)
  /** `4h 12m`, `12m`, `<1m`. */
  fun duration(millis: Double): String = texts.duration(millis.toLong())
  /** An age: `3d 4h` from a day on, else as [duration]. */
  fun age(millis: Double): String = texts.age(millis.toLong())
  /** `just now`, `5m ago`, … (`null`: `never`). */
  fun ago(epochMillis: Double?, now: Double): String = texts.ago(epochMillis?.toLong(), now.toLong())
  /** `08:17`. */
  fun clock(epochMillis: Double): String = clockOf(epochMillis, texts.language)
  /** `14 Nov 2026, 08:17`, `14.11.2026, 08:17`. */
  fun date(epochMillis: Double): String = dateOf(epochMillis, texts.language)
}

/** Around every page (shared's `FrameTexts`): for now the live state's words. */
class FrameTextsJs internal constructor(t: FrameTexts) {
  val reconnecting: String = t.reconnecting
  val finished: String = t.finished
  val live: String = t.live
  val serverOffline: String = t.serverOffline
}

/** The share link's page (shared's `WatchTexts`). */
class WatchTextsJs internal constructor(private val t: WatchTexts) {
  val linkGone: String = t.linkGone
  /** [percent] and [total] formatted already. */
  fun progress(percent: String, total: String): String = t.progress(percent, total)
}

/** The dashboard (shared's `DashboardTexts`): what the page says itself; its parts come whole (`Watch.kt`). */
class DashboardTextsJs internal constructor(private val t: DashboardTexts) {
  // The overview
  val overview: String = t.overview
  // The players
  val players: String = t.players
  fun playersSubtitle(players: Int, slots: Int): String = t.playersSubtitle(players, slots)
  val sortPlayer: String = t.sortPlayer
  val sortProgress: String = t.sortProgress
  val sortActivity: String = t.sortActivity
  val waitingForServer: String = t.waitingForServer
  val checksBar: String = t.checksBar
  val progressionChecksBar: String = t.progressionChecksBar
  val availableTip: String = t.availableTip
  val availablePackTip: String = t.availablePackTip
  val availablePackLastKnown: String = t.availablePackLastKnown
  fun mismatchBanner(reason: String): String = t.mismatchBanner(reason)
  // The hints
  val hints: String = t.hints
  fun hintsSubtitle(open: Int, total: Int): String = t.hintsSubtitle(open, total)
  val allPlayers: String = t.allPlayers
  val allSlots: String = t.allSlots
  val noHintsYet: String = t.noHintsYet
  val noHintsMatch: String = t.noHintsMatch
  val hintStateTip: String = t.hintStateTip
  val hintOpenMeaning: String = t.hintOpenMeaning
  val hintPriorityMeaning: String = t.hintPriorityMeaning
  val hintNoPriorityMeaning: String = t.hintNoPriorityMeaning
  val hintAvoidMeaning: String = t.hintAvoidMeaning
  val hintFoundMeaning: String = t.hintFoundMeaning
  val columnFor: String = t.columnFor
  val columnItem: String = t.columnItem
  val columnCheck: String = t.columnCheck
  val columnInSlot: String = t.columnInSlot
  val pillFound: String = t.pillFound
  val pillPriority: String = t.pillPriority
  val pillAvoid: String = t.pillAvoid
  val pillNoPriority: String = t.pillNoPriority
  val pillOpen: String = t.pillOpen
}

/** The live feed (shared's `FeedTexts`): its frame; its lines come whole (`feedLine`). */
class FeedTextsJs internal constructor(t: FeedTexts) {
  val title: String = t.title
  val newestFirst: String = t.newestFirst
  val everyone: String = t.everyone
  val nothingYet: String = t.nothingYet
  val nothingFound: String = t.nothingFound
}

/** The dialogs (shared's `DialogTexts`): the buttons at a dialog's top right, a person's and a slot's panel. */
class DialogTextsJs internal constructor(private val t: DialogTexts) {
  val close: String = t.close
  val back: String = t.back
  val loading: String = t.loading
  // A person
  fun personLine(slots: Int, checked: Int, total: Int, online: Boolean): String =
    t.personLine(slots, checked, total, online)
  val slots: String = t.slots
  fun openHints(name: String, n: Int): String = t.openHints(name, n)
  val none: String = t.none
  fun connections(n: Int): String = t.connections(n)
  val noClientYet: String = t.noClientYet
  val recentActivity: String = t.recentActivity
  val nothingYet: String = t.nothingYet
  // A slot
  /** [percent] formatted already. */
  fun slotHeading(game: String, checked: Int, total: Int, percent: String): String =
    t.slotHeading(game, checked, total, percent)
  /** The slot panel's tabs, by key: `checks`, `map`, `transported`, `connections`. */
  fun tab(key: String): String = t.tab(key)
  val filter: String = t.filter
  fun availableChecks(n: Int): String = t.availableChecks(n)
  fun remainingChecks(n: Int): String = t.remainingChecks(n)
  val availableUnknown: String = t.availableUnknown
  val allDone: String = t.allDone
  fun sentItems(n: Int): String = t.sentItems(n)
  fun receivedItems(n: Int): String = t.receivedItems(n)
  /** After a sent item: its receiver and the location it was at. */
  fun to(receiver: String, location: String): String = t.to(receiver, location)
  /** After a received item: who sent it, and where it was (`null`: from the server). */
  fun from(sender: String, location: String?): String = t.from(sender, location)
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
