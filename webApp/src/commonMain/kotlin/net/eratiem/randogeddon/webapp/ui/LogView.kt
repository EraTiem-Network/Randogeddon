package net.eratiem.randogeddon.webapp.ui

import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.launch
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import net.eratiem.randogeddon.shared.LogLine
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.webapp.app.LocalTexts

/** A search looks for at least this many characters. */
private const val MIN_QUERY = 2

/**
 * A log as it grows ([lines]: oldest first, numbered), newest line on top, as a windowed list (only the lines shown
 * are drawn): shown on top, new lines come in on top; scrolled down, the lines stay put while more come. The search
 * (in what is here) counts the lines found, and its arrows, or Enter and Shift+Enter, go
 * from one to the next, to whichever page it is on; what is found is marked. [color]: a line's own colour, if any.
 */
@Composable
fun LogView(
  lines: List<LogLine>,
  empty: String,
  modifier: Modifier = Modifier,
  height: Dp = 420.dp,
  color: (LogLine) -> Color? = { null },
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  // Newest on top: while it is shown on top it follows the new lines, else it stays where it is
  val list = rememberLazyListState()
  val scope = rememberCoroutineScope()
  val atTop = remember { booleanArrayOf(true) }
  var query by remember { mutableStateOf("") }
  val q = query.trim()
  var current by remember { mutableStateOf(0) }
  val count = lines.size
  // The lines found, newest first (as they are shown), as indices into [lines]
  val found = remember(q, count, lines.firstOrNull()?.n) {
    if (q.length < MIN_QUERY) emptyList()
    else (count - 1 downTo 0).filter { lines[it].text.contains(q, ignoreCase = true) }
  }
  LaunchedEffect(q) { current = 0 }
  fun jump(by: Int) {
    if (found.isEmpty()) return
    current = (current + by).mod(found.size)
    scope.launch { list.scrollToItem(count - 1 - found[current]) }
  }
  LaunchedEffect(list) {
    snapshotFlow { list.firstVisibleItemIndex == 0 && list.firstVisibleItemScrollOffset == 0 }.collect { atTop[0] = it }
  }
  LaunchedEffect(count, lines.lastOrNull()?.n) { if (atTop[0] && count > 0) list.scrollToItem(0) }
  val currentLine = found.getOrNull(current)?.let { lines[it].n }
  val newestFirst = remember(lines, count, lines.firstOrNull()?.n) { lines.asReversed().toList() }
  Column(modifier.fillMaxWidth().card(p)) {
    Row(
      Modifier.fillMaxWidth().padding(start = 12.dp, end = 8.dp, top = 8.dp),
      verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
      FilterField(
        query, { query = it.take(100) }, t.common.search,
        Modifier.width(220.dp).onPreviewKeyEvent { event ->
          if (event.type == KeyEventType.KeyDown && (event.key == Key.Enter || event.key == Key.NumPadEnter)) {
            jump(if (event.isShiftPressed) -1 else 1)
            true
          } else false
        },
        clearable = true,
      )
      if (q.length >= MIN_QUERY) {
        Txt(
          if (found.isEmpty()) t.spoiler.none else "${current + 1} / ${found.size}",
          size = 12.5.sp, maxLines = 1, color = if (found.isEmpty()) p.trap else p.muted,
        )
        if (found.isNotEmpty()) {
          IconButton({ jump(-1) }, Icon.CHEVRON, Modifier.size(30.dp).rotate(180f), label = t.dialogs.previousPage)
          IconButton({ jump(1) }, Icon.CHEVRON, Modifier.size(30.dp), label = t.dialogs.nextPage)
        }
      }
    }
    Box(Modifier.fillMaxWidth().height(height)) {
      Selectable {
        if (count == 0) Txt(empty, size = 13.sp, color = p.muted, modifier = Modifier.padding(12.dp))
        else WindowedColumn(
          newestFirst, Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 6.dp),
          maxHeight = null, state = list, key = { it.n },
        ) { line ->
          val text = remember(line, q, line.n == currentLine, p) {
            buildAnnotatedString {
              append(line.text)
              color(line)?.let { addStyle(SpanStyle(color = it), 0, length) }
              if (q.length >= MIN_QUERY) {
                var at = line.text.indexOf(q, 0, ignoreCase = true)
                while (at >= 0) {
                  val mark = if (line.n == currentLine) p.accent.copy(alpha = 0.55f) else p.warn.copy(alpha = 0.35f)
                  addStyle(SpanStyle(background = mark), at, at + q.length)
                  at = line.text.indexOf(q, at + q.length, ignoreCase = true)
                }
              }
            }
          }
          BasicText(text, style = TextStyle(color = p.text, fontSize = 12.sp, fontFamily = FontFamily.Monospace))
        }
      }
    }
  }
}
