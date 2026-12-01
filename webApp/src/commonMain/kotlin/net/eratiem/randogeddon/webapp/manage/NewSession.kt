package net.eratiem.randogeddon.webapp.manage

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.builtins.ListSerializer
import net.eratiem.randogeddon.shared.MINECRAFT_DIG
import net.eratiem.randogeddon.shared.AdminOverview
import net.eratiem.randogeddon.shared.AdminSessionView
import net.eratiem.randogeddon.shared.ApiError
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.CreateSessionRequest
import net.eratiem.randogeddon.shared.CreateSessionResult
import net.eratiem.randogeddon.shared.Creation
import net.eratiem.randogeddon.shared.CreationState
import net.eratiem.randogeddon.shared.GenerationProgress
import net.eratiem.randogeddon.shared.GenerationStage
import net.eratiem.randogeddon.shared.GenerationStep
import net.eratiem.randogeddon.shared.InspectRequest
import net.eratiem.randogeddon.shared.InspectResult
import net.eratiem.randogeddon.shared.KeyRange
import net.eratiem.randogeddon.shared.LogLine
import net.eratiem.randogeddon.shared.LogLines
import net.eratiem.randogeddon.shared.PlandoModule
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.SessionIds
import net.eratiem.randogeddon.shared.SessionOptions
import net.eratiem.randogeddon.shared.SeedInfo
import net.eratiem.randogeddon.shared.SeedUpload
import net.eratiem.randogeddon.shared.UploadedYaml
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.WorldPlan
import net.eratiem.randogeddon.shared.YamlWorld
import net.eratiem.randogeddon.shared.i18n.fileSize
import net.eratiem.randogeddon.shared.i18n.text
import net.eratiem.randogeddon.shared.web.LockForm
import net.eratiem.randogeddon.shared.web.SyncLocks
import net.eratiem.randogeddon.webapp.api.Answer
import net.eratiem.randogeddon.webapp.api.call
import net.eratiem.randogeddon.webapp.api.load
import net.eratiem.randogeddon.webapp.api.pollWait
import net.eratiem.randogeddon.webapp.api.post
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.PickLimits
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.app.word
import net.eratiem.randogeddon.webapp.ui.Button
import net.eratiem.randogeddon.webapp.ui.Check
import net.eratiem.randogeddon.webapp.ui.DrawnIcon
import net.eratiem.randogeddon.webapp.ui.FilterField
import net.eratiem.randogeddon.webapp.ui.Icon
import net.eratiem.randogeddon.webapp.ui.InfoTip
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.ProgressBar
import net.eratiem.randogeddon.webapp.ui.Section
import net.eratiem.randogeddon.webapp.ui.Select
import net.eratiem.randogeddon.webapp.ui.StepSlider
import net.eratiem.randogeddon.webapp.ui.Tip
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.card
import net.eratiem.randogeddon.webapp.ui.focusRing
import net.eratiem.randogeddon.webapp.ui.hand

/** Archipelago's choices for release and collect (see .env.example). */
private val RELEASE_MODES = listOf("auto", "enabled", "disabled", "goal", "auto-enabled")
private val REMAINING_MODES = listOf("enabled", "disabled", "goal")

/** The locks' accessibility (Archipelago's `full` and `minimal`). */
private val LOCKS_ACCESSIBILITY = listOf("full", "minimal")

/** After this many answers in a row (half a second apart) that the tracker doesn't know a creation, it is lost. */
private const val LOST_AFTER = 3

/** A slot's lock with mixed locks: the switch's three stops, left to right. */
private enum class LockChoice { OPEN, RANDOM, LOCKED }

/**
 * A new session: its ID (a suggestion to start with; checked as it is typed) and the form (YAMLs, who plays which
 * slot, locks, options). Its logins are shown once it is created.
 */
@Composable
fun NewSessionSection(overview: AdminOverview?, administrator: Boolean, onCreated: (CreateSessionResult) -> Unit) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  var id by remember { mutableStateOf<String?>(null) }
  var created by remember { mutableStateOf<CreateSessionResult?>(null) }
  // A new form (and a new suggestion) after each session
  var round by remember { mutableStateOf(0) }
  // The first suggestion stays for this form: the panel loads its overview again every 15 s, each time with a new
  // one, and the ID shown (and generated with) mustn't change under the user's hands
  val suggested = remember(round, overview != null) { overview?.suggestedId.orEmpty() }
  // As typed (a hyphen at its end while the next word comes), and the ID it stands for
  val shown = id ?: suggested
  val chosen = SessionIds.trimEnd(shown)
  val taken = overview?.taken?.contains(chosen) == true || overview?.sessions?.any { it.id == chosen } == true
  // What the server says about the ID (a word nobody wants in one), asked a moment after the last key
  var idRefused by remember { mutableStateOf<String?>(null) }
  val formProblem = if (chosen.isEmpty()) null else SessionIds.problem(chosen)?.let { t.problems.text(it) } ?: if (taken) t.sessionAdmin.taken else null
  LaunchedEffect(chosen) {
    idRefused = null
    if (chosen.isEmpty() || formProblem != null) return@LaunchedEffect
    delay(400)
    idRefused = (call("GET", "api/sessions/new/id?id=$chosen", null) { } as? Answer.Failed)?.message
  }
  val idProblem = formProblem ?: idRefused
  // While it generates, the form makes room for the ID and the bar
  var generating by remember { mutableStateOf(false) }
  // The form shrinks to the bar when it starts generating (the button was at its end, far down): the page goes back
  // up to it, once it has its new height
  val card = remember { BringIntoViewRequester() }
  LaunchedEffect(generating) {
    if (generating) {
      withFrameNanos { }
      card.bringIntoView()
    }
  }
  // As many game servers run as the Administrators allow (0: no limit)
  val full = overview != null && overview.capacity > 0 && overview.inUse >= overview.capacity
  // The user manages as many running sessions as the Administrators allow
  val atLimit = overview?.left == 0
  // Enter in the ID's field generates, as the form's button does (while it may)
  val submit = remember { Submit() }
  Section(t.sessionAdmin.newSession, subtitle = overview?.capacity?.let(t.sessionAdmin::newSessionSubtitle) ?: "…") {
    Column(
      Modifier.fillMaxWidth().bringIntoViewRequester(card).card(p).padding(16.dp),
      verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
      created?.let { result ->
        Created(result.locked, onDone = { created = null })
      }
      if (!generating) {
        if (full) Txt(t.sessionAdmin.everyServerInUse, size = 12.5.sp, color = p.trap)
        if (atLimit) Txt(t.sessionAdmin.atLimit, size = 12.5.sp, color = p.trap)
        overview?.left?.takeIf { it > 0 }?.let { Txt(t.sessionAdmin.mayCreate(it), size = 12.5.sp, color = p.muted) }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
          Txt(t.sessionAdmin.sessionId, size = 13.sp, weight = FontWeight.SemiBold)
          InfoTip(t.tips.sessionId)
          // Only the start trimmed: a space typed at the end becomes its hyphen at once
          FilterField(
            shown, { id = SessionIds.typed(it.trimStart()) }, "friday-chaos", Modifier.width(220.dp), minHeight = FIELD_HEIGHT,
            onSubmit = { submit.action?.invoke() },
          )
          idProblem?.let { Txt(it, size = 12.5.sp, color = p.trap) }
        }
      }
      if (overview != null) key(round) {
        CreateSession(
          AdminSessionView(apVersions = overview.apVersions, users = overview.users, people = overview.people), chosen,
          administrator = administrator,
          ready = idProblem == null && chosen.isNotEmpty() && !full && !atLimit,
          submit = submit,
          onBusy = { generating = it },
          onCreated = { result ->
            created = result
            id = null
            round++
            onCreated(result)
          },
        )
      }
    }
  }
}

/** What Enter in the new session's ID does: generate, while the form may (`null`: nothing). */
private class Submit {
  var action: (() -> Unit)? = null
}

/** A number counted up, not a state: nothing is drawn from it. */
private class Counter {
  var n = 0
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun CreateSession(
  view: AdminSessionView,
  id: String,
  ready: Boolean,
  onCreated: (CreateSessionResult) -> Unit,
  administrator: Boolean,
  /** Where the form leaves its *Generate*, for Enter in the ID's field. */
  submit: Submit,
  /** It generates (or stopped): the form around this hides what it shows besides. */
  onBusy: (Boolean) -> Unit = {},
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val scope = rememberCoroutineScope()
  val yamls = remember { mutableStateListOf<UploadedYaml>() }
  // A seed generated elsewhere instead of YAMLs (Administrators): what the gateway found in the uploaded zip
  var seed by remember { mutableStateOf<SeedInfo?>(null) }
  var seedFile by remember { mutableStateOf("") }
  var seedChecking by remember { mutableStateOf(false) }
  var worlds by remember { mutableStateOf<List<YamlWorld>>(emptyList()) }
  var problems by remember { mutableStateOf<List<ApiError>>(emptyList()) }
  // Slot -> the IDs of its players; the accounts to pick from, with those invited from here
  val users = remember { mutableStateMapOf<String, List<String>>() }
  // The hosted slots: no players, their games run as servers of their own
  val hosted = remember { mutableStateMapOf<String, Boolean>() }
  // Of them, the Minecraft Dig slots whose server Randogeddon runs (Administrators only)
  val direct = remember { mutableStateMapOf<String, Boolean>() }
  // The slots open to all of the session's players (a hosted one starts so)
  val openToAll = remember { mutableStateMapOf<String, Boolean>() }
  val people = remember { mutableStateListOf<UserRef>().apply { addAll(view.people) } }
  // The locks are off until switched on
  var locksOn by remember { mutableStateOf(false) }
  // Each slot's SyncLock number (absent: in none), and its own number of keys (absent: the session's)
  val sync = remember { mutableStateMapOf<String, Int>() }
  val slotKeys = remember { mutableStateMapOf<String, KeyRange>() }
  // Each slot's switch (left to chance until moved)
  val choices = remember { mutableStateMapOf<String, LockChoice>() }
  // How many slots start open with random or mixed locks; `null`: about half
  var openCount by remember { mutableStateOf<Int?>(null) }
  // Hints are off until switched on for the session
  var options by remember { mutableStateOf(SessionOptions(pointHints = false, autoHints = false)) }
  var version by remember { mutableStateOf(view.apVersions.firstOrNull()) }
  var busy by remember { mutableStateOf(false) }
  // The ID it was sent with: what the bar asks about and shows, whatever happens to the form's meanwhile
  var sentId by remember { mutableStateOf<String?>(null) }
  var error by remember { mutableStateOf<Answer.Failed?>(null) }
  // How far the generation is while it runs (asked about twice a second)
  var progress by remember { mutableStateOf<GenerationProgress?>(null) }
  // Generate.py's output as it comes (and after a failure, with its download)
  val log = remember { mutableStateListOf<LogLine>() }
  var logLast by remember { mutableStateOf(0L) }
  // The creation that failed (its log stays to be read and downloaded), and a cancelled one's note
  var failedId by remember { mutableStateOf<String?>(null) }
  // When it started (the creation's), and since when Generate.py has used next to no CPU (null: it works)
  var startedAt by remember { mutableStateOf<Long?>(null) }
  var quietSince by remember { mutableStateOf<Long?>(null) }
  fun seen(progress: GenerationProgress?) {
    val cpu = progress?.cpu
    quietSince = if (cpu != null && cpu < QUIET_CPU) quietSince ?: Platform.now() else null
  }
  var cancelledNote by remember { mutableStateOf(false) }
  var cancelling by remember { mutableStateOf(false) }
  // The tracker answered the creation (it knows it); one it no longer knows afterwards was lost (a restart), and the
  // form says so
  var accepted by remember { mutableStateOf(false) }
  var lostNote by remember { mutableStateOf(false) }
  // Nothing of the form until the first check: Enter in the ID's field does nothing either
  SideEffect { submit.action = null }

  suspend fun loadLog(creation: String) {
    while (true) {
      val part = load("api/sessions/new/creation/$creation/log?since=$logLast", LogLines.serializer()) ?: return
      // Its numbers started again (below what was had): from the start
      if (part.last < logLast) {
        log.clear()
        logLast = 0
        continue
      }
      if (part.lines.isNotEmpty() && log.isNotEmpty() && part.lines.first().n <= log.last().n) log.clear()
      log.addAll(part.lines)
      if (log.size > MAX_GENERATION_LOG) log.removeRange(0, log.size - MAX_GENERATION_LOG)
      logLast = part.last
      // The gateway answers a part at a time: ask on until it has no more
      if (part.lines.size < 1000) return
    }
  }

  /**
   * The creation ended: the session, or why not (the log stays), or cancelled; it is forgotten once seen. `busy`
   * going off ends the effect that follows the creation, which this runs in: what comes after the request that
   * forgets it is done all the same ([NonCancellable]), or the form would stay as it was with its session made.
   */
  suspend fun ended(creation: Creation) {
    busy = false
    cancelling = false
    when (creation.state) {
      CreationState.DONE -> withContext(NonCancellable) {
        post("api/sessions/new/creation/${creation.id}", null, method = "DELETE")
        creation.created?.let(onCreated)
      }
      CreationState.FAILED -> {
        val e = creation.error
        error = Answer.Failed(e?.let { t.word(it) } ?: t.common.failed(500), e?.detail)
        failedId = creation.id
      }
      CreationState.CANCELLED -> withContext(NonCancellable) {
        post("api/sessions/new/creation/${creation.id}", null, method = "DELETE")
        cancelledNote = true
      }
      CreationState.RUNNING -> {}
    }
  }

  // After a reload: the user's own creation that runs comes back (one that ended shows how)
  LaunchedEffect(Unit) {
    val own = (call("GET", "api/sessions/new/creation", null) {
      if (it.isBlank()) null else ApiJson.decodeFromString(Creation.serializer(), it)
    } as? Answer.Ok)?.value ?: return@LaunchedEffect
    if (busy || failedId != null) return@LaunchedEffect
    sentId = own.id
    accepted = true
    progress = own.progress
    startedAt = own.startedAt.takeIf { it > 0 }
    loadLog(own.id)
    if (own.state == CreationState.RUNNING) busy = true else ended(own)
  }

  LaunchedEffect(busy) {
    onBusy(busy)
    // Answers in a row that the tracker doesn't know the creation (204)
    var unknown = 0
    while (busy) {
      pollWait(500)
      val creation = sentId ?: break
      val answer = call("GET", "api/sessions/new/creation/$creation", null) {
        if (it.isBlank()) null else ApiJson.decodeFromString(Creation.serializer(), it)
      }
      val now = (answer as? Answer.Ok)?.value
      // Known once, then gone: the tracker was restarted, and the creation (kept in its memory) with it
      unknown = if (answer is Answer.Ok && now == null && accepted) unknown + 1 else 0
      if (unknown >= LOST_AFTER) {
        busy = false
        cancelling = false
        lostNote = true
        break
      }
      now?.progress?.let { progress = it; seen(it) }
      now?.startedAt?.takeIf { it > 0 }?.let { startedAt = it }
      loadLog(creation)
      if (now != null && now.state != CreationState.RUNNING) ended(now)
    }
  }
  // The YAML to remove, asked once more; "": all of them
  var removing by remember { mutableStateOf<String?>(null) }
  // Why the files just picked that aren't player YAMLs weren't taken
  var refused by remember { mutableStateOf<List<String>>(emptyList()) }
  // Why picked files weren't read at all (too large, unreadable), until the next pick
  var pickProblems by remember { mutableStateOf<List<String>>(emptyList()) }
  // Slot -> why an invitation from its picker failed
  val inviteProblems = remember { mutableStateMapOf<String, String>() }
  // The latest check: an answer to an earlier one (the YAMLs changed meanwhile) is dropped
  val checks = remember { Counter() }
  // The session would use locks as the form is set (it gets the locks' slot then, whose name no YAML's slot may have)
  var usesLocks by remember { mutableStateOf(false) }

  fun inspect(): Job = scope.launch {
    val round = ++checks.n
    val body = ApiJson.encodeToString(InspectRequest.serializer(), InspectRequest(yamls.toList(), version, usesLocks))
    val answer = call("POST", "api/sessions/new/inspect", body, InspectResult.serializer())
    if (round != checks.n) return@launch
    when (answer) {
      is Answer.Ok -> {
        val invalid = answer.value.invalid.toSet()
        if (invalid.isNotEmpty()) {
          // Not taken at all; the others are checked again without them
          refused = refused + answer.value.problems.filter { it.args["file"] in invalid }.map { t.word(it) }
          yamls.removeAll { it.fileName in invalid }
          if (yamls.isEmpty()) {
            worlds = emptyList(); problems = emptyList()
          } else {
            inspect()
          }
          return@launch
        }
        worlds = answer.value.worlds
        problems = answer.value.problems
      }
      is Answer.Failed -> problems = listOf(ApiError(answer.message))
    }
  }
  // Another release may have other games
  LaunchedEffect(version) { if (yamls.isNotEmpty()) inspect() }

  // While it generates: nothing of the form (there is nothing to change now), just the session's ID, the stage
  // and about how far. A failure brings the form back as it was
  if (busy) {
    val now = progress ?: GenerationProgress(GenerationStage.CHECKING, 0)
    Txt(sentId ?: id, size = 18.sp, weight = FontWeight.Bold)
    Txt(t.sessionAdmin.generatesSeed, size = 12.5.sp, color = p.muted)
    // The four steps: the ones done with a check mark, the one it is at in the accent colour
    FlowRow(
      horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp),
      itemVerticalAlignment = Alignment.CenterVertically,
    ) {
      GenerationStep.entries.forEach { step ->
        val done = step < now.stage.step
        val current = step == now.stage.step
        val color = if (done) p.ok else if (current) p.accent else p.muted
        Row(
          Modifier.clip(CircleShape).background(color.copy(alpha = if (current) 0.16f else 0.1f)).padding(horizontal = 10.dp, vertical = 4.dp),
          verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp),
        ) {
          if (done) DrawnIcon(Icon.CHECK, color, 11.dp)
          Txt(
            "${step.ordinal + 1}. ${t.sessionAdmin.generationStep(step)}", size = 12.sp, color = color, maxLines = 1,
            weight = if (current) FontWeight.SemiBold else FontWeight.Normal,
          )
        }
      }
    }
    ProgressBar(now.percent / 100f)
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
      Txt("${t.sessionAdmin.generationStage(now.stage)} ${now.percent} %", size = 12.5.sp, color = p.muted, modifier = Modifier.weight(1f))
      Button(t.sessionAdmin.cancelGeneration, enabled = !cancelling, danger = true) {
        val creation = sentId ?: return@Button
        cancelling = true
        scope.launch {
          post("api/sessions/new/creation/$creation", null, method = "DELETE")?.let { problem ->
            error = Answer.Failed(problem)
            cancelling = false
          }
        }
      }
    }
    GenerationLiveness(now, startedAt, quietSince)
    Txt(t.sessionAdmin.generatesInBackground, size = 12.sp, color = p.muted)
    error?.let { Txt(it.message, size = 12.5.sp, color = p.trap) }
    GenerationLog(log)
    return
  }

  // How the last generation ended, above the form (after a reload the form is empty): cancelled, or failed with why
  // and its whole output, to read here or download (with the command that ran)
  if (cancelledNote) Txt(t.sessionAdmin.generationCancelled, size = 12.5.sp, color = p.muted)
  if (lostNote) Txt(t.sessionAdmin.generationLost, size = 12.5.sp, color = p.trap)
  failedId?.let { failed ->
    error?.let { GenerationError(it.message, it.detail) }
    if (log.isNotEmpty()) GenerationLog(log)
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      Button(t.sessionAdmin.downloadLog) { Platform.download("api/sessions/new/creation/$failed/log.txt") }
      Button(t.sessionAdmin.backToForm) {
        failedId = null
        error = null
        log.clear()
        logLast = 0
        scope.launch { post("api/sessions/new/creation/$failed", null, method = "DELETE") }
      }
    }
  }

  Txt(if (seed != null) t.sessionAdmin.stepSeed else t.sessionAdmin.stepYamls, size = 13.sp, weight = FontWeight.SemiBold)
  Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    if (seed == null) Button(t.sessionAdmin.addYamls) {
      pickProblems = emptyList()
      Platform.pickFiles(
        "yaml", ".yaml,.yml", binary = false, PickLimits.YAML_BYTES, multiple = true,
        onProblem = { file, problem -> pickProblems = pickProblems + pickProblem(t, file, problem, PickLimits.YAML_BYTES) },
      ) { json ->
        val picked = runCatching { ApiJson.decodeFromString(ListSerializer(UploadedYaml.serializer()), json) }.getOrDefault(emptyList())
        // Choosing again adds files; one with the same name replaces the earlier one
        val all = yamls.filter { have -> picked.none { it.fileName == have.fileName } } + picked
        // Together they go in one request (the check's, the generation's), which the tracker takes up to its limit
        val size = ApiJson.encodeToString(InspectRequest.serializer(), InspectRequest(all, version)).encodeToByteArray().size
        if (size > PickLimits.YAML_BYTES) {
          pickProblems = pickProblems +
            t.sessionAdmin.yamlsTooLarge(picked.joinToString(", ") { it.fileName }, t.fileSize(PickLimits.YAML_BYTES))
          return@pickFiles
        }
        picked.forEach { file -> yamls.removeAll { it.fileName == file.fileName }; yamls += file }
        refused = emptyList()
        inspect()
      }
    }
    if (yamls.isNotEmpty() && removing == null) Button(t.sessionAdmin.clearAll, danger = true) { removing = "" }
    // Or the zip Archipelago made elsewhere: checked by the gateway, which keeps it for the session. Administrators'
    // only: the tracker refuses the upload to anyone else too
    if (administrator && yamls.isEmpty() && seed == null) Button(t.sessionAdmin.useSeed, enabled = !seedChecking) {
      pickProblems = emptyList()
      Platform.pickFiles(
        "seed", ".zip", binary = true, PickLimits.SEED_BYTES, multiple = false,
        onProblem = { file, problem -> pickProblems = pickProblems + pickProblem(t, file, problem, PickLimits.SEED_BYTES) },
      ) { json ->
        val file = runCatching { ApiJson.decodeFromString(ListSerializer(UploadedYaml.serializer()), json) }.getOrDefault(emptyList())
          .firstOrNull() ?: return@pickFiles
        if (seedChecking) return@pickFiles
        seedChecking = true
        refused = emptyList()
        problems = emptyList()
        scope.launch {
          val body = ApiJson.encodeToString(SeedUpload.serializer(), SeedUpload(file.fileName, file.content, version))
          when (val answer = call("POST", "api/sessions/new/seed", body, SeedInfo.serializer())) {
            is Answer.Ok -> {
              seed = answer.value
              seedFile = file.fileName
              version = answer.value.release
              worlds = answer.value.slots.map { YamlWorld(file.fileName, it.name, it.game) }
              users.clear(); hosted.clear(); choices.clear(); sync.clear(); slotKeys.clear()
            }
            is Answer.Failed -> problems = listOf(ApiError(listOfNotNull(answer.message, answer.detail).joinToString(": ")))
          }
          seedChecking = false
        }
      }
    }
  }
  pickProblems.forEach { Txt(it, size = 12.5.sp, color = p.trap) }
  if (seedChecking) Txt(t.sessionAdmin.seedChecking, size = 12.5.sp, color = p.muted)
  seed?.let { info ->
    YamlChip(seedFile, emptyList()) {
      scope.launch { post("api/sessions/new/seed/${info.token}", null, method = "DELETE") }
      seed = null
      worlds = emptyList(); problems = emptyList(); users.clear(); hosted.clear()
      sync.clear(); slotKeys.clear()
    }
    Txt(t.sessionAdmin.seedFound(info.seedName, info.generatedWith, info.slots.size, info.files), size = 12.5.sp)
    Txt(t.sessionAdmin.seedNotes, size = 12.sp, color = p.muted)
    if (!info.spoiler) Txt(t.sessionAdmin.seedNoSpoiler, size = 12.sp, color = p.warn)
  }
  // Asked once more: removing all of them right below their buttons, one of them below the YAMLs
  @Composable
  fun ConfirmRemoval(file: String) = Confirm(
    if (file.isEmpty()) t.sessionAdmin.removeAll(yamls.size) else t.sessionAdmin.removeFile(file),
    t.apworlds.yesRemove, danger = true,
    onYes = {
      removing = null
      if (file.isEmpty()) yamls.clear() else yamls.removeAll { it.fileName == file }
      if (yamls.isEmpty()) {
        // A check still under way is of no interest now
        checks.n++
        worlds = emptyList(); problems = emptyList(); users.clear(); choices.clear()
        sync.clear(); slotKeys.clear()
      } else {
        inspect()
      }
    },
    onCancel = { removing = null },
  )
  if (removing == "") ConfirmRemoval("")
  if (yamls.isNotEmpty()) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
      yamls.forEach { yaml ->
        YamlChip(yaml.fileName, worlds.filter { it.fileName == yaml.fileName }.map { it.game }.distinct()) { removing = yaml.fileName }
      }
    }
  }
  removing?.takeIf { it.isNotEmpty() }?.let { ConfirmRemoval(it) }
  refused.forEach { Txt(t.sessionAdmin.notAdded(it), size = 12.5.sp, color = p.trap) }
  problems.filter { it.code != Problem.NO_APWORLD }.forEach { Txt(t.word(it), size = 12.5.sp, color = p.trap) }
  // YAMLs with a game the release has no APWorld for: no slots, one message; checked again by themselves meanwhile (an
  // upload by anyone, anywhere, makes them slots)
  val missingGames = problems.filter { it.code == Problem.NO_APWORLD }.mapNotNull { it.args["game"] }.toSet()
  val waitingFiles = worlds.filter { w -> w.game.split(" / ").any { it in missingGames } }.map { it.fileName }.toSet()
  if (waitingFiles.isNotEmpty()) {
    val files = waitingFiles.joinToString(", ") { file ->
      "$file (${worlds.filter { it.fileName == file }.flatMap { it.game.split(" / ") }.filter { it in missingGames }.distinct().joinToString(", ")})"
    }
    Txt(
      "${t.sessionAdmin.missingApworlds(files, version.orEmpty())} " +
        if (administrator) t.sessionAdmin.uploadThem else t.sessionAdmin.askAdministrator,
      size = 12.5.sp, color = p.warn,
    )
    LaunchedEffect(Unit) {
      while (true) {
        pollWait(8_000)
        inspect().join()
      }
    }
  }
  val usable = worlds.filter { it.fileName !in waitingFiles }

  if (usable.isNotEmpty()) {
    // A single slot can't be locked; otherwise at least one slot starts open
    val n = usable.size
    // A seed from elsewhere has no locks: they are generated in
    val lockable = n > 1 && seed == null
    val on = lockable && locksOn
    // SyncLocks: their slots are locked (whatever their switch says) and open together; the numbers have no gaps
    val names = usable.map { it.name }.toSet()
    val syncs: Map<String, Int?> = if (on) SyncLocks.compact(sync.filterKeys { it in names }) else emptyMap()
    val syncSlots = syncs.filterValues { it != null }.keys
    fun setSync(name: String, number: Int?) {
      if (number == null) sync.remove(name) else sync[name] = number
      val closed = SyncLocks.compact(sync.filterKeys { it in names })
      sync.clear()
      closed.forEach { (slot, at) -> if (at != null) sync[slot] = at }
    }
    // The slots outside the SyncLocks: each says open, left to chance or locked
    val plain = usable.filter { it.name !in syncSlots }
    // A switch left to chance whose outcome is already given by the others shows that outcome: e.g. of two slots,
    // one open, the other has to be locked
    val chosen = plain.associate { it.name to (choices[it.name] ?: LockChoice.RANDOM) }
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
    // Locked for sure (the SyncLocks' slots aside), and how many are left to chance
    val lockedNow = if (on) plain.filter { choice(it) == LockChoice.LOCKED }.map { it.name }.toSet() else emptySet()
    val pool = if (on) plain.count { choice(it) == LockChoice.RANDOM } else 0
    val sureOpen = plain.size - lockedNow.size - pool
    // The bar: how many slots start open in all at least (from 1, or the slots set open), up to the most; the session
    // picks a number from the bar's value up. Nothing left to chance: every slot says open or locked
    val bar = if (on) LockForm.openBar(pool, sureOpen, lockedNow.size + syncSlots.size) else null
    val barOk = bar == null || !bar.isEmpty()
    val shown = if (bar != null && barOk) LockForm.openShown(openCount, n, bar) else null
    val open = shown
    // A slot can be locked while another one can still start open
    val canLock = plain.size - lockedNow.size > 1
    val lonely = SyncLocks.lonely(syncs)
    // With locks (one locked for sure, or some left to chance: the tracker locks at least one of them then), the YAMLs
    // are checked again for a slot named like the locks' slot; without, again without that check
    val locks = on && (pool > 0 || lockedNow.isNotEmpty() || syncSlots.isNotEmpty())
    LaunchedEffect(locks) {
      if (locks != usesLocks) {
        usesLocks = locks
        inspect()
      }
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
      Txt(t.sessionAdmin.stepPlayers, size = 13.sp, weight = FontWeight.SemiBold)
      InfoTip(t.tips.players)
    }
    Txt(t.sessionAdmin.playersHint, size = 12.sp, color = p.muted)
    if (lockable) {
      Check(t.sessionAdmin.locks, locksOn, t.tips.locks) { locksOn = it }
      // On a line of its own: room for the slider on a phone
      if (shown != null && bar != null) {
        Row(
          Modifier.widthIn(max = 480.dp).fillMaxWidth().heightIn(min = FIELD_HEIGHT),
          verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
          Txt(t.sessionAdmin.startOpen, size = 12.5.sp, color = p.muted, maxLines = 1)
          InfoTip(t.tips.openSlots)
          if (bar.first < bar.last && !options.openByChance) {
            // The slider's own ends, then what it is set to
            Txt("${bar.first}", size = 12.sp, color = p.muted, maxLines = 1)
            StepSlider(shown, bar, { openCount = it }, Modifier.weight(1f))
            Txt("${bar.last}", size = 12.sp, color = p.muted, maxLines = 1)
          } else {
            Spacer(Modifier.weight(1f))
          }
          Txt(
            if (options.openByChance) "${bar.first}–${bar.last}" else t.sessionAdmin.openOf(shown, n),
            size = 13.sp, weight = FontWeight.SemiBold, maxLines = 1,
          )
        }
        // The number itself picked by chance within the bar's range
        if (bar.first < bar.last) {
          Check(t.sessionAdmin.openByChance, options.openByChance, t.tips.openByChance) { options = options.copy(openByChance = it) }
        }
      }
      lonely.forEach { Txt(t.sessionAdmin.syncLockAlone(it), size = 12.sp, color = p.trap) }
    }
    usable.forEach { world ->
      val isLocked = world.name in lockedNow
      WorldRow(
        world, users[world.name].orEmpty(), people, hosted = hosted[world.name] == true,
        onHosted = { yes ->
          hosted[world.name] = yes
          openToAll[world.name] = yes
          if (yes) users[world.name] = emptyList() else direct.remove(world.name)
        },
        open = openToAll[world.name] == true,
        onOpen = { yes -> openToAll[world.name] = yes },
        hostedLabel = t.sessionAdmin.hostedCheck,
        // Administrators' only: the tracker refuses a direct server to anyone else too
        direct = (direct[world.name] == true).takeIf { administrator && world.game == MINECRAFT_DIG },
        onDirect = { yes -> direct[world.name] = yes },
        // A failed invitation shows below its slot's picker, where it was asked for
        inviteProblem = inviteProblems[world.name],
        onInvite = { email ->
          when (val r = inviteForSession(email)) {
            is Answer.Ok -> r.value.also { people += it; inviteProblems.remove(world.name) }
            is Answer.Failed -> { inviteProblems[world.name] = r.message; null }
          }
        },
        lock = { compact ->
          // A SyncLock's slot is locked: no switch
          if (on && world.name !in syncSlots) {
            LockSwitch(choice(world), lockAllowed = isLocked || canLock, word = !compact) { choices[world.name] = it }
          }
        },
        hasLockExtras = on,
        lockExtras = {
          // The SyncLock drop-down grows by itself; the slot's own number of keys (a locked slot or a SyncLock's)
          val syncChoices = listOf<Pair<Int?, String>>(null to t.sessionAdmin.syncLockNone) +
            SyncLocks.offered(syncs, world.name).map { number -> number to t.sessionAdmin.syncLockName(number) }
          Select(syncChoices, syncs[world.name], { setSync(world.name, it) }, minHeight = FIELD_HEIGHT)
          if (isLocked || world.name in syncSlots) {
            val keyChoices = LockForm.KEY_CHOICES.map { range ->
              range to (if (range == null) t.sessionAdmin.keysDefault else "${t.sessionAdmin.keysOfSlot} $range")
            }
            Select(
              keyChoices, slotKeys[world.name], { if (it == null) slotKeys.remove(world.name) else slotKeys[world.name] = it },
              minHeight = FIELD_HEIGHT,
            )
          }
        },
        onUsers = { users[world.name] = it },
      )
    }

    Txt(t.sessionAdmin.stepOptions, size = 13.sp, weight = FontWeight.SemiBold)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
      Check(t.sessionAdmin.pointHintsCheck, options.pointHints, t.tips.pointHints) { options = options.copy(pointHints = it) }
      Check(t.sessionAdmin.automaticHintsCheck, options.autoHints, t.tips.autoHints) { options = options.copy(autoHints = it) }
      if (locks) {
        Check(t.sessionAdmin.keysEarly, options.earlyKeys, t.tips.earlyKeys) { options = options.copy(earlyKeys = it) }
      }
      Check(t.sessionAdmin.cheatHints, options.cheatHints, t.tips.cheatHints) { options = options.copy(cheatHints = it) }
    }
    // The locks: the keys a locked slot gets (any one opens it; the number is picked by chance in the range), and
    // Archipelago's progression balancing and accessibility for the locks' slot
    if (locks) FlowRow(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
      LabeledNumber(t.sessionAdmin.keysLeast, options.keysMin, t.tips.keys) {
        val least = it.coerceIn(1, KeyRange.MAX_KEYS_A_WORLD)
        options = options.copy(keysMin = least, keysMax = maxOf(options.keysMax, least))
      }
      LabeledNumber(t.sessionAdmin.keysMost, options.keysMax) {
        options = options.copy(keysMax = it.coerceIn(options.keysMin, KeyRange.MAX_KEYS_A_WORLD))
      }
      LabeledNumber(t.sessionAdmin.locksBalancing, options.locksProgressionBalancing, t.tips.locksBalancing) {
        options = options.copy(locksProgressionBalancing = it.coerceIn(0, 99))
      }
      Labeled(t.sessionAdmin.locksAccessibility, t.tips.locksAccessibility) {
        Select(
          LOCKS_ACCESSIBILITY.map { it to it }, options.locksAccessibility,
          { options = options.copy(locksAccessibility = it) }, minHeight = FIELD_HEIGHT,
        )
      }
    }
    FlowRow(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
      if (options.pointHints) {
        LabeledNumber(t.sessionAdmin.hintCost, options.hintCost, t.tips.hintCost) { options = options.copy(hintCost = it) }
        LabeledNumber(t.sessionAdmin.pointsPerCheck, options.locationCheckPoints, t.tips.checkPoints) { options = options.copy(locationCheckPoints = it) }
      }
      Labeled(t.sessionAdmin.release, t.tips.release, t.tips.releaseChoices) { Select(RELEASE_MODES.map { it to it }, options.releaseMode, { options = options.copy(releaseMode = it) }, minHeight = FIELD_HEIGHT) }
      Labeled(t.sessionAdmin.collect, t.tips.collect, t.tips.collectChoices) { Select(RELEASE_MODES.map { it to it }, options.collectMode, { options = options.copy(collectMode = it) }, minHeight = FIELD_HEIGHT) }
      Labeled(t.sessionAdmin.remaining, t.tips.remaining, t.tips.remainingChoices) { Select(REMAINING_MODES.map { it to it }, options.remainingMode, { options = options.copy(remainingMode = it) }, minHeight = FIELD_HEIGHT) }
      when {
        view.apVersions.size > 1 && seed == null -> Labeled(t.sessionAdmin.archipelago, t.tips.releaseVersion) {
          Select(view.apVersions.map { it to it }, version ?: "", { version = it }, minHeight = FIELD_HEIGHT)
        }
        version != null -> Labeled(t.sessionAdmin.archipelagoVersion(version.orEmpty()), t.tips.releaseVersion) {}
      }
    }
    // The generation's settings (not for a seed that is there already): what the YAMLs may plan by hand in a row of
    // its own, then the balancing and race mode
    if (seed == null) {
      FlowRow(
        horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp),
        itemVerticalAlignment = Alignment.CenterVertically,
      ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
          Txt(t.sessionAdmin.plando, size = 12.5.sp, color = p.muted)
          InfoTip(t.tips.plando)
        }
        PlandoModule.entries.forEach { module ->
          Check(t.sessionAdmin.plandoModule(module), module in options.plando) { on ->
            options = options.copy(plando = if (on) options.plando + module else options.plando - module)
          }
        }
      }
      FlowRow(
        horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp),
        itemVerticalAlignment = Alignment.CenterVertically,
      ) {
        Txt(t.sessionAdmin.generation, size = 12.5.sp, color = p.muted)
        Check(t.sessionAdmin.skipBalancing, options.skipBalancing, t.tips.skipBalancing) { options = options.copy(skipBalancing = it) }
        Check(t.sessionAdmin.raceMode, options.race, t.tips.raceMode) { options = options.copy(race = it) }
      }
    }
    if (view.apVersions.isEmpty()) Txt(t.apworlds.noRelease, size = 12.5.sp, color = p.trap)
    // Someone has to start, and no SyncLock has a single slot
    val openOk = lockedNow.size + syncSlots.size < n && barOk && lonely.isEmpty()
    // Every slot played by someone, hosted, or open to all
    val unplayed = usable.filter { hosted[it.name] != true && openToAll[it.name] != true && users[it.name].isNullOrEmpty() }.map { it.name }
    if (unplayed.isNotEmpty()) Txt(t.sessionAdmin.slotsWithoutPlayer(unplayed.joinToString(", ")), size = 12.5.sp, color = p.warn)

    val canGenerate = ready && problems.none { it.code != Problem.NO_APWORLD } && view.apVersions.isNotEmpty() && openOk &&
      unplayed.isEmpty()
    fun generate() {
      if (busy) return
      busy = true
      sentId = id
      accepted = false
      lostNote = false
      error = null
      failedId = null
      cancelledNote = false
      log.clear()
      logLast = 0
      progress = null
      startedAt = Platform.now()
      quietSince = null
      scope.launch {
        val request = CreateSessionRequest(
          id = id,
          yamls = if (seed != null) emptyList() else yamls.filter { it.fileName !in waitingFiles },
          worlds = usable.map {
            WorldPlan(
              it.name, userIds = if (openToAll[it.name] == true) emptyList() else users[it.name].orEmpty(),
              locked = it.name in lockedNow, random = on && it.name !in syncSlots && choice(it) == LockChoice.RANDOM,
              syncLock = syncs[it.name].takeIf { on },
              keys = if (on && (it.name in lockedNow || it.name in syncSlots)) slotKeys[it.name] else null,
              hosted = hosted[it.name] == true,
              direct = hosted[it.name] == true && direct[it.name] == true,
              open = openToAll[it.name] == true,
            )
          },
          options = (if (locks) options else options.copy(earlyKeys = false, openByChance = false)).copy(openSlots = open),
          apVersion = version,
          seed = seed?.token,
        )
        val body = ApiJson.encodeToString(CreateSessionRequest.serializer(), request)
        // Answered at once: it generates in the background, and the page asks how far it is
        when (val answer = call("POST", "api/sessions", body, Creation.serializer())) {
          is Answer.Ok -> {
            progress = answer.value.progress
            accepted = true
          }
          is Answer.Failed -> {
            error = answer
            busy = false
          }
        }
      }
    }
    // Enter in the session's ID does the same, while the button may
    SideEffect { submit.action = if (canGenerate) ({ generate() }) else null }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
      Button(if (seed != null) t.sessionAdmin.startWithSeed else t.sessionAdmin.generateAndStart, enabled = canGenerate) {
        generate()
      }
    }
    // A refusal of the form: below it, where it was sent
    if (failedId == null) error?.let { GenerationError(it.message, it.detail) }
  }
}

/** A session just created: its game server starts; the slots that start locked. */
@Composable
private fun Created(locked: List<String>, onDone: () -> Unit) {
  val p = LocalPalette.current
  Column(
    Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(p.ok.copy(alpha = 0.1f)).padding(12.dp),
    verticalArrangement = Arrangement.spacedBy(8.dp),
  ) {
    val texts = LocalTexts.current.sessionAdmin
    Txt(texts.sessionCreated, size = 13.sp, weight = FontWeight.SemiBold)
    if (locked.isNotEmpty()) Txt(texts.startLocked(locked.joinToString(", ")), size = 12.5.sp)
    Row { Button(texts.done) { onDone() } }
  }
}

/**
 * A slot's lock with mixed locks: a switch with three stops, open, left to chance, locked. Tap a stop or drag the
 * knob; locked only while [lockAllowed]. Without its [word] (a narrow page's), the stop's word is still the switch's
 * state for assistive tools, and its tip stays.
 */
@Composable
private fun LockSwitch(choice: LockChoice, lockAllowed: Boolean, word: Boolean = true, onChange: (LockChoice) -> Unit) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val current by rememberUpdatedState(choice)
  val change by rememberUpdatedState(onChange)
  val color = when (choice) {
    LockChoice.OPEN -> p.ok
    LockChoice.RANDOM -> p.accent
    LockChoice.LOCKED -> p.locked
  }
  val position by animateFloatAsState(choice.ordinal / 2f, tween(160))
  val label = when (choice) {
    LockChoice.OPEN -> t.sessionAdmin.lockOpen
    LockChoice.RANDOM -> t.sessionAdmin.lockChance
    LockChoice.LOCKED -> t.sessionAdmin.lockLocked
  }
  Tip(t.tips.lockSwitch) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      if (word) Txt(label, size = 12.5.sp, weight = FontWeight.SemiBold, color = color, maxLines = 1)
      BoxWithConstraints(
        Modifier.width(78.dp).height(28.dp).focusRing(CircleShape).clip(CircleShape).background(color.copy(alpha = 0.16f))
          .border(1.dp, color.copy(alpha = 0.5f), CircleShape).hand()
          // The keyboard's (a stop of Tab): Left and Right move it a stop
          .onKeyEvent { event ->
            if (event.type != KeyEventType.KeyDown) return@onKeyEvent false
            val by = when (event.key) {
              Key.DirectionLeft -> -1
              Key.DirectionRight -> 1
              else -> return@onKeyEvent false
            }
            val picked = LockChoice.entries[(current.ordinal + by).coerceIn(0, 2)]
            if (picked != current && (picked != LockChoice.LOCKED || lockAllowed)) change(picked)
            true
          }
          .focusable()
          .semantics { stateDescription = label }
          .pointerInput(lockAllowed) {
            awaitEachGesture {
              val down = awaitFirstDown()
              down.consume()
              var at = down.position.x
              while (true) {
                val moved = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                if (!moved.pressed) break
                if (moved.positionChanged()) {
                  moved.consume()
                  at = moved.position.x
                }
              }
              val picked = LockChoice.entries[(at / size.width * 3).toInt().coerceIn(0, 2)]
              if (picked != LockChoice.LOCKED || lockAllowed || current == LockChoice.LOCKED) change(picked)
            }
          },
        contentAlignment = Alignment.CenterStart,
      ) {
        val travel = maxWidth - 28.dp
        // The stops; locked is faint while it can't be chosen
        LockChoice.entries.forEach { stop ->
          Box(
            Modifier.offset(x = 4.dp + travel * (stop.ordinal / 2f) + 7.dp).size(6.dp).clip(CircleShape)
              .background(p.muted.copy(alpha = if (stop == LockChoice.LOCKED && !lockAllowed) 0.2f else 0.6f))
          )
        }
        Box(
          Modifier.offset(x = 4.dp + travel * position).size(20.dp).clip(CircleShape).background(color),
          contentAlignment = Alignment.Center,
        ) {
          when (choice) {
            LockChoice.OPEN -> DrawnIcon(Icon.CHECK, p.onBrand, 12.dp)
            LockChoice.RANDOM -> Txt("?", size = 12.sp, color = p.onBrand, weight = FontWeight.Bold, maxLines = 1)
            LockChoice.LOCKED -> DrawnIcon(Icon.LOCK, p.onBrand, 12.dp)
          }
        }
      }
    }
  }
}
