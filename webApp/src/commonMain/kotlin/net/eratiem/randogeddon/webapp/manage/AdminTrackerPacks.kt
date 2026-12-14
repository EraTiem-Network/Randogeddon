package net.eratiem.randogeddon.webapp.manage

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.builtins.ListSerializer
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.TrackerPackInfo
import net.eratiem.randogeddon.shared.TrackerPackList
import net.eratiem.randogeddon.shared.TrackerPackResult
import net.eratiem.randogeddon.shared.TrackerPackSetting
import net.eratiem.randogeddon.shared.TrackerPackUpload
import net.eratiem.randogeddon.shared.UploadedYaml
import net.eratiem.randogeddon.shared.i18n.fileSize
import net.eratiem.randogeddon.webapp.api.Answer
import net.eratiem.randogeddon.webapp.api.call
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.PickLimits
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.ui.Button
import net.eratiem.randogeddon.webapp.ui.Check
import net.eratiem.randogeddon.webapp.ui.InfoTip
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.Pill
import net.eratiem.randogeddon.webapp.ui.Section
import net.eratiem.randogeddon.webapp.ui.Select
import net.eratiem.randogeddon.webapp.ui.SmallButton
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.card

/**
 * The admin panel's tracker packs (PopTracker packs, for the games' own maps): an upload (a zip; one of the same pack
 * and version is replaced only once that is confirmed), and per pack its game (the one it names itself for suggested
 * until confirmed), its variant, how many of the game's checks it places, its notes, whether it is in use (switching
 * it on confirms the game; one pack per game), and its deletion.
 */
@Composable
fun TrackerPacksSection() {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val texts = t.trackerPacks
  val scope = rememberCoroutineScope()
  var list by remember { mutableStateOf<TrackerPackList?>(null) }
  var problem by remember { mutableStateOf<String?>(null) }
  // What goes on now (an upload, a pack prepared again, a deletion); what the last one said
  var busy by remember { mutableStateOf<String?>(null) }
  var outcome by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
  var pill by remember { mutableStateOf<UploadPill?>(null) }
  // An upload of a pack that is there already, and the answer it waits for (true: replace)
  var asking by remember { mutableStateOf<Pair<TrackerPackInfo, CompletableDeferred<Boolean>>?>(null) }

  fun load() = scope.launch {
    when (val answer = call("GET", "api/admin/trackerpacks", null, TrackerPackList.serializer())) {
      is Answer.Ok -> { list = answer.value; problem = null }
      is Answer.Failed -> problem = answer.message
    }
  }
  LaunchedEffect(Unit) { load() }

  suspend fun send(file: UploadedYaml, replace: Boolean): Answer<TrackerPackResult> {
    val body = ApiJson.encodeToString(TrackerPackUpload.serializer(), TrackerPackUpload(file.fileName, file.content, replace))
    return call("POST", "api/admin/trackerpacks", body, TrackerPackResult.serializer())
  }

  /** The upload's pill and line for [r]: taken, or why not. */
  fun ended(r: TrackerPackResult) {
    val added = r.pack
    pill = UploadPill(r.file, if (added != null) UploadState.ADDED else UploadState.FAILED,
      added?.let { texts.added(texts.named(it.name, it.version)) } ?: texts.notAdded(r.file, r.error.orEmpty()))
  }

  fun upload() {
    if (busy != null) return
    Platform.pickFiles(
      "trackerpack", ".zip", binary = true, PickLimits.TRACKER_PACK_BYTES, multiple = false,
      onProblem = { file, why ->
        pill = null
        outcome = false to pickProblem(t, file, why, PickLimits.TRACKER_PACK_BYTES)
      },
    ) { json ->
      val file = runCatching { ApiJson.decodeFromString(ListSerializer(UploadedYaml.serializer()), json) }.getOrDefault(emptyList())
        .firstOrNull() ?: return@pickFiles
      if (busy != null) return@pickFiles
      busy = texts.uploading(file.fileName)
      outcome = null
      pill = UploadPill(file.fileName, UploadState.CHECKING, texts.pillChecking)
      scope.launch {
        when (val answer = send(file, replace = false)) {
          is Answer.Failed -> pill = UploadPill(file.fileName, UploadState.FAILED, answer.message)
          is Answer.Ok -> {
            val there = answer.value.conflict
            if (there == null) ended(answer.value)
            else {
              pill = UploadPill(file.fileName, UploadState.ASKING, texts.pillAsking)
              val decision = CompletableDeferred<Boolean>()
              asking = there to decision
              val replace = decision.await()
              asking = null
              if (!replace) pill = UploadPill(file.fileName, UploadState.SKIPPED, texts.skipped(file.fileName))
              else {
                pill = UploadPill(file.fileName, UploadState.CHECKING, texts.pillChecking)
                when (val again = send(file, replace = true)) {
                  is Answer.Ok -> ended(again.value)
                  is Answer.Failed -> pill = UploadPill(file.fileName, UploadState.FAILED, again.message)
                }
              }
            }
          }
        }
        busy = null
        load()
        // Taken without trouble: its pill goes by itself after a while
        val shown = pill
        if (shown?.state == UploadState.ADDED) {
          delay(10_000)
          if (pill == shown) pill = null
        }
      }
    }
  }

  /** Pack [pack] set to [setting] (prepared again where its game or variant changes: a moment). */
  fun set(pack: TrackerPackInfo, setting: TrackerPackSetting) {
    if (busy != null) return
    busy = texts.working(texts.named(pack.name, pack.version))
    outcome = null
    scope.launch {
      val body = ApiJson.encodeToString(TrackerPackSetting.serializer(), setting)
      when (val answer = call("PUT", "api/admin/trackerpacks/${pack.id}", body, TrackerPackList.serializer())) {
        is Answer.Ok -> list = answer.value
        is Answer.Failed -> outcome = false to answer.message
      }
      busy = null
    }
  }

  fun delete(pack: TrackerPackInfo) {
    if (busy != null) return
    busy = texts.working(texts.named(pack.name, pack.version))
    outcome = null
    scope.launch {
      when (val answer = call("DELETE", "api/admin/trackerpacks/${pack.id}", null, TrackerPackList.serializer())) {
        is Answer.Ok -> list = answer.value
        is Answer.Failed -> outcome = false to answer.message
      }
      busy = null
    }
  }

  val current = list
  Section(texts.title, subtitle = texts.subtitle, actions = {
    InfoTip(texts.tip)
    if (busy == null) SmallButton(texts.upload, ::upload)
  }) {
    Column(Modifier.fillMaxWidth().card(p).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
      problem?.let { Txt(it, size = 12.5.sp, color = p.trap) }
      current?.problem?.let { Txt(it, size = 12.5.sp, color = p.trap) }
      pill?.let { UploadPills(listOf(it)) }
      busy?.takeIf { pill == null }?.let { Txt(it, size = 12.5.sp, color = p.muted) }
      outcome?.let { (ok, text) -> Txt(text, size = 12.5.sp, color = if (ok) p.ok else p.trap) }
      if (busy == null && asking == null && (pill != null || outcome != null)) {
        Row { SmallButton(texts.clearOutcome, { pill = null; outcome = null }) }
      }
      asking?.let { (there, decision) ->
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
          Txt(texts.replaces(texts.named(there.name, there.version)), size = 13.sp)
          Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(texts.replace, danger = true) { decision.complete(true) }
            Button(texts.skip) { decision.complete(false) }
          }
        }
      }
      when {
        current == null -> Txt(if (problem == null) texts.listing else "…", size = 13.sp, color = p.muted)
        current.packs.isEmpty() -> Txt(texts.noneYet, size = 13.sp, color = p.muted)
        else -> current.packs.forEach { pack ->
          key(pack.id) {
            PackCard(
              pack, current.games, current.release, enabled = busy == null,
              onSet = { set(pack, it) }, onDelete = { delete(pack) },
            )
          }
        }
      }
    }
  }
}

/**
 * One pack: its name and version (and its zip's size), its game and variant as choices, what its maps place of the
 * game's checks, how many items its item grid has, its notes, its use, its deletion (asked once more). The rows wrap on
 * a narrow page.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PackCard(
  pack: TrackerPackInfo,
  games: List<String>,
  release: String?,
  enabled: Boolean,
  onSet: (TrackerPackSetting) -> Unit,
  onDelete: () -> Unit,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val texts = t.trackerPacks
  var deleting by remember(pack.id) { mutableStateOf(false) }
  // The game shown: the one set, else the suggested one (it counts as chosen once the pack is switched on)
  val game = pack.game ?: pack.suggestion
  val suggested = pack.game == null && pack.suggestion != null
  Column(
    Modifier.fillMaxWidth().card(p, color = p.panelAlt).padding(12.dp),
    verticalArrangement = Arrangement.spacedBy(8.dp),
  ) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      Txt(texts.named(pack.name, pack.version), size = 14.sp, weight = FontWeight.SemiBold, maxLines = 2, modifier = Modifier.weight(1f))
      Txt(t.fileSize(pack.size), size = 12.sp, color = p.muted, maxLines = 1)
      if (enabled && !deleting) SmallButton(texts.delete, { deleting = true })
    }
    FlowRow(
      horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp),
      itemVerticalAlignment = Alignment.CenterVertically,
    ) {
      Labeled(texts.game, tip = release?.let { texts.gamesOf(it) }) {
        Select(
          listOf<Pair<String?, String>>(null to texts.chooseGame) + games.map { it to it }, game,
          onSelect = { chosen -> if (enabled && chosen != game) onSet(TrackerPackSetting(chosen, pack.variant, pack.inUse && chosen != null)) },
          minHeight = FIELD_HEIGHT, maxLabel = 220.dp,
        )
      }
      if (suggested) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
          Pill(texts.suggested, p.warn)
          InfoTip(texts.suggestedTip(pack.gameName.orEmpty()))
        }
      }
      if (pack.variants.size > 1) {
        Labeled(texts.variant) {
          Select(
            pack.variants.map { it.key to it.name }, pack.variant,
            onSelect = { chosen -> if (enabled && chosen != pack.variant) onSet(TrackerPackSetting(pack.game, chosen, pack.inUse)) },
            minHeight = FIELD_HEIGHT, maxLabel = 180.dp,
          )
        }
      }
      Check(texts.inUse, pack.inUse, tip = texts.inUseTip, enabled = enabled && game != null) { on ->
        onSet(TrackerPackSetting(game, pack.variant, on))
      }
    }
    if (game == null) Txt(pack.gameName?.let { texts.notInstalled(it) } ?: texts.namesNoGame, size = 12.5.sp, color = p.warn)
    FlowRow(
      horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp),
      itemVerticalAlignment = Alignment.CenterVertically,
    ) {
      Txt(texts.maps(pack.maps, pack.images), size = 12.5.sp, color = p.muted, maxLines = 1)
      // Its item grid, where it has one: how many item cells each of its layouts has
      if (pack.itemsCompact > 0 || pack.itemsAll > 0) {
        Txt(texts.itemGrid(pack.itemsCompact, pack.itemsAll), size = 12.5.sp, color = p.muted, maxLines = 1)
      }
      val locations = pack.locations
      if (pack.matchedWith != null) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
          if (locations != null) {
            Txt(texts.places(pack.placed, locations), size = 12.5.sp, weight = FontWeight.SemiBold, maxLines = 1)
            InfoTip(texts.placesTip(pack.unmatched))
          } else {
            Txt(texts.notCounted, size = 12.5.sp, color = p.warn, maxLines = 1)
          }
        }
      }
      if (pack.notes.isNotEmpty()) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
          Txt(texts.notes(pack.notes.size), size = 12.5.sp, color = p.muted, maxLines = 1)
          InfoTip(pack.notes.joinToString("\n"))
        }
      }
    }
    if (deleting) {
      Confirm(texts.deleteQuestion(texts.named(pack.name, pack.version)), texts.yesDelete, danger = true,
        onYes = { deleting = false; onDelete() }, onCancel = { deleting = false })
    }
  }
}
