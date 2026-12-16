package net.eratiem.randogeddon.shared.web.manage

import net.eratiem.randogeddon.shared.AddPersonRequest
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.CommandRequest
import net.eratiem.randogeddon.shared.EmailAddresses
import net.eratiem.randogeddon.shared.GameServerState
import net.eratiem.randogeddon.shared.GameServerStatus
import net.eratiem.randogeddon.shared.InviteRequest
import net.eratiem.randogeddon.shared.KeepRequest
import net.eratiem.randogeddon.shared.KeepRunningRequest
import net.eratiem.randogeddon.shared.LogicProgress
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.MinecraftDirectRequest
import net.eratiem.randogeddon.shared.MinecraftServerView
import net.eratiem.randogeddon.shared.MinecraftStatus
import net.eratiem.randogeddon.shared.RoleRequest
import net.eratiem.randogeddon.shared.SessionInfo
import net.eratiem.randogeddon.shared.SessionPeople
import net.eratiem.randogeddon.shared.SessionPerson
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.SlotPlayersRequest
import net.eratiem.randogeddon.shared.SpoilerProgress
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.WorldPlan
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.web.dashboard.allChecked
import net.eratiem.randogeddon.shared.web.dashboard.dotSegment
import net.eratiem.randogeddon.shared.web.dashboard.watcherAdd
import net.eratiem.randogeddon.shared.web.pathSegment

/*
 * The Session-Management panel's actions: what a session, its game server, a person, a slot, the spoiler log's run,
 * the logic and a Minecraft server offer to do, the questions asked before what can't be undone, and the requests'
 * paths and bodies. Copied in 0.25.8 for the new web app from the old web app's manage/ (RunningSession.kt's
 * SessionSummary, Admin.kt's ServerControls and ConsoleSection, People.kt's PeopleSection, AddPerson and PersonPanel,
 * SlotsSection.kt's SlotEditor, SlotRows.kt's PlayerPicker and UserChip, SpoilerRunSection.kt, LogicSection.kt,
 * MinecraftSection.kt, PastSessionsAdmin.kt), which keep their own copy until the old app goes.
 */

/** A question asked in place of the buttons before something is done: its words, its yes, red if [danger]. */
data class Question(val text: String, val yes: String, val danger: Boolean)

// The requests' bodies

fun keepBody(keep: Boolean): String = ApiJson.encodeToString(KeepRequest.serializer(), KeepRequest(keep))

fun keepRunningBody(keepRunning: Boolean): String =
  ApiJson.encodeToString(KeepRunningRequest.serializer(), KeepRunningRequest(keepRunning))

fun commandBody(line: String): String = ApiJson.encodeToString(CommandRequest.serializer(), CommandRequest(line))

fun roleBody(role: SessionRole): String = ApiJson.encodeToString(RoleRequest.serializer(), RoleRequest(role))

/** An invitation from the slots' editor: the address as typed, trimmed; no name suggested. */
fun inviteBody(email: String): String =
  ApiJson.encodeToString(InviteRequest.serializer(), InviteRequest(email.trim(), null))

fun minecraftDirectBody(direct: Boolean): String =
  ApiJson.encodeToString(MinecraftDirectRequest.serializer(), MinecraftDirectRequest(direct))

/** Who plays a slot now: [userIds] unless it is [open] (then none); [hosted] as it is when `null`. */
fun slotPlayersBody(userIds: List<String>, open: Boolean, hosted: Boolean?): String =
  ApiJson.encodeToString(
    SlotPlayersRequest.serializer(), SlotPlayersRequest(if (open) emptyList() else userIds, open, hosted),
  )

/** An Administrator's: session [id]'s game server keeps running without players (`PUT`). */
fun keepRunningPath(id: String): String = "/api/admin/sessions/${id.pathSegment()}/keep-running"

/** Person [userId] of session [id]: another part (`PUT`), or theirs taken (`DELETE`). */
fun personPath(id: String, userId: String): String = managePath(id, "people/${userId.pathSegment()}")

/** Slot [slot] of session [id]: who plays it, open to all, hosted (`POST`). */
fun slotPath(id: String, slot: String): String = managePath(id, "manage/slots/${slot.pathSegment()}")

// The session

/** A finished session's auto-deletion: its button's word, and the question before it is switched. */
data class KeepChoice(val label: String, val question: Question)

fun keepChoice(t: Texts, keep: Boolean): KeepChoice {
  val s = t.sessionAdmin
  return KeepChoice(
    if (keep) s.enableAutoDeletion else s.disableAutoDeletion,
    Question(if (keep) s.confirmEnable else s.confirmDisable, if (keep) s.yesEnable else s.yesDisable, danger = false),
  )
}

/**
 * A session's line of actions in its *State and Control*: a finished one can be reopened ([reopen]) while it can be;
 * one that ends by itself soon can be ended now or not ([ending]); a running one paused or ended ([finish]: the
 * button's word, its tip, asked first). Every one can be deleted (asked first); a finished one's auto-deletion
 * switched ([keep]); a running one's game server kept running without players by an Administrator ([keepRunning]:
 * its state; `null`: not offered).
 */
data class SessionControls(
  val reopen: Boolean,
  val ending: Boolean,
  val finish: String?,
  val finishTip: String?,
  val finishQuestion: Question,
  val deleteQuestion: Question,
  val keep: KeepChoice?,
  val keepRunning: Boolean?,
)

fun sessionControls(t: Texts, session: SessionInfo, now: Long, administrator: Boolean): SessionControls {
  val s = t.sessionAdmin
  val finished = session.finishedAt != null
  val ending = !finished && session.finishesAt != null
  // By the counts: a big session's rounded percentage would say 100 with a check or two left
  val complete = allChecked(session.checked, session.total)
  return SessionControls(
    reopen = finished && reopenable(session.reopenUntil, now),
    ending = ending,
    finish = if (finished || ending) null else if (complete) s.endSession else s.pauseSession,
    finishTip = if (finished || ending) null else if (complete) t.tips.end else t.tips.pause,
    finishQuestion = Question(
      if (complete) s.confirmEnd else s.confirmPause, if (complete) s.yesEnd else s.yesPause, danger = true,
    ),
    deleteQuestion = Question(
      if (finished) s.confirmDeleteFinished else s.confirmDeleteRunning, s.yesDelete, danger = true,
    ),
    keep = if (finished) keepChoice(t, session.keep) else null,
    keepRunning = if (!finished && administrator) session.keepRunning else null,
  )
}

/** The question before a finished session is deleted from the list below the frame. */
fun deleteFinishedQuestion(t: Texts): Question =
  Question(t.sessionAdmin.confirmDeleteFinished, t.sessionAdmin.yesDelete, danger = true)

/** The question before a running session's spoiler log is shown (it spoils the seed). */
fun spoilerQuestion(t: Texts): Question = Question(t.sessionAdmin.confirmSpoiler, t.sessionAdmin.showIt, danger = true)

// The game server

/** Its buttons as [state] has it: *Start* while it doesn't run, *Stop* and *Restart* (asked first) while it does. */
data class ServerControls(val start: Boolean, val stop: Boolean)

fun serverControls(state: GameServerState?): ServerControls {
  val running = state?.status == GameServerStatus.RUNNING || state?.status == GameServerStatus.STARTING
  return ServerControls(start = !running, stop = running)
}

/** Stop and restart end every running game: asked once more. */
fun serverQuestion(t: Texts, restart: Boolean): Question =
  Question(t.panel.confirm(restart), t.panel.yes(restart), danger = true)

// The people

/** The parts a Session-Manager gives (players come with the slots), the first one picked at first. */
val GIVEN_ROLES: List<SessionRole> = listOf(SessionRole.WATCHER, SessionRole.SUPPORT, SessionRole.MANAGER)

/**
 * Someone gets [role]: by the account [userId] picked or a new address [email] (it wins once anything is typed).
 * [ready] to be sent unless [busy]; [body] what is sent (`POST …/people`).
 */
data class PersonAdd(val byAddress: Boolean, val address: String, val ready: Boolean, val body: AddPersonRequest)

fun personAdd(role: SessionRole, userId: String?, email: String, busy: Boolean): PersonAdd {
  val add = watcherAdd(userId, email, busy)
  return PersonAdd(add.byAddress, add.address, add.ready, AddPersonRequest(role, add.body.userId, add.body.email))
}

/** What adding said: the address invited as [role], or the account ([choices]' name for [userId]) is [role] now. */
fun personAdded(t: Texts, choices: List<UserRef>, role: SessionRole, userId: String?, email: String): String {
  val add = personAdd(role, userId, email, busy = false)
  if (add.byAddress) return t.people.invited(add.address, role)
  return t.people.isNow(choices.firstOrNull { it.id == userId }?.label ?: add.address, role)
}

/**
 * What a person's panel offers: the parts they can get ([roles]: none where their part isn't to be changed), taking
 * theirs ([remove]: the button's word; `null`: not offered) with its question ([takeAway]). Their own Session-Manager
 * part isn't theirs to take (unless an Administrator), the last one's nobody's (the tracker refuses both too); a
 * player gets a part besides their slots, but not watcher.
 */
data class PartChoices(val roles: List<SessionRole>, val remove: String?, val takeAway: String)

fun partChoices(t: Texts, person: SessionPerson, people: SessionPeople): PartChoices {
  val managers = people.people.count { it.role == SessionRole.MANAGER }
  val mayLeave = person.role != SessionRole.MANAGER ||
    (managers > 1 && (person.id != people.you || people.mayLeave))
  val roles = if (!mayLeave) emptyList() else listOf(SessionRole.MANAGER, SessionRole.SUPPORT, SessionRole.WATCHER)
    .filter { it != person.role && (person.slots.isEmpty() || it != SessionRole.WATCHER) }
  val remove = when {
    person.role == SessionRole.PLAYER || !mayLeave -> null
    person.slots.isEmpty() -> t.people.remove
    else -> t.people.onlyPlayer
  }
  return PartChoices(roles, remove, t.people.takeAway(person.role))
}

// The slots

/** How many accounts the player picker lists at most (its search finds the others). */
const val PICKER_AT_MOST = 200

/** A player's chip in the slots' editor: [label] (its hue's name), [text] as shown (an invited one so marked). */
data class SlotChip(val id: String, val label: String, val text: String, val remove: String)

/**
 * The slots' editor of [world] as changed here ([ids], [open]): whether it was [changed] (its *Save* shown), whether
 * someone [loses] it (no longer open, or a player taken off: asked first, in red), the line of an open or hosted slot,
 * its players' chips, the accounts still to pick ([choices], of [people]) and the picker's word. A slot named `.` or
 * `..` can't be named in a request's path (the browser resolves it away, encoded too): not [pathSafe].
 */
data class SlotEdit(
  val changed: Boolean,
  val loses: Boolean,
  val line: String?,
  val chips: List<SlotChip>,
  val choices: List<UserRef>,
  val placeholder: String,
  val pathSafe: Boolean,
)

fun slotEdit(t: Texts, world: WorldPlan, ids: List<String>, open: Boolean, people: List<UserRef>): SlotEdit {
  val s = t.sessionAdmin
  val saved = world.userIds
  return SlotEdit(
    changed = open != world.open || ids.toSet() != saved.toSet(),
    loses = (world.open && !open) || (!open && !world.open && (saved - ids.toSet()).isNotEmpty()),
    line = when {
      open -> if (world.hosted) s.openHostedLine else s.openLine
      world.hosted -> s.hostedPlayersLine
      else -> null
    },
    chips = ids.map { id ->
      val user = people.firstOrNull { it.id == id }
      val label = user?.label ?: id
      SlotChip(id, label, if (user?.name == null) s.invitedName(label) else label, s.removeItem(label))
    },
    choices = people.filter { it.id !in ids },
    placeholder = if (ids.isEmpty()) s.addPlayer else s.addAnother,
    pathSafe = !dotSegment(world.name),
  )
}

/** The questions of a slot's *Hosted*: on asked once, off twice (a directly hosted Minecraft server stops). */
fun hostedQuestions(t: Texts, world: WorldPlan): List<Question> {
  val s = t.sessionAdmin
  return listOf(
    Question(s.hostedOnQuestion, s.yesHosted, danger = true),
    Question(s.hostedOffQuestion(world.direct), s.yesNotHosted, danger = true),
    Question(s.hostedOffSure, s.yesNotHosted, danger = true),
  )
}

/** Before a slot is saved that someone loses: they lose its connection (a new password). */
fun slotLosesQuestion(t: Texts): Question =
  Question(t.sessionAdmin.slotLosesQuestion, t.sessionAdmin.slotLosesYes, danger = true)

/**
 * The player picker's list for [query]: the accounts of [choices] whose name has it (any case), at most
 * [PICKER_AT_MOST]; none matching, a valid address offers its invitation ([invite]).
 */
data class PickerView(val rows: List<UserRef>, val invite: String?)

fun playerPicker(choices: List<UserRef>, query: String): PickerView {
  val rows = choices.filter { query.isBlank() || it.label.contains(query.trim(), ignoreCase = true) }
    .take(PICKER_AT_MOST)
  val address = EmailAddresses.normalize(query)
  return PickerView(rows, if (rows.isEmpty() && EmailAddresses.valid(address)) address else null)
}

// The sections that ask by themselves

/** A stopped spoiler log's run is tried again by its Session-Managers and Administrators (not support). */
fun spoilerRetryOffered(progress: SpoilerProgress?, base: String): Boolean =
  base == "manage" && progress?.stopped != null

/** The logic is built again on request, not while it is being built (nor twice at once). */
fun logicRebuildOffered(progress: LogicProgress?): Boolean =
  progress != null && progress.status != LogicStatus.STARTING

/** What a Minecraft server's button does: its server no longer hosted here, hosted here, started, stopped. */
enum class MinecraftAction { DONT_HOST, HOST_HERE, START, STOP }

/**
 * A Minecraft server's button: its word, its request ([path], [body]; `POST`), and whether its success takes the
 * server's last problem away ([clears]: not a stop's, as the old one).
 */
data class MinecraftButton(
  val action: MinecraftAction,
  val label: String,
  val path: String,
  val body: String?,
  val clears: Boolean,
)

/**
 * [server]'s buttons in session [id]: hosted here, *Don't host here* (its server stops); else *Host here* for
 * Administrators only (the tracker refuses it to anyone else too); while [hosting] and hosted here, *Start* or *Stop*
 * as it runs. A slot named `.` or `..` can't be named in a request's path: none.
 */
fun minecraftButtons(
  t: Texts,
  id: String,
  server: MinecraftServerView,
  hosting: Boolean,
  administrator: Boolean,
): List<MinecraftButton> {
  if (dotSegment(server.slot)) return emptyList()
  val s = t.sessionAdmin
  val base = "manage/minecraft/${server.slot.pathSegment()}"
  fun button(action: MinecraftAction, label: String, verb: String, body: String? = null, clears: Boolean = true) =
    MinecraftButton(action, label, managePath(id, "$base/$verb"), body, clears)
  return listOfNotNull(
    when {
      server.direct -> button(MinecraftAction.DONT_HOST, s.minecraftDontHost, "direct", minecraftDirectBody(false))
      administrator -> button(MinecraftAction.HOST_HERE, s.minecraftHostHere, "direct", minecraftDirectBody(true))
      else -> null
    },
    if (!hosting || !server.direct) null else when (server.status) {
      MinecraftStatus.ASLEEP, MinecraftStatus.CRASHED -> button(MinecraftAction.START, s.minecraftStart, "start")
      MinecraftStatus.STARTING, MinecraftStatus.RUNNING ->
        button(MinecraftAction.STOP, s.minecraftStop, "stop", clears = false)
    },
  )
}
