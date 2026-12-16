@file:JsExport

package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.KSerializer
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
import net.eratiem.randogeddon.shared.SpoilerRunView
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.web.NEW_PAGE
import net.eratiem.randogeddon.shared.web.dashboard.FactView
import net.eratiem.randogeddon.shared.web.dashboard.PillView
import net.eratiem.randogeddon.shared.web.dashboard.finishablePill
import net.eratiem.randogeddon.shared.web.dashboard.logicRunning as logicRunningOf
import net.eratiem.randogeddon.shared.web.dashboard.statusPill as worldStatusPill
import net.eratiem.randogeddon.shared.web.manage.LOG_MAX_QUERY
import net.eratiem.randogeddon.shared.web.manage.LOG_MIN_QUERY
import net.eratiem.randogeddon.shared.web.manage.LogOrder
import net.eratiem.randogeddon.shared.web.manage.MISMATCHES_ASK_MS
import net.eratiem.randogeddon.shared.web.manage.PANEL_POLL_MS
import net.eratiem.randogeddon.shared.web.manage.PolledLog
import net.eratiem.randogeddon.shared.web.manage.RUN_LOG_LINES
import net.eratiem.randogeddon.shared.web.manage.SECTION_ASK_MS
import net.eratiem.randogeddon.shared.web.manage.SECTION_ASK_NONE_MS
import net.eratiem.randogeddon.shared.web.manage.SERVER_LOG_LINES
import net.eratiem.randogeddon.shared.web.manage.gatewayLine
import net.eratiem.randogeddon.shared.web.manage.logFindings
import net.eratiem.randogeddon.shared.web.manage.logMarks as logMarksOf
import net.eratiem.randogeddon.shared.web.manage.logicLine
import net.eratiem.randogeddon.shared.web.manage.logicMismatches
import net.eratiem.randogeddon.shared.web.manage.managePath as managePathOf
import net.eratiem.randogeddon.shared.web.manage.minecraftLogSlots
import net.eratiem.randogeddon.shared.web.manage.minecraftRow
import net.eratiem.randogeddon.shared.web.manage.oldPanelUrl as oldPanelUrlOf
import net.eratiem.randogeddon.shared.web.manage.panelPage
import net.eratiem.randogeddon.shared.web.manage.partPanel
import net.eratiem.randogeddon.shared.web.manage.pastLine
import net.eratiem.randogeddon.shared.web.manage.pastRows
import net.eratiem.randogeddon.shared.web.manage.pastSessions
import net.eratiem.randogeddon.shared.web.manage.patchFileRow
import net.eratiem.randogeddon.shared.web.manage.patchFilesSubtitle as patchFilesSubtitleOf
import net.eratiem.randogeddon.shared.web.manage.peopleSubtitle
import net.eratiem.randogeddon.shared.web.manage.personPill
import net.eratiem.randogeddon.shared.web.manage.reopenable as reopenableOf
import net.eratiem.randogeddon.shared.web.manage.runningSessions
import net.eratiem.randogeddon.shared.web.manage.serverView as serverViewOf
import net.eratiem.randogeddon.shared.web.manage.sessionDetails
import net.eratiem.randogeddon.shared.web.manage.sessionSentence
import net.eratiem.randogeddon.shared.web.manage.slotPlan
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
 * The Session-Management panel (`#/manage`, `#/manage/<id>`) as far as the new app shows it: how things stand, read
 * only (changes are still made in the old app's panel). Its answers decoded by ApiJson, what it shows worked out by
 * shared's web/manage/Panel.kt. Times are epoch milliseconds as numbers; colours CSS; paths the origin's (`/api/…`).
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

/**
 * The old app's panel at [page] (a session; `null`: its first page) on this site: [site] is this page's address
 * without its hash; the new app's `next/` is taken off it.
 */
fun oldPanelUrl(site: String, page: String?): String = oldPanelUrlOf(site.replace(Regex("next/?$"), ""), page)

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
 * The panel's page: [picked] from the route while it runs, else the newest running session; `null`: none, or the
 * sessions aren't had yet. The new session's page isn't the new app's (yet): it goes to the newest running one too.
 */
fun managePage(picked: String?, overview: AdminOverviewJs?): String? =
  panelPage(picked?.takeIf { it != NEW_PAGE }, overview?.o)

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

/** A line of a log: its number, its text; [gateway]: the gateway's own (it stands out). */
class LogLineJs internal constructor(l: LogLine) {
  val n: Double = l.n.toDouble()
  val text: String = l.text
  val gateway: Boolean = gatewayLine(l)
}

/**
 * A log as far as it is had, oldest first inside; shown newest first ([newestFirst]). Each change makes a new one
 * (the page keeps the one it shows). [last]: the number to ask a polled log with next (`since=`).
 */
class LogJs internal constructor(internal val lines: List<LogLine>, internal val lastN: Long) {
  val size: Int = lines.size
  val last: Double = lastN.toDouble()
  private var newest: Array<LogLineJs>? = null

  /** Its lines, the newest on top. */
  fun newestFirst(): Array<LogLineJs> =
    newest ?: lines.asReversed().map(::LogLineJs).toTypedArray().also { newest = it }

  /** The lines that contain [query] (any case, at least two characters), as places in [newestFirst]. */
  fun findings(query: String): Array<Int> = logFindings(lines, query).map { lines.size - 1 - it }.toTypedArray()

  /** With a stream's `log` event's lines ([json]); unchanged where it isn't one. */
  fun withStream(json: String): LogJs {
    val part = decodeManageAnswer(LogLines.serializer(), json) ?: return this
    return LogJs(withStreamLines(lines, part.lines), part.last)
  }

  /** With a polled part ([json], asked for `since=`[last]); unchanged where it isn't one. */
  fun withPolled(json: String): LogJs {
    val part = decodeManageAnswer(LogLines.serializer(), json) ?: return this
    val next = withPolledLines(PolledLog(lines, lastN), part)
    return LogJs(next.lines, next.last)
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
)

/** `GET /api/sessions/{id}/manage`: the session as its Session-Managers see it. */
class AdminSessionJs internal constructor(internal val v: AdminSessionView) {
  /** It is had (a session gone has none). */
  val known: Boolean = v.session != null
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
    )
  }.toTypedArray()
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
