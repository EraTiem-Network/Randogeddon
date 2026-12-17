@file:JsExport

package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import net.eratiem.randogeddon.shared.ApiError
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.Creation
import net.eratiem.randogeddon.shared.CreationState
import net.eratiem.randogeddon.shared.GenerationProgress
import net.eratiem.randogeddon.shared.InspectResult
import net.eratiem.randogeddon.shared.KeyRange
import net.eratiem.randogeddon.shared.LogLines
import net.eratiem.randogeddon.shared.SeedInfo
import net.eratiem.randogeddon.shared.SessionIds
import net.eratiem.randogeddon.shared.UploadedYaml
import net.eratiem.randogeddon.shared.i18n.SessionAdminTexts
import net.eratiem.randogeddon.shared.i18n.SessionTips
import net.eratiem.randogeddon.shared.web.manage.PolledLog
import net.eratiem.randogeddon.shared.web.manage.Question
import net.eratiem.randogeddon.shared.web.manage.withPolledLines
import net.eratiem.randogeddon.shared.web.manage.newsession.CREATE_PATH
import net.eratiem.randogeddon.shared.web.manage.newsession.CREATION_PATH
import net.eratiem.randogeddon.shared.web.manage.newsession.CREATION_POLL_MS
import net.eratiem.randogeddon.shared.web.manage.newsession.CheckView
import net.eratiem.randogeddon.shared.web.manage.newsession.GENERATION_LOG_PART
import net.eratiem.randogeddon.shared.web.manage.newsession.ID_CHECK_MS
import net.eratiem.randogeddon.shared.web.manage.newsession.INSPECT_PATH
import net.eratiem.randogeddon.shared.web.manage.newsession.INVITE_PATH
import net.eratiem.randogeddon.shared.web.manage.newsession.Inspected
import net.eratiem.randogeddon.shared.web.manage.newsession.LOST_AFTER
import net.eratiem.randogeddon.shared.web.manage.newsession.LockChoice
import net.eratiem.randogeddon.shared.web.manage.newsession.MAX_GENERATION_LOG
import net.eratiem.randogeddon.shared.web.manage.newsession.MISSING_CHECK_MS
import net.eratiem.randogeddon.shared.web.manage.newsession.NewSessionForm
import net.eratiem.randogeddon.shared.web.manage.newsession.NumberView
import net.eratiem.randogeddon.shared.web.manage.newsession.SEED_BYTES
import net.eratiem.randogeddon.shared.web.manage.newsession.SEED_PATH
import net.eratiem.randogeddon.shared.web.manage.newsession.SelectView
import net.eratiem.randogeddon.shared.web.manage.newsession.YAML_BYTES
import net.eratiem.randogeddon.shared.web.manage.newsession.createBody as createBodyOf
import net.eratiem.randogeddon.shared.web.manage.newsession.createdLines as createdLinesOf
import net.eratiem.randogeddon.shared.web.manage.newsession.creationLogFile as creationLogFileOf
import net.eratiem.randogeddon.shared.web.manage.newsession.creationLogPath as creationLogPathOf
import net.eratiem.randogeddon.shared.web.manage.newsession.creationPath as creationPathOf
import net.eratiem.randogeddon.shared.web.manage.newsession.generationAccent
import net.eratiem.randogeddon.shared.web.manage.newsession.generationView as generationViewOf
import net.eratiem.randogeddon.shared.web.manage.newsession.idCheckPath as idCheckPathOf
import net.eratiem.randogeddon.shared.web.manage.newsession.idProblem
import net.eratiem.randogeddon.shared.web.manage.newsession.newInviteBody as newInviteBodyOf
import net.eratiem.randogeddon.shared.web.manage.newsession.newSessionForm as newSessionFormOf
import net.eratiem.randogeddon.shared.web.manage.newsession.newSessionHead as newSessionHeadOf
import net.eratiem.randogeddon.shared.web.manage.newsession.newSessionView as newSessionViewOf
import net.eratiem.randogeddon.shared.web.manage.newsession.pickProblem as pickProblemOf
import net.eratiem.randogeddon.shared.web.manage.newsession.quietSince as quietSinceOf
import net.eratiem.randogeddon.shared.web.manage.newsession.removeQuestion as removeQuestionOf
import net.eratiem.randogeddon.shared.web.manage.newsession.seedBody as seedBodyOf
import net.eratiem.randogeddon.shared.web.manage.newsession.seedPath as seedPathOf
import net.eratiem.randogeddon.shared.web.manage.newsession.word
import net.eratiem.randogeddon.shared.web.manage.newsession.yamlsTooLarge as yamlsTooLargeOf

/*
 * The new session's page of the Session-Management panel (`#/manage/new`, 0.25.9; the old app's manage/NewSession.kt
 * and GenerationViews.kt): its head, the form's state and every change of it, what it shows, the requests it sends
 * (encoded by ApiJson) and the generation as it goes on, all worked out by shared's web/manage/newsession/. Its
 * answers decoded by ApiJson. A lock's stop goes in and out by its code (`open`, `random`, `locked`), a slot's keys
 * as the form writes them (`3`, `1-3`; `null`: the session's). The page's texts are [NewSessionTextsJs] and
 * [NewSessionTipsJs]; whole lines come made (with their texts in them) from here.
 */

private fun <T> decodeNew(serializer: KSerializer<T>, json: String): T? =
  runCatching { ApiJson.decodeFromString(serializer, json) }.getOrNull()

private fun colourOf(name: String): String = "var(${cssVariable(name)})"

private val LockChoice.lockCode: String get() = name.lowercase()

private fun lockOf(code: String): LockChoice =
  LockChoice.entries.firstOrNull { it.lockCode == code } ?: throw IllegalArgumentException("No lock $code")

private fun keysOf(text: String?): KeyRange? = text?.split('-')?.mapNotNull { it.trim().toIntOrNull() }?.let { n ->
  when (n.size) {
    1 -> KeyRange(n[0])
    2 -> KeyRange(n[0], n[1])
    else -> null
  }
}

/** How large a picked file may be, how often what is asked, and the page's requests' paths (the origin's). */
class NewSessionLimitsJs internal constructor() {
  val yamlBytes: Double = YAML_BYTES.toDouble()
  val seedBytes: Double = SEED_BYTES.toDouble()
  val idCheckMs: Int = ID_CHECK_MS.toInt()
  val creationPollMs: Int = CREATION_POLL_MS.toInt()
  val lostAfter: Int = LOST_AFTER
  val missingCheckMs: Int = MISSING_CHECK_MS.toInt()
  val inspectPath: String = INSPECT_PATH
  val seedPath: String = SEED_PATH
  val invitePath: String = INVITE_PATH
  val createPath: String = CREATE_PATH
  val creationPath: String = CREATION_PATH
}

fun newSessionLimits(): NewSessionLimitsJs = NewSessionLimitsJs()

// The head

/** The section's subtitle; every game server in use, the user's own limit reached; how many more they may create. */
class NewSessionHeadJs internal constructor(
  val subtitle: String,
  val full: Boolean,
  val atLimit: Boolean,
  val mayCreate: String?,
  /** A free ID to start with (the overview's suggestion). */
  val suggested: String,
)

fun newSessionHead(t: TextsJs, overview: AdminOverviewJs?): NewSessionHeadJs {
  val head = newSessionHeadOf(t.texts, overview?.o)
  return NewSessionHeadJs(head.subtitle, head.full, head.atLimit, head.mayCreate, overview?.o?.suggestedId.orEmpty())
}

/** [text] as typed into the ID's field (its start trimmed): what a subdomain allows, a hyphen at the end kept. */
fun sessionIdTyped(text: String): String = SessionIds.typed(text.trimStart())

/** The ID the field's [shown] text stands for: without a hyphen at its end. */
fun sessionIdChosen(shown: String): String = SessionIds.trimEnd(shown)

/** What's wrong with [chosen] before the server is asked (its form, taken); `null`: nothing, or nothing typed. */
fun sessionIdProblem(t: TextsJs, chosen: String, overview: AdminOverviewJs?): String? =
  idProblem(t.texts, chosen, overview?.o)

/** `GET`: the server's word on ID [id]; a refusal says why. */
fun idCheckPath(id: String): String = idCheckPathOf(id)

// The form

/** The form's state: each change makes a new one; see shared's `NewSessionForm`. */
class NewSessionFormJs internal constructor(internal val f: NewSessionForm) {
  /** The last check was asked with locks. */
  val usesLocks: Boolean = f.usesLocks
  val yamlCount: Int = f.yamls.size
  /** The uploaded seed's token (`null`: none). */
  val seedToken: String? = f.seed?.token
  /** Archipelago's release picked (`null`: none had). */
  val version: String? = f.version

  /** The check's request (`POST` [NewSessionLimitsJs.inspectPath]). */
  fun inspectBody(): String = f.inspectBody()

  /**
   * With the YAMLs [json] (a list of `{fileName, content}`) added; `null`: together they'd be too large (nothing added,
   * [yamlsTooLarge] says so), or [json] isn't such a list.
   */
  fun withPicked(json: String): NewSessionFormJs? =
    decodeNew(ListSerializer(UploadedYaml.serializer()), json)?.let(f::withPicked)?.let(::NewSessionFormJs)

  /** Without YAML [file] (`null`: every one). */
  fun withoutYaml(file: String?): NewSessionFormJs = NewSessionFormJs(f.withoutYaml(file))

  /** With the check's answer [json]; `null`: it isn't one. */
  fun withInspected(json: String): InspectedJs? =
    decodeNew(InspectResult.serializer(), json)?.let { InspectedJs(f.withInspected(it)) }

  fun withInspectFailed(message: String): NewSessionFormJs = NewSessionFormJs(f.withInspectFailed(message))

  fun seedChecking(): NewSessionFormJs = NewSessionFormJs(f.seedChecking())

  /** With the gateway's answer [json] about the seed of [file]; `null`: it isn't one. */
  fun withSeed(json: String, file: String): NewSessionFormJs? =
    decodeNew(SeedInfo.serializer(), json)?.let { NewSessionFormJs(f.withSeed(it, file)) }

  fun withSeedRefused(message: String, detail: String?): NewSessionFormJs =
    NewSessionFormJs(f.withSeedRefused(message, detail))

  fun withoutSeed(): NewSessionFormJs = NewSessionFormJs(f.withoutSeed())

  fun withUsers(slot: String, ids: Array<String>): NewSessionFormJs = NewSessionFormJs(f.withUsers(slot, ids.toList()))

  fun withHosted(slot: String, yes: Boolean): NewSessionFormJs = NewSessionFormJs(f.withHosted(slot, yes))

  fun withOpen(slot: String, yes: Boolean): NewSessionFormJs = NewSessionFormJs(f.withOpen(slot, yes))

  fun withDirect(slot: String, yes: Boolean): NewSessionFormJs = NewSessionFormJs(f.withDirect(slot, yes))

  fun withInvited(user: UserRefJs): NewSessionFormJs = NewSessionFormJs(f.withInvited(user.r))

  fun withLocks(on: Boolean): NewSessionFormJs = NewSessionFormJs(f.withLocks(on))

  /** Slot [slot]'s switch at [lock] (`open`, `random`, `locked`). */
  fun withChoice(slot: String, lock: String): NewSessionFormJs = NewSessionFormJs(f.withChoice(slot, lockOf(lock)))

  fun withOpenCount(count: Int): NewSessionFormJs = NewSessionFormJs(f.withOpenCount(count))

  /** Slot [slot] in SyncLock [number] (`null`: in none). */
  fun withSync(slot: String, number: Int?): NewSessionFormJs = NewSessionFormJs(f.withSync(slot, number))

  /** Slot [slot]'s own keys as the form writes them (`3`, `1-3`; `null`: the session's). */
  fun withKeys(slot: String, keys: String?): NewSessionFormJs = NewSessionFormJs(f.withKeys(slot, keysOf(keys)))

  fun withCheck(key: String, on: Boolean): NewSessionFormJs = NewSessionFormJs(f.withCheck(key, on))

  fun withNumber(key: String, value: Int): NewSessionFormJs = NewSessionFormJs(f.withNumber(key, value))

  fun withSelect(key: String, value: String): NewSessionFormJs = NewSessionFormJs(f.withSelect(key, value))

  fun withVersion(version: String): NewSessionFormJs = NewSessionFormJs(f.withVersion(version))

  fun withUsesLocks(locks: Boolean): NewSessionFormJs = NewSessionFormJs(f.withUsesLocks(locks))

  /** The request that creates session [id] (`POST` [NewSessionLimitsJs.createPath]). */
  fun createBody(id: String): String = createBodyOf(f, id)

  /** The same state as [other]. */
  fun same(other: NewSessionFormJs?): Boolean = other != null && other.f == f
}

/** A new form, the newest release of [overview] picked. */
fun newSessionForm(overview: AdminOverviewJs?): NewSessionFormJs = NewSessionFormJs(newSessionFormOf(overview?.o))

/** The form after a check's answer, and whether its YAMLs are to be checked again (some weren't player YAMLs). */
class InspectedJs internal constructor(i: Inspected) {
  val form: NewSessionFormJs = NewSessionFormJs(i.form)
  val again: Boolean = i.again
}

// What the form shows

/** A check box: its key (the form's `withCheck`), label, whether ticked, its tip (`null`: none). */
class CheckViewJs internal constructor(c: CheckView) {
  val key: String = c.key
  val label: String = c.label
  val checked: Boolean = c.checked
  val tip: String? = c.tip
}

/** A number: its key (the form's `withNumber`), label, value, tip. */
class NumberViewJs internal constructor(n: NumberView) {
  val key: String = n.key
  val label: String = n.label
  val value: Int = n.value
  val tip: String? = n.tip
}

/** A choice of a dropdown's tip: its value and what it means. */
class MeaningJs internal constructor(val name: String, val meaning: String)

/** A dropdown: its key (the form's `withSelect`), label, tip with what each choice means, choices, the one picked. */
class SelectViewJs internal constructor(v: SelectView) {
  val key: String = v.key
  val label: String = v.label
  val tip: String = v.tip
  val meanings: Array<MeaningJs> = v.meanings.map { MeaningJs(it.first, it.second) }.toTypedArray()
  val choices: Array<String> = v.choices.toTypedArray()
  val value: String = v.value
}

/** The bar of how many slots start open; see shared's `OpenBarView`. */
class OpenBarViewJs internal constructor(
  val first: Int,
  val last: Int,
  val value: Int,
  val slider: Boolean,
  val text: String,
)

/** A slot's lock switch: its stop's code (`open`, `random`, `locked`), whether *locked* may be chosen. */
class LockSwitchViewJs internal constructor(val choice: String, val lockAllowed: Boolean)

/** A SyncLock's entry of a slot's dropdown: its number (`null`: none) and name. */
class SyncChoiceJs internal constructor(val value: Int?, val label: String)

/** A slot's own keys' entry: as the form writes them (`null`: the session's), and its words. */
class KeyChoiceJs internal constructor(val value: String?, val label: String)

/** A slot of the form; see shared's `SlotRowView`. Its game's chip: [initials] in [hue]. */
class SlotRowJs internal constructor(
  val name: String,
  val game: String,
  val initials: String,
  val hue: String,
  val line: String,
  val chips: Array<SlotChipJs>,
  val choices: Array<UserRefJs>,
  val placeholder: String,
  val open: Boolean,
  val hosted: Boolean,
  /** Its Minecraft server run here (an Administrator's Minecraft Dig slot); `null`: not offered. */
  val direct: Boolean?,
  val notes: Array<String>,
  val lock: LockSwitchViewJs?,
  /** The locks are on: its SyncLock (and its own keys, where [keyChoices]) on a line below it. */
  val extras: Boolean,
  val syncs: Array<SyncChoiceJs>,
  val sync: Int?,
  val keyChoices: Array<KeyChoiceJs>?,
  val keys: String?,
)

/** The seed from elsewhere; see shared's `SeedView`. */
class SeedViewJs internal constructor(val file: String, val found: String, val notes: String, val noSpoiler: String?)

/** A chosen YAML's chip: its file, its games (`null`: none known yet), the ×'s name. */
class YamlChipJs internal constructor(val fileName: String, val games: String?, val remove: String)

/** What the form shows; see shared's `NewSessionView`. */
class NewSessionViewJs internal constructor(
  val step: String,
  val addYamls: Boolean,
  val clearAll: Boolean,
  val useSeed: Boolean,
  val seed: SeedViewJs?,
  val chips: Array<YamlChipJs>,
  val refused: Array<String>,
  val problems: Array<String>,
  val missing: String?,
  val waiting: Boolean,
  val slots: Array<SlotRowJs>,
  val locks: CheckViewJs?,
  val bar: OpenBarViewJs?,
  val byChance: CheckViewJs?,
  val lonely: Array<String>,
  val checks: Array<CheckViewJs>,
  val lockNumbers: Array<NumberViewJs>,
  val accessibility: SelectViewJs?,
  val hintNumbers: Array<NumberViewJs>,
  val selects: Array<SelectViewJs>,
  val versions: Array<String>?,
  val versionLabel: String?,
  val versionTip: String,
  val plando: Array<CheckViewJs>,
  val generation: Array<CheckViewJs>,
  val noRelease: String?,
  val unplayed: String?,
  val generate: String,
  val canGenerate: Boolean,
  val usesLocks: Boolean,
)

/**
 * What [form] shows with [overview]'s releases and accounts, for an [administrator]; [ready]: the ID is fine and a
 * session may be created now.
 */
fun newSessionView(
  t: TextsJs,
  form: NewSessionFormJs,
  overview: AdminOverviewJs?,
  administrator: Boolean,
  ready: Boolean,
): NewSessionViewJs {
  val v = newSessionViewOf(t.texts, form.f, overview?.o, administrator, ready)
  return NewSessionViewJs(
    step = v.step,
    addYamls = v.addYamls,
    clearAll = v.clearAll,
    useSeed = v.useSeed,
    seed = v.seed?.let { SeedViewJs(it.file, it.found, it.notes, it.noSpoiler) },
    chips = v.chips.map { YamlChipJs(it.fileName, it.games, it.remove) }.toTypedArray(),
    refused = v.refused.toTypedArray(),
    problems = v.problems.toTypedArray(),
    missing = v.missing,
    waiting = v.waiting,
    slots = v.slots.map { row ->
      SlotRowJs(
        name = row.name,
        game = row.game,
        initials = initials(row.game),
        hue = hue(row.game),
        line = row.line,
        chips = row.chips.map { SlotChipJs(it.id, it.text, it.remove, it.label) }.toTypedArray(),
        choices = row.choices.map(::UserRefJs).toTypedArray(),
        placeholder = row.placeholder,
        open = row.open,
        hosted = row.hosted,
        direct = row.direct,
        notes = row.notes.toTypedArray(),
        lock = row.lock?.let { LockSwitchViewJs(it.choice.lockCode, it.lockAllowed) },
        extras = row.extras,
        syncs = row.syncs.map { SyncChoiceJs(it.first, it.second) }.toTypedArray(),
        sync = row.sync,
        keyChoices = row.keyChoices?.map { KeyChoiceJs(it.first?.toString(), it.second) }?.toTypedArray(),
        keys = row.keys?.toString(),
      )
    }.toTypedArray(),
    locks = v.locks?.let(::CheckViewJs),
    bar = v.bar?.let { OpenBarViewJs(it.first, it.last, it.value, it.slider, it.text) },
    byChance = v.byChance?.let(::CheckViewJs),
    lonely = v.lonely.toTypedArray(),
    checks = v.checks.map(::CheckViewJs).toTypedArray(),
    lockNumbers = v.lockNumbers.map(::NumberViewJs).toTypedArray(),
    accessibility = v.accessibility?.let(::SelectViewJs),
    hintNumbers = v.hintNumbers.map(::NumberViewJs).toTypedArray(),
    selects = v.selects.map(::SelectViewJs).toTypedArray(),
    versions = v.versions?.toTypedArray(),
    versionLabel = v.versionLabel,
    versionTip = v.versionTip,
    plando = v.plando.map(::CheckViewJs).toTypedArray(),
    generation = v.generation.map(::CheckViewJs).toTypedArray(),
    noRelease = v.noRelease,
    unplayed = v.unplayed,
    generate = v.generate,
    canGenerate = v.canGenerate,
    usesLocks = v.usesLocks,
  )
}

/** The question before YAML [file] is removed (`null`: all [count] of them). */
fun removeQuestion(t: TextsJs, file: String?, count: Int): QuestionJs =
  removeQuestionOf(t.texts, file, count).let { (text, yes) -> QuestionJs(Question(text, yes, danger = true)) }

/** The question before a slot is made hosted (its players are removed). */
fun hostedQuestion(t: TextsJs): QuestionJs =
  QuestionJs(Question(t.texts.sessionAdmin.hostedQuestion, t.texts.sessionAdmin.yesHosted, danger = false))

/** Why picked file [file] was left out unread: [problem] `too-large` (than [limit] bytes) or `unreadable`. */
fun pickProblem(t: TextsJs, file: String, problem: String, limit: Double): String =
  pickProblemOf(t.texts, file, problem, limit.toLong())

/** YAMLs [files] weren't added: with the others they'd be more than a session takes. */
fun yamlsTooLarge(t: TextsJs, files: Array<String>): String = yamlsTooLargeOf(t.texts, files.toList())

/** A seed from elsewhere (`POST` [NewSessionLimitsJs.seedPath]): [base64] for release [version]. */
fun seedBody(fileName: String, base64: String, version: String?): String = seedBodyOf(fileName, base64, version)

/** `DELETE`: the uploaded seed [token] forgotten. */
fun seedPath(token: String): String = seedPathOf(token)

/** `POST` [NewSessionLimitsJs.invitePath]: an address invited to play (the account comes back: `decodeUserRef`). */
fun newInviteBody(email: String): String = newInviteBodyOf(email)

/** A refusal's words in [t]'s language (by its code, else the server's), and what another program said ([detail]). */
class RefusalJs internal constructor(val message: String, val detail: String?)

/** The refusal of an answer [status] with [body]; no answer at all (`status` 0): the server can't be reached. */
fun refusal(t: TextsJs, status: Int, body: String): RefusalJs {
  if (status == 0) return RefusalJs(t.texts.common.serverUnreachable, null)
  val error = decodeNew(ApiError.serializer(), body)
  return RefusalJs(errorText(t, status, body), error?.detail)
}

// The generation

/** How far a generation is (its stage and share in all, Generate.py's CPU). */
class ProgressJs internal constructor(internal val p: GenerationProgress)

/**
 * A creation (`POST /api/sessions`'s answer, `GET …/creation[/{id}]`): its [id], its [state] (`running`, `done`,
 * `failed`, `cancelled`), how far it is, when it started (`null`: not known), the session made ([createdId], the slots
 * that start [locked]), or why it failed ([error] in [t]'s words, Generate.py's output as its [detail]).
 */
class CreationJs internal constructor(c: Creation, t: TextsJs) {
  val id: String = c.id
  val state: String = c.state.name.lowercase()
  val running: Boolean = c.state == CreationState.RUNNING
  val progress: ProgressJs? = c.progress?.let(::ProgressJs)
  val startedAt: Double? = c.startedAt.takeIf { it > 0 }?.toDouble()
  val createdId: String? = c.created?.id
  val locked: Array<String> = c.created?.locked.orEmpty().toTypedArray()
  val error: String = c.error?.let { word(t.texts, it) } ?: t.texts.common.failed(500)
  val detail: String? = c.error?.detail
}

/** A creation's answer; `null`: none (an empty answer: the tracker doesn't know one), or not one. */
fun decodeCreation(t: TextsJs, json: String): CreationJs? =
  if (json.isBlank()) null else decodeNew(Creation.serializer(), json)?.let { CreationJs(it, t) }

/** Creation [id]: `GET` how far it is, `DELETE` it cancelled or forgotten. */
fun creationPath(id: String): String = creationPathOf(id)

/** Its log from line [since] on, and all of it as a file. */
fun creationLogPath(id: String, since: Double): String = creationLogPathOf(id, since.toLong())

fun creationLogFile(id: String): String = creationLogFileOf(id)

/** A generation as it shows at [now]; see shared's `GenerationView`. Its pill's colour as CSS. */
class GenerationViewJs internal constructor(
  val steps: Array<StepJs>,
  val fraction: Double,
  val line: String,
  val time: String?,
  val pill: String,
  val pillColor: String,
)

/** One of the four steps: its words, and `done`, `current` or `todo`. */
class StepJs internal constructor(val text: String, val state: String)

fun generationView(
  t: TextsJs,
  progress: ProgressJs?,
  startedAt: Double?,
  quietSince: Double?,
  now: Double,
): GenerationViewJs {
  val v = generationViewOf(t.texts, progress?.p, startedAt?.toLong(), quietSince?.toLong(), now.toLong())
  return GenerationViewJs(
    v.steps.map { StepJs(it.text, it.state.name.lowercase()) }.toTypedArray(), v.fraction, v.line, v.time, v.pill,
    colourOf(v.pillColor),
  )
}

/** Since when Generate.py has used next to no CPU, after [progress] came at [now]; `null`: it works. */
fun quietSince(progress: ProgressJs?, before: Double?, now: Double): Double? =
  quietSinceOf(progress?.p, before?.toLong(), now.toLong())?.toDouble()

/** A generation's log, empty: the gateway's notes and what ran stand out. */
fun generationLog(): LogJs = LogJs(emptyList(), 0L) { generationAccent(it.text) }

/** A generation's log with a part asked for, and whether to ask on at once ([again]: it started over, or more came). */
class GenerationPartJs internal constructor(val log: LogJs, val again: Boolean)

/** [log] with the answer [json] to `…/log?since=` its last; unchanged (and not again) where it isn't one. */
fun withGenerationPart(log: LogJs, json: String): GenerationPartJs {
  val part = decodeNew(LogLines.serializer(), json) ?: return GenerationPartJs(log, false)
  val next = withPolledLines(PolledLog(log.lines, log.lastN), part, MAX_GENERATION_LOG)
  // Its numbers started again (below what was had): from the start, at once
  val restarted = part.last < log.lastN
  return GenerationPartJs(
    LogJs(next.lines, next.last, log.accent),
    restarted || part.lines.size >= GENERATION_LOG_PART,
  )
}

/** The card of a session just created: its words, the slots that start [locked]. */
fun createdLines(t: TextsJs, locked: Array<String>): Array<String> =
  createdLinesOf(t.texts, locked.toList()).toTypedArray()

// The texts

/**
 * The new session's words (shared's `SessionAdminTexts`), member by member by the same names, as far as the page shows
 * them itself; lines with something in them come whole from the view.
 */
class NewSessionTextsJs internal constructor(private val t: SessionAdminTexts) {
  val newSession: String = t.newSession
  val sessionId: String = t.sessionId
  val everyServerInUse: String = t.everyServerInUse
  val atLimit: String = t.atLimit
  val addYamls: String = t.addYamls
  val clearAll: String = t.clearAll
  val useSeed: String = t.useSeed
  val seedChecking: String = t.seedChecking
  val stepPlayers: String = t.stepPlayers
  val playersHint: String = t.playersHint
  val startOpen: String = t.startOpen
  val stepOptions: String = t.stepOptions
  val plando: String = t.plando
  val generation: String = t.generation
  val archipelago: String = t.archipelago
  val generatesSeed: String = t.generatesSeed
  val generatesInBackground: String = t.generatesInBackground
  val cancelGeneration: String = t.cancelGeneration
  val generationCancelled: String = t.generationCancelled
  val generationLost: String = t.generationLost
  val generationLog: String = t.generationLog
  val downloadLog: String = t.downloadLog
  val backToForm: String = t.backToForm
  val done: String = t.done
  val openCheck: String = t.openCheck
  val openTip: String = t.openTip
  val hostedCheck: String = t.hostedCheck
  val hostedTip: String = t.hostedTip
  val hostDirectly: String = t.hostDirectly
  val lockOpen: String = t.lockOpen
  val lockChance: String = t.lockChance
  val lockLocked: String = t.lockLocked
  /** A lock's stop's word by its code (`open`, `random`, `locked`). */
  fun lock(code: String): String = when (lockOf(code)) {
    LockChoice.OPEN -> t.lockOpen
    LockChoice.RANDOM -> t.lockChance
    LockChoice.LOCKED -> t.lockLocked
  }
}

fun newSessionTexts(t: TextsJs): NewSessionTextsJs = NewSessionTextsJs(t.texts.sessionAdmin)

/** The new session's tips (shared's `SessionTips`), member by member by the same names, as far as the page shows. */
class NewSessionTipsJs internal constructor(t: SessionTips) {
  val sessionId: String = t.sessionId
  val players: String = t.players
  val openSlots: String = t.openSlots
  val lockSwitch: String = t.lockSwitch
  val plando: String = t.plando
}

fun newSessionTips(t: TextsJs): NewSessionTipsJs = NewSessionTipsJs(t.texts.tips)
