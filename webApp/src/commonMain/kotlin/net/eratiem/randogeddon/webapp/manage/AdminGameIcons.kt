package net.eratiem.randogeddon.webapp.manage

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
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
import kotlin.io.encoding.Base64
import kotlin.io.encoding.ExperimentalEncodingApi
import kotlinx.coroutines.launch
import kotlinx.serialization.builtins.ListSerializer
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.GAME_NAME_MAX
import net.eratiem.randogeddon.shared.GameIcon
import net.eratiem.randogeddon.shared.GameIconAdminList
import net.eratiem.randogeddon.shared.GameIconIndex
import net.eratiem.randogeddon.shared.GameIconRemoval
import net.eratiem.randogeddon.shared.GameIconResult
import net.eratiem.randogeddon.shared.GameIconUpload
import net.eratiem.randogeddon.shared.UploadedYaml
import net.eratiem.randogeddon.shared.i18n.fileSize
import net.eratiem.randogeddon.shared.web.compactSize
import net.eratiem.randogeddon.webapp.api.Answer
import net.eratiem.randogeddon.webapp.api.call
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.PickLimits
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.ui.Button
import net.eratiem.randogeddon.webapp.ui.FilterField
import net.eratiem.randogeddon.webapp.ui.GameChip
import net.eratiem.randogeddon.webapp.ui.GameIconImages
import net.eratiem.randogeddon.webapp.ui.InfoTip
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.Section
import net.eratiem.randogeddon.webapp.ui.SmallButton
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.card

/**
 * The admin panel's game icons: every icon (its picture, size, replacement and removal, asked once more), the games of
 * current and past sessions without one (each with its upload), and an upload for a game typed in. A picked picture is
 * compacted in the browser to [net.eratiem.randogeddon.shared.GAME_ICON_EDGE] pixels on its longer side first (a
 * smaller one goes as it is); the gateway checks what arrives.
 */
@OptIn(ExperimentalLayoutApi::class, ExperimentalEncodingApi::class)
@Composable
fun GameIconsSection() {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val texts = t.gameIcons
  val scope = rememberCoroutineScope()
  var list by remember { mutableStateOf<GameIconAdminList?>(null) }
  var problem by remember { mutableStateOf<String?>(null) }
  var busy by remember { mutableStateOf<String?>(null) }
  var outcome by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
  var other by remember { mutableStateOf("") }
  var removing by remember { mutableStateOf<String?>(null) }

  fun load() = scope.launch {
    when (val answer = call("GET", "api/admin/gameicons", null, GameIconAdminList.serializer())) {
      is Answer.Ok -> { list = answer.value; problem = null }
      is Answer.Failed -> problem = answer.withDetail()
    }
  }
  LaunchedEffect(Unit) { load() }

  fun changed() {
    load()
    // Every chip on the page shows the change
    GameIconImages.refresh()
  }

  fun upload(game: String) {
    if (busy != null || game.isBlank()) return
    Platform.pickFiles(
      "gameicon", ".png,.jpg,.jpeg,.gif,.webp", binary = true, PickLimits.GAME_ICON_BYTES, multiple = false,
      onProblem = { file, why -> outcome = false to pickProblem(t, file, why, PickLimits.GAME_ICON_BYTES) },
    ) { json ->
      val file = runCatching { ApiJson.decodeFromString(ListSerializer(UploadedYaml.serializer()), json) }.getOrDefault(emptyList())
        .firstOrNull() ?: return@pickFiles
      if (busy != null) return@pickFiles
      val bytes = runCatching { Base64.decode(file.content) }.getOrNull()
      val size = bytes?.let { Platform.imageSize(it) }
      if (bytes == null || size == null) {
        outcome = false to texts.notAdded(game, texts.notAnImage)
        return@pickFiles
      }
      val (width, height) = compactSize(size.first, size.second)
      val compacted = if (width to height == size) bytes else Platform.compactImage(bytes, width, height)
      if (compacted == null) {
        outcome = false to texts.notAdded(game, texts.notAnImage)
        return@pickFiles
      }
      busy = texts.uploading(game)
      outcome = null
      scope.launch {
        val body = ApiJson.encodeToString(GameIconUpload.serializer(), GameIconUpload(game, Base64.encode(compacted)))
        outcome = when (val answer = call("POST", "api/admin/gameicons", body, GameIconResult.serializer())) {
          is Answer.Ok -> answer.value.error?.let { false to texts.notAdded(game, it) } ?: (true to texts.added(game))
          is Answer.Failed -> false to texts.notAdded(game, answer.withDetail())
        }
        if (outcome?.first == true && game == other.trim()) other = ""
        busy = null
        changed()
      }
    }
  }

  fun remove(game: String) {
    removing = null
    busy = game
    scope.launch {
      val body = ApiJson.encodeToString(GameIconRemoval.serializer(), GameIconRemoval(game))
      outcome = when (val answer = call("POST", "api/admin/gameicons/remove", body, GameIconIndex.serializer())) {
        is Answer.Ok -> true to texts.removed(game)
        is Answer.Failed -> false to answer.withDetail()
      }
      busy = null
      changed()
    }
  }

  val current = list
  Section(texts.title, subtitle = texts.subtitle, actions = { InfoTip(texts.tip) }) {
    Column(Modifier.fillMaxWidth().card(p).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
      problem?.let { Txt(it, size = 12.5.sp, color = p.trap) }
      current?.problem?.let { Txt(it, size = 12.5.sp, color = p.trap) }
      busy?.let { Txt(it, size = 12.5.sp, color = p.muted) }
      outcome?.let { (ok, text) -> Txt(text, size = 12.5.sp, color = if (ok) p.ok else p.trap) }
      removing?.let { game ->
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
          Txt(texts.removeQuestion(game), size = 13.sp)
          Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(texts.yesRemove, danger = true) { remove(game) }
            Button(t.common.cancel) { removing = null }
          }
        }
      }
      when {
        current == null -> Txt(if (problem == null) texts.listing else "…", size = 13.sp, color = p.muted)
        else -> {
          // The games of the sessions still without one
          Txt(texts.missing, size = 13.sp, weight = FontWeight.SemiBold)
          if (current.missing.isEmpty()) Txt(texts.noneMissing, size = 12.5.sp, color = p.muted)
          FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            current.missing.forEach { game ->
              key(game) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                  GameChip(game, size = 28.dp)
                  Txt(game, size = 13.sp, maxLines = 1)
                  if (busy == null) SmallButton(texts.upload, { upload(game) })
                }
              }
            }
          }
          // A game typed in (one no session has yet)
          Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            FilterField(other, { other = it.take(GAME_NAME_MAX) }, texts.gameName, Modifier.widthIn(max = 360.dp).weight(1f, fill = false))
            if (busy == null && other.isNotBlank()) SmallButton(texts.upload, { upload(other.trim()) })
          }
          if (current.icons.isEmpty()) Txt(texts.noneYet, size = 13.sp, color = p.muted)
          current.icons.forEach { icon -> key(icon.game) { IconRow(icon, enabled = busy == null, { upload(icon.game) }, { removing = icon.game }) } }
        }
      }
    }
  }
}

/** One icon: its picture as its chip shows it, its game, its size, and its replacement and removal. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun IconRow(icon: GameIcon, enabled: Boolean, onReplace: () -> Unit, onRemove: () -> Unit) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  FlowRow(
    horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(6.dp),
    itemVerticalAlignment = Alignment.CenterVertically,
  ) {
    GameChip(icon.game, size = 40.dp)
    Column {
      Txt(icon.game, size = 13.5.sp, weight = FontWeight.SemiBold, maxLines = 1)
      Txt(t.gameIcons.sized(icon.width, icon.height, t.fileSize(icon.size.toLong())), size = 12.sp, color = p.muted)
    }
    if (enabled) {
      SmallButton(t.gameIcons.replace, onReplace)
      SmallButton(t.gameIcons.remove, onRemove)
    }
  }
}

/** A failure's words with what the tracker or the gateway said below them (the cause, for the Administrator). */
private fun Answer.Failed.withDetail(): String = listOfNotNull(message, detail?.takeIf { it.isNotBlank() }).joinToString("\n")
