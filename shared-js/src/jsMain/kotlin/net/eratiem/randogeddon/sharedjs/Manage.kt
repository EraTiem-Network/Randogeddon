@file:JsExport

package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import net.eratiem.randogeddon.shared.AddPersonRequest
import net.eratiem.randogeddon.shared.AdminOverview
import net.eratiem.randogeddon.shared.AdminSessionView
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.GameServerState
import net.eratiem.randogeddon.shared.LogLine
import net.eratiem.randogeddon.shared.LogLines
import net.eratiem.randogeddon.shared.LogicView
import net.eratiem.randogeddon.shared.MinecraftLogs
import net.eratiem.randogeddon.shared.MinecraftServers
import net.eratiem.randogeddon.shared.SessionEntry
import net.eratiem.randogeddon.shared.SessionPeople
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.SpoilerRunView
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.WorldPlan
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.web.NEW_PAGE
import net.eratiem.randogeddon.shared.web.dashboard.FactView
import net.eratiem.randogeddon.shared.web.dashboard.PillView
import net.eratiem.randogeddon.shared.web.dashboard.finishablePill
import net.eratiem.randogeddon.shared.web.dashboard.logicRunning as logicRunningOf
import net.eratiem.randogeddon.shared.web.dashboard.statusPill as worldStatusPill
import net.eratiem.randogeddon.shared.web.dashboard.watcherAddLabel
import net.eratiem.randogeddon.shared.web.manage.GIVEN_ROLES
import net.eratiem.randogeddon.shared.web.manage.KeepChoice
import net.eratiem.randogeddon.shared.web.manage.LOG_MAX_QUERY
import net.eratiem.randogeddon.shared.web.manage.LOG_MIN_QUERY
import net.eratiem.randogeddon.shared.web.manage.LogOrder
import net.eratiem.randogeddon.shared.web.manage.MISMATCHES_ASK_MS
import net.eratiem.randogeddon.shared.web.manage.MinecraftButton
import net.eratiem.randogeddon.shared.web.manage.PANEL_POLL_MS
import net.eratiem.randogeddon.shared.web.manage.PartChoices
import net.eratiem.randogeddon.shared.web.manage.PersonAdd
import net.eratiem.randogeddon.shared.web.manage.PolledLog
import net.eratiem.randogeddon.shared.web.manage.Question
import net.eratiem.randogeddon.shared.web.manage.RUN_LOG_LINES
import net.eratiem.randogeddon.shared.web.manage.SECTION_ASK_MS
import net.eratiem.randogeddon.shared.web.manage.SECTION_ASK_NONE_MS
import net.eratiem.randogeddon.shared.web.manage.SERVER_LOG_LINES
import net.eratiem.randogeddon.shared.web.manage.SessionControls
import net.eratiem.randogeddon.shared.web.manage.SlotEdit
import net.eratiem.randogeddon.shared.web.manage.commandBody as commandBodyOf
import net.eratiem.randogeddon.shared.web.manage.deleteFinishedQuestion
import net.eratiem.randogeddon.shared.web.manage.gatewayLine
import net.eratiem.randogeddon.shared.web.manage.hostedQuestions as hostedQuestionsOf
import net.eratiem.randogeddon.shared.web.manage.inviteBody as inviteBodyOf
import net.eratiem.randogeddon.shared.web.manage.keepBody as keepBodyOf
import net.eratiem.randogeddon.shared.web.manage.keepChoice as keepChoiceOf
import net.eratiem.randogeddon.shared.web.manage.keepRunningBody as keepRunningBodyOf
import net.eratiem.randogeddon.shared.web.manage.keepRunningPath as keepRunningPathOf
import net.eratiem.randogeddon.shared.web.manage.logFindings
import net.eratiem.randogeddon.shared.web.manage.logMarks as logMarksOf
import net.eratiem.randogeddon.shared.web.manage.logicLine
import net.eratiem.randogeddon.shared.web.manage.logicMismatches
import net.eratiem.randogeddon.shared.web.manage.logicRebuildOffered
import net.eratiem.randogeddon.shared.web.manage.managePath as managePathOf
import net.eratiem.randogeddon.shared.web.manage.minecraftButtons
import net.eratiem.randogeddon.shared.web.manage.minecraftLogSlots
import net.eratiem.randogeddon.shared.web.manage.minecraftRow
import net.eratiem.randogeddon.shared.web.manage.panelPage
import net.eratiem.randogeddon.shared.web.manage.partChoices
import net.eratiem.randogeddon.shared.web.manage.partPanel
import net.eratiem.randogeddon.shared.web.manage.pastLine
import net.eratiem.randogeddon.shared.web.manage.pastRows
import net.eratiem.randogeddon.shared.web.manage.pastSessions
import net.eratiem.randogeddon.shared.web.manage.patchFileRow
import net.eratiem.randogeddon.shared.web.manage.patchFilesSubtitle as patchFilesSubtitleOf
import net.eratiem.randogeddon.shared.web.manage.peopleSubtitle
import net.eratiem.randogeddon.shared.web.manage.personAdd as personAddOf
import net.eratiem.randogeddon.shared.web.manage.personAdded as personAddedOf
import net.eratiem.randogeddon.shared.web.manage.personPath as personPathOf
import net.eratiem.randogeddon.shared.web.manage.personPill
import net.eratiem.randogeddon.shared.web.manage.playerPicker as playerPickerOf
import net.eratiem.randogeddon.shared.web.manage.reopenable as reopenableOf
import net.eratiem.randogeddon.shared.web.manage.roleBody as roleBodyOf
import net.eratiem.randogeddon.shared.web.manage.runningSessions
import net.eratiem.randogeddon.shared.web.manage.serverControls as serverControlsOf
import net.eratiem.randogeddon.shared.web.manage.serverQuestion as serverQuestionOf
import net.eratiem.randogeddon.shared.web.manage.serverView as serverViewOf
import net.eratiem.randogeddon.shared.web.manage.sessionControls as sessionControlsOf
import net.eratiem.randogeddon.shared.web.manage.sessionDetails
import net.eratiem.randogeddon.shared.web.manage.sessionSentence
import net.eratiem.randogeddon.shared.web.manage.slotEdit
import net.eratiem.randogeddon.shared.web.manage.slotLosesQuestion as slotLosesQuestionOf
import net.eratiem.randogeddon.shared.web.manage.slotPath as slotPathOf
import net.eratiem.randogeddon.shared.web.manage.slotPlan
import net.eratiem.randogeddon.shared.web.manage.slotPlayersBody
import net.eratiem.randogeddon.shared.web.manage.spoilerQuestion as spoilerQuestionOf
import net.eratiem.randogeddon.shared.web.manage.spoilerRetryOffered
import net.eratiem.randogeddon.shared.web.manage.spoilerRunLine
import net.eratiem.randogeddon.shared.web.manage.stateLines as stateLinesOf
import net.eratiem.randogeddon.shared.web.manage.statusPill as sessionStatusPill
import net.eratiem.randogeddon.shared.web.manage.supportLine as supportLineOf
import net.eratiem.randogeddon.shared.web.manage.supportOnly as supportOnlyOf
import net.eratiem.randogeddon.shared.web.manage.switchDetails
import net.eratiem.randogeddon.shared.web.manage.withMinecraftLines
import net.eratiem.randogeddon.shared.web.manage.withPolledLines
import net.eratiem.randogeddon.shared.web.manage.withServer as withServerOf
import net.eratiem.randogeddon.shared.web.manage.withStreamLines
import net.eratiem.randogeddon.shared.web.running

/*
 * The Session-Management panel (`#/manage`, `#/manage/<id>`) as far as the new app shows it: how things stand and,
 * since 0.25.8, what a Session-Manager does during a run; since 0.25.9 the new session's page (`#/manage/new`, its
 * form: NewSession.kt).
 * Its answers decoded and its requests' bodies encoded by ApiJson, what it shows worked out by shared's
 * web/manage/Panel.kt, what it offers to do by web/manage/Actions.kt. Times are epoch milliseconds as numbers; colours
 * CSS; paths the origin's (`/api/…`).
 */

private fun <T> decodeManageAnswer(serializer: KSerializer<T>, json: String): T? =
  runCatching { ApiJson.decodeFromString(serializer, json) }.getOrNull()

private fun cssOf(name: String): String = "var(${cssVariable(name)})"

private fun dateIn(t: TextsJs): (Long) -> String = { t.date(it.toDouble()) }

private fun clockIn(t: TextsJs): (Long) -> String = { t.clock(it.toDouble()) }

/** How often the panel asks for what (milliseconds), how many lines its logs keep, what their search looks for. */
class PanelLimitsJs internal constructor() {
  val pollMs: Int = PANEL_POLL_MS.toInt()
  val serverLogLines: Int = SERVER_LOG_LINES
  val runLogLines: Int = RUN_LOG_LINES
  val askMs: Int = SECTION_ASK_MS.toInt()
  val askNoneMs: Int = SECTION_ASK_NONE_MS.toInt()
  val mismatchesMs: Int = MISMATCHES_ASK_MS.toInt()
  val minQuery: Int = LOG_MIN_QUERY
  val maxQuery: Int = LOG_MAX_QUERY
  /** The order of the *Logs* tabs: the game server's, the spoiler log's run, the logic's, the Minecraft servers'. */
  val orderGameServer: Int = LogOrder.GAME_SERVER
  val orderSpoiler: Int = LogOrder.SPOILER
  val orderLogic: Int = LogOrder.LOGIC
  val orderMinecraft: Int = LogOrder.MINECRAFT
}

fun panelLimits(): PanelLimitsJs = PanelLimitsJs()

/** The panel's requests under session [id] (`manage`, `manage/stream`, `people`, `files`, …). */
fun managePath(id: String, rest: String): String = managePathOf(id, rest)

// The sessions

/** A name with its avatar's initial and hue. */
class NamedJs internal constructor(val name: String) {
  val initial: String = name.take(1).uppercase()
  val hue: String = hue(name)
}

/** A label and its value: a row of a finished session's overview. */
class LabelledJs internal constructor(val label: String, val value: String)

/** A session of the panel (`GET /api/manage`): its pill, support's line, a finished one's line and overview. */
class ManageEntryJs internal constructor(internal val e: SessionEntry, t: TextsJs, administrator: Boolean) {
  val id: String = e.id
  val title: String = e.title
  val seed: String = t.texts.frame.seed(e.seedName)
  val running: Boolean = e.status.running
  val finished: Boolean = e.finishedAt != null
  val spoilerReady: Boolean = e.spoilerReady
  /** The user only supports it (support's view). */
  val supportOnly: Boolean = supportOnlyOf(e, administrator)
  private val pill = sessionStatusPill(t.texts, e)
  val statusText: String = pill.text
  val statusColor: String = cssOf(pill.color)
  /** Support's card's line: the session, how far, its slots. */
  val supportLine: String = supportLineOf(t.texts, e)
  val percent: String = "${t.texts.decimal(e.percent)}%"
  val fraction: Double = e.percent / 100
  val facts: Array<FactJs> = arrayOf(
    FactJs(FactView(t.texts.dialogs.slots, "${e.slots}")),
    FactJs(FactView(t.texts.dialogs.goals, "${e.goals} / ${e.slots}", if (e.goals > 0) "ok" else "text")),
    FactJs(FactView(t.texts.dashboard.players, "${e.players.size}")),
  )
  val players: Array<NamedJs> = e.players.map(::NamedJs).toTypedArray()
  /** A finished one's line in the list: when and by whom, how far, its deletion. */
  val line: String = pastLine(t.texts, e, dateIn(t))
  /** A finished one's overview's rows at [now]. */
  fun rows(t: TextsJs, now: Double): Array<LabelledJs> =
    pastRows(t.texts, e, now.toLong(), dateIn(t)).map { LabelledJs(it.first, it.second) }.toTypedArray()
  fun reopenable(now: Double): Boolean = reopenableOf(e.reopenUntil, now.toLong())
  /** Its auto-deletion is disabled. */
  val keep: Boolean = e.keep
  /** A finished one's auto-deletion: its button's word and its question. */
  fun keepChoice(t: TextsJs): KeepChoiceJs = KeepChoiceJs(keepChoiceOf(t.texts, e.keep))
  /** The question before a finished one is deleted. */
  fun deleteQuestion(t: TextsJs): QuestionJs = QuestionJs(deleteFinishedQuestion(t.texts))
}

/** `GET /api/manage`: the sessions the user manages (an Administrator: every one) and the game servers in use. */
class AdminOverviewJs internal constructor(internal val o: AdminOverview) {
  /** None is running: the switch says so. */
  val noneRunning: Boolean = runningSessions(o).isEmpty()
  /** The running sessions' IDs. */
  val running: Array<String> = runningSessions(o).map { it.id }.toTypedArray()
  /** The switch's choices: each running session with its line. */
  fun options(t: TextsJs): Array<SwitchOptionJs> =
    runningSessions(o).map { SwitchOptionJs(it.id, it.id, switchDetails(t.texts, it, dateIn(t))) }.toTypedArray()
  /** How session [id] stands, and how many game servers are in use. */
  fun stateLines(t: TextsJs, id: String?): Array<String> =
    stateLinesOf(t.texts, o.sessions.firstOrNull { it.id == id }, o, dateIn(t)).toTypedArray()
  fun entry(t: TextsJs, id: String, administrator: Boolean): ManageEntryJs? =
    o.sessions.firstOrNull { it.id == id }?.let { ManageEntryJs(it, t, administrator) }
  /** The finished sessions below the frame (not the ones the user only supports). */
  fun past(t: TextsJs, administrator: Boolean): Array<ManageEntryJs> =
    pastSessions(o, administrator).map { ManageEntryJs(it, t, administrator) }.toTypedArray()
  /** With session [id]'s game server as its stream has it. */
  fun withServer(id: String?, server: GameServerStateJs?): AdminOverviewJs =
    server?.let { AdminOverviewJs(withServerOf(o, id, it.s) ?: o) } ?: this
}

fun decodeAdminOverview(json: String): AdminOverviewJs? =
  decodeManageAnswer(AdminOverview.serializer(), json)?.let(::AdminOverviewJs)

/**
 * The panel's page: the new session's ([newPage]) once asked for, or [picked] from the route while it runs, else the
 * newest running session; `null`: none, or the sessions aren't had yet.
 */
fun managePage(picked: String?, overview: AdminOverviewJs?): String? = panelPage(picked, overview?.o)

/** The panel's page of a new session (`#/manage/new`); no session's ID looks like it. */
fun newPage(): String = NEW_PAGE

// The game server

/** A game server's state, from the stream's `state` (or the overview's). */
class GameServerStateJs internal constructor(internal val s: GameServerState) {
  /** `no_seed`, `starting`, `running`, `stopped`, `crashed`, `failed`, `idle`. */
  val status: String = s.status.name.lowercase()
}

fun decodeGameServerState(json: String): GameServerStateJs? =
  decodeManageAnswer(GameServerState.serializer(), json)?.let(::GameServerStateJs)

/** The overview's state of session [id]'s game server; `null`: none (yet). */
fun overviewServer(overview: AdminOverviewJs?, id: String): GameServerStateJs? =
  overview?.o?.sessions?.firstOrNull { it.id == id }?.server?.let(::GameServerStateJs)

/** The game server's block: its pills (state in its colour, uptime), details, why it can't be had or failed. */
class ServerViewJs internal constructor(
  val pill: String,
  val pillColor: String,
  val uptime: String?,
  val details: String,
  val problem: String?,
  val failedBecause: String?,
)

fun serverView(t: TextsJs, state: GameServerStateJs?, problem: String?, now: Double, log: LogJs): ServerViewJs {
  val v = serverViewOf(t.texts, state?.s, problem, now.toLong(), log.lines)
  return ServerViewJs(v.pill, cssOf(v.pillColor), v.uptime, v.details, v.problem, v.failedBecause)
}

// The logs

/**
 * A line of a log: its number, its text; [gateway]: it stands out (the gateway's own; in a generation's log, what ran
 * too).
 */
class LogLineJs internal constructor(l: LogLine, accent: Boolean = gatewayLine(l)) {
  val n: Double = l.n.toDouble()
  val text: String = l.text
  val gateway: Boolean = accent
}

/**
 * A log as far as it is had, oldest first inside; shown newest first ([newestFirst]). Each change makes a new one
 * (the page keeps the one it shows). [last]: the number to ask a polled log with next (`since=`). [accent]: the lines
 * that stand out (the gateway's own).
 */
class LogJs internal constructor(
  internal val lines: List<LogLine>,
  internal val lastN: Long,
  internal val accent: (LogLine) -> Boolean = ::gatewayLine,
) {
  val size: Int = lines.size
  val last: Double = lastN.toDouble()
  private var newest: Array<LogLineJs>? = null

  /** Its lines, the newest on top. */
  fun newestFirst(): Array<LogLineJs> =
    newest ?: lines.asReversed().map { LogLineJs(it, accent(it)) }.toTypedArray().also { newest = it }

  /** The lines that contain [query] (any case, at least two characters), as places in [newestFirst]. */
  fun findings(query: String): Array<Int> = logFindings(lines, query).map { lines.size - 1 - it }.toTypedArray()

  /** With a stream's `log` event's lines ([json]); unchanged where it isn't one. */
  fun withStream(json: String): LogJs {
    val part = decodeManageAnswer(LogLines.serializer(), json) ?: return this
    return LogJs(withStreamLines(lines, part.lines), part.last, accent)
  }

  /** With a polled part ([json], asked for `since=`[last]); unchanged where it isn't one. */
  fun withPolled(json: String): LogJs {
    val part = decodeManageAnswer(LogLines.serializer(), json) ?: return this
    val next = withPolledLines(PolledLog(lines, lastN), part)
    return LogJs(next.lines, next.last, accent)
  }
}

fun emptyLog(): LogJs = LogJs(emptyList(), 0L)

/** Where [text] has [query] (trimmed, any case; at least two characters): the starts. */
fun logMarks(text: String, query: String): Array<Int> = logMarksOf(text, query).toTypedArray()

/** Each hosted Minecraft server's log by its slot (each numbers its own lines). */
class MinecraftLogsJs internal constructor(internal val logs: Map<String, PolledLog>) {
  /** What to ask with (`since=`) for [slots]: the lowest each has. */
  fun since(slots: Array<String>): Double = (slots.minOfOrNull { logs[it]?.last ?: 0L } ?: 0L).toDouble()

  /** With an answer of `…/minecraft/log` ([json]); unchanged where it isn't one. */
  fun with(json: String): MinecraftLogsJs {
    val part = decodeManageAnswer(MinecraftLogs.serializer(), json) ?: return this
    val next = logs.toMutableMap()
    part.logs.forEach { (slot, lines) ->
      val log = withMinecraftLines(next[slot], lines)
      if (log == null) next.remove(slot) else next[slot] = log
    }
    return MinecraftLogsJs(next)
  }

  /** [slot]'s log; `null`: none had (yet). */
  fun log(slot: String): LogJs? = logs[slot]?.let { LogJs(it.lines, it.last) }
}

fun emptyMinecraftLogs(): MinecraftLogsJs = MinecraftLogsJs(emptyMap())

// The session's own sections

/** A slot as its section shows it: its players' chips (an invited one so marked), open to all, hosted, its line. */
class SlotPlayerJs internal constructor(val text: String, name: String) {
  val hue: String = hue(name)
}

class SlotPlanJs internal constructor(
  val name: String,
  val players: Array<SlotPlayerJs>,
  val open: Boolean,
  val hosted: Boolean,
  val line: String?,
  /** As saved: who plays it (account IDs), its Minecraft server hosted here. */
  val userIds: Array<String>,
  val direct: Boolean,
  /** The same for the same slot as saved: its editor starts again once it is saved otherwise. */
  val key: String,
)

/** `GET /api/sessions/{id}/manage`: the session as its Session-Managers see it. */
class AdminSessionJs internal constructor(internal val v: AdminSessionView) {
  /** It is had (a session gone has none). */
  val known: Boolean = v.session != null
  /** Its auto-deletion is disabled (a finished one's; its button switches it). */
  val keep: Boolean = v.session?.keep ?: false
  /** The section's subtitle: Archipelago's release, created, the main options. */
  fun details(t: TextsJs): String = sessionDetails(t.texts, v.session, dateIn(t))
  /** How it stands once finished or ending; `null`: it runs. */
  fun sentence(t: TextsJs, now: Double): String? =
    v.session?.let { sessionSentence(t.texts, it, now.toLong(), dateIn(t), clockIn(t)) }
  /** Its slots (none: no section). */
  fun slots(t: TextsJs): Array<SlotPlanJs> = v.session?.worlds.orEmpty().map { world ->
    val plan = slotPlan(t.texts, world, v.people)
    SlotPlanJs(
      plan.name, plan.players.map { SlotPlayerJs(it.text, it.name) }.toTypedArray(), plan.open, plan.hosted, plan.line,
      world.userIds.toTypedArray(), world.direct, ApiJson.encodeToString(WorldPlan.serializer(), world),
    )
  }.toTypedArray()

  /**
   * Its actions in its *State and Control* at [now] (an [administrator] keeps its game server running without
   * players); `null`: the session is gone.
   */
  fun controls(t: TextsJs, now: Double, administrator: Boolean): SessionControlsJs? =
    v.session?.let { SessionControlsJs(sessionControlsOf(t.texts, it, now.toLong(), administrator)) }

  /**
   * Slot [name]'s editor as changed here ([ids], [open]), its players among the accounts the session can be played by
   * and those invited from here ([invited]); `null`: no such slot.
   */
  fun editor(t: TextsJs, name: String, ids: Array<String>, open: Boolean, invited: Array<UserRefJs>): SlotEditJs? {
    val world = v.session?.worlds.orEmpty().firstOrNull { it.name == name } ?: return null
    val people = v.people + invited.map { it.r }.filter { ref -> v.people.none { it.id == ref.id } }
    return SlotEditJs(slotEdit(t.texts, world, ids.toList(), open, people))
  }

  /** Slot [name]'s *Hosted* questions: on (once), off (twice). */
  fun hostedQuestions(t: TextsJs, name: String): Array<QuestionJs> =
    v.session?.worlds.orEmpty().firstOrNull { it.name == name }
      ?.let { world -> hostedQuestionsOf(t.texts, world).map(::QuestionJs).toTypedArray() } ?: emptyArray()
}

fun decodeAdminSession(json: String): AdminSessionJs? =
  decodeManageAnswer(AdminSessionView.serializer(), json)?.let(::AdminSessionJs)

/** The state section's subtitle (`…` until the session is had). */
fun adminSessionDetails(t: TextsJs, session: AdminSessionJs?): String =
  session?.details(t) ?: sessionDetails(t.texts, null) { "" }

/** A person of the session as their pill shows them (avatar, name, part). */
class ManagePersonJs internal constructor(
  val id: String,
  val name: String,
  val account: String,
  val deleted: Boolean,
  val role: String,
  val roleColor: String,
  /** The pill's ground: its role's colour, faint. */
  val tint: String,
  val initial: String,
  val hue: String,
)

/** A slot of a person's panel: its game's chip, its state's pills, its line and bar. */
class PartSlotJs internal constructor(
  val name: String,
  val game: String,
  val initials: String,
  val hue: String,
  val locked: Boolean,
  val pills: Array<PillJs>,
  val line: String?,
  val fraction: Double,
)

/** One person's panel, read-only: their part, how far they are, their slots. */
class PartPanelJs internal constructor(
  val name: String,
  val initial: String,
  val hue: String,
  val role: String,
  val roleColor: String,
  val percent: String?,
  val fraction: Double,
  val facts: Array<FactJs>,
  val lastSeen: String?,
  val online: Boolean,
  val slots: Array<PartSlotJs>,
  /** The session's only Session-Manager: said so. */
  val lastManager: String?,
)

/** `GET /api/sessions/{id}/people`: everyone with a part in the session. */
class ManagePeopleJs internal constructor(internal val p: SessionPeople) {
  val count: Int = p.people.size
  fun pills(t: TextsJs): Array<ManagePersonJs> = p.people.map { person ->
    val pill = personPill(t.texts, person)
    val color = cssOf(pill.roleColor)
    ManagePersonJs(
      pill.id, pill.name, pill.account, pill.deleted, pill.role, color,
      "color-mix(in srgb, $color 14%, transparent)", person.name.take(1).uppercase(), hue(person.name),
    )
  }.toTypedArray()

  /** Person [personId]'s panel, with how far they are in [summary] (`null`: not had); `null`: no such person. */
  fun panel(t: TextsJs, personId: String, summary: SummaryJs?, now: Double): PartPanelJs? {
    val person = p.people.firstOrNull { it.id == personId } ?: return null
    val s = summary?.s
    val v = partPanel(t.texts, person, p.people, s, now.toLong(), dateIn(t), clockIn(t))
    val logic = logicRunningOf(s)
    val worlds = s?.players.orEmpty()
    return PartPanelJs(
      v.name, person.name.take(1).uppercase(), hue(person.name), v.role, cssOf(v.roleColor), v.percent, v.fraction,
      listOfNotNull(
        v.progress?.let { FactView(t.texts.people.progressLabel, it) },
        v.goals?.let { FactView(t.texts.dialogs.goals, it, if (v.goalsDone) "ok" else "text") },
        v.played?.let { FactView(t.texts.people.playedLabel, it) },
      ).map(::FactJs).toTypedArray(),
      v.lastSeen, v.online,
      v.slots.map { slot ->
        val w = worlds.firstOrNull { it.name == slot.name }
        val pills = if (w == null) emptyList()
        else listOfNotNull(finishablePill(w, t.texts, logic), worldStatusPill(w, t.texts, false))
        PartSlotJs(
          slot.name, slot.game, initials(slot.game), hue(slot.game), slot.locked, pills.map(::PillJs).toTypedArray(),
          slot.line, slot.fraction,
        )
      }.toTypedArray(),
      if (v.lastManager) t.texts.people.lastManager else null,
    )
  }

  /** What person [personId]'s panel offers: other parts, taking theirs; `null`: no such person. */
  fun choices(t: TextsJs, personId: String): PartChoicesJs? =
    p.people.firstOrNull { it.id == personId }?.let { PartChoicesJs(partChoices(t.texts, it, p), t) }
}

fun decodeManagePeople(json: String): ManagePeopleJs? =
  decodeManageAnswer(SessionPeople.serializer(), json)?.let(::ManagePeopleJs)

/** The people's section's subtitle: how many of each role (`…` until they are had). */
fun managePeopleSubtitle(t: TextsJs, people: ManagePeopleJs?): String = peopleSubtitle(t.texts, people?.p?.people)

/** A section's state line: its text in [color], a dot in [dot] or an arc going round ([working]), its pill. */
class StateLineJs internal constructor(
  val text: String,
  val color: String,
  val dot: String?,
  val working: Boolean,
  val pill: String?,
)

/** `GET …/{manage|support}/spoiler-run`: the spoiler log's run; [known] `false`: none (it is complete). */
class SpoilerRunJs internal constructor(internal val v: SpoilerRunView) {
  val known: Boolean = v.progress != null
  /** Its level's line. */
  fun level(t: TextsJs): String = v.progress?.let { t.texts.sessionAdmin.spoilerLevel(it.level) }.orEmpty()
  fun line(t: TextsJs): StateLineJs? = v.progress?.let { progress ->
    val l = spoilerRunLine(t.texts, progress)
    StateLineJs(l.text, cssOf(l.color), null, l.working, l.pill)
  }
  /** Stopped, and tried again from [base] (`manage`; support looks on). */
  fun retry(base: String): Boolean = spoilerRetryOffered(v.progress, base)
}

fun decodeSpoilerRun(json: String): SpoilerRunJs? =
  decodeManageAnswer(SpoilerRunView.serializer(), json)?.let(::SpoilerRunJs)

/** `GET …/manage/logic`: the session's logic; [known] `false`: it can have none. */
class LogicStateJs internal constructor(internal val v: LogicView) {
  val known: Boolean = v.progress != null
  fun line(t: TextsJs): StateLineJs? = v.progress?.let { progress ->
    val l = logicLine(t.texts, progress)
    StateLineJs(l.text, cssOf(l.color), cssOf(l.dot), l.working, null)
  }
  /** *Build again* is offered (not while it is being built). */
  val rebuild: Boolean = logicRebuildOffered(v.progress)
}

fun decodeLogicState(json: String): LogicStateJs? =
  decodeManageAnswer(LogicView.serializer(), json)?.let(::LogicStateJs)

/** The logic's warning of [summary]'s slots whose rebuild doesn't fit the seed; `null`: every one fits. */
fun logicMismatchWarning(t: TextsJs, summary: SummaryJs?): String? = logicMismatches(t.texts, summary?.s)

/** A hosted Minecraft server's row. */
class MinecraftRowJs internal constructor(
  val slot: String,
  val dot: String,
  val working: Boolean,
  val line: String,
  val lineColor: String,
  val problem: String?,
)

/** `GET …/manage/minecraft`: the session's hosted Minecraft servers. */
class MinecraftJs internal constructor(internal val m: MinecraftServers) {
  val slots: Array<String> = m.servers.map { it.slot }.toTypedArray()
  val hosting: Boolean = m.hosting
  fun rows(t: TextsJs): Array<MinecraftRowJs> = m.servers.map {
    val r = minecraftRow(t.texts, it)
    MinecraftRowJs(r.slot, cssOf(r.dot), r.working, r.line, cssOf(r.lineColor), r.problem)
  }.toTypedArray()
  /** The servers whose logs show ([administrator] only). */
  fun logSlots(administrator: Boolean): Array<String> = minecraftLogSlots(m, administrator).toTypedArray()
  /** Slot [slot]'s server's buttons in session [id] (an [administrator] may host it here). */
  fun buttons(t: TextsJs, id: String, slot: String, administrator: Boolean): Array<MinecraftButtonJs> =
    m.servers.firstOrNull { it.slot == slot }
      ?.let { server -> minecraftButtons(t.texts, id, server, m.hosting, administrator).map(::MinecraftButtonJs) }
      .orEmpty().toTypedArray()
}

fun decodeMinecraft(json: String): MinecraftJs? =
  decodeManageAnswer(MinecraftServers.serializer(), json)?.let(::MinecraftJs)

/** A seed's file in its section: its slot's pill (in its hue), its name, size, download (`null`: none). */
class PatchFileJs internal constructor(
  val slot: String,
  val hue: String,
  val name: String,
  val size: String,
  val path: String?,
)

fun patchFiles(t: TextsJs, id: String, files: SlotFilesJs): Array<PatchFileJs> = files.files.map {
  val row = patchFileRow(t.texts, id, it)
  PatchFileJs(row.slot, hue(row.hue), row.name, row.size, row.path)
}.toTypedArray()

/** The files' section's subtitle (`…` until they are had). */
fun patchFilesSubtitle(t: TextsJs, files: SlotFilesJs?): String = patchFilesSubtitleOf(t.texts, files?.files)

// The actions (0.25.8): shared's web/manage/Actions.kt

/** A question asked in place of the buttons before something is done: its words, its yes (red if [danger]). */
class QuestionJs internal constructor(q: Question) {
  val text: String = q.text
  val yes: String = q.yes
  val danger: Boolean = q.danger
}

/** A finished session's auto-deletion: its button's word, the question before it is switched. */
class KeepChoiceJs internal constructor(k: KeepChoice) {
  val label: String = k.label
  val question: QuestionJs = QuestionJs(k.question)
}

/**
 * A session's line of actions: reopen it ([reopen]), end it now or not ([ending]), pause or end it ([finish]: the
 * button's word, [finishTip], asked first), delete it (asked first), its auto-deletion ([keep]: a finished one's), its
 * game server kept running without players ([keepRunning]: its state, an Administrator's; `null`: not offered).
 */
class SessionControlsJs internal constructor(c: SessionControls) {
  val reopen: Boolean = c.reopen
  val ending: Boolean = c.ending
  val finish: String? = c.finish
  val finishTip: String? = c.finishTip
  val finishQuestion: QuestionJs = QuestionJs(c.finishQuestion)
  val deleteQuestion: QuestionJs = QuestionJs(c.deleteQuestion)
  val keep: KeepChoiceJs? = c.keep?.let(::KeepChoiceJs)
  val keepRunning: Boolean? = c.keepRunning
}

/** The question before a running session's spoiler log is shown. */
fun spoilerQuestion(t: TextsJs): QuestionJs = QuestionJs(spoilerQuestionOf(t.texts))

/** `POST …/manage/keep`: [keep] disables a session's auto-deletion. */
fun keepBody(keep: Boolean): String = keepBodyOf(keep)

/** An Administrator's `PUT` of session [id]'s game server kept running without players ([keepRunningBody]). */
fun keepRunningPath(id: String): String = keepRunningPathOf(id)

fun keepRunningBody(keepRunning: Boolean): String = keepRunningBodyOf(keepRunning)

/** The game server's buttons as its state has it: *Start* while it doesn't run, *Stop* and *Restart* while it does. */
class ServerControlsJs internal constructor(val start: Boolean, val stop: Boolean)

fun serverControls(state: GameServerStateJs?): ServerControlsJs =
  serverControlsOf(state?.s).let { ServerControlsJs(it.start, it.stop) }

/** The question before the game server is stopped or restarted ([restart]). */
fun serverQuestion(t: TextsJs, restart: Boolean): QuestionJs = QuestionJs(serverQuestionOf(t.texts, restart))

/** `POST …/manage/command`: a line for the game server's console. */
fun commandBody(line: String): String = commandBodyOf(line)

// The people

/** A part to give: its code (`manager`, `support`, `watcher`), its name, what it may do. */
class RoleChoiceJs internal constructor(role: SessionRole, t: TextsJs) {
  val code: String = role.code
  val label: String = t.texts.people.role(role)
  val tip: String = t.texts.people.roleTip(role)
}

/** The parts a Session-Manager gives by name or address, the first one picked at first. */
fun givenRoles(t: TextsJs): Array<RoleChoiceJs> = GIVEN_ROLES.map { RoleChoiceJs(it, t) }.toTypedArray()

private fun roleOf(code: String): SessionRole = SessionRole.of(code) ?: SessionRole.WATCHER

/**
 * Giving someone part [role] (its code) by the account [userId] picked or a new address [email] (it wins once anything
 * is typed): [ready] to be sent unless [busy], its [body] (`POST …/people`), the button's [label].
 */
class PersonAddJs internal constructor(add: PersonAdd, val label: String) {
  val byAddress: Boolean = add.byAddress
  val ready: Boolean = add.ready
  val body: String = ApiJson.encodeToString(AddPersonRequest.serializer(), add.body)
}

fun personAdd(t: TextsJs, role: String, userId: String?, email: String, busy: Boolean): PersonAddJs =
  personAddOf(roleOf(role), userId, email, busy).let { PersonAddJs(it, watcherAddLabel(t.texts, busy, it.byAddress)) }

/** What adding said: the address invited as [role], or the account (by its name in [choices]) is [role] now. */
fun personAdded(t: TextsJs, choices: WatcherChoicesJs?, role: String, userId: String?, email: String): String =
  personAddedOf(t.texts, choices?.refs.orEmpty(), roleOf(role), userId, email)

/** Person [userId] of session [id]: another part (`PUT`, [roleBody]) or theirs taken (`DELETE`). */
fun personPath(id: String, userId: String): String = personPathOf(id, userId)

fun roleBody(role: String): String = roleBodyOf(roleOf(role))

/** A part a person can get in their panel: its code and its button's word. */
class PartRoleJs internal constructor(val code: String, val label: String)

/** What a person's panel offers: other parts ([roles]), taking theirs ([remove]; `null`: not) and its question. */
class PartChoicesJs internal constructor(c: PartChoices, t: TextsJs) {
  val roles: Array<PartRoleJs> = c.roles.map { PartRoleJs(it.code, t.texts.people.makeRole(it)) }.toTypedArray()
  val remove: String? = c.remove
  val takeAway: String = c.takeAway
}

// The slots

/** An account to pick for a slot: its ID, its name (or address); [invited]: no name yet (muted in a list). */
class UserRefJs internal constructor(internal val r: UserRef) {
  val id: String = r.id
  val label: String = r.label
  val invited: Boolean = r.name == null
}

/** `POST …/manage/invite`'s answer: the account invited. */
fun decodeUserRef(json: String): UserRefJs? = decodeManageAnswer(UserRef.serializer(), json)?.let(::UserRefJs)

/** A list of accounts (`…/people/choices`, the kit's made-up ones). */
fun decodeUserRefs(json: String): Array<UserRefJs>? =
  decodeManageAnswer(ListSerializer(UserRef.serializer()), json)?.map(::UserRefJs)?.toTypedArray()

/** A player's chip in the slots' editor: its text (an invited one so marked) in its hue, its ×'s name. */
class SlotChipJs internal constructor(val id: String, val text: String, val remove: String, label: String) {
  val hue: String = hue(label)
}

/** A slot's editor as changed here; see shared's `SlotEdit`. */
class SlotEditJs internal constructor(e: SlotEdit) {
  val changed: Boolean = e.changed
  val loses: Boolean = e.loses
  val line: String? = e.line
  val chips: Array<SlotChipJs> = e.chips.map { SlotChipJs(it.id, it.text, it.remove, it.label) }.toTypedArray()
  val choices: Array<UserRefJs> = e.choices.map(::UserRefJs).toTypedArray()
  val placeholder: String = e.placeholder
  val pathSafe: Boolean = e.pathSafe
}

/** `POST` slot [slot] of session [id] ([slotBody]). */
fun slotPath(id: String, slot: String): String = slotPathOf(id, slot)

/** Who plays a slot: [ids] unless it is [open]; [hosted] switched (`null`: as it is). */
fun slotBody(ids: Array<String>, open: Boolean, hosted: Boolean?): String = slotPlayersBody(ids.toList(), open, hosted)

/** `POST …/manage/invite`: an address invited from the slots' editor. */
fun inviteBody(email: String): String = inviteBodyOf(email)

/** The question before a slot is saved that someone loses. */
fun slotLosesQuestion(t: TextsJs): QuestionJs = QuestionJs(slotLosesQuestionOf(t.texts))

/** The player picker's list for [query]: the accounts that match, or an address to invite ([invite]). */
class PickerJs internal constructor(val rows: Array<UserRefJs>, val invite: String?)

fun playerPicker(choices: Array<UserRefJs>, query: String): PickerJs {
  val view = playerPickerOf(choices.map { it.r }, query)
  return PickerJs(view.rows.map(::UserRefJs).toTypedArray(), view.invite)
}

// A Minecraft server

/** A Minecraft server's button: its word, its request (`POST` [path], [body]), [clears] its problem when it goes. */
class MinecraftButtonJs internal constructor(b: MinecraftButton) {
  /** `dont_host`, `host_here`, `start`, `stop`. */
  val action: String = b.action.name.lowercase()
  val label: String = b.label
  val path: String = b.path
  val body: String? = b.body
  val clears: Boolean = b.clears
}
