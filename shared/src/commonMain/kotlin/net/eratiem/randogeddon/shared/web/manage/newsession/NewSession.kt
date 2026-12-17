package net.eratiem.randogeddon.shared.web.manage.newsession

import net.eratiem.randogeddon.shared.AdminOverview
import net.eratiem.randogeddon.shared.ApiError
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.CreateSessionRequest
import net.eratiem.randogeddon.shared.GenerationProgress
import net.eratiem.randogeddon.shared.GenerationStage
import net.eratiem.randogeddon.shared.GenerationStep
import net.eratiem.randogeddon.shared.InspectRequest
import net.eratiem.randogeddon.shared.InspectResult
import net.eratiem.randogeddon.shared.InviteRequest
import net.eratiem.randogeddon.shared.KeyRange
import net.eratiem.randogeddon.shared.MINECRAFT_DIG
import net.eratiem.randogeddon.shared.PlandoModule
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.SeedInfo
import net.eratiem.randogeddon.shared.SeedUpload
import net.eratiem.randogeddon.shared.SessionIds
import net.eratiem.randogeddon.shared.SessionOptions
import net.eratiem.randogeddon.shared.UploadedYaml
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.WorldPlan
import net.eratiem.randogeddon.shared.YamlWorld
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.fileSize
import net.eratiem.randogeddon.shared.i18n.text
import net.eratiem.randogeddon.shared.web.LockForm
import net.eratiem.randogeddon.shared.web.SyncLocks
import net.eratiem.randogeddon.shared.web.manage.SlotChip
import net.eratiem.randogeddon.shared.web.pathSegment

/*
 * A new session (`#/manage/new`): its ID, the form (the YAMLs or a seed generated elsewhere, who plays which slot,
 * the locks, the options), the request it sends, and the generation as it goes on. Copied in 0.25.9 for the new web
 * app from the old web app's manage/NewSession.kt, SlotRows.kt (WorldRow), GenerationViews.kt, Fields.kt
 * (pickProblem) and app/Platform.kt (PickLimits), which keep their own until the old app goes. The form is a value:
 * each change makes a new one; what it shows is [newSessionView], what it sends [createRequest].
 */

/** The YAMLs go together in one request (the check's, the generation's) of at most this much (the tracker's limit). */
const val YAML_BYTES: Long = 8L * 1024 * 1024

/** The largest seed (a zip) the picker reads. */
const val SEED_BYTES: Long = 64L * 1024 * 1024

/** The ID's check with the server waits this long after the last key. */
const val ID_CHECK_MS: Long = 400L

/** How often a running generation is asked about. */
const val CREATION_POLL_MS: Long = 500L

/** After this many answers in a row that the tracker doesn't know a creation it knew, the creation is lost. */
const val LOST_AFTER: Int = 3

/** YAMLs with a game the release has no APWorld for are checked again this often (an upload makes them slots). */
const val MISSING_CHECK_MS: Long = 8_000L

/** Below this share of one core, Generate.py does nothing; that long of it ([QUIET_FOR_MS]) is no response. */
const val QUIET_CPU: Int = 5
const val QUIET_FOR_MS: Long = 60_000L

/** How many lines of a generation's output the page keeps (as many as the gateway). */
const val MAX_GENERATION_LOG: Int = 20_000

/** The gateway answers a generation's log a part at a time: a part this long (or longer) is asked on at once. */
const val GENERATION_LOG_PART: Int = 1000

/** Archipelago's choices for release and collect (see .env.example), and for remaining. */
val RELEASE_MODES: List<String> = listOf("auto", "enabled", "disabled", "goal", "auto-enabled")
val REMAINING_MODES: List<String> = listOf("enabled", "disabled", "goal")

/** The locks' accessibility (Archipelago's `full` and `minimal`). */
val LOCKS_ACCESSIBILITY: List<String> = listOf("full", "minimal")

/** A slot's lock with mixed locks: the switch's three stops, left to right. */
enum class LockChoice { OPEN, RANDOM, LOCKED }

/** A refusal of the server as the language words it (by its code), else as the server worded it. */
fun word(t: Texts, error: ApiError): String = error.code?.let { t.problems.text(it, error.args) } ?: error.message

// The head: the ID and what the user may create

/** The section's subtitle and what stops a new session: every game server in use, the user's own limit reached. */
data class NewSessionHead(val subtitle: String, val full: Boolean, val atLimit: Boolean, val mayCreate: String?)

fun newSessionHead(t: Texts, overview: AdminOverview?): NewSessionHead = NewSessionHead(
  subtitle = overview?.capacity?.let(t.sessionAdmin::newSessionSubtitle) ?: "…",
  // As many game servers run as the Administrators allow (0: no limit)
  full = overview != null && overview.capacity > 0 && overview.inUse >= overview.capacity,
  // The user manages as many running sessions as the Administrators allow
  atLimit = overview?.left == 0,
  mayCreate = overview?.left?.takeIf { it > 0 }?.let(t.sessionAdmin::mayCreate),
)

/**
 * What's wrong with [chosen] as the new session's ID before the server is asked: its form, or taken (by a session of
 * the list, or one the user doesn't see); `null`: nothing (or nothing typed).
 */
fun idProblem(t: Texts, chosen: String, overview: AdminOverview?): String? {
  if (chosen.isEmpty()) return null
  val taken = overview?.taken?.contains(chosen) == true || overview?.sessions?.any { it.id == chosen } == true
  return SessionIds.problem(chosen)?.let { t.problems.text(it) } ?: if (taken) t.sessionAdmin.taken else null
}

/** The server's word on an ID (a word nobody wants in one): `GET`, a refusal says why. */
fun idCheckPath(id: String): String = "/api/sessions/new/id?id=${id.pathSegment()}"

// The form

/**
 * The form as far as it is filled in: the YAMLs (or the seed from elsewhere, an Administrator's, and its file's name),
 * the slots the check found in them and what's wrong with them, the files refused as no player YAMLs, each slot's
 * players (account IDs), the hosted ones (of them the Minecraft Dig slots whose server Randogeddon runs), the ones open
 * to all, the accounts invited from here; the locks (on, each slot's SyncLock and its own keys, its switch, how many
 * start open: `null` about half), the options, Archipelago's release, and whether the last check was asked with locks.
 */
data class NewSessionForm(
  val yamls: List<UploadedYaml> = emptyList(),
  val seed: SeedInfo? = null,
  val seedFile: String = "",
  val worlds: List<YamlWorld> = emptyList(),
  val problems: List<ApiError> = emptyList(),
  val refused: List<ApiError> = emptyList(),
  val users: Map<String, List<String>> = emptyMap(),
  val hosted: Set<String> = emptySet(),
  val direct: Set<String> = emptySet(),
  val openToAll: Set<String> = emptySet(),
  val invited: List<UserRef> = emptyList(),
  val locksOn: Boolean = false,
  val sync: Map<String, Int> = emptyMap(),
  val slotKeys: Map<String, KeyRange> = emptyMap(),
  val choices: Map<String, LockChoice> = emptyMap(),
  val openCount: Int? = null,
  // Hints are off until switched on for the session
  val options: SessionOptions = SessionOptions(pointHints = false, autoHints = false),
  val version: String? = null,
  val usesLocks: Boolean = false,
) {
  /** The games the release has no APWorld for (the check's problems). */
  private val missingGames: Set<String>
    get() = problems.filter { it.code == Problem.NO_APWORLD }.mapNotNull { it.args["game"] }.toSet()

  /** The YAMLs with such a game: no slots yet, checked again by themselves meanwhile. */
  val waitingFiles: Set<String>
    get() {
      val missing = missingGames
      return worlds.filter { w -> w.game.split(" / ").any { it in missing } }.map { it.fileName }.toSet()
    }

  /** The slots of the other YAMLs (of a seed: every slot). */
  val usable: List<YamlWorld>
    get() {
      val waiting = waitingFiles
      return worlds.filter { it.fileName !in waiting }
    }

  /** The check's request: the YAMLs, the release, and whether the session would use locks. */
  fun inspectBody(): String =
    ApiJson.encodeToString(InspectRequest.serializer(), InspectRequest(yamls, version, usesLocks))

  /**
   * [picked] added: one with the name of one chosen already replaces it (choosing again adds files). `null`: together
   * they would be more than a new session's request may bring ([YAML_BYTES]), and nothing is added.
   */
  fun withPicked(picked: List<UploadedYaml>): NewSessionForm? {
    val all = yamls.filter { have -> picked.none { it.fileName == have.fileName } } + picked
    val body = ApiJson.encodeToString(InspectRequest.serializer(), InspectRequest(all, version))
    if (body.encodeToByteArray().size > YAML_BYTES) return null
    var next = yamls
    picked.forEach { file -> next = next.filter { it.fileName != file.fileName } + file }
    return copy(yamls = next, refused = emptyList())
  }

  /**
   * Without YAML [file] (`null`: every one); with none left, without the slots, their problems, players, locks and
   * keys (a check still under way is of no interest then).
   */
  fun withoutYaml(file: String?): NewSessionForm {
    val left = if (file == null) emptyList() else yamls.filter { it.fileName != file }
    if (left.isNotEmpty()) return copy(yamls = left)
    return copy(
      yamls = left, worlds = emptyList(), problems = emptyList(), users = emptyMap(), choices = emptyMap(),
      sync = emptyMap(), slotKeys = emptyMap(),
    )
  }

  /**
   * The check's answer: its slots and problems; files that aren't player YAMLs aren't taken at all (why: [refused]),
   * and the others are to be checked again without them ([Inspected.again]).
   */
  fun withInspected(result: InspectResult): Inspected {
    val invalid = result.invalid.toSet()
    if (invalid.isEmpty()) return Inspected(copy(worlds = result.worlds, problems = result.problems), false)
    val left = yamls.filter { it.fileName !in invalid }
    val next = copy(refused = refused + result.problems.filter { it.args["file"] in invalid }, yamls = left)
    return if (left.isEmpty()) Inspected(next.copy(worlds = emptyList(), problems = emptyList()), false)
    else Inspected(next, true)
  }

  /** The check failed: why, as its one problem. */
  fun withInspectFailed(message: String): NewSessionForm = copy(problems = listOf(ApiError(message)))

  /** A seed is being checked: the last pick's and check's words go. */
  fun seedChecking(): NewSessionForm = copy(refused = emptyList(), problems = emptyList())

  /** The gateway took the seed [info] of [file]: its slots, its release; players, locks and keys start again. */
  fun withSeed(info: SeedInfo, file: String): NewSessionForm = copy(
    seed = info, seedFile = file, version = info.release,
    worlds = info.slots.map { YamlWorld(file, it.name, it.game) },
    users = emptyMap(), hosted = emptySet(), choices = emptyMap(), sync = emptyMap(), slotKeys = emptyMap(),
  )

  /** The seed was refused: why, and what the gateway said ([detail]). */
  fun withSeedRefused(message: String, detail: String?): NewSessionForm =
    copy(problems = listOf(ApiError(listOfNotNull(message, detail).joinToString(": "))))

  /** Without the seed: no slots, players, hosted ones, locks or keys. */
  fun withoutSeed(): NewSessionForm = copy(
    seed = null, worlds = emptyList(), problems = emptyList(), users = emptyMap(), hosted = emptySet(),
    sync = emptyMap(), slotKeys = emptyMap(),
  )

  fun withUsers(slot: String, ids: List<String>): NewSessionForm = copy(users = users + (slot to ids))

  /** Hosted (asked first): no players, open to all with it; no longer: its server isn't run here either. */
  fun withHosted(slot: String, yes: Boolean): NewSessionForm = copy(
    hosted = if (yes) hosted + slot else hosted - slot,
    openToAll = if (yes) openToAll + slot else openToAll - slot,
    users = if (yes) users + (slot to emptyList()) else users,
    direct = if (yes) direct else direct - slot,
  )

  fun withOpen(slot: String, yes: Boolean): NewSessionForm =
    copy(openToAll = if (yes) openToAll + slot else openToAll - slot)

  fun withDirect(slot: String, yes: Boolean): NewSessionForm = copy(direct = if (yes) direct + slot else direct - slot)

  /** An account invited from here: a choice for every slot from now on. */
  fun withInvited(user: UserRef): NewSessionForm =
    if (invited.any { it.id == user.id }) this else copy(invited = invited + user)

  fun withLocks(on: Boolean): NewSessionForm = copy(locksOn = on)

  fun withChoice(slot: String, choice: LockChoice): NewSessionForm = copy(choices = choices + (slot to choice))

  fun withOpenCount(count: Int): NewSessionForm = copy(openCount = count)

  /** Slot [slot] in SyncLock [number] (`null`: in none); the numbers closed up again, without gaps. */
  fun withSync(slot: String, number: Int?): NewSessionForm {
    val names = usable.map { it.name }.toSet()
    val changed = if (number == null) sync - slot else sync + (slot to number)
    val closed = SyncLocks.compact(changed.filterKeys { it in names })
    return copy(sync = closed.mapNotNull { (name, at) -> at?.let { name to it } }.toMap())
  }

  /** Slot [slot]'s own number of keys (`null`: the session's). */
  fun withKeys(slot: String, keys: KeyRange?): NewSessionForm =
    copy(slotKeys = if (keys == null) slotKeys - slot else slotKeys + (slot to keys))

  /** A check box of the options by its key ([CHECK_KEYS], `plando:<module>`). */
  fun withCheck(key: String, on: Boolean): NewSessionForm {
    val o = options
    val module = PlandoModule.entries.firstOrNull { key == "plando:${it.argument}" }
    return copy(
      options = when {
        module != null -> o.copy(plando = if (on) o.plando + module else o.plando - module)
        key == "pointHints" -> o.copy(pointHints = on)
        key == "autoHints" -> o.copy(autoHints = on)
        key == "earlyKeys" -> o.copy(earlyKeys = on)
        key == "cheatHints" -> o.copy(cheatHints = on)
        key == "openByChance" -> o.copy(openByChance = on)
        key == "skipBalancing" -> o.copy(skipBalancing = on)
        key == "race" -> o.copy(race = on)
        else -> o
      },
    )
  }

  /** A number of the options by its key, kept within what it may be (keys 1 to 16, the least not above the most). */
  fun withNumber(key: String, value: Int): NewSessionForm {
    val o = options
    return copy(
      options = when (key) {
        "keysMin" -> {
          val least = value.coerceIn(1, KeyRange.MAX_KEYS_A_WORLD)
          o.copy(keysMin = least, keysMax = maxOf(o.keysMax, least))
        }
        "keysMax" -> o.copy(keysMax = value.coerceIn(o.keysMin, KeyRange.MAX_KEYS_A_WORLD))
        "locksProgressionBalancing" -> o.copy(locksProgressionBalancing = value.coerceIn(0, 99))
        "hintCost" -> o.copy(hintCost = value)
        "locationCheckPoints" -> o.copy(locationCheckPoints = value)
        else -> o
      },
    )
  }

  /** A dropdown of the options by its key: `releaseMode`, `collectMode`, `remainingMode`, `locksAccessibility`. */
  fun withSelect(key: String, value: String): NewSessionForm {
    val o = options
    return copy(
      options = when (key) {
        "releaseMode" -> o.copy(releaseMode = value)
        "collectMode" -> o.copy(collectMode = value)
        "remainingMode" -> o.copy(remainingMode = value)
        "locksAccessibility" -> o.copy(locksAccessibility = value)
        else -> o
      },
    )
  }

  fun withVersion(version: String): NewSessionForm = copy(version = version)

  fun withUsesLocks(locks: Boolean): NewSessionForm = copy(usesLocks = locks)

  /** How the locks stand as the form is set. */
  fun lockPlan(): LockPlan = lockPlanOf(this)
}

/** A form with the newest release of [overview] picked. */
fun newSessionForm(overview: AdminOverview?): NewSessionForm =
  NewSessionForm(version = overview?.apVersions?.firstOrNull())

/** The form after a check's answer, and whether its YAMLs are to be checked again. */
data class Inspected(val form: NewSessionForm, val again: Boolean)

/**
 * The locks as the form is set: a single slot can't be locked, nor a seed from elsewhere (they are generated in); the
 * SyncLocks' slots ([syncs], closed up) are locked and open together; the others ([plain]) each say open, left to
 * chance or locked, a switch left to chance whose outcome the others give showing it ([settled]). [lockedNow]: locked
 * for sure (the SyncLocks' aside), [pool] how many are left to chance; [bar] how many start open in all at least, from
 * which the session picks ([shown] the number shown on it); [canLock]: a slot can be locked while another one can still
 * start open; [lonely] the SyncLocks with a single slot; [locks]: the session would use locks at all.
 */
class LockPlan internal constructor(
  val n: Int,
  val lockable: Boolean,
  val on: Boolean,
  val syncs: Map<String, Int?>,
  val syncSlots: Set<String>,
  val plain: List<YamlWorld>,
  val settled: Map<String, LockChoice>,
  val lockedNow: Set<String>,
  val pool: Int,
  val bar: IntRange?,
  val barOk: Boolean,
  val shown: Int?,
  val canLock: Boolean,
  val lonely: List<Int>,
  val locks: Boolean,
) {
  fun choice(name: String): LockChoice = settled[name] ?: LockChoice.OPEN
}

private fun lockPlanOf(form: NewSessionForm): LockPlan {
  val usable = form.usable
  val n = usable.size
  val lockable = n > 1 && form.seed == null
  val on = lockable && form.locksOn
  val names = usable.map { it.name }.toSet()
  val syncs: Map<String, Int?> = if (on) SyncLocks.compact(form.sync.filterKeys { it in names }) else emptyMap()
  val syncSlots = syncs.filterValues { it != null }.keys
  val plain = usable.filter { it.name !in syncSlots }
  // A switch left to chance whose outcome is already given by the others shows that outcome: e.g. of two slots, one
  // open, the other has to be locked
  val chosen = plain.associate { it.name to (form.choices[it.name] ?: LockChoice.RANDOM) }
  val settled = if (!on) chosen else run {
    val chance = chosen.values.count { it == LockChoice.RANDOM }
    val sureLocked = chosen.values.count { it == LockChoice.LOCKED } + syncSlots.size
    val sureOpen = plain.size - chosen.values.count { it == LockChoice.LOCKED } - chance
    val bar = LockForm.openBar(chance, sureOpen, sureLocked)
    val outcome = when {
      bar == null || bar.isEmpty() || bar.first < bar.last -> null
      bar.last == sureOpen -> LockChoice.LOCKED
      bar.first == sureOpen + chance -> LockChoice.OPEN
      else -> null
    }
    if (outcome == null) chosen else chosen.mapValues { (_, c) -> if (c == LockChoice.RANDOM) outcome else c }
  }
  fun choice(world: YamlWorld) = settled[world.name] ?: LockChoice.OPEN
  val lockedNow = if (on) plain.filter { choice(it) == LockChoice.LOCKED }.map { it.name }.toSet() else emptySet()
  val pool = if (on) plain.count { choice(it) == LockChoice.RANDOM } else 0
  val sureOpen = plain.size - lockedNow.size - pool
  val bar = if (on) LockForm.openBar(pool, sureOpen, lockedNow.size + syncSlots.size) else null
  val barOk = bar == null || !bar.isEmpty()
  val shown = if (bar != null && barOk) LockForm.openShown(form.openCount, n, bar) else null
  return LockPlan(
    n = n, lockable = lockable, on = on, syncs = syncs, syncSlots = syncSlots, plain = plain, settled = settled,
    lockedNow = lockedNow, pool = pool, bar = bar, barOk = barOk, shown = shown,
    canLock = plain.size - lockedNow.size > 1,
    lonely = SyncLocks.lonely(syncs),
    // With locks (one locked for sure, or some left to chance: the tracker locks at least one of them then)
    locks = on && (pool > 0 || lockedNow.isNotEmpty() || syncSlots.isNotEmpty()),
  )
}

/** The request that creates the session [id] as the form is set (`POST /api/sessions`). */
fun createRequest(form: NewSessionForm, id: String): CreateSessionRequest {
  val plan = form.lockPlan()
  val waiting = form.waitingFiles
  return CreateSessionRequest(
    id = id,
    yamls = if (form.seed != null) emptyList() else form.yamls.filter { it.fileName !in waiting },
    worlds = form.usable.map {
      val name = it.name
      WorldPlan(
        name, userIds = if (name in form.openToAll) emptyList() else form.users[name].orEmpty(),
        locked = name in plan.lockedNow,
        random = plan.on && name !in plan.syncSlots && plan.choice(name) == LockChoice.RANDOM,
        syncLock = plan.syncs[name].takeIf { plan.on },
        keys = if (plan.on && (name in plan.lockedNow || name in plan.syncSlots)) form.slotKeys[name] else null,
        hosted = name in form.hosted,
        direct = name in form.hosted && name in form.direct,
        open = name in form.openToAll,
      )
    },
    options = (if (plan.locks) form.options else form.options.copy(earlyKeys = false, openByChance = false))
      .copy(openSlots = plan.shown),
    apVersion = form.version,
    seed = form.seed?.token,
  )
}

fun createBody(form: NewSessionForm, id: String): String =
  ApiJson.encodeToString(CreateSessionRequest.serializer(), createRequest(form, id))

// What the form shows

/** A chosen YAML's chip: its file, its games, the ×'s name. */
data class YamlChipView(val fileName: String, val games: String?, val remove: String)

/** A check box of the options: its key ([NewSessionForm.withCheck]), its label, whether it is ticked, its tip. */
data class CheckView(val key: String, val label: String, val checked: Boolean, val tip: String?)

/** A number of the options: its key ([NewSessionForm.withNumber]), its label, its value, its tip. */
data class NumberView(val key: String, val label: String, val value: Int, val tip: String?)

/**
 * A dropdown of the options: its key ([NewSessionForm.withSelect]), its label, its tip with what each choice means, its
 * choices and the one picked.
 */
data class SelectView(
  val key: String,
  val label: String,
  val tip: String,
  val meanings: List<Pair<String, String>>,
  val choices: List<String>,
  val value: String,
)

/** The bar of how many slots start open: its ends, the number shown, its slider (not while by chance), its words. */
data class OpenBarView(
  val first: Int,
  val last: Int,
  val value: Int,
  val slider: Boolean,
  val text: String,
  /** *Pick that number by chance* is offered (the bar has a range). */
  val byChance: Boolean,
)

/** A slot's lock switch: its stop, and whether *locked* may be chosen. */
data class LockSwitchView(val choice: LockChoice, val lockAllowed: Boolean)

/**
 * A slot of the form: its name, game and file, its players' chips and the accounts to pick ([choices], the picker's
 * [placeholder]), open to all, hosted (with its server here, an Administrator's Minecraft Dig: [direct], `null` not
 * offered), the lines below it ([notes]), its lock switch (`null`: none), and with the locks on its SyncLock ([syncs]:
 * the numbers offered, `null` none) and its own keys ([keyChoices]: `null` not offered).
 */
data class SlotRowView(
  val name: String,
  val game: String,
  val line: String,
  val chips: List<SlotChip>,
  val choices: List<UserRef>,
  val placeholder: String,
  val open: Boolean,
  val hosted: Boolean,
  val direct: Boolean?,
  val notes: List<String>,
  val lock: LockSwitchView?,
  val extras: Boolean,
  val syncs: List<Pair<Int?, String>>,
  val sync: Int?,
  val keyChoices: List<Pair<KeyRange?, String>>?,
  val keys: KeyRange?,
)

/** The seed from elsewhere: its chip's file, what the gateway found, the notes, that it has no spoiler log. */
data class SeedView(val file: String, val found: String, val notes: String, val noSpoiler: String?)

/**
 * The form as it shows: its first step's title and buttons, the seed, the YAMLs' chips, what was refused and what's
 * wrong, the YAMLs waiting for an APWorld ([missing]; [waiting]: they are checked again meanwhile); once there are
 * slots ([slots] not empty) the players' step with the locks, the slots, the options, and *Generate*.
 */
data class NewSessionView(
  val step: String,
  val addYamls: Boolean,
  val clearAll: Boolean,
  val useSeed: Boolean,
  val seed: SeedView?,
  val chips: List<YamlChipView>,
  val refused: List<String>,
  val problems: List<String>,
  val missing: String?,
  val waiting: Boolean,
  val slots: List<SlotRowView>,
  /** The locks' check box (`null`: a single slot or a seed, no locks). */
  val locks: CheckView?,
  val bar: OpenBarView?,
  val byChance: CheckView?,
  val lonely: List<String>,
  val checks: List<CheckView>,
  val lockNumbers: List<NumberView>,
  val accessibility: SelectView?,
  val hintNumbers: List<NumberView>,
  val selects: List<SelectView>,
  /** Archipelago's releases to pick from (`null`: one, or a seed's), else the one it is ([versionLabel]). */
  val versions: List<String>?,
  val versionLabel: String?,
  val versionTip: String,
  /** What the YAMLs may plan by hand and the generation's settings (not for a seed from elsewhere). */
  val plando: List<CheckView>,
  val generation: List<CheckView>,
  val noRelease: String?,
  val unplayed: String?,
  val generate: String,
  val canGenerate: Boolean,
  /**
   * The session would use locks: while there are slots, the YAMLs are checked again with that when it changes (the
   * locks' slot's name is then no slot's).
   */
  val usesLocks: Boolean,
)

/**
 * What [form] shows with [overview] (its releases and accounts) for an [administrator] (a seed from elsewhere, a
 * Minecraft server run here: theirs only); [ready]: the ID is fine and a session may be created now.
 */
fun newSessionView(
  t: Texts,
  form: NewSessionForm,
  overview: AdminOverview?,
  administrator: Boolean,
  ready: Boolean,
): NewSessionView {
  val s = t.sessionAdmin
  val tips = t.tips
  val o = form.options
  val seed = form.seed
  val apVersions = overview?.apVersions.orEmpty()
  val known = overview?.people.orEmpty()
  val people = known + form.invited.filter { invited -> known.none { it.id == invited.id } }
  val waiting = form.waitingFiles
  val missingGames = form.problems.filter { it.code == Problem.NO_APWORLD }.mapNotNull { it.args["game"] }.toSet()
  val missing = if (waiting.isEmpty()) null else {
    val files = waiting.joinToString(", ") { file ->
      val games = form.worlds.filter { it.fileName == file }.flatMap { it.game.split(" / ") }
        .filter { it in missingGames }.distinct().joinToString(", ")
      "$file ($games)"
    }
    "${s.missingApworlds(files, form.version.orEmpty())} " + if (administrator) s.uploadThem else s.askAdministrator
  }
  val usable = form.usable
  val plan = form.lockPlan()
  val bar = plan.bar
  val shown = plan.shown
  val rows = usable.map { world ->
    val name = world.name
    val ids = form.users[name].orEmpty()
    val open = name in form.openToAll
    val hosted = name in form.hosted
    val isLocked = name in plan.lockedNow
    val inSync = name in plan.syncSlots
    SlotRowView(
      name = name,
      game = world.game,
      line = "${world.game} · ${world.fileName}",
      chips = ids.map { id ->
        val user = people.firstOrNull { it.id == id }
        val label = user?.label ?: id
        SlotChip(id, label, if (user?.name == null) s.invitedName(label) else label, s.removeItem(label))
      },
      choices = people.filter { it.id !in ids },
      placeholder = if (ids.isEmpty()) s.addPlayer else s.addAnother,
      open = open,
      hosted = hosted,
      // Administrators' only: the tracker refuses a direct server to anyone else too
      direct = (name in form.direct).takeIf { administrator && world.game == MINECRAFT_DIG },
      notes = listOfNotNull(
        s.hostedLine.takeIf { hosted },
        when {
          open -> if (hosted) s.openHostedLine else s.openLine
          hosted -> s.hostedPlayersLine
          else -> null
        },
      ),
      // A SyncLock's slot is locked: no switch
      lock = if (plan.on && !inSync) LockSwitchView(plan.choice(name), isLocked || plan.canLock) else null,
      extras = plan.on,
      // The SyncLock drop-down grows by itself
      syncs = listOf<Pair<Int?, String>>(null to s.syncLockNone) +
        SyncLocks.offered(plan.syncs, name).map { number -> number to s.syncLockName(number) },
      sync = plan.syncs[name],
      // The slot's own number of keys: a locked slot's, or a SyncLock's
      keyChoices = if (plan.on && (isLocked || inSync)) {
        LockForm.KEY_CHOICES.map { range -> range to (if (range == null) s.keysDefault else "${s.keysOfSlot} $range") }
      } else null,
      keys = form.slotKeys[name],
    )
  }
  val locks = plan.locks
  // Someone has to start, and no SyncLock has a single slot
  val openOk = plan.lockedNow.size + plan.syncSlots.size < plan.n && plan.barOk && plan.lonely.isEmpty()
  // Every slot played by someone, hosted, or open to all
  val unplayed = usable
    .filter { it.name !in form.hosted && it.name !in form.openToAll && form.users[it.name].isNullOrEmpty() }
    .map { it.name }
  return NewSessionView(
    step = if (seed != null) s.stepSeed else s.stepYamls,
    addYamls = seed == null,
    clearAll = form.yamls.isNotEmpty(),
    // Or the zip Archipelago made elsewhere: Administrators' only (the tracker refuses the upload to anyone else too)
    useSeed = administrator && form.yamls.isEmpty() && seed == null,
    seed = seed?.let {
      SeedView(
        form.seedFile, s.seedFound(it.seedName, it.generatedWith, it.slots.size, it.files), s.seedNotes,
        s.seedNoSpoiler.takeIf { _ -> !it.spoiler },
      )
    },
    chips = form.yamls.map { yaml ->
      val games = form.worlds.filter { it.fileName == yaml.fileName }.map { it.game }.distinct()
      YamlChipView(yaml.fileName, games.joinToString(", ").takeIf { games.isNotEmpty() }, s.removeItem(yaml.fileName))
    },
    refused = form.refused.map { s.notAdded(word(t, it)) },
    problems = form.problems.filter { it.code != Problem.NO_APWORLD }.map { word(t, it) },
    missing = missing,
    waiting = waiting.isNotEmpty(),
    slots = rows,
    locks = if (plan.lockable) CheckView("locks", s.locks, form.locksOn, tips.locks) else null,
    bar = if (plan.lockable && shown != null && bar != null) {
      OpenBarView(
        bar.first, bar.last, shown, slider = bar.first < bar.last && !o.openByChance,
        text = if (o.openByChance) "${bar.first}–${bar.last}" else s.openOf(shown, plan.n),
        byChance = bar.first < bar.last,
      )
    } else null,
    byChance = if (plan.lockable && shown != null && bar != null && bar.first < bar.last) {
      CheckView("openByChance", s.openByChance, o.openByChance, tips.openByChance)
    } else null,
    lonely = if (plan.lockable) plan.lonely.map(s::syncLockAlone) else emptyList(),
    checks = listOfNotNull(
      CheckView("pointHints", s.pointHintsCheck, o.pointHints, tips.pointHints),
      CheckView("autoHints", s.automaticHintsCheck, o.autoHints, tips.autoHints),
      CheckView("earlyKeys", s.keysEarly, o.earlyKeys, tips.earlyKeys).takeIf { locks },
      CheckView("cheatHints", s.cheatHints, o.cheatHints, tips.cheatHints),
    ),
    // The locks: the keys a locked slot gets (any one opens it; the number is picked by chance in the range), and
    // Archipelago's progression balancing and accessibility for the locks' slot
    lockNumbers = if (!locks) emptyList() else listOf(
      NumberView("keysMin", s.keysLeast, o.keysMin, tips.keys),
      NumberView("keysMax", s.keysMost, o.keysMax, null),
      NumberView("locksProgressionBalancing", s.locksBalancing, o.locksProgressionBalancing, tips.locksBalancing),
    ),
    accessibility = if (!locks) null else SelectView(
      "locksAccessibility", s.locksAccessibility, tips.locksAccessibility, emptyList(), LOCKS_ACCESSIBILITY,
      o.locksAccessibility,
    ),
    hintNumbers = if (!o.pointHints) emptyList() else listOf(
      NumberView("hintCost", s.hintCost, o.hintCost, tips.hintCost),
      NumberView("locationCheckPoints", s.pointsPerCheck, o.locationCheckPoints, tips.checkPoints),
    ),
    selects = listOf(
      SelectView("releaseMode", s.release, tips.release, tips.releaseChoices, RELEASE_MODES, o.releaseMode),
      SelectView("collectMode", s.collect, tips.collect, tips.collectChoices, RELEASE_MODES, o.collectMode),
      SelectView("remainingMode", s.remaining, tips.remaining, tips.remainingChoices, REMAINING_MODES, o.remainingMode),
    ),
    versions = apVersions.takeIf { it.size > 1 && seed == null },
    versionLabel = if (apVersions.size > 1 && seed == null) null else form.version?.let(s::archipelagoVersion),
    versionTip = tips.releaseVersion,
    plando = if (seed != null) emptyList() else PlandoModule.entries.map { module ->
      CheckView("plando:${module.argument}", s.plandoModule(module), module in o.plando, null)
    },
    generation = if (seed != null) emptyList() else listOf(
      CheckView("skipBalancing", s.skipBalancing, o.skipBalancing, tips.skipBalancing),
      CheckView("race", s.raceMode, o.race, tips.raceMode),
    ),
    noRelease = t.apworlds.noRelease.takeIf { apVersions.isEmpty() },
    unplayed = unplayed.takeIf { it.isNotEmpty() }?.let { s.slotsWithoutPlayer(it.joinToString(", ")) },
    generate = if (seed != null) s.startWithSeed else s.generateAndStart,
    canGenerate = usable.isNotEmpty() && ready && form.problems.none { it.code != Problem.NO_APWORLD } &&
      apVersions.isNotEmpty() && openOk && unplayed.isEmpty(),
    usesLocks = locks,
  )
}

/** The question before YAML [file] is removed (`null`: every one of them). */
fun removeQuestion(t: Texts, file: String?, count: Int): Pair<String, String> =
  (if (file == null) t.sessionAdmin.removeAll(count) else t.sessionAdmin.removeFile(file)) to t.apworlds.yesRemove

/** Why a picked file was left out unread: larger than [limit] (`too-large`), or unreadable. */
fun pickProblem(t: Texts, file: String, problem: String, limit: Long): String =
  if (problem == "too-large") t.sessionAdmin.fileTooLarge(file, t.fileSize(limit))
  else t.sessionAdmin.fileUnreadable(file)

/** YAMLs picked that, with the ones chosen already, would be more than a session's request may bring. */
fun yamlsTooLarge(t: Texts, files: List<String>): String =
  t.sessionAdmin.yamlsTooLarge(files.joinToString(", "), t.fileSize(YAML_BYTES))

// The requests besides the form's

const val INSPECT_PATH: String = "/api/sessions/new/inspect"
const val SEED_PATH: String = "/api/sessions/new/seed"
const val INVITE_PATH: String = "/api/sessions/new/invite"
const val CREATE_PATH: String = "/api/sessions"
const val CREATION_PATH: String = "/api/sessions/new/creation"

/** A seed from elsewhere, uploaded ([base64]) for release [version]. */
fun seedBody(fileName: String, base64: String, version: String?): String =
  ApiJson.encodeToString(SeedUpload.serializer(), SeedUpload(fileName, base64, version))

/** The uploaded seed [token], forgotten. */
fun seedPath(token: String): String = "$SEED_PATH/${token.pathSegment()}"

/** An address invited to play in the new session: as typed, trimmed; no name suggested. */
fun newInviteBody(email: String): String =
  ApiJson.encodeToString(InviteRequest.serializer(), InviteRequest(email.trim(), null))

/** Creation [id]: asked about, forgotten (`DELETE`: a running one is cancelled). */
fun creationPath(id: String): String = "$CREATION_PATH/${id.pathSegment()}"

/** Its log from line [since] on, and all of it as a file. */
fun creationLogPath(id: String, since: Long): String = "${creationPath(id)}/log?since=$since"

fun creationLogFile(id: String): String = "${creationPath(id)}/log.txt"

// The generation

/** One of the four steps above the bar: done, the one it is at, or still to come. */
enum class StepState { DONE, CURRENT, TODO }

data class StepView(val text: String, val state: StepState)

/**
 * A generation as it shows: the steps, about how far in all, the stage's line, how long it has run ([time]; `null`:
 * not known), and what it does: working (with Generate.py's share of one core), waiting for its turn, or no response
 * ([pill] in the colour named [pillColor]).
 */
data class GenerationView(
  val steps: List<StepView>,
  val fraction: Double,
  val line: String,
  val time: String?,
  val pill: String,
  val pillColor: String,
)

/** [ms] as a clock: `4:05`, `1:02:03`. */
fun generationClock(ms: Long): String {
  val s = (ms / 1000).coerceAtLeast(0)
  val h = s / 3600
  val m = s / 60 % 60
  val sec = s % 60
  fun two(n: Long) = n.toString().padStart(2, '0')
  return if (h > 0) "$h:${two(m)}:${two(sec)}" else "$m:${two(sec)}"
}

fun generationView(
  t: Texts,
  progress: GenerationProgress?,
  startedAt: Long?,
  quietSince: Long?,
  now: Long,
): GenerationView {
  val s = t.sessionAdmin
  val at = progress ?: GenerationProgress(GenerationStage.CHECKING, 0)
  val quiet = quietSince?.let { now - it }?.takeIf { it >= QUIET_FOR_MS }
  val (pill, color) = when {
    at.stage == GenerationStage.WAITING -> s.generationWaitingTurn to "muted"
    quiet != null -> s.generationQuiet((quiet / 60_000).toInt()) to "trap"
    else -> (at.cpu?.let(s::generationWorkingCpu) ?: s.generationWorking) to "ok"
  }
  return GenerationView(
    steps = GenerationStep.entries.map { step ->
      val state = when {
        step < at.stage.step -> StepState.DONE
        step == at.stage.step -> StepState.CURRENT
        else -> StepState.TODO
      }
      StepView("${step.ordinal + 1}. ${s.generationStep(step)}", state)
    },
    fraction = at.percent / 100.0,
    line = "${s.generationStage(at.stage)} ${at.percent} %",
    time = startedAt?.let { s.generationTime(generationClock(now - it)) },
    pill = pill,
    pillColor = color,
  )
}

/** Since when Generate.py has used next to no CPU, after [progress] came at [now]; `null`: it works. */
fun quietSince(progress: GenerationProgress?, before: Long?, now: Long): Long? {
  val cpu = progress?.cpu
  return if (cpu != null && cpu < QUIET_CPU) before ?: now else null
}

/** A line of the generation's log that stands out: the gateway's own notes and what ran. */
fun generationAccent(text: String): Boolean = text.startsWith("[gateway]") || text.startsWith("$ ")

/** The card of a session just created: its game server starts; the slots that start locked. */
fun createdLines(t: Texts, locked: List<String>): List<String> = listOfNotNull(
  t.sessionAdmin.sessionCreated,
  locked.takeIf { it.isNotEmpty() }?.let { t.sessionAdmin.startLocked(it.joinToString(", ")) },
)
