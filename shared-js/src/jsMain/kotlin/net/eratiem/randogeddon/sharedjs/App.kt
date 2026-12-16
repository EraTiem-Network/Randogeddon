@file:JsExport

package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import net.eratiem.randogeddon.shared.AccountView
import net.eratiem.randogeddon.shared.ApiError
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AutoDelete
import net.eratiem.randogeddon.shared.AutoDeleteRequest
import net.eratiem.randogeddon.shared.BridgeKeyView
import net.eratiem.randogeddon.shared.CodeRequest
import net.eratiem.randogeddon.shared.EmailRequest
import net.eratiem.randogeddon.shared.FontRequest
import net.eratiem.randogeddon.shared.FontScope
import net.eratiem.randogeddon.shared.ForgotHint
import net.eratiem.randogeddon.shared.ForgotRequest
import net.eratiem.randogeddon.shared.ForgotSendRequest
import net.eratiem.randogeddon.shared.InvitationInfo
import net.eratiem.randogeddon.shared.LanguageRequest
import net.eratiem.randogeddon.shared.LinkLoginRequest
import net.eratiem.randogeddon.shared.LoginOptions
import net.eratiem.randogeddon.shared.LoginRequest
import net.eratiem.randogeddon.shared.LoginStep
import net.eratiem.randogeddon.shared.Me
import net.eratiem.randogeddon.shared.NameRequest
import net.eratiem.randogeddon.shared.PasswordChangeRequest
import net.eratiem.randogeddon.shared.PasswordRules
import net.eratiem.randogeddon.shared.PendingRequest
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.RecoveryCodeList
import net.eratiem.randogeddon.shared.ResetRequest
import net.eratiem.randogeddon.shared.ResetView
import net.eratiem.randogeddon.shared.SessionEntry
import net.eratiem.randogeddon.shared.SignupRequest
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeMode
import net.eratiem.randogeddon.shared.ThemeRequest
import net.eratiem.randogeddon.shared.TimeZoneRequest
import net.eratiem.randogeddon.shared.TokenRequest
import net.eratiem.randogeddon.shared.TotpSetup
import net.eratiem.randogeddon.shared.UserNames
import net.eratiem.randogeddon.shared.i18n.Language
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.palettes
import net.eratiem.randogeddon.shared.web.FORGOTTEN_SETTINGS
import net.eratiem.randogeddon.shared.web.Route
import net.eratiem.randogeddon.shared.web.hash
import net.eratiem.randogeddon.shared.web.ownSessions
import net.eratiem.randogeddon.shared.web.running
import net.eratiem.randogeddon.shared.web.deletionLine as deletionLineOf
import net.eratiem.randogeddon.shared.web.emailReady as emailReadyOf
import net.eratiem.randogeddon.shared.web.fontChoices as fontChoicesOf
import net.eratiem.randogeddon.shared.web.fontScopeOffered as fontScopeOfferedOf
import net.eratiem.randogeddon.shared.web.heroHeading as heroHeadingOf
import net.eratiem.randogeddon.shared.web.heroLine as heroLineOf
import net.eratiem.randogeddon.shared.web.homeTarget as homeTargetOf
import net.eratiem.randogeddon.shared.web.loginLink as loginLinkOf
import net.eratiem.randogeddon.shared.web.loginProblemLink as loginProblemLinkOf
import net.eratiem.randogeddon.shared.web.nameProblem as nameProblemOf
import net.eratiem.randogeddon.shared.web.nameReady as nameReadyOf
import net.eratiem.randogeddon.shared.web.newSessionHint as newSessionHintOf
import net.eratiem.randogeddon.shared.web.panelTarget as panelTargetOf
import net.eratiem.randogeddon.shared.web.pickerColumns as pickerColumnsOf
import net.eratiem.randogeddon.shared.web.secretGroups as secretGroupsOf
import net.eratiem.randogeddon.shared.web.sessionLine as sessionLineOf
import net.eratiem.randogeddon.shared.web.sessionPeople as sessionPeopleOf
import net.eratiem.randogeddon.shared.web.sessionPlace as sessionPlaceOf
import net.eratiem.randogeddon.shared.web.sessionSwitch as sessionSwitchOf
import net.eratiem.randogeddon.shared.web.statusColor as statusColorOf
import net.eratiem.randogeddon.shared.web.switchableSessions as switchableSessionsOf
import net.eratiem.randogeddon.shared.web.timeZoneToTell as timeZoneToTellOf
import net.eratiem.randogeddon.shared.web.toSessions as toSessionsOf

/*
 * The logged-in app up to the dashboard (`#/`, `#/settings`) and the login before it: the server's answers decoded
 * and the requests' bodies encoded here by ApiJson, as the old web app does (so the web app has no copy of the
 * models), and what the pages show worked out here (shared's web/Account.kt, web/Router.kt). Times are epoch
 * milliseconds as numbers; colours CSS (`var(--c-ok)`); an enum by its code as the API writes it (`2w`, `dark`).
 */

/** [json] decoded with ApiJson; `null`: it isn't one. */
private fun <T> decodeOrNull(serializer: KSerializer<T>, json: String): T? =
  runCatching { ApiJson.decodeFromString(serializer, json) }.getOrNull()

private fun <T> encode(serializer: KSerializer<T>, value: T): String = ApiJson.encodeToString(serializer, value)

/** A colour of the palette by its name in ThemeColors, as CSS. */
private fun colorCss(name: String): String = "var(${cssVariable(name)})"

// The route

/**
 * Where the page is, as shared's `Route` reads the hash: its [kind] (`home`, `dashboard`, `spoiler`, `manage`,
 * `settings`, `invite`, `email`, `reset`, `watch`), the session's [id] (a dashboard, a spoiler log, the panel's page:
 * a session, `+new`, `null` for its first), the link's [token], and the hash it is written as.
 */
class RouteJs internal constructor(internal val route: Route) {
  val kind: String = when (route) {
    Route.Home -> "home"
    is Route.Dashboard -> "dashboard"
    is Route.Spoiler -> "spoiler"
    is Route.Admin -> "manage"
    Route.Settings -> "settings"
    is Route.Invite -> "invite"
    is Route.ConfirmEmail -> "email"
    is Route.Reset -> "reset"
    is Route.Watch -> "watch"
  }
  val id: String? = when (route) {
    is Route.Dashboard -> route.id
    is Route.Spoiler -> route.id
    is Route.Admin -> route.page
    else -> null
  }
  val token: String? = when (route) {
    is Route.Invite -> route.token
    is Route.ConfirmEmail -> route.token
    is Route.Reset -> route.token
    is Route.Watch -> route.token
    else -> null
  }
  /** A spoiler log opened from the panel: back goes there. */
  val fromAdmin: Boolean = (route as? Route.Spoiler)?.fromAdmin ?: false
  val hash: String = route.hash
}

/** The route of the page's [hash] (`#/settings`); anything it can't be is the sessions' page. */
fun parseRoute(hash: String): RouteJs = RouteJs(Route.parse(hash))

/** The hash of session [id]'s dashboard. */
fun dashboardHash(id: String): String = Route.Dashboard(id).hash

/** The hash is one of the login form's links (`#/login/<token>`, `#/login-problem`), which the route doesn't keep. */
fun loginLink(hash: String): Boolean = loginLinkOf(hash)

/** The hash is where a login through the provider came back without a login (`#/login-problem`). */
fun loginProblemLink(hash: String): Boolean = loginProblemLinkOf(hash)

// Who is logged in, their sessions

/** Who is logged in (`GET /api/me`); the enums by their codes, `null` where the account chose nothing. */
class MeJs internal constructor(internal val me: Me) {
  val name: String = me.name
  val administrator: Boolean = me.administrator
  val manages: Array<String> = me.manages.toTypedArray()
  val language: String? = me.language?.code
  val theme: String? = me.theme?.code
  val themeMode: String? = me.themeMode?.code
  val font: String? = me.font
  val fontScope: String = me.fontScope.code
  val createsSessions: Boolean = me.createsSessions
  val timeZone: String? = me.timeZone
}

fun decodeMe(json: String): MeJs? = decodeOrNull(Me.serializer(), json)?.let(::MeJs)

/** A session the user sees (`GET /api/sessions`). */
class SessionEntryJs internal constructor(internal val e: SessionEntry) {
  val id: String = e.id
  val title: String = e.title
  /** `live`, `finishing`, `paused`, `ended`. */
  val status: String = e.status.name.lowercase()
  val running: Boolean = e.status.running
  val percent: Double = e.percent
  val mySlots: Array<String> = e.mySlots.toTypedArray()
  /** `player`, `manager`, `support`, `watcher`; `null`: an Administrator without a role there. */
  val myRole: String? = e.myRole?.name?.lowercase()
}

/** The sessions' list; `null`: it isn't one. */
fun decodeSessions(json: String): Array<SessionEntryJs>? =
  decodeOrNull(ListSerializer(SessionEntry.serializer()), json)?.map(::SessionEntryJs)?.toTypedArray()

private fun entries(sessions: Array<SessionEntryJs>): List<SessionEntry> = sessions.map { it.e }

/**
 * The session the sessions' page opens by itself (shared's `homeTarget`): the user's only one, or [arriving] (the
 * first page after loading it or the login) their only running one they play in; `null`: the page lists them.
 */
fun homeTarget(sessions: Array<SessionEntryJs>, arriving: Boolean): String? = homeTargetOf(entries(sessions), arriving)

/** Where "back to the sessions" goes, by its words. */
fun toSessions(t: TextsJs, sessions: Array<SessionEntryJs>): String = toSessionsOf(t.texts, entries(sessions))

/** The session is one of the list's. */
fun knownSession(sessions: Array<SessionEntryJs>, id: String): Boolean = sessions.any { it.id == id }

// The top card

/** A choice of the top card's switch: a session's ID (empty: all sessions), its name and its line. */
class SwitchOptionJs internal constructor(val value: String, val label: String, val detail: String)

/** The top card without a session's summary: its heading or switch, its line, the panel's button. */
class HeroJs internal constructor(t: TextsJs, me: MeJs, sessions: List<SessionEntry>, shown: String?, home: Boolean) {
  private val switchable = switchableSessionsOf(sessions, shown)
  /** The heading is a switch of [options]. */
  val switches: Boolean = sessionSwitchOf(switchable)
  /** The heading without a switch, and the switch's placeholder. */
  val heading: String = heroHeadingOf(t.texts, switchable, shown)
  val placeholder: String = t.texts.frame.pickASession
  /** The switch's choices: all sessions first, then each of the user's (and the one shown). */
  val options: Array<SwitchOptionJs> = (
    listOf(SwitchOptionJs("", t.texts.frame.allSessions, "")) +
      switchable.map { SwitchOptionJs(it.id, it.id, sessionLineOf(t.texts, it)) }
    ).toTypedArray()
  /** The line under the heading; `null`: none. */
  val line: String? = heroLineOf(t.texts, switchable, shown)
  /** The bubble at the panel's button (the sessions' page, no session of the user's, may create one). */
  val newSessionHint: Boolean = home && newSessionHintOf(me.me, sessions)
}

/** The top card for [me] with [sessions] (`null`: not loaded yet), [shown] the session shown; [home]: `#/`. */
fun hero(t: TextsJs, me: MeJs, sessions: Array<SessionEntryJs>?, shown: String?, home: Boolean): HeroJs =
  HeroJs(t, me, sessions?.let(::entries) ?: emptyList(), shown, home && sessions != null)

/** The session the panel's button opens ([selected], if the panel has it); `null`: its first page. */
fun panelTarget(me: MeJs, sessions: Array<SessionEntryJs>, selected: String?): String? =
  panelTargetOf(me.me, entries(sessions), selected)

/** The hash of the panel at [page] (a session; `null`: its first page). */
fun panelHash(page: String?): String = Route.Admin(page).hash

// The sessions' page

/** A session's card: its title and state, its ID and dates, its progress, the user's slots and who is online. */
class SessionCardJs internal constructor(e: SessionEntry, t: TextsJs) {
  val id: String = e.id
  val title: String = e.title
  val status: String = t.texts.sessions.status(e.status)
  val statusColor: String = colorCss(statusColorOf(e.status))
  val place: String = sessionPlaceOf(t.texts, e) { t.date(it.toDouble()) }
  val fraction: Double = e.percent / 100
  val percent: String = "${t.texts.decimal(e.percent)}%"
  val people: String = sessionPeopleOf(t.texts, e)
}

/** A group of the sessions' page: running or finished, with its title and the cards. */
class SessionGroupJs internal constructor(val title: String, val subtitle: String, val cards: Array<SessionCardJs>)

/** The sessions' page: the user's own sessions, the running ones, then the finished; only groups with some. */
fun sessionGroups(sessions: Array<SessionEntryJs>, t: TextsJs): Array<SessionGroupJs> {
  val own = ownSessions(entries(sessions))
  val s = t.texts.sessions
  return listOf(
    Triple(s.running, s.runningSubtitle, own.filter { it.status.running }),
    Triple(s.finished, s.finishedSubtitle, own.filter { !it.status.running }),
  ).filter { it.third.isNotEmpty() }
    .map { (title, subtitle, list) ->
      SessionGroupJs(title, subtitle, list.map { SessionCardJs(it, t) }.toTypedArray())
    }
    .toTypedArray()
}

/** How many session cards stand in a row [width] wide. */
fun pickerColumns(width: Double): Int = pickerColumnsOf(width)

// Your account

/** The user's own account (`GET /api/account`). */
class AccountJs internal constructor(internal val a: AccountView) {
  val id: String = a.id
  val name: String = a.name
  val email: String? = a.email
  val pendingEmail: String? = a.pendingEmail
  /** `2w`, …, `never`. */
  val autoDelete: String = a.autoDelete.code
  val deletesAt: Double? = a.deletesAt?.toDouble()
  val administrator: Boolean = a.administrator
  val twoFactor: Boolean = a.twoFactor
  val recoveryCodesLeft: Int = a.recoveryCodesLeft
  val singleSignOn: String? = a.singleSignOn
  val singleSignOnAccount: String? = a.singleSignOnAccount
  val language: String? = a.language?.code
}

fun decodeAccount(json: String): AccountJs? = decodeOrNull(AccountView.serializer(), json)?.let(::AccountJs)

/** The line under the deletion's choice. */
fun deletionLine(t: TextsJs, a: AccountJs): String =
  deletionLineOf(t.texts, a.a.autoDelete, a.a.deletesAt) { t.date(it.toDouble()) }

/** The deletion's choices in *Your account*, by their codes. */
fun autoDeleteChoices(t: TextsJs): Array<OptionJs> =
  AutoDelete.entries.map { OptionJs(it.code, t.texts.account.autoDelete(it)) }.toTypedArray()

/** The deletion's choices at the sign-up, by their codes. */
fun signupDeleteChoices(t: TextsJs): Array<OptionJs> =
  AutoDelete.entries.map { OptionJs(it.code, t.texts.login.autoDelete(it)) }.toTypedArray()

/** The language's choices: automatic (empty value; the browser speaks [browser] now), then each language. */
fun languageChoices(t: TextsJs, browser: String): Array<OptionJs> = (
  listOf(OptionJs("", t.texts.account.automatic(Language.of(browser) ?: Language.DEFAULT))) +
    Language.entries.map { OptionJs(it.code, it.label) }
  ).toTypedArray()

/** Every language by its code and its name in itself (the login's chooser). */
fun languages(): Array<OptionJs> = Language.entries.map { OptionJs(it.code, it.label) }.toTypedArray()

/** The font's choices with [theme] (empty value: the theme's own). */
fun fontChoices(t: TextsJs, theme: String): Array<OptionJs> =
  fontChoicesOf(t.texts, Theme.of(theme) ?: Theme.DEFAULT).map { (value, label) -> OptionJs(value.orEmpty(), label) }
    .toTypedArray()

/** Where the font shows is offered: a font shows with [theme] for [font] (`null`: the theme's). */
fun fontScopeOffered(theme: String, font: String?): Boolean = fontScopeOfferedOf(Theme.of(theme) ?: Theme.DEFAULT, font)

/** A group of theme cards: its heading and its themes' codes. */
class ThemeGroupJs internal constructor(val title: String, val themes: Array<String>)

/** The theme cards by group, in their order. */
fun themeGroups(t: TextsJs): Array<ThemeGroupJs> = Theme.entries.groupBy { it.group }.map { (group, list) ->
  ThemeGroupJs(t.texts.account.themeGroup(group), list.map { it.code }.toTypedArray())
}.toTypedArray()

/** A theme's colours for its card (`#rrggbb`), light or [dark]: its page, panel, text and the six item colours. */
class SwatchJs internal constructor(theme: Theme, dark: Boolean) {
  private val c = palettes(theme).let { (light, darkOne) -> if (dark) darkOne else light }
  val background: String = cssColour(c.background)
  val panel: String = cssColour(c.panel)
  val border: String = cssColour(c.border)
  val text: String = cssColour(c.text)
  val muted: String = cssColour(c.muted)
  val brandStart: String = cssColour(c.brandStart)
  val brandEnd: String = cssColour(c.brandEnd)
  /** Progression, useful, trap, ok, warn, key. */
  val colors: Array<String> =
    listOf(c.progression, c.useful, c.trap, c.ok, c.warn, c.key).map(::cssColour).toTypedArray()
}

fun themeSwatch(theme: String, dark: Boolean): SwatchJs = SwatchJs(Theme.of(theme) ?: Theme.DEFAULT, dark)

/** What's wrong with the [name] typed (the account's is [current]); `null`: nothing, or unchanged. */
fun nameProblem(t: TextsJs, name: String, current: String): String? = nameProblemOf(t.texts, name, current)

fun nameReady(name: String, current: String): Boolean = nameReadyOf(name, current)

fun emailReady(email: String): Boolean = emailReadyOf(email)

/** A Randogeddon Bridge key (`GET /api/account/bridge-keys`). */
class BridgeKeyJs internal constructor(internal val k: BridgeKeyView) {
  val id: String = k.id

  /** When it was made, last used and until when it works. */
  fun line(t: TextsJs): String = t.texts.account.bridgeKey(
    t.date(k.createdAt.toDouble()), k.lastUsedAt?.let { t.date(it.toDouble()) }, t.date(k.expiresAt.toDouble()),
  )
}

fun decodeBridgeKeys(json: String): Array<BridgeKeyJs>? =
  decodeOrNull(ListSerializer(BridgeKeyView.serializer()), json)?.map(::BridgeKeyJs)?.toTypedArray()

/** A new two-factor secret: its QR code's [rows] of `0`/`1`, and the key to type in, in groups of four. */
class TotpSetupJs internal constructor(s: TotpSetup) {
  val rows: Array<String> = s.rows.toTypedArray()
  val secret: String = secretGroupsOf(s.secret)
}

fun decodeTotpSetup(json: String): TotpSetupJs? = decodeOrNull(TotpSetup.serializer(), json)?.let(::TotpSetupJs)

/** The recovery codes, shown only this once. */
fun decodeRecoveryCodes(json: String): Array<String>? =
  decodeOrNull(RecoveryCodeList.serializer(), json)?.codes?.toTypedArray()

/** The address a confirmation link confirmed (`POST /api/email/confirm`). */
fun decodeConfirmedEmail(json: String): String? = decodeOrNull(EmailRequest.serializer(), json)?.email

/** The browser's time zone ([browser]) to tell the account, which has [account]; `null`: nothing to tell. */
fun timeZoneToTell(browser: String?, account: String?): String? = timeZoneToTellOf(browser, account)

/** What this browser keeps that a logout forgets (besides the theme, the font and the language). */
fun forgottenSettings(): Array<String> = FORGOTTEN_SETTINGS.toTypedArray()

// The login

/** After the right password: the next step (`code` or `setup`) and the pending login for it. */
class LoginStepJs internal constructor(val next: String, val pending: String)

fun decodeLoginStep(json: String): LoginStepJs? =
  decodeOrNull(LoginStep.serializer(), json)?.let { LoginStepJs(it.next.name.lowercase(), it.pending) }

/** What the login offers: the provider's login (its name; `null`: none) and a forgotten password's way back. */
class LoginOptionsJs internal constructor(val singleSignOn: String?, val passwordReset: Boolean)

/** The login's options; anything else (a refusal, nothing): none of them. */
fun decodeLoginOptions(json: String): LoginOptionsJs =
  (decodeOrNull(LoginOptions.serializer(), json) ?: LoginOptions())
    .let { LoginOptionsJs(it.singleSignOn, it.passwordReset) }

/** An invitation's link: whether it works, its address, the name suggested; why not, in the server's words. */
class InvitationJs internal constructor(i: InvitationInfo) {
  val valid: Boolean = i.valid
  val email: String? = i.email
  val suggestedName: String? = i.suggestedName
  val problem: String? = i.problem
}

fun decodeInvitation(json: String): InvitationJs? = decodeOrNull(InvitationInfo.serializer(), json)?.let(::InvitationJs)

/** A forgotten password's account's address, partly hidden. */
fun decodeForgotHint(json: String): String? = decodeOrNull(ForgotHint.serializer(), json)?.address

/** The name of the account a reset link is for. */
fun decodeResetName(json: String): String? = decodeOrNull(ResetView.serializer(), json)?.name

/** The rules of the forms' fields: a new password's least length, a name's least and most, an address's most. */
fun passwordMinLength(): Int = PasswordRules.MIN_LENGTH
fun nameMinLength(): Int = UserNames.MIN_LENGTH
fun nameMaxLength(): Int = UserNames.MAX_LENGTH
fun accountMaxLength(): Int = ForgotRequest.MAX_LENGTH

// The requests' bodies

fun loginBody(username: String, password: String): String =
  encode(LoginRequest.serializer(), LoginRequest(username, password))
fun codeBody(code: String, pending: String?): String = encode(CodeRequest.serializer(), CodeRequest(code, pending))
fun pendingBody(pending: String): String = encode(PendingRequest.serializer(), PendingRequest(pending))
fun linkBody(token: String): String = encode(LinkLoginRequest.serializer(), LinkLoginRequest(token))
fun tokenBody(token: String): String = encode(TokenRequest.serializer(), TokenRequest(token))
fun signupBody(token: String, name: String, password: String, autoDelete: String): String =
  encode(SignupRequest.serializer(), SignupRequest(token, name, password, AutoDelete.of(autoDelete)))
fun passwordChangeBody(current: String, password: String): String =
  encode(PasswordChangeRequest.serializer(), PasswordChangeRequest(current, password))
fun forgotBody(account: String): String = encode(ForgotRequest.serializer(), ForgotRequest(account))
fun forgotSendBody(account: String, email: String): String =
  encode(ForgotSendRequest.serializer(), ForgotSendRequest(account, email))
fun resetBody(token: String, password: String): String =
  encode(ResetRequest.serializer(), ResetRequest(token, password))
fun nameBody(name: String): String = encode(NameRequest.serializer(), NameRequest(name))
fun emailBody(email: String): String = encode(EmailRequest.serializer(), EmailRequest(email))

/** The account's language; `null`: the browser's. */
fun languageBody(language: String?): String =
  encode(LanguageRequest.serializer(), LanguageRequest(Language.entries.firstOrNull { it.code == language }))

/** The account's theme and mode by their codes; `null`: the default theme, automatic. */
fun themeBody(theme: String?, mode: String?): String =
  encode(ThemeRequest.serializer(), ThemeRequest(Theme.of(theme), ThemeMode.of(mode)))

/** The account's font ([font]; `null`: the theme's) and where it shows. */
fun fontBody(font: String?, scope: String): String =
  encode(FontRequest.serializer(), FontRequest(font, FontScope.of(scope)))

fun autoDeleteBody(autoDelete: String): String =
  encode(AutoDeleteRequest.serializer(), AutoDeleteRequest(AutoDelete.of(autoDelete)))

fun timeZoneBody(zone: String): String = encode(TimeZoneRequest.serializer(), TimeZoneRequest(zone))

// The server's refusals

private fun apiError(body: String): ApiError? = decodeOrNull(ApiError.serializer(), body)

/**
 * A refusal as the app words it (the old web app's `call`): by its code in [t]'s language, else as the server worded
 * it; an answer without the server's JSON by its [status].
 */
fun errorText(t: TextsJs, status: Int, body: String): String = apiError(body)?.let { error ->
  error.code?.let { t.texts.problems.text(it, error.args) } ?: error.message
} ?: t.texts.common.failed(status)

/** A refusal's own words (as the login's forms show them: the server words them in the page's language). */
fun serverMessage(body: String): String? = apiError(body)?.message

/** A new password the server refused (too short, too simple, the name in it): its field takes the focus again. */
fun passwordRefused(body: String): Boolean = apiError(body)?.code?.name?.startsWith("PASSWORD_") == true

/**
 * The answer says the login ended (logged out elsewhere, at the provider, expired): a 401 of `/api` with
 * `NOT_LOGGED_IN`. Other 401s (a wrong password or code at the login) don't.
 */
fun loginEnded(status: Int, body: String): Boolean = status == 401 && apiError(body)?.code == Problem.NOT_LOGGED_IN
