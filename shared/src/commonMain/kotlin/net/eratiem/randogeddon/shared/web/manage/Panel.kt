package net.eratiem.randogeddon.shared.web.manage

import net.eratiem.randogeddon.shared.AdminOverview
import net.eratiem.randogeddon.shared.GameServerState
import net.eratiem.randogeddon.shared.GameServerStatus
import net.eratiem.randogeddon.shared.LogLine
import net.eratiem.randogeddon.shared.LogLines
import net.eratiem.randogeddon.shared.LogicProgress
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.MinecraftServerView
import net.eratiem.randogeddon.shared.MinecraftServers
import net.eratiem.randogeddon.shared.MinecraftStatus
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.SessionEntry
import net.eratiem.randogeddon.shared.SessionInfo
import net.eratiem.randogeddon.shared.SessionPerson
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.SlotFile
import net.eratiem.randogeddon.shared.SpoilerProgress
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.WorldPlan
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.i18n.duration
import net.eratiem.randogeddon.shared.i18n.fileSize
import net.eratiem.randogeddon.shared.saveUnreadable
import net.eratiem.randogeddon.shared.web.NEW_PAGE
import net.eratiem.randogeddon.shared.web.Route
import net.eratiem.randogeddon.shared.web.dashboard.allChecked
import net.eratiem.randogeddon.shared.web.dashboard.dotSegment
import net.eratiem.randogeddon.shared.web.dashboard.playTime
import net.eratiem.randogeddon.shared.web.dashboard.roleColor
import net.eratiem.randogeddon.shared.web.dashboard.slotFilePath
import net.eratiem.randogeddon.shared.web.hash
import net.eratiem.randogeddon.shared.web.pathSegment
import net.eratiem.randogeddon.shared.web.running
import net.eratiem.randogeddon.shared.web.statusColor

/*
 * The Session-Management panel (`#/manage`, `#/manage/<id>`) as far as it shows how things stand: which session's page
 * is shown, the switch's lines, the session's state and its game server, its people and slots, the spoiler log's
 * run, the logic, the Minecraft servers, the seed's files, the logs (newest on top, searched), support's card, the
 * finished sessions and their overview. Copied in 0.25.7 for the new web app from the old web app's manage/
 * (Admin.kt, SessionSwitch.kt, RunningSession.kt, People.kt, SlotsSection.kt, SpoilerRunSection.kt, LogicSection.kt,
 * MinecraftSection.kt, PanelLogs.kt, PastSessionsAdmin.kt), ui/LogView.kt and api/AdminRepository.kt, which keep their
 * own copy until the old app goes. Its actions are the old app's still. Colours by their names in ThemeColors.
 */

/** How often the panel asks for its sessions (the game servers' states move on by themselves). */
const val PANEL_POLL_MS = 15_000L

/** As many lines as the gateway keeps of a game server's output; the panel shows them a page at a time. */
const val SERVER_LOG_LINES = 10_000

/** How many lines of a spoiler log's run, of the logic's log and of each Minecraft server's log the page keeps. */
const val RUN_LOG_LINES = 20_000

/** How often the spoiler log's run, the logic and the Minecraft servers are asked about; without one, rarely. */
const val SECTION_ASK_MS = 3_000L
const val SECTION_ASK_NONE_MS = 60_000L

/** How often the logic's section asks which slots' rebuild doesn't fit the seed (the session's whole state). */
const val MISMATCHES_ASK_MS = 15_000L

/** A log's search looks for at least this many characters, at most [LOG_MAX_QUERY]. */
const val LOG_MIN_QUERY = 2
const val LOG_MAX_QUERY = 100

/** The order of the log's tabs: the game server's, the spoiler log's run, the logic's, the Minecraft servers'. */
object LogOrder {
  const val GAME_SERVER = 0
  const val SPOILER = 1
  const val LOGIC = 2
  const val MINECRAFT = 10
}

/** The user is [session]'s support and nothing more: they help its players, they don't manage it. */
fun supportOnly(session: SessionEntry, administrator: Boolean): Boolean =
  !administrator && session.myRole == SessionRole.SUPPORT

/**
 * The panel's page: [picked] from the route (a session, [NEW_PAGE]); a session that isn't running (gone, finished)
 * or none picked goes to the newest running one; with none running, to none. `null` too until [overview] is there.
 */
fun panelPage(picked: String?, overview: AdminOverview?): String? {
  val all = overview?.sessions.orEmpty()
  return when {
    picked == NEW_PAGE -> NEW_PAGE
    picked != null && all.any { it.id == picked && it.status.running } -> picked
    overview == null -> null
    else -> all.firstOrNull { it.status.running }?.id
  }
}

/** The panel's running sessions, the switch's choices, the newest first (as the overview has them). */
fun runningSessions(overview: AdminOverview?): List<SessionEntry> =
  overview?.sessions.orEmpty().filter { it.status.running }

/** The finished sessions below the frame: not the ones the user only supports. */
fun pastSessions(overview: AdminOverview?, administrator: Boolean): List<SessionEntry> =
  overview?.sessions.orEmpty().filter { !it.status.running && !supportOnly(it, administrator) }

/**
 * [overview] with session [id]'s game server as [server] has it (its stream, as the game server's block shows it);
 * unchanged without one. The list's state is up to half a minute behind its stream.
 */
fun withServer(overview: AdminOverview?, id: String?, server: GameServerState?): AdminOverview? =
  if (overview == null || id == null || server == null) overview
  else overview.copy(sessions = overview.sessions.map { if (it.id == id) it.copy(server = server) else it })

/** A session in the switch's list: how it stands, how far it got, its game server, who is online. */
fun switchDetails(t: Texts, session: SessionEntry, date: (Long) -> String): String = listOfNotNull(
  t.sessions.status(session.status),
  "${t.decimal(session.percent)}%",
  session.server?.let {
    if (it.saveUnreadable) t.sessionAdmin.serverSaveUnreadable else t.sessionAdmin.server(it.status)
  },
  session.online.takeIf { it > 0 }?.let { t.sessions.online(it) },
  session.finishedAt?.let { t.sessions.finishedOn(date(it)) },
).joinToString(" · ")

/** How [session] stands (as the switch says it), and how many of the gateway's game servers are in use. */
fun stateLines(t: Texts, session: SessionEntry?, overview: AdminOverview?, date: (Long) -> String): List<String> {
  val all = overview?.sessions.orEmpty()
  return listOfNotNull(
    session?.let { switchDetails(t, it, date) }?.replaceFirstChar { it.uppercase() },
    overview?.let { t.sessionAdmin.sessionsRunning(all.count { s -> s.status.running }, it.inUse, it.capacity) },
  )
}

/** Archipelago's release, when it was created, the main options: the session section's subtitle (`…` until known). */
fun sessionDetails(t: Texts, session: SessionInfo?, date: (Long) -> String): String = session?.let { s ->
  listOfNotNull(
    s.apVersion?.let { t.sessionAdmin.archipelagoVersion(it) } ?: t.sessionAdmin.deployedWithCli,
    s.createdAt?.let { t.sessionAdmin.created(date(it)) },
    s.options?.let { o ->
      listOfNotNull(
        if (o.pointHints) t.sessionAdmin.pointHints(o.hintCost) else null,
        if (o.autoHints) t.sessionAdmin.automaticHints else null,
        t.sessionAdmin.releaseMode(o.releaseMode),
      ).joinToString(", ")
    },
  ).joinToString(" · ")
} ?: "…"

/** When a finished session is deleted by itself, or that it isn't. */
fun deletion(t: Texts, deletesAt: Long?, keep: Boolean, date: (Long) -> String): String? = when {
  keep -> t.sessionAdmin.autoDeletionDisabled
  deletesAt != null -> t.sessionAdmin.deletedAutomaticallyOn(date(deletesAt))
  else -> null
}

/** Reopening is possible until [until]; `null`: not at all (it was completed). */
fun reopenable(until: Long?, now: Long): Boolean = until != null && now < until

/**
 * How the session stands in its section: finished (complete or paused, when, whether it can be reopened, its
 * deletion), or that it ends by itself soon; `null`: it runs.
 */
fun sessionSentence(
  t: Texts,
  session: SessionInfo,
  now: Long,
  date: (Long) -> String,
  clock: (Long) -> String,
): String? {
  val finishedAt = session.finishedAt
  val finishesAt = session.finishesAt
  val until = session.reopenUntil
  // By the counts: a big session's rounded percentage would say 100 with a check or two left
  val complete = allChecked(session.checked, session.total)
  return when {
    finishedAt != null -> listOfNotNull(
      t.sessionAdmin.finishedSentence(complete, date(finishedAt)),
      when {
        until == null -> t.sessionAdmin.completedNoReopen
        reopenable(until, now) -> t.sessionAdmin.reopenUntilSentence(date(until))
        else -> t.sessionAdmin.pausedTooLong
      },
      deletion(t, session.deletesAt, session.keep, date)?.let { t.sessionAdmin.onceNewer(it) },
    ).joinToString(" ")
    finishesAt != null -> t.sessionAdmin.endsByItselfAt(clock(finishesAt))
    else -> null
  }
}

/**
 * The session's game server as its block says it: its state's pill ([pill] in [pillColor]) and its uptime's
 * ([uptime]; `null`: none), its details line, why the gateway can't be reached ([problem]) and, while it has failed,
 * its own last line saying why ([failedBecause]).
 */
data class ServerView(
  val pill: String,
  val pillColor: String,
  val uptime: String?,
  val details: String,
  val problem: String?,
  val failedBecause: String?,
)

/** A line the gateway wrote into a game server's output itself (it stands out in its log). */
fun gatewayLine(line: LogLine): Boolean = line.text.startsWith("[gateway]")

/** [state] (`null`: not known yet) at [now]; [problem]: the gateway can't be reached; [log]: its output so far. */
fun serverView(t: Texts, state: GameServerState?, problem: String?, now: Long, log: List<LogLine>): ServerView {
  val status = state?.status
  val pill = when {
    problem != null -> t.panel.gatewayUnreachable
    status == null -> "…"
    state?.saveUnreadable == true -> t.panel.saveUnreadable
    else -> t.panel.status(status)
  }
  val color = when (status) {
    GameServerStatus.RUNNING -> "ok"
    GameServerStatus.STARTING -> "useful"
    GameServerStatus.CRASHED, GameServerStatus.FAILED -> "trap"
    GameServerStatus.IDLE -> "muted"
    GameServerStatus.STOPPED, GameServerStatus.NO_SEED, null -> if (problem != null) "trap" else "muted"
  }
  val details = listOfNotNull(
    state?.seed?.let { t.panel.seedFile(it) } ?: t.panel.runByGateway,
    state?.lastExitCode?.let { t.panel.lastExitCode(it) },
    state?.restarts?.takeIf { it > 0 }?.let { t.panel.restarts(it) },
  ).joinToString(" · ")
  // Failed (ended again and again, or once for a save it can't read): its own last line says why
  val lastLine = if (status != GameServerStatus.FAILED) null else log.lastOrNull { !gatewayLine(it) }?.text
  return ServerView(
    pill, color, state?.since?.let { t.panel.up(t.duration(now - it)) }, details, problem,
    lastLine?.let { t.panel.failedBecause(it) },
  )
}

/**
 * The game server's log with the lines of a stream's `log` event added: after a gateway restart the numbers start at 1
 * again (the log starts over); at most [max] lines, the oldest dropped.
 */
fun withStreamLines(log: List<LogLine>, lines: List<LogLine>, max: Int = SERVER_LOG_LINES): List<LogLine> {
  val start = if (lines.isNotEmpty() && log.isNotEmpty() && lines.first().n <= log.last().n) emptyList() else log
  return (start + lines).takeLast(max)
}

/** A polled log as far as it is had: its [lines] and the number to ask with next time ([last]). */
data class PolledLog(val lines: List<LogLine>, val last: Long)

/**
 * [log] with [part] (asked for with `since=`[log]'s last) added: a log whose numbers start again (a new run, built
 * again) is had from its start, asked for next time when [part] is behind; at most [max] lines.
 */
fun withPolledLines(log: PolledLog, part: LogLines, max: Int = RUN_LOG_LINES): PolledLog {
  val behind = part.last < log.last
  val lines = log.lines
  val start = if (behind || (part.lines.isNotEmpty() && lines.isNotEmpty() && part.lines.first().n <= lines.last().n)) {
    emptyList()
  } else lines
  if (behind) return PolledLog(start, 0L)
  return PolledLog((start + part.lines).takeLast(max), part.last)
}

/**
 * A Minecraft server's log with [part] added (each server numbers its own lines): one that starts again (its numbers
 * below what was had) is forgotten and had from its start next time (`null`); at most [max] lines.
 */
fun withMinecraftLines(log: PolledLog?, part: LogLines, max: Int = RUN_LOG_LINES): PolledLog? {
  val from = log?.last ?: 0L
  if (part.last < from) return null
  val new = part.lines.filter { it.n > from }
  return PolledLog((log?.lines.orEmpty() + new).takeLast(max), maxOf(from, part.last))
}

/** The lines of [lines] (oldest first) that contain [query] (any case), newest first, as indices into [lines]. */
fun logFindings(lines: List<LogLine>, query: String): List<Int> {
  val q = query.trim()
  if (q.length < LOG_MIN_QUERY) return emptyList()
  return (lines.size - 1 downTo 0).filter { lines[it].text.contains(q, ignoreCase = true) }
}

/** Where [text] has [query] (trimmed, any case): its starts; nothing for less than [LOG_MIN_QUERY] characters. */
fun logMarks(text: String, query: String): List<Int> {
  val q = query.trim()
  if (q.length < LOG_MIN_QUERY) return emptyList()
  return buildList {
    var at = text.indexOf(q, 0, ignoreCase = true)
    while (at >= 0) {
      add(at)
      at = text.indexOf(q, at + q.length, ignoreCase = true)
    }
  }
}

/** The people's section's subtitle: how many of each role, in the roles' order (`…` until they are known). */
fun peopleSubtitle(t: Texts, people: List<SessionPerson>?): String =
  people.orEmpty().groupBy { it.role }.entries.sortedBy { it.key.ordinal }
    .joinToString(" · ") { (role, all) -> t.people.roleCount(role, all.size) }.ifEmpty { "…" }

/** A person of the session as their pill shows them: their name (deleted: so marked), their role and its colour. */
data class PersonPillView(
  val id: String,
  val name: String,
  val account: String,
  val deleted: Boolean,
  val role: String,
  val roleColor: String,
)

fun personPill(t: Texts, person: SessionPerson): PersonPillView = PersonPillView(
  person.id,
  if (person.deleted) t.dashboard.deleted(person.name) else person.name,
  t.dashboard.account(person.id, person.deleted),
  person.deleted,
  t.people.role(person.role),
  roleColor(person.role),
)

/** A person's slot in their panel: its game, state, how far, the logic's flag where its goal is in reach. */
data class PartSlotView(
  val name: String,
  val game: String,
  val locked: Boolean,
  val status: String?,
  val statusColor: String?,
  val finishable: Boolean,
  val line: String?,
  val fraction: Double,
)

/**
 * One person's panel, read-only: their part, how far they are in the session ([summary]'s person of their account or
 * name; `null` facts while it isn't had) and their slots. [lastManager]: the session's only Session-Manager.
 */
data class PartPanelView(
  val name: String,
  val role: String,
  val roleColor: String,
  val percent: String?,
  val fraction: Double,
  val progress: String?,
  val goals: String?,
  val goalsDone: Boolean,
  val played: String?,
  val lastSeen: String?,
  val online: Boolean,
  val slots: List<PartSlotView>,
  val lastManager: Boolean,
)

fun partPanel(
  t: Texts,
  person: SessionPerson,
  people: List<SessionPerson>,
  summary: Summary?,
  now: Long,
  date: (Long) -> String,
  clock: (Long) -> String,
): PartPanelView {
  val stats = summary?.people?.firstOrNull { it.userId == person.id || (it.userId == null && it.name == person.name) }
  val worlds = summary?.players.orEmpty().filter { it.name in person.slots }
  return PartPanelView(
    name = if (person.deleted) t.dashboard.deleted(person.name) else person.name,
    role = t.people.role(person.role),
    roleColor = roleColor(person.role),
    percent = stats?.let { "${t.decimal(it.percent)}%" },
    fraction = (stats?.percent ?: 0.0) / 100,
    progress = stats?.let { "${it.checked} / ${it.total}" },
    goals = stats?.let { "${it.goals} / ${worlds.size}" },
    goalsDone = (stats?.goals ?: 0) > 0,
    played = stats?.let { t.duration(worlds.sumOf { w -> playTime(w, now) }) },
    lastSeen = stats?.let {
      "${t.people.lastSeenLabel}: " + when {
        it.online -> t.people.nowOnline
        else -> it.lastActivity?.let(date) ?: t.people.never
      }
    },
    online = stats?.online == true,
    slots = person.slots.map { slot ->
      val w = worlds.firstOrNull { it.name == slot }
      PartSlotView(
        slot, w?.game.orEmpty(), w?.status == PlayerStatus.LOCKED, w?.let { t.dashboard.status(it.status) },
        w?.let { net.eratiem.randogeddon.shared.web.dashboard.statusColor(it.status) },
        w != null && net.eratiem.randogeddon.shared.web.showsFinishable(w),
        w?.let { t.dialogs.slotLine(it.checked, it.total, t.duration(playTime(it, now)), it.goalAt?.let(clock)) },
        (w?.percent ?: 0.0) / 100,
      )
    },
    lastManager = person.role == SessionRole.MANAGER && people.count { it.role == SessionRole.MANAGER } <= 1,
  )
}

/** A slot's player as its chip shows them: [text] (an invited one so marked) in the hue of [name]. */
data class SlotPlayer(val name: String, val text: String)

/** A slot of the slots' section, read-only: who may play it (their chips), open to all, hosted, and its line. */
data class SlotPlanView(
  val name: String,
  val players: List<SlotPlayer>,
  val open: Boolean,
  val hosted: Boolean,
  val line: String?,
)

/**
 * [world] as its section shows it: its players by their names as [people] (the accounts a session can be played by)
 * have them, an invited one by its address, so marked; the line of an open or hosted slot.
 */
fun slotPlan(t: Texts, world: WorldPlan, people: List<UserRef>): SlotPlanView = SlotPlanView(
  world.name,
  if (world.open) emptyList() else world.userIds.map { id ->
    val user = people.firstOrNull { it.id == id }
    val name = user?.label ?: id
    SlotPlayer(name, if (user != null && user.name == null) t.sessionAdmin.invitedName(name) else name)
  },
  world.open,
  world.hosted,
  when {
    world.open -> if (world.hosted) t.sessionAdmin.openHostedLine else t.sessionAdmin.openLine
    world.hosted -> t.sessionAdmin.hostedPlayersLine
    else -> null
  },
)

/** The spoiler log's run as its section says it: a line in [color], [working] (an arc going round) with its pill. */
data class SpoilerRunLine(val text: String, val color: String, val working: Boolean, val pill: String?)

fun spoilerRunLine(t: Texts, progress: SpoilerProgress): SpoilerRunLine {
  val s = t.sessionAdmin
  val running = progress.running
  val stopped = progress.stopped
  return when {
    stopped != null -> SpoilerRunLine(s.spoilerStopped(progress.level, stopped), "trap", false, null)
    progress.paused -> SpoilerRunLine(s.spoilerPaused, "muted", false, null)
    running != null ->
      SpoilerRunLine(
        s.spoilerWorking(running), "text", true, progress.cpu?.let(s::generationWorkingCpu) ?: s.generationWorking,
      )
    else -> SpoilerRunLine(s.spoilerWaiting, "muted", false, null)
  }
}

/** The logic's state as its section says it: a dot in [dot] (or an arc going round: [working]), its line. */
data class LogicLine(val text: String, val color: String, val dot: String, val working: Boolean)

fun logicLine(t: Texts, progress: LogicProgress): LogicLine = LogicLine(
  t.sessionAdmin.logicState(progress.status, progress.problem),
  if (progress.status == LogicStatus.FAILED) "trap" else "text",
  when (progress.status) {
    LogicStatus.STARTING, LogicStatus.RUNNING -> "ok"
    LogicStatus.STOPPED -> "muted"
    LogicStatus.FAILED -> "trap"
  },
  progress.status == LogicStatus.STARTING,
)

/**
 * The logic's warning: the slots whose rebuild doesn't fit the seed ([summary]'s), each with the logic's reason where
 * there is one (the tracker leaves it empty for whoever may not read it); `null`: every slot fits.
 */
fun logicMismatches(t: Texts, summary: Summary?): String? {
  val off = summary?.players.orEmpty().mapNotNull { w -> w.logicMismatch?.let { w.name to it } }
  if (off.isEmpty()) return null
  val lines = off.map { (slot, reason) -> if (reason.isEmpty()) "• $slot" else "• $slot: $reason" }
  return (listOf(t.sessionAdmin.logicMismatches(off.size)) + lines).joinToString("\n")
}

/** A hosted Minecraft server's row: its slot, a dot in [dot] (or [working]), its line in [lineColor], its problem. */
data class MinecraftRow(
  val slot: String,
  val dot: String,
  val working: Boolean,
  val line: String,
  val lineColor: String,
  val problem: String?,
)

fun minecraftRow(t: Texts, server: MinecraftServerView): MinecraftRow = MinecraftRow(
  server.slot,
  when (server.status) {
    MinecraftStatus.STARTING, MinecraftStatus.RUNNING -> "ok"
    MinecraftStatus.ASLEEP -> "muted"
    MinecraftStatus.CRASHED -> "trap"
  },
  server.status == MinecraftStatus.STARTING,
  if (server.direct) t.sessionAdmin.minecraftState(server.status, server.players.joinToString())
  else t.sessionAdmin.minecraftNotDirect,
  if (server.direct && server.status == MinecraftStatus.CRASHED) "trap" else "muted",
  server.problem,
)

/** The Minecraft servers whose logs are shown ([administrator] only): run here ([MinecraftServerView.direct]). */
fun minecraftLogSlots(servers: MinecraftServers?, administrator: Boolean): List<String> =
  if (!administrator) emptyList() else servers?.servers.orEmpty().filter { it.direct }.map { it.slot }

/** A seed's file in the files' section: its slot's pill, its name, its size, its download (`null`: none). */
data class PatchFileRow(val slot: String, val hue: String, val name: String, val size: String, val path: String?)

fun patchFileRow(t: Texts, id: String, file: SlotFile): PatchFileRow = PatchFileRow(
  file.slotName ?: t.sessionAdmin.slotNumber(file.slot),
  file.slotName ?: file.name,
  file.name,
  t.fileSize(file.size),
  // `.` or `..` would be resolved away in the path (encoded too): no download for such a name
  if (dotSegment(file.name)) null else "/" + slotFilePath(id, file.name),
)

/** The files' section's subtitle (`…` until they are known). */
fun patchFilesSubtitle(t: Texts, files: List<SlotFile>?): String =
  if (files == null) "…" else t.sessionAdmin.patchFilesSubtitle(files.size)

/** Support's card's line: the session, how far it got, its slots. */
fun supportLine(t: Texts, session: SessionEntry): String =
  "${session.id} · ${t.decimal(session.percent)}% · ${t.sessions.slots(session.slots)}"

/** A session's state as its pill shows it: its word and its colour. */
data class StatusPillView(val text: String, val color: String)

fun statusPill(t: Texts, session: SessionEntry): StatusPillView =
  StatusPillView(t.sessions.status(session.status), statusColor(session.status))

/** A finished session's line in the list: when and by whom it finished, how far it got, its deletion. */
fun pastLine(t: Texts, past: SessionEntry, date: (Long) -> String): String = listOfNotNull(
  past.finishedAt?.let { t.sessionAdmin.finishedOn(date(it), past.finishedBy) },
  "${t.decimal(past.percent)}%",
  deletion(t, past.deletesAt, past.keep, date),
).joinToString(" · ")

/** A finished session's overview: its facts' rows (label, value) under its numbers. */
fun pastRows(t: Texts, past: SessionEntry, now: Long, date: (Long) -> String): List<Pair<String, String>> {
  val s = t.sessionAdmin
  val until = past.reopenUntil
  return listOfNotNull(
    past.createdAt?.let { s.createdLabel to date(it) },
    s.finishedLabel to s.finishedValue(past.finishedAt?.let(date), past.finishedBy),
    s.reopenLabel to when {
      until == null -> s.reopenNotPossible
      reopenable(until, now) -> s.reopenPossibleUntil(date(until))
      else -> s.reopenNoLonger
    },
    s.deletionLabel to (deletion(t, past.deletesAt, past.keep, date) ?: s.notAutomatic),
  )
}

/**
 * The old app's panel at [page] (a session; `null`: its first page) on the site's page [site] (without its hash and
 * without the new app's `next/`): where changes are still made.
 */
fun oldPanelUrl(site: String, page: String?): String = site + Route.Admin(page).hash

/** The panel's requests under session [id]: `manage`, `manage/stream`, `people`, `files`, … */
fun managePath(id: String, rest: String): String = "/api/sessions/${id.pathSegment()}/$rest"
