@file:JsExport

package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeGroup
import net.eratiem.randogeddon.shared.ThemeMode
import net.eratiem.randogeddon.shared.AutoDelete
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.GameServerStatus
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.SessionStatus
import net.eratiem.randogeddon.shared.i18n.AccountTexts
import net.eratiem.randogeddon.shared.i18n.CommonTexts
import net.eratiem.randogeddon.shared.i18n.ConnectionTexts
import net.eratiem.randogeddon.shared.i18n.DashboardTexts
import net.eratiem.randogeddon.shared.i18n.DialogTexts
import net.eratiem.randogeddon.shared.i18n.FeedTexts
import net.eratiem.randogeddon.shared.i18n.FinishTexts
import net.eratiem.randogeddon.shared.i18n.FrameTexts
import net.eratiem.randogeddon.shared.i18n.Language
import net.eratiem.randogeddon.shared.i18n.LoginTexts
import net.eratiem.randogeddon.shared.i18n.PanelTexts
import net.eratiem.randogeddon.shared.i18n.PeopleTexts
import net.eratiem.randogeddon.shared.i18n.SessionAdminTexts
import net.eratiem.randogeddon.shared.i18n.SessionTips
import net.eratiem.randogeddon.shared.i18n.SpoilerTexts
import net.eratiem.randogeddon.shared.i18n.SessionListTexts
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
  val sessions: SessionListTextsJs = SessionListTextsJs(texts.sessions)
  val account: AccountTextsJs = AccountTextsJs(texts.account)
  val dashboard: DashboardTextsJs = DashboardTextsJs(texts.dashboard)
  val feed: FeedTextsJs = FeedTextsJs(texts.feed)
  val finish: FinishTextsJs = FinishTextsJs(texts.finish)
  val dialogs: DialogTextsJs = DialogTextsJs(texts.dialogs)
  val connection: ConnectionTextsJs = ConnectionTextsJs(texts.connection)
  val watch: WatchTextsJs = WatchTextsJs(texts.watch)
  val people: PeopleTextsJs = PeopleTextsJs(texts.people)
  val panel: PanelTextsJs = PanelTextsJs(texts.panel)
  val spoiler: SpoilerTextsJs = SpoilerTextsJs(texts.spoiler)
  val sessionAdmin: SessionAdminTextsJs = SessionAdminTextsJs(texts.sessionAdmin)
  val tips: SessionTipsJs = SessionTipsJs(texts.tips)
  val next: NextTextsJs = NextTextsJs()
  val login: LoginTextsJs = LoginTextsJs(texts.login)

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

/** Around every page (shared's `FrameTexts`): the top card without a session's summary, the live state's words. */
class FrameTextsJs internal constructor(private val t: FrameTexts) {
  val cantReachServer: String = t.cantReachServer
  /** A logout that didn't reach the server: the login is still valid. */
  val notLoggedOut: String = t.notLoggedOut
  fun loggedInAs(name: String): String = t.loggedInAs(name)
  fun noSuchSession(id: String): String = t.noSuchSession(id)
  val allSessions: String = t.allSessions
  val pickASession: String = t.pickASession
  val noSession: String = t.noSession
  /** The bubble at the panel's button while the user has no session. */
  val newSessionQuestion: String = t.newSessionQuestion
  val pickOneOfYourSessions: String = t.pickOneOfYourSessions
  /** `Seed AP_…` under a finished session's name. */
  fun seed(name: String): String = t.seed(name)
  val connecting: String = t.connecting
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
  /** The panel's switch's heading. */
  val session: String = t.session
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
  /** The slot panel's switch of which logic counts its available checks: its label, its two ways, its tip. */
  val availableBy: String = t.availableBy
  val availableByPack: String = t.availableByPack
  val availableByOurs: String = t.availableByOurs
  val availableByTip: String = t.availableByTip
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

/** The live feed (shared's `FeedTexts`): its frame; its lines come whole (`feedLine`), its places too. */
class FeedTextsJs internal constructor(t: FeedTexts) {
  val title: String = t.title
  val newestFirst: String = t.newestFirst
  val everyone: String = t.everyone
  val nothingYet: String = t.nothingYet
  val nothingFound: String = t.nothingFound
  /** The feed's pin (kept on every view), and its floating window's fold. */
  val pin: String = t.pin
  val unpin: String = t.unpin
  val fold: String = t.fold
  val unfold: String = t.unfold
  /** The top card's button that shows the feed on the dashboard, and the feed's own that hides it. */
  val show: String = t.show
  val hide: String = t.hide
}

/** Under the top card while a session finishes, and once it has (shared's `FinishTexts`). */
class FinishTextsJs internal constructor(private val t: FinishTexts) {
  val ended: String = t.ended
  val paused: String = t.paused
  fun finishedAt(ended: Boolean, date: String): String = t.finishedAt(ended, date)
  val everySlotDone: String = t.everySlotDone
  /** [left] as `m:ss`. */
  fun endsIn(left: String): String = t.endsIn(left)
  val spoilerLog: String = t.spoilerLog
  val endNow: String = t.endNow
  val tip: String = t.tip
}

/** *Your connection* on the dashboard (shared's `ConnectionTexts`); its notes and parts come whole (`Session.kt`). */
class ConnectionTextsJs internal constructor(private val t: ConnectionTexts) {
  val title: String = t.title
  fun loggedInAs(name: String): String = t.loggedInAs(name)
  val watching: String = t.watching
  val support: String = t.support
  val sessionManager: String = t.sessionManager
  val server: String = t.server
  val watcherNote: String = t.watcherNote
  val supportNote: String = t.supportNote
  val notPlaying: String = t.notPlaying
  val slotsAppear: String = t.slotsAppear
  val slot: String = t.slot
  val password: String = t.password
  val hide: String = t.hide
  val show: String = t.show
  val patchFiles: String = t.patchFiles
  val noPatchFiles: String = t.noPatchFiles
  val hostedNote: String = t.hostedNote
  val lockedNote: String = t.lockedNote
  val hostedManagerNote: String = t.hostedManagerNote
  val download: String = t.download
  val patchHowTo: String = t.patchHowTo
  // Randogeddon Bridge
  val bridge: String = t.bridge
  fun downloads(version: String): String = t.downloads(version)
  val checksums: String = t.checksums
  val signature: String = t.signature
  val signingKey: String = t.signingKey
  val fingerprintHint: String = t.fingerprintHint
  val bridgeWhatTitle: String = t.bridgeWhatTitle
  val bridgeWhat: String = t.bridgeWhat
  val bridgeDoesTitle: String = t.bridgeDoesTitle
  val bridgeDoes: String = t.bridgeDoes
  val bridgeHowTitle: String = t.bridgeHowTitle
  val bridgeHow: String = t.bridgeHow
  val bridgeWindows: String = t.bridgeWindows
  val bridgeMacos: String = t.bridgeMacos
  val bridgeLinux: String = t.bridgeLinux
  val makeKey: String = t.makeKey
  /** Under a new key: shown once, works until [until] (formatted already). */
  fun keyMade(until: String): String = t.keyMade(until)
  val foldBridge: String = t.foldBridge
  val openBridge: String = t.openBridge
  val copyAsShown: String = t.copyAsShown
  val copyHost: String = t.copyHost
  val copyPort: String = t.copyPort
  val copyWss: String = t.copyWss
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
  val goals: String = t.goals
  /** A log's search arrows (the panel's logs). */
  val previousPage: String = t.previousPage
  val nextPage: String = t.nextPage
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
  // A slot's maps (their states, notes, views and lines come whole too: `Maps.kt`)
  val mapAll: String = t.mapAll
  val mapChecked: String = t.mapChecked
  val mapOpen: String = t.mapOpen
  val mapAvailable: String = t.mapAvailable
  fun mapFound(item: String, receiver: String): String = t.mapFound(item, receiver)
  fun mapRegion(checked: Int, total: Int): String = t.mapRegion(checked, total)
  val mapBlocked: String = t.mapBlocked
  fun mapOpensWith(several: Boolean): String = t.mapOpensWith(several)
  fun mapConnections(count: Int): String = t.mapConnections(count)
  val mapConnectionsToggle: String = t.mapConnectionsToggle
  val mapToWindow: String = t.mapToWindow
  val mapToFullScreen: String = t.mapToFullScreen
  val mapSmaller: String = t.mapSmaller
  val mapNone: String = t.mapNone
  val mapGenerated: String = t.mapGenerated
  val mapMixed: String = t.mapMixed
  val mapPackView: String = t.mapPackView
  val mapGeneratedTip: String = t.mapGeneratedTip
  val mapMixedTip: String = t.mapMixedTip
  val mapPackViewTip: String = t.mapPackViewTip
  val mapLineGenerated: String = t.mapLineGenerated
  val mapLineMixed: String = t.mapLineMixed
  val mapLinePackLive: String = t.mapLinePackLive
  fun mapLastKnown(why: String): String = t.mapLastKnown(why)
  fun mapNotKnown(why: String): String = t.mapNotKnown(why)
  val mapSlotLocked: String = t.mapSlotLocked
  /** Why the pack's logic isn't live: its last answer's [status] by name (`null`: none). */
  fun mapPackWhy(status: String?, answered: Boolean): String =
    t.mapPackWhy(PackLogicStatus.entries.firstOrNull { it.name == status }, answered)
  /** The pack's logic's state in one line, [status] by name (`RUNNING`, …; unknown: not running with its server). */
  fun mapPackLogic(status: String): String =
    t.mapPackLogic(PackLogicStatus.entries.firstOrNull { it.name == status } ?: PackLogicStatus.SERVER_NOT_RUNNING)
  val mapSequenceBreak: String = t.mapSequenceBreak
  val mapInspect: String = t.mapInspect
  val mapSequenceBreakNote: String = t.mapSequenceBreakNote
  val mapInspectNote: String = t.mapInspectNote
  val mapFollow: String = t.mapFollow
  val mapFollowTip: String = t.mapFollowTip
  val mapZoomIn: String = t.mapZoomIn
  val mapZoomOut: String = t.mapZoomOut
  val mapFit: String = t.mapFit
  val mapAutoFit: String = t.mapAutoFit
  val mapImageMissing: String = t.mapImageMissing
  fun mapUnplaced(n: Int, available: Int): String = t.mapUnplaced(n, available)
  fun mapMore(n: Int): String = t.mapMore(n)
  // The pack's item grid
  val itemsCompact: String = t.itemsCompact
  val itemsAll: String = t.itemsAll
  fun itemsLastKnown(ago: String): String = t.itemsLastKnown(ago)
  val itemsStarting: String = t.itemsStarting
  val itemsNotKnown: String = t.itemsNotKnown
  val itemsToggle: String = t.itemsToggle
  fun itemCount(count: Int, max: Int): String = t.itemCount(count, max)
}

/** The new web app while it is built (shared's `NextTexts`): its own words; none now. */
class NextTextsJs internal constructor()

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

/** *Your account* (shared's `AccountTexts`). */
class AccountTextsJs internal constructor(private val t: AccountTexts) {
  val title: String = t.title
  // The provider's account (single sign-on)
  fun providerAccount(provider: String): String = t.providerAccount(provider)
  val providerAccountSubtitle: String = t.providerAccountSubtitle
  fun providerAccountHint(provider: String): String = t.providerAccountHint(provider)
  fun openProvider(provider: String): String = t.openProvider(provider)
  // The name
  val name: String = t.name
  val nameSubtitle: String = t.nameSubtitle
  val yourName: String = t.yourName
  val nameSaved: String = t.nameSaved
  val idTip: String = t.idTip
  fun id(id: String): String = t.id(id)
  /** The account's ID here, beside the provider's account. */
  fun localId(id: String): String = t.localId(id)
  // The password
  val password: String = t.password
  val changePassword: String = t.changePassword
  val passwordChanged: String = t.passwordChanged
  /** A forgotten password's link opened while logged in as [name]: it is used logged out. */
  fun resetLoggedIn(name: String): String = t.resetLoggedIn(name)
  val logOutToReset: String = t.logOutToReset
  // Two-factor login
  val twoFactor: String = t.twoFactor
  val twoFactorSubtitleAdministrator: String = t.twoFactorSubtitleAdministrator
  val twoFactorSubtitle: String = t.twoFactorSubtitle
  val twoFactorAdministratorsNeedIt: String = t.twoFactorAdministratorsNeedIt
  val twoFactorIsOff: String = t.twoFactorIsOff
  val recoveryCodes: String = t.recoveryCodes
  val recoveryCodesHint: String = t.recoveryCodesHint
  val savedThem: String = t.savedThem
  val scanThis: String = t.scanThis
  val turnItOn: String = t.turnItOn
  val off: String = t.off
  val setItUp: String = t.setItUp
  fun on(codesLeft: Int): String = t.on(codesLeft)
  val codeFor: String = t.codeFor
  val newRecoveryCodes: String = t.newRecoveryCodes
  val turnItOff: String = t.turnItOff
  val code: String = t.code
  // The e-mail address
  val email: String = t.email
  val emailSubtitle: String = t.emailSubtitle
  val noAddress: String = t.noAddress
  fun waitingForConfirmation(address: String): String = t.waitingForConfirmation(address)
  val newAddress: String = t.newAddress
  val sendConfirmation: String = t.sendConfirmation
  val confirmationSent: String = t.confirmationSent
  fun addressIsNow(address: String): String = t.addressIsNow(address)
  val confirmingAddress: String = t.confirmingAddress
  val yourAccount: String = t.yourAccount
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
  // Randogeddon Bridge's keys
  val bridgeKeys: String = t.bridgeKeys
  val bridgeKeysSubtitle: String = t.bridgeKeysSubtitle
  /** One key: when it was made, last used (`null`: not yet) and until when it works (dates formatted already). */
  fun bridgeKey(made: String, used: String?, until: String): String = t.bridgeKey(made, used, until)
  val endKey: String = t.endKey
  // Deleting the account
  val deletion: String = t.deletion
  val deletionSubtitle: String = t.deletionSubtitle
  val deleteIt: String = t.deleteIt
  /** A deletion period by its code (`2w`, …, `never`). */
  fun autoDelete(period: String): String = t.autoDelete(AutoDelete.of(period))
  val staysUntilChanged: String = t.staysUntilChanged
  val notWhileRunning: String = t.notWhileRunning
  fun deletesOn(date: String): String = t.deletesOn(date)
}

/** The list of the user's sessions, and how a session stands (shared's `SessionListTexts`). */
class SessionListTextsJs internal constructor(private val t: SessionListTexts) {
  /** A session's state by its code: `live`, `finishing`, `paused`, `ended`. */
  fun status(status: String): String = t.status(
    requireNotNull(SessionStatus.entries.firstOrNull { it.name.lowercase() == status }) { "No status $status" }
  )
  val running: String = t.running
  val runningSubtitle: String = t.runningSubtitle
  val finished: String = t.finished
  val finishedSubtitle: String = t.finishedSubtitle
  fun finishedOn(date: String): String = t.finishedOn(date)
  fun since(date: String): String = t.since(date)
  fun yourSlots(slots: String): String = t.yourSlots(slots)
  fun online(n: Int): String = t.online(n)
  fun slots(n: Int): String = t.slots(n)
}

/**
 * A session's people, its watchers (for its players) and its share link (shared's `PeopleTexts`); a role by its code
 * (`player`, `manager`, `support`, `watcher`; anything else: a watcher).
 */
class PeopleTextsJs internal constructor(private val t: PeopleTexts) {
  private fun roleOf(code: String): SessionRole =
    SessionRole.entries.firstOrNull { it.code == code } ?: SessionRole.WATCHER
  fun role(role: String): String = t.role(roleOf(role))
  fun roleCount(role: String, n: Int): String = t.roleCount(roleOf(role), n)
  fun roleTip(role: String): String = t.roleTip(roleOf(role))
  val title: String = t.title
  fun makeRole(role: String): String = t.makeRole(roleOf(role))
  val onlyPlayer: String = t.onlyPlayer
  val partLabel: String = t.partLabel
  val slotsLabel: String = t.slotsLabel
  val noSlots: String = t.noSlots
  val progressLabel: String = t.progressLabel
  val playedLabel: String = t.playedLabel
  val lastSeenLabel: String = t.lastSeenLabel
  val nowOnline: String = t.nowOnline
  val never: String = t.never
  val lastManager: String = t.lastManager
  val watchers: String = t.watchers
  val nobodyWatches: String = t.nobodyWatches
  fun watching(n: Int): String = t.watching(n)
  fun invited(address: String, role: String): String = t.invited(address, roleOf(role))
  fun isNow(name: String, role: String): String = t.isNow(name, roleOf(role))
  val nobodyLeft: String = t.nobodyLeft
  val someone: String = t.someone
  val or: String = t.or
  val newAddress: String = t.newAddress
  val adding: String = t.adding
  val invite: String = t.invite
  val add: String = t.add
  val inviteTip: String = t.inviteTip
  fun takeAway(role: String): String = t.takeAway(roleOf(role))
  val yes: String = t.yes
  val remove: String = t.remove
  val shareLink: String = t.shareLink
  val shareLinkTip: String = t.shareLinkTip
  val off: String = t.off
  fun onSince(date: String, by: String?): String = t.onSince(date, by)
  val newLink: String = t.newLink
  val makeLink: String = t.makeLink
  val yesOff: String = t.yesOff
  val turnOff: String = t.turnOff
  val shownOnlyNow: String = t.shownOnlyNow
}

/** The Session-Management panel (shared's `PanelTexts`): its name, its game server and console, its logs. */
class PanelTextsJs internal constructor(private val t: PanelTexts) {
  val title: String = t.title
  val titleAdministrator: String = t.titleAdministrator
  val general: String = t.general
  // The game server (its state's words come whole: `Manage.kt`)
  val gameServer: String = t.gameServer
  val gatewayUnreachable: String = t.gatewayUnreachable
  /** [status]: `no_seed`, `starting`, `running`, `stopped`, `crashed`, `failed`, `idle`. */
  fun status(status: String): String =
    t.status(GameServerStatus.entries.firstOrNull { it.name.lowercase() == status } ?: GameServerStatus.STOPPED)
  val saveUnreadable: String = t.saveUnreadable
  val startTip: String = t.startTip
  val start: String = t.start
  val stopTip: String = t.stopTip
  val stop: String = t.stop
  val restartTip: String = t.restartTip
  val restart: String = t.restart
  fun confirm(restart: Boolean): String = t.confirm(restart)
  fun yes(restart: Boolean): String = t.yes(restart)
  // The console
  val console: String = t.console
  val consoleSubtitle: String = t.consoleSubtitle
  val consoleTip: String = t.consoleTip
  val send: String = t.send
  // The logs
  val log: String = t.log
  val logSubtitle: String = t.logSubtitle
  val nothingYet: String = t.nothingYet
  val newerLines: String = t.newerLines
  val olderLines: String = t.olderLines
}

/** A session's spoiler log page (shared's `SpoilerTexts`). */
class SpoilerTextsJs internal constructor(private val t: SpoilerTexts) {
  val title: String = t.title
  fun spheres(n: Int): String = t.spheres(n)
  val unreduced: String = t.unreduced
  val everySlot: String = t.everySlot
  val foldAll: String = t.foldAll
  val unfoldAll: String = t.unfoldAll
  val playthrough: String = t.playthrough
  val playthroughSubtitle: String = t.playthroughSubtitle
  fun nothingFor(slot: String): String = t.nothingFor(slot)
  fun nothingMatches(query: String): String = t.nothingMatches(query)
  val searchSteps: String = t.searchSteps
  val sphereZero: String = t.sphereZero
  fun sphere(n: Int): String = t.sphere(n)
  fun steps(n: Int): String = t.steps(n)
  fun checked(done: Int, of: Int): String = t.checked(done, of)
  val checkedTip: String = t.checkedTip
  val slot: String = t.slot
  val item: String = t.item
  val check: String = t.check
  val none: String = t.none
  val fullLog: String = t.fullLog
  val fullLogSubtitle: String = t.fullLogSubtitle
  val tabEverything: String = t.tabEverything
  val paths: String = t.paths
  val pathsSubtitle: String = t.pathsSubtitle
  val tabText: String = t.tabText
  val settings: String = t.settings
  val settingsSubtitle: String = t.settingsSubtitle
  val generalSettings: String = t.generalSettings
  fun options(n: Int): String = t.options(n)
  val moreInRaw: String = t.moreInRaw
  val placements: String = t.placements
  val placementsSubtitle: String = t.placementsSubtitle
  val searchPaths: String = t.searchPaths
  fun regions(n: Int): String = t.regions(n)
  /** The numbers formatted already. */
  fun rowsOf(from: String, to: String, total: String): String = t.rowsOf(from, to, total)
  val earlierRows: String = t.earlierRows
  val laterRows: String = t.laterRows
  fun linesOf(from: String, to: String, total: String): String = t.linesOf(from, to, total)
  val earlierLines: String = t.earlierLines
  val laterLines: String = t.laterLines
  val previousFinding: String = t.previousFinding
  val nextFinding: String = t.nextFinding
}

/**
 * The Session-Management panel's words (shared's `SessionAdminTexts`), as far as the new app's panel shows them (not
 * yet the new session's). Lines with something in them and the questions come whole (`Manage.kt`).
 */
class SessionAdminTextsJs internal constructor(private val t: SessionAdminTexts) {
  val stateAndControl: String = t.stateAndControl
  val deleted: String = t.deleted
  val patchFiles: String = t.patchFiles
  val noPatchFiles: String = t.noPatchFiles
  val filesTip: String = t.filesTip
  // The switch
  val noneRunning: String = t.noneRunning
  val nothingRunning: String = t.nothingRunning
  val pickOne: String = t.pickOne
  val newSession: String = t.newSession
  // Past sessions
  val pastSessions: String = t.pastSessions
  val pastSubtitle: String = t.pastSubtitle
  val noneYet: String = t.noneYet
  val playersHeading: String = t.playersHeading
  val nobodyWasNamed: String = t.nobodyWasNamed
  // The session's links
  val confirmSpoiler: String = t.confirmSpoiler
  val showIt: String = t.showIt
  val dashboard: String = t.dashboard
  val spoilerLog: String = t.spoilerLog
  // The sections
  val spoilerSection: String = t.spoilerSection
  val spoilerSectionSubtitle: String = t.spoilerSectionSubtitle
  val logicSection: String = t.logicSection
  val logicSectionSubtitle: String = t.logicSectionSubtitle
  val minecraftSection: String = t.minecraftSection
  val minecraftSectionSubtitle: String = t.minecraftSectionSubtitle
  val minecraftNotHosted: String = t.minecraftNotHosted
  val editSlot: String = t.editSlot
  val openCheck: String = t.openCheck
  val openTip: String = t.openTip
  val hostedCheck: String = t.hostedCheck
  val hostedTip: String = t.hostedTip
  // The session's actions
  val reopen: String = t.reopen
  val endSession: String = t.endSession
  val pauseSession: String = t.pauseSession
  val deleteSession: String = t.deleteSession
  val delete: String = t.delete
  val keepRunning: String = t.keepRunning
  val keepRunningTip: String = t.keepRunningTip
  val enableAutoDeletion: String = t.enableAutoDeletion
  val disableAutoDeletion: String = t.disableAutoDeletion
  // The sections' actions
  val spoilerRetry: String = t.spoilerRetry
  val logicRebuild: String = t.logicRebuild
  val minecraftStart: String = t.minecraftStart
  val minecraftStop: String = t.minecraftStop
  val minecraftHostHere: String = t.minecraftHostHere
  val minecraftDontHost: String = t.minecraftDontHost
  // The slots' editor
  val slotSave: String = t.slotSave
  val addPlayer: String = t.addPlayer
  val addAnother: String = t.addAnother
  val inviting: String = t.inviting
  fun inviteAddress(address: String): String = t.inviteAddress(address)
  val noAccountMatches: String = t.noAccountMatches
  fun invitedName(name: String): String = t.invitedName(name)
  fun removeItem(name: String): String = t.removeItem(name)
}

/** The tips of the panel's links (shared's `SessionTips`), as far as the new app's panel shows them. */
class SessionTipsJs internal constructor(t: SessionTips) {
  val dashboard: String = t.dashboard
  val spoiler: String = t.spoiler
  val keep: String = t.keep
  val reopen: String = t.reopen
  val pause: String = t.pause
  val end: String = t.end
}

/** The login and its forms (shared's `LoginTexts`). */
class LoginTextsJs internal constructor(private val t: LoginTexts) {
  val nameOrEmail: String = t.nameOrEmail
  val password: String = t.password
  val logIn: String = t.logIn
  // The second factor
  val yourCode: String = t.yourCode
  val code: String = t.code
  val codeHint: String = t.codeHint
  val twoFactor: String = t.twoFactor
  val turnItOn: String = t.turnItOn
  val setupHint: String = t.setupHint
  val recoveryCodes: String = t.recoveryCodes
  val copy: String = t.copy
  val savedThem: String = t.savedThem
  val recoveryHint: String = t.recoveryHint
  // The sign-up
  val welcome: String = t.welcome
  val name: String = t.name
  val passwordAgain: String = t.passwordAgain
  val deleteByItself: String = t.deleteByItself
  /** A deletion period by its code (`2w`, …, `never`). */
  fun autoDelete(period: String): String = t.autoDelete(AutoDelete.of(period))
  val signUp: String = t.signUp
  fun invited(address: String): String = t.invited(address)
  // A new password
  val newPassword: String = t.newPassword
  val currentPassword: String = t.currentPassword
  val newPasswordAgain: String = t.newPasswordAgain
  val otherLoginsEnd: String = t.otherLoginsEnd
  val changePassword: String = t.changePassword
  val cancel: String = t.cancel
  // What went wrong
  val tooMany: String = t.tooMany
  fun failed(status: Int): String = t.failed(status)
  val didntWork: String = t.didntWork
  val unreachable: String = t.unreachable
  val differ: String = t.differ
  val copied: String = t.copied
  fun sso(provider: String): String = t.sso(provider)
  val show: String = t.show
  val hide: String = t.hide
  val passwordRules: String = t.passwordRules
  // A forgotten password
  val forgot: String = t.forgot
  val forgotTitle: String = t.forgotTitle
  val forgotHint: String = t.forgotHint
  val next: String = t.next
  val backToLogin: String = t.backToLogin
  val verifyTitle: String = t.verifyTitle
  val email: String = t.email
  fun verifyHint(address: String): String = t.verifyHint(address)
  val sendLink: String = t.sendLink
  val sentTitle: String = t.sentTitle
  val sentHint: String = t.sentHint
  fun resetFor(name: String): String = t.resetFor(name)
  val allLoginsEnd: String = t.allLoginsEnd
  val setPassword: String = t.setPassword
  val goneTitle: String = t.goneTitle
  val goneHint: String = t.goneHint
  val askAgain: String = t.askAgain
  val passwordSet: String = t.passwordSet
  val passwordSetHint: String = t.passwordSetHint
  val toLogin: String = t.toLogin
}

private fun themeOf(id: String): Theme = requireNotNull(Theme.of(id)) { "No theme $id" }
