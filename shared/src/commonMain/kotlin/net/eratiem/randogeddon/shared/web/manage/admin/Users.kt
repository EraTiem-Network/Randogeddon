package net.eratiem.randogeddon.shared.web.manage.admin

import net.eratiem.randogeddon.shared.AccountActionRequest
import net.eratiem.randogeddon.shared.AccountState
import net.eratiem.randogeddon.shared.AdminUser
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AppSettings
import net.eratiem.randogeddon.shared.AutoDelete
import net.eratiem.randogeddon.shared.EmailAddresses
import net.eratiem.randogeddon.shared.EmailRequest
import net.eratiem.randogeddon.shared.InviteRequest
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.RandogeddonVersion
import net.eratiem.randogeddon.shared.Refusal
import net.eratiem.randogeddon.shared.SessionLimitRequest
import net.eratiem.randogeddon.shared.TimeOut
import net.eratiem.randogeddon.shared.UserNames
import net.eratiem.randogeddon.shared.Versions
import net.eratiem.randogeddon.shared.i18n.Language
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.text
import net.eratiem.randogeddon.shared.web.pathSegment

/*
 * The Session-Management panel's Administrator sections, the users' card: an invitation, the settings for everyone,
 * the accounts as pills, an account's panel with its facts, its own limit, its time-out, suspension and deletion, and
 * the versions' card. Copied in 0.25.9 for the new web app from the old web app's manage/AdminUsers.kt, which keeps its
 * own copy until the old app goes. Colours are the palette's names (`accent`, `ok`, `warn`, `trap`).
 */

/** The accounts (`GET`), an invitation (`POST`). */
const val ADMIN_USERS_PATH = "/api/admin/users"

/** The settings for everyone (`GET`, `PUT`). */
const val ADMIN_SETTINGS_PATH = "/api/admin/settings"

/** What runs now (`GET`). */
const val ADMIN_VERSIONS_PATH = "/api/admin/versions"

/** The most sessions per user, and the other settings' ranges (each field's own). */
val SESSIONS_PER_USER_RANGE = 0..20
val GAME_SERVERS_RANGE = 1..100
val IDLE_MINUTES_RANGE = 0..1440
val WATCH_STREAMS_RANGE = 1..1000

/** Account [id]'s [rest] (`email`, `invite`, `session-limit`, `block`, `delete`). */
fun adminUserPath(id: String, rest: String): String = "$ADMIN_USERS_PATH/${id.pathSegment()}/$rest"

/** An invitation of [email] with a [suggestedName] for the sign-up page (none when empty). */
fun userInviteBody(email: String, suggestedName: String?): String = ApiJson.encodeToString(
  InviteRequest.serializer(), InviteRequest(email.trim(), suggestedName?.trim()?.takeIf { it.isNotEmpty() }),
)

/** Another address for an invited one. */
fun userEmailBody(email: String): String = ApiJson.encodeToString(EmailRequest.serializer(), EmailRequest(email.trim()))

/** An account's own limit of running sessions; `null`: the default again. */
fun sessionLimitBody(limit: Int?): String =
  ApiJson.encodeToString(SessionLimitRequest.serializer(), SessionLimitRequest(limit))

/** A time-out for [timeOut] (`null`: a suspension), or a deletion, with its [reason] (none when empty). */
fun accountActionBody(timeOut: TimeOut?, reason: String): String = ApiJson.encodeToString(
  AccountActionRequest.serializer(), AccountActionRequest(timeOut, reason.trim().ifEmpty { null }),
)

fun settingsBody(settings: AppSettings): String = ApiJson.encodeToString(AppSettings.serializer(), settings)

/** A time-out's code as the API has it (`1h`, `1d`, …). */
val TimeOut.code: String get() = ApiJson.encodeToString(TimeOut.serializer(), this).trim('"')

/** A time-out by its [code]; an unknown one is a day (the form's default). */
fun timeOutOf(code: String): TimeOut = TimeOut.entries.firstOrNull { it.code == code } ?: TimeOut.DAY

/** The name an account goes by: its name, or an invited one's address. */
fun userLabel(user: AdminUser): String = user.name ?: user.email.orEmpty()

/** The users' card's subtitle: how many signed up, how many are invited. */
fun usersSubtitle(t: Texts, users: List<AdminUser>): String {
  val invited = users.count { it.state == AccountState.INVITED }
  return t.users.subtitle(users.size - invited, invited)
}

/** An invitation as typed: why the suggested name won't do (worded; `null`: it will), whether it can be sent. */
data class InviteForm(val nameProblem: String?, val ready: Boolean)

fun inviteForm(t: Texts, email: String, name: String, busy: Boolean): InviteForm {
  val nameProblem = name.trim().takeIf { it.isNotEmpty() }?.let(UserNames::problem)?.let { t.problems.text(it) }
  return InviteForm(nameProblem, EmailAddresses.valid(EmailAddresses.normalize(email)) && nameProblem == null && !busy)
}

/** Another [address] for an invited account whose address is [current] can be sent. */
fun addressReady(address: String, current: String?, busy: Boolean): Boolean =
  EmailAddresses.valid(EmailAddresses.normalize(address)) && address.trim() != current && !busy

/** A pill: its words and its colour (the palette's name). */
data class NamedPill(val text: String, val color: String)

/** What an account is, as pills: invited, an Administrator, timed out or suspended. */
fun userPills(t: Texts, user: AdminUser): List<NamedPill> = listOfNotNull(
  NamedPill(t.users.invitedPill, "accent").takeIf { user.state == AccountState.INVITED },
  NamedPill(t.users.administrator, "ok").takeIf { user.administrator },
  user.block?.let {
    if (it.until != null) NamedPill(t.users.timedOutPill, "warn") else NamedPill(t.users.suspendedPill, "trap")
  },
)

/**
 * One line of an account's panel: its label (empty: one that goes on the line before) and its value; [copy]: its
 * ID.
 */
data class UserFact(val label: String, val value: String, val copy: Boolean = false)

/**
 * Everything about [user], each with its label (*n/a* for what it doesn't have), as its panel lists it. [default]: the
 * sessions per user for everyone (`null`: not loaded); [now] and [date] (an epoch's words) for its times.
 */
fun userFacts(t: Texts, user: AdminUser, default: Int?, now: Long, date: (Long) -> String): List<UserFact> {
  val u = t.users
  val none = u.notAvailable
  val invited = user.state == AccountState.INVITED
  // An Administrator with single sign-on has no other way in (their password is one nobody knows)
  val sso = u.ssoLogin(user.provider).takeIf { user.singleSignOn }
  val logins =
    if (sso != null && user.administrator) listOf(sso) else listOfNotNull(u.passwordLogin.takeIf { user.password }, sso)
  val deletion = user.deletesAt?.let { u.deletedOn(date(it)) }
    ?: user.autoDelete.takeIf { it != AutoDelete.NEVER && !invited }?.let { u.autoDeletion(t.account.autoDelete(it)) }
  // An address from the provider: whether it is verified there
  val verified = user.emailVerified?.let { v -> user.provider?.let { " (${u.emailVerifiedBy(it, v)})" } }.orEmpty()
  val block = user.block
  return listOfNotNull(
    UserFact(u.nameLabel, user.name ?: none),
    UserFact(u.emailLabel, user.email?.let { it + verified } ?: none),
    UserFact(u.idLabel, user.id, copy = true),
    UserFact(u.stateLabel, if (invited) u.invitedPill else u.active),
    UserFact(u.groupLabel, if (user.administrator) u.administrator else u.userGroup),
    UserFact(u.loginLabel, logins.joinToString(" + ").ifEmpty { none }),
    UserFact(u.twoFactorLabel, if (invited) none else if (user.twoFactor) u.on else u.off),
    UserFact(u.languageLabel, if (invited) none else Language.of(user.language)?.label ?: u.browserLanguage),
    UserFact(u.madeLabel, if (user.createdAt > 0) date(user.createdAt) else none),
    UserFact(
      u.invitationLabel,
      user.invitationExpiresAt?.let { if (it < now) u.linkExpired else u.linkWorksUntil(date(it)) } ?: none,
    ),
    UserFact(u.deletionLabel, deletion ?: none),
    // Their running sessions against their limit (their own number, or the default)
    UserFact(
      u.ownSessionsLabel,
      when {
        user.administrator -> u.noLimit
        invited -> none
        else -> (user.sessionLimit ?: default)?.let { limit ->
          u.sessionsOf(user.sessionsRunning, limit) + if (user.sessionLimit == null) " ${u.theDefault}" else ""
        } ?: none
      },
    ),
    UserFact(
      u.accessLabel,
      when {
        invited -> none
        block == null -> u.mayLogIn
        else -> listOfNotNull(
          block.until?.let { u.timedOutUntil(date(it)) } ?: u.suspended,
          block.by?.let { u.keptOutBy(it) },
        ).joinToString(" ")
      },
    ),
    block?.reason?.let { UserFact("", u.keptOutFor(it)) },
  )
}

/**
 * An account's own limit as typed ([text]): the number, whether it can be saved (another than its [current] one),
 * and why not (worded).
 */
data class LimitForm(val value: Int?, val ready: Boolean, val problem: String?)

fun ownLimitForm(t: Texts, text: String, current: Int?, busy: Boolean): LimitForm {
  val value = text.trim().toIntOrNull()?.takeIf { it in SESSIONS_PER_USER_RANGE }
  return LimitForm(
    value,
    value != null && value != current && !busy,
    t.users.zeroToTwenty.takeIf { value == null && text.isNotBlank() },
  )
}

/** The settings' four fields as they show [settings] (no limit: empty). */
data class SettingsFields(val perUser: String, val servers: String, val idle: String, val watch: String)

fun settingsFields(settings: AppSettings): SettingsFields = SettingsFields(
  settings.sessionsPerUser.toString(),
  settings.gameServers.takeIf { it > 0 }?.toString().orEmpty(),
  settings.idleMinutes.toString(),
  settings.watchStreams.takeIf { it > 0 }?.toString().orEmpty(),
)

/** The settings as typed: the settings to save (`null`: a field won't do), and why not, a line each. */
data class SettingsForm(val settings: AppSettings?, val problems: List<String>)

fun settingsForm(t: Texts, fields: SettingsFields): SettingsForm {
  val value = fields.perUser.trim().toIntOrNull()?.takeIf { it in SESSIONS_PER_USER_RANGE }
  // Empty: no limit (0)
  val servers =
    if (fields.servers.isBlank()) 0 else fields.servers.trim().toIntOrNull()?.takeIf { it in GAME_SERVERS_RANGE }
  val idle = fields.idle.trim().toIntOrNull()?.takeIf { it in IDLE_MINUTES_RANGE }
  val watch = if (fields.watch.isBlank()) 0 else fields.watch.trim().toIntOrNull()?.takeIf { it in WATCH_STREAMS_RANGE }
  val settings =
    if (value != null && servers != null && idle != null && watch != null) AppSettings(value, servers, idle, watch)
    else null
  return SettingsForm(
    settings,
    listOfNotNull(
      t.users.zeroToTwenty.takeIf { value == null && fields.perUser.isNotBlank() },
      t.users.oneToHundred.takeIf { servers == null },
      t.users.zeroToDay.takeIf { idle == null && fields.idle.isNotBlank() },
      t.users.oneToThousand.takeIf { watch == null },
    ),
  )
}

/** Why a [reason] won't do (too long, worded); `null`: it will. */
fun reasonProblem(t: Texts, reason: String): String? =
  if (reason.trim().length > AccountActionRequest.MAX_REASON) {
    t.problems.text(Refusal.of(Problem.REASON_TOO_LONG, "max" to AccountActionRequest.MAX_REASON))
  } else null

/** The versions' card: each line's label and value (`…` while not loaded; [versions] `null`: not yet). */
fun versionLines(t: Texts, versions: Versions?): List<Pair<String, String>> {
  val u = t.users
  return listOf(
    u.trackerVersion to (versions?.tracker ?: "…"),
    u.gatewayVersion to (versions?.let { it.gateway ?: u.notReachable } ?: "…"),
    u.pageVersion to RandogeddonVersion.VERSION,
    u.releasesLabel to (versions?.releases?.joinToString(", ")?.ifEmpty { u.notReachable } ?: "…"),
  )
}
