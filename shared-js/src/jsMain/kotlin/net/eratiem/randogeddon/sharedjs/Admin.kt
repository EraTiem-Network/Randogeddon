@file:JsExport

package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import net.eratiem.randogeddon.shared.AccountState
import net.eratiem.randogeddon.shared.AdminUser
import net.eratiem.randogeddon.shared.ApiError
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AppSettings
import net.eratiem.randogeddon.shared.ApworldFile
import net.eratiem.randogeddon.shared.ApworldResult
import net.eratiem.randogeddon.shared.ApworldResults
import net.eratiem.randogeddon.shared.ArchipelagoInfo
import net.eratiem.randogeddon.shared.GAME_ICON_EDGE
import net.eratiem.randogeddon.shared.GAME_NAME_MAX
import net.eratiem.randogeddon.shared.GameIconAdminList
import net.eratiem.randogeddon.shared.GameIconIndex
import net.eratiem.randogeddon.shared.GameIconResult
import net.eratiem.randogeddon.shared.TimeOut
import net.eratiem.randogeddon.shared.TrackerPackInfo
import net.eratiem.randogeddon.shared.TrackerPackList
import net.eratiem.randogeddon.shared.TrackerPackResult
import net.eratiem.randogeddon.shared.UploadedYaml
import net.eratiem.randogeddon.shared.Versions
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.web.compactSize as compactSizeOf
import net.eratiem.randogeddon.shared.web.manage.admin.ADMIN_APWORLDS_PATH
import net.eratiem.randogeddon.shared.web.manage.admin.ADMIN_APWORLDS_REMOVE_PATH
import net.eratiem.randogeddon.shared.web.manage.admin.ADMIN_APWORLDS_TRY_PATH
import net.eratiem.randogeddon.shared.web.manage.admin.ADMIN_GAME_ICONS_PATH
import net.eratiem.randogeddon.shared.web.manage.admin.ADMIN_GAME_ICONS_REMOVE_PATH
import net.eratiem.randogeddon.shared.web.manage.admin.ADMIN_SETTINGS_PATH
import net.eratiem.randogeddon.shared.web.manage.admin.ADMIN_TRACKER_PACKS_PATH
import net.eratiem.randogeddon.shared.web.manage.admin.ADMIN_USERS_PATH
import net.eratiem.randogeddon.shared.web.manage.admin.ADMIN_VERSIONS_PATH
import net.eratiem.randogeddon.shared.web.manage.admin.APWORLD_PICK_BYTES
import net.eratiem.randogeddon.shared.web.manage.admin.GAME_ICON_PICK_BYTES
import net.eratiem.randogeddon.shared.web.manage.admin.GAME_SERVERS_RANGE
import net.eratiem.randogeddon.shared.web.manage.admin.IDLE_MINUTES_RANGE
import net.eratiem.randogeddon.shared.web.manage.admin.PackCard
import net.eratiem.randogeddon.shared.web.manage.admin.PackLine
import net.eratiem.randogeddon.shared.web.manage.admin.ReleaseView
import net.eratiem.randogeddon.shared.web.manage.admin.SESSIONS_PER_USER_RANGE
import net.eratiem.randogeddon.shared.web.manage.admin.SettingsFields
import net.eratiem.randogeddon.shared.web.manage.admin.TRACKER_PACK_PICK_BYTES
import net.eratiem.randogeddon.shared.web.manage.admin.UPLOAD_CLEAR_MS
import net.eratiem.randogeddon.shared.web.manage.admin.UploadState
import net.eratiem.randogeddon.shared.web.manage.admin.WATCH_STREAMS_RANGE
import net.eratiem.randogeddon.shared.web.manage.admin.accountActionBody as accountActionBodyOf
import net.eratiem.randogeddon.shared.web.manage.admin.addressReady as addressReadyOf
import net.eratiem.randogeddon.shared.web.manage.admin.adminUserPath as adminUserPathOf
import net.eratiem.randogeddon.shared.web.manage.admin.apworldConflictLines
import net.eratiem.randogeddon.shared.web.manage.admin.apworldLine
import net.eratiem.randogeddon.shared.web.manage.admin.apworldParts as apworldPartsOf
import net.eratiem.randogeddon.shared.web.manage.admin.apworldRemovalBody as apworldRemovalBodyOf
import net.eratiem.randogeddon.shared.web.manage.admin.apworldTryBody as apworldTryBodyOf
import net.eratiem.randogeddon.shared.web.manage.admin.apworldUploadBody as apworldUploadBodyOf
import net.eratiem.randogeddon.shared.web.manage.admin.code
import net.eratiem.randogeddon.shared.web.manage.admin.gameIconOutcome as gameIconOutcomeOf
import net.eratiem.randogeddon.shared.web.manage.admin.gameIconRemovalBody as gameIconRemovalBodyOf
import net.eratiem.randogeddon.shared.web.manage.admin.gameIconSized
import net.eratiem.randogeddon.shared.web.manage.admin.gameIconUploadBody as gameIconUploadBodyOf
import net.eratiem.randogeddon.shared.web.manage.admin.inviteForm as inviteFormOf
import net.eratiem.randogeddon.shared.web.manage.admin.ownLimitForm as ownLimitFormOf
import net.eratiem.randogeddon.shared.web.manage.admin.packCard
import net.eratiem.randogeddon.shared.web.manage.admin.packGameSetting
import net.eratiem.randogeddon.shared.web.manage.admin.packName
import net.eratiem.randogeddon.shared.web.manage.admin.packUseSetting
import net.eratiem.randogeddon.shared.web.manage.admin.packVariantSetting
import net.eratiem.randogeddon.shared.web.manage.admin.pickProblemText
import net.eratiem.randogeddon.shared.web.manage.admin.reasonProblem as reasonProblemOf
import net.eratiem.randogeddon.shared.web.manage.admin.releaseView as releaseViewOf
import net.eratiem.randogeddon.shared.web.manage.admin.sessionLimitBody as sessionLimitBodyOf
import net.eratiem.randogeddon.shared.web.manage.admin.settingsBody
import net.eratiem.randogeddon.shared.web.manage.admin.settingsFields
import net.eratiem.randogeddon.shared.web.manage.admin.settingsForm as settingsFormOf
import net.eratiem.randogeddon.shared.web.manage.admin.timeOutOf
import net.eratiem.randogeddon.shared.web.manage.admin.trackerPackEnded
import net.eratiem.randogeddon.shared.web.manage.admin.trackerPackPath as trackerPackPathOf
import net.eratiem.randogeddon.shared.web.manage.admin.trackerPackSettingBody
import net.eratiem.randogeddon.shared.web.manage.admin.trackerPackUploadBody as trackerPackUploadBodyOf
import net.eratiem.randogeddon.shared.web.manage.admin.uploadPillColor
import net.eratiem.randogeddon.shared.web.manage.admin.uploadPillTip
import net.eratiem.randogeddon.shared.web.manage.admin.userFacts
import net.eratiem.randogeddon.shared.web.manage.admin.userInviteBody as userInviteBodyOf
import net.eratiem.randogeddon.shared.web.manage.admin.userEmailBody as userEmailBodyOf
import net.eratiem.randogeddon.shared.web.manage.admin.userLabel
import net.eratiem.randogeddon.shared.web.manage.admin.userPills
import net.eratiem.randogeddon.shared.web.manage.admin.usersSubtitle as usersSubtitleOf
import net.eratiem.randogeddon.shared.web.manage.admin.versionLines as versionLinesOf
import net.eratiem.randogeddon.shared.web.manage.admin.withDetail

/*
 * The Session-Management panel's Administrator sections (0.25.9; the old app's manage/AdminUsers.kt,
 * AdminApworlds.kt, AdminGameIcons.kt, AdminTrackerPacks.kt and Admin.kt's *General*): the answers of `api/admin/…`
 * decoded by ApiJson, the requests' bodies encoded by it, what each card shows and checks worked out by shared's
 * web/manage/admin/. Paths are the origin's (`/api/admin/…`), colours CSS, times epoch milliseconds as numbers, a
 * time-out by its code (`1d`), an upload's state by its name (`CHECKING`), a release's games by `all`, `bundled` or
 * `custom`.
 */

private fun <T> decodeAdmin(serializer: KSerializer<T>, json: String): T? =
  runCatching { ApiJson.decodeFromString(serializer, json) }.getOrNull()

private fun adminCss(name: String): String = "var(${cssVariable(name)})"

/** The sections' routes, the pickers' limits (bytes), how long a clean upload's pills stay, the fields' ranges. */
class AdminLimitsJs internal constructor() {
  val usersPath: String = ADMIN_USERS_PATH
  val settingsPath: String = ADMIN_SETTINGS_PATH
  val versionsPath: String = ADMIN_VERSIONS_PATH
  val apworldsPath: String = ADMIN_APWORLDS_PATH
  val apworldsTryPath: String = ADMIN_APWORLDS_TRY_PATH
  val apworldsRemovePath: String = ADMIN_APWORLDS_REMOVE_PATH
  val gameIconsPath: String = ADMIN_GAME_ICONS_PATH
  val gameIconsRemovePath: String = ADMIN_GAME_ICONS_REMOVE_PATH
  val trackerPacksPath: String = ADMIN_TRACKER_PACKS_PATH
  val apworldBytes: Double = APWORLD_PICK_BYTES.toDouble()
  val trackerPackBytes: Double = TRACKER_PACK_PICK_BYTES.toDouble()
  val gameIconBytes: Double = GAME_ICON_PICK_BYTES.toDouble()
  val clearMs: Int = UPLOAD_CLEAR_MS
  val gameNameMax: Int = GAME_NAME_MAX
  val gameIconEdge: Int = GAME_ICON_EDGE
  val sessionsPerUserMin: Int = SESSIONS_PER_USER_RANGE.first
  val sessionsPerUserMax: Int = SESSIONS_PER_USER_RANGE.last
  val gameServersMin: Int = GAME_SERVERS_RANGE.first
  val gameServersMax: Int = GAME_SERVERS_RANGE.last
  val idleMinutesMin: Int = IDLE_MINUTES_RANGE.first
  val idleMinutesMax: Int = IDLE_MINUTES_RANGE.last
  val watchStreamsMin: Int = WATCH_STREAMS_RANGE.first
  val watchStreamsMax: Int = WATCH_STREAMS_RANGE.last
}

fun adminLimits(): AdminLimitsJs = AdminLimitsJs()

/** A pill: its words and its colour (CSS). */
class AdminPillJs internal constructor(val text: String, val color: String)

/** What a request said: [ok] (taken) or not, in [text]. */
class AdminOutcomeJs internal constructor(val ok: Boolean, val text: String)

/** A line of label and value; [copy]: the value can be copied (an ID). */
class AdminFactJs internal constructor(val label: String, val value: String, val copy: Boolean)

/** The detail of a refusal (what another program said), shown under its words; `null`: none. */
fun adminErrorDetail(body: String): String? = decodeAdmin(ApiError.serializer(), body)?.detail

/** [message] with [detail] below it (none when blank). */
fun adminWithDetail(message: String, detail: String?): String = withDetail(message, detail)

/** Why a picked file was left out unread ([problem] `too-large` or `unreadable`); [limit] the picker's, in bytes. */
fun adminPickProblem(t: TextsJs, file: String, problem: String, limit: Double): String =
  pickProblemText(t.texts, file, problem, limit.toLong())

// The users

/** Account [id]'s [rest] (`email`, `invite`, `session-limit`, `block`, `delete`). */
fun adminUserPath(id: String, rest: String): String = adminUserPathOf(id, rest)

/** An account as the users' card lists it (`GET /api/admin/users`). */
class AdminUserJs internal constructor(internal val u: AdminUser) {
  val id: String = u.id
  /** Its name, or an invited one's address. */
  val label: String = userLabel(u)
  val name: String? = u.name
  val email: String? = u.email
  val invited: Boolean = u.state == AccountState.INVITED
  val administrator: Boolean = u.administrator
  val blocked: Boolean = u.block != null
  val sessionLimit: Int? = u.sessionLimit
  /** The sessions it plays in, by ID. */
  val sessions: Array<String> = u.sessions.toTypedArray()
  /** Its avatar's initial and hue (CSS). */
  val initial: String = userLabel(u).take(1).uppercase()
  val hue: String = hue(userLabel(u))

  fun pills(t: TextsJs): Array<AdminPillJs> =
    userPills(t.texts, u).map { AdminPillJs(it.text, adminCss(it.color)) }.toTypedArray()

  /** Everything about it with its labels; [default]: the sessions per user (`null`: not loaded). */
  fun facts(t: TextsJs, default: Int?, now: Double): Array<AdminFactJs> =
    userFacts(t.texts, u, default, now.toLong()) { t.date(it.toDouble()) }
      .map { AdminFactJs(it.label, it.value, it.copy) }.toTypedArray()
}

fun decodeAdminUsers(json: String): Array<AdminUserJs>? =
  decodeAdmin(ListSerializer(AdminUser.serializer()), json)?.map(::AdminUserJs)?.toTypedArray()

fun decodeAdminUser(json: String): AdminUserJs? = decodeAdmin(AdminUser.serializer(), json)?.let(::AdminUserJs)

fun usersSubtitle(t: TextsJs, users: Array<AdminUserJs>): String = usersSubtitleOf(t.texts, users.map { it.u })

/** An invitation as typed: why the suggested name won't do (`null`: it will), whether it can be sent. */
class InviteFormJs internal constructor(val nameProblem: String?, val ready: Boolean)

fun inviteForm(t: TextsJs, email: String, name: String, busy: Boolean): InviteFormJs =
  inviteFormOf(t.texts, email, name, busy).let { InviteFormJs(it.nameProblem, it.ready) }

fun userInviteBody(email: String, suggestedName: String): String = userInviteBodyOf(email, suggestedName)

fun userEmailBody(email: String): String = userEmailBodyOf(email)

fun addressReady(address: String, current: String?, busy: Boolean): Boolean = addressReadyOf(address, current, busy)

fun sessionLimitBody(limit: Int?): String = sessionLimitBodyOf(limit)

/** A time-out by its code (`null`: a suspension), or a deletion, with its reason. */
fun accountActionBody(timeOut: String?, reason: String): String = accountActionBodyOf(timeOut?.let(::timeOutOf), reason)

/** The time-outs to choose from, by their codes, with their words. */
fun timeOutChoices(t: TextsJs): Array<OptionJs> =
  TimeOut.entries.map { OptionJs(it.code, t.texts.users.timeOut(it)) }.toTypedArray()

/** The time-out chosen at first. */
fun defaultTimeOut(): String = TimeOut.DAY.code

/** An account's own limit as typed: the number (`null`: none), whether it can be saved, why not. */
class LimitFormJs internal constructor(val value: Int?, val ready: Boolean, val problem: String?)

fun ownLimitForm(t: TextsJs, text: String, current: Int?, busy: Boolean): LimitFormJs =
  ownLimitFormOf(t.texts, text, current, busy).let { LimitFormJs(it.value, it.ready, it.problem) }

fun reasonProblem(t: TextsJs, reason: String): String? = reasonProblemOf(t.texts, reason)

/** The settings for everyone (`GET /api/admin/settings`), as their fields show them. */
class AppSettingsJs internal constructor(internal val s: AppSettings) {
  val sessionsPerUser: Int = s.sessionsPerUser
  private val fields = settingsFields(s)
  val perUser: String = fields.perUser
  val servers: String = fields.servers
  val idle: String = fields.idle
  val watch: String = fields.watch
}

fun decodeAppSettings(json: String): AppSettingsJs? = decodeAdmin(AppSettings.serializer(), json)?.let(::AppSettingsJs)

/**
 * The settings as typed: the [settings] to save (`null`: a field won't do) and their [body], whether they can be
 * saved (other than [saved]), why not (a line each).
 */
class SettingsFormJs internal constructor(
  val settings: AppSettingsJs?,
  val ready: Boolean,
  val problems: Array<String>,
) {
  val body: String? = settings?.let { settingsBody(it.s) }
}

fun settingsForm(
  t: TextsJs,
  saved: AppSettingsJs?,
  perUser: String,
  servers: String,
  idle: String,
  watch: String,
  busy: Boolean,
): SettingsFormJs {
  val form = settingsFormOf(t.texts, SettingsFields(perUser, servers, idle, watch))
  val settings = form.settings
  return SettingsFormJs(
    settings?.let(::AppSettingsJs), settings != null && settings != saved?.s && !busy, form.problems.toTypedArray(),
  )
}

/** What runs now (`GET /api/admin/versions`). */
class VersionsJs internal constructor(internal val v: Versions)

fun decodeVersions(json: String): VersionsJs? = decodeAdmin(Versions.serializer(), json)?.let(::VersionsJs)

/** The versions' card's lines (`…` until [versions] are had). */
fun versionLines(t: TextsJs, versions: VersionsJs?): Array<AdminFactJs> =
  versionLinesOf(t.texts, versions?.v).map { (label, value) -> AdminFactJs(label, value, false) }.toTypedArray()

// The APWorlds

/** `GET /api/admin/apworlds`: the gateway's releases and their libraries. */
class ArchipelagoInfoJs internal constructor(internal val i: ArchipelagoInfo) {
  /** It has no release at all. */
  val empty: Boolean = i.releases.isEmpty()
}

fun decodeArchipelagoInfo(json: String): ArchipelagoInfoJs? =
  decodeAdmin(ArchipelagoInfo.serializer(), json)?.let(::ArchipelagoInfoJs)

/** A release's pill: its version, whether it is the one shown. */
class ReleasePillJs internal constructor(val version: String, val on: Boolean)

/** A game or an APWorld as its chip; see shared's `ApworldChip`. [file]: the APWorld's name (`null`: bundled). */
class ApworldChipJs internal constructor(
  val title: String,
  val file: String?,
  val color: String,
  val version: String?,
  val tip: String?,
  val uploaded: Boolean,
) {
  /** Its key in the list: the file, else the bundled game. */
  val key: String = file ?: "bundled:$title"
}

/** Another release's uploaded file to try with the one shown: its line, and the try's body. */
class OtherApworldJs internal constructor(internal val f: ApworldFile, val line: String) {
  val file: String = f.file

  fun tryBody(release: String): String = apworldTryBodyOf(release, f)
}

/** The release shown and its games; see shared's `ReleaseView`. */
class ReleaseViewJs internal constructor(v: ReleaseView) {
  val version: String = v.release.version
  val error: String? = v.release.error
  val pills: Array<ReleasePillJs> = v.pills.map { ReleasePillJs(it.version, it.on) }.toTypedArray()
  val heading: String = v.heading
  val chips: Array<ApworldChipJs> = v.chips.map {
    ApworldChipJs(it.title, it.file?.file, adminCss(it.color), it.version, it.tip, it.uploaded)
  }.toTypedArray()
  val noneYet: Boolean = v.noneYet
  val uploaded: Array<String> = v.uploaded.toTypedArray()
  val failed: Array<String> = v.failed.toTypedArray()
  val others: Array<OtherApworldJs> = v.others.map { OtherApworldJs(it.file, it.line) }.toTypedArray()
}

/** The release [shown] (its version; else the newest), its games narrowed to [source] and [filter]; `null`: none. */
fun releaseView(t: TextsJs, info: ArchipelagoInfoJs, shown: String?, filter: String, source: String): ReleaseViewJs? =
  releaseViewOf(
    t.texts, info.i, shown, filter,
    when (source) {
      "bundled" -> true
      "custom" -> false
      else -> null
    },
  )?.let(::ReleaseViewJs)

/** The picked files by the lengths of their base64 [sizes], in as few requests as the size allows: their indexes. */
fun apworldParts(sizes: Array<Int>): Array<Array<Int>> =
  apworldPartsOf(sizes.toList()).map { it.toTypedArray() }.toTypedArray()

/** The files [names] with their base64 [contents] for [release]'s library; [replace]: what they'd replace goes. */
fun apworldUploadBody(release: String, names: Array<String>, contents: Array<String>, replace: Boolean): String =
  apworldUploadBodyOf(release, names.zip(contents).map { (name, content) -> UploadedYaml(name, content) }, replace)

fun apworldRemovalBody(release: String, names: Array<String>): String = apworldRemovalBodyOf(release, names.toList())

/** What an upload or a try did with one file: added or not ([line]), or that it would replace something. */
class ApworldResultJs internal constructor(r: ApworldResult, t: Texts) {
  val file: String = r.file
  /** It would replace something, and wasn't added: the question's lines. */
  val conflict: Boolean = r.conflict != null
  val conflictLines: Array<String> = apworldConflictLines(t, r).toTypedArray()
  private val outcome = apworldLine(t, r)
  val ok: Boolean = outcome.first
  val line: String = outcome.second
}

/** `POST /api/admin/apworlds`'s answer, one result per file, in their order. */
fun decodeApworldResults(t: TextsJs, json: String): Array<ApworldResultJs>? =
  decodeAdmin(ApworldResults.serializer(), json)?.results?.map { ApworldResultJs(it, t.texts) }?.toTypedArray()

/** `POST /api/admin/apworlds/try`'s answer. */
fun decodeApworldResult(t: TextsJs, json: String): ApworldResultJs? =
  decodeAdmin(ApworldResult.serializer(), json)?.let { ApworldResultJs(it, t.texts) }

/** An upload's pill in [state] (its name, `CHECKING`): its colour (CSS), and its tip unless it has [detail]. */
fun adminUploadPillColor(state: String): String = adminCss(uploadPillColor(UploadState.valueOf(state)))

fun adminUploadPillTip(t: TextsJs, state: String, detail: String?): String =
  uploadPillTip(t.texts, UploadState.valueOf(state), detail)

// The game icons

/** A game's icon, or a game without one: its name, its chip's initials and hue (CSS), its size's words. */
class GameIconRowJs internal constructor(val game: String, val sized: String?) {
  val initials: String = initials(game)
  val hue: String = hue(game)
}

/** `GET /api/admin/gameicons`: every icon, the sessions' games without one, why the gateway couldn't be asked. */
class GameIconListJs internal constructor(l: GameIconAdminList, t: Texts) {
  val icons: Array<GameIconRowJs> = l.icons.map { GameIconRowJs(it.game, gameIconSized(t, it)) }.toTypedArray()
  val missing: Array<GameIconRowJs> = l.missing.map { GameIconRowJs(it, null) }.toTypedArray()
  val problem: String? = l.problem
}

fun decodeGameIconList(t: TextsJs, json: String): GameIconListJs? =
  decodeAdmin(GameIconAdminList.serializer(), json)?.let { GameIconListJs(it, t.texts) }

/** What an upload of [game]'s icon answered ([json]); `null`: not its answer. */
fun gameIconOutcome(t: TextsJs, game: String, json: String): AdminOutcomeJs? =
  decodeAdmin(GameIconResult.serializer(), json)?.let { gameIconOutcomeOf(t.texts, game, it) }
    ?.let { (ok, text) -> AdminOutcomeJs(ok, text) }

/** A removal's answer is the icons that are left. */
fun gameIconRemoved(json: String): Boolean = decodeAdmin(GameIconIndex.serializer(), json) != null

fun gameIconUploadBody(game: String, base64: String): String = gameIconUploadBodyOf(game, base64)

fun gameIconRemovalBody(game: String): String = gameIconRemovalBodyOf(game)

/** The size a picture of [width] by [height] pixels is compacted to before its upload: `[width, height]`. */
fun compactSize(width: Int, height: Int): Array<Int> = compactSizeOf(width, height).let { arrayOf(it.first, it.second) }

// The tracker packs

/** A tracker pack of the list; its card, and what each of its choices sends (`null`: nothing changes). */
class TrackerPackJs internal constructor(internal val p: TrackerPackInfo) {
  val id: String = p.id
  val inUse: Boolean = p.inUse
  val variant: String = p.variant

  fun name(t: TextsJs): String = packName(t.texts, p)
  fun card(t: TextsJs, games: Array<String>, release: String?): PackCardJs =
    PackCardJs(packCard(t.texts, p, games.toList(), release))
  fun gameBody(chosen: String): String? = packGameSetting(p, chosen)?.let(::trackerPackSettingBody)
  fun variantBody(chosen: String): String? = packVariantSetting(p, chosen)?.let(::trackerPackSettingBody)
  fun useBody(on: Boolean): String = trackerPackSettingBody(packUseSetting(p, on))
}

/** A line of a pack's card; see shared's `PackLine`. [color] as CSS. */
class PackLineJs internal constructor(l: PackLine) {
  val text: String = l.text
  val color: String = adminCss(l.color)
  val strong: Boolean = l.strong
  val tip: String? = l.tip
}

/** A pack's card; see shared's `PackCard`. [game] `""`: none; [games] and [variants] as a dropdown's choices. */
class PackCardJs internal constructor(c: PackCard) {
  val name: String = c.name
  val size: String = c.size
  val game: String = c.game.orEmpty()
  val games: Array<OptionJs> = c.games.map { (value, label) -> OptionJs(value, label) }.toTypedArray()
  val gameTip: String? = c.gameTip
  val suggestedTip: String? = c.suggestedTip
  val variants: Array<OptionJs> = c.variants.map { (value, label) -> OptionJs(value, label) }.toTypedArray()
  val inUseEnabled: Boolean = c.inUseEnabled
  val warning: String? = c.warning
  val lines: Array<PackLineJs> = c.lines.map(::PackLineJs).toTypedArray()
  val deleteQuestion: String = c.deleteQuestion
}

/** `GET /api/admin/trackerpacks` (and a change's answer): the packs, the games they can be for, of [release]. */
class TrackerPackListJs internal constructor(l: TrackerPackList) {
  val packs: Array<TrackerPackJs> = l.packs.map(::TrackerPackJs).toTypedArray()
  val games: Array<String> = l.games.toTypedArray()
  val release: String? = l.release
  val problem: String? = l.problem
}

fun decodeTrackerPackList(json: String): TrackerPackListJs? =
  decodeAdmin(TrackerPackList.serializer(), json)?.let(::TrackerPackListJs)

/** What an upload did: [conflict] the pack of its ID that is there (not replaced), else how it [ended]. */
class TrackerPackResultJs internal constructor(r: TrackerPackResult, t: Texts) {
  val file: String = r.file
  val conflict: TrackerPackJs? = r.conflict?.let(::TrackerPackJs)
  val ended: AdminOutcomeJs = trackerPackEnded(t, r).let { (ok, text) -> AdminOutcomeJs(ok, text) }
}

fun decodeTrackerPackResult(t: TextsJs, json: String): TrackerPackResultJs? =
  decodeAdmin(TrackerPackResult.serializer(), json)?.let { TrackerPackResultJs(it, t.texts) }

fun trackerPackUploadBody(fileName: String, base64: String, replace: Boolean): String =
  trackerPackUploadBodyOf(fileName, base64, replace)

/** Pack [id] (`PUT` a setting, `DELETE` it). */
fun trackerPackPath(id: String): String = trackerPackPathOf(id)

// The texts
