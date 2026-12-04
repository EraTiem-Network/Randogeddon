package net.eratiem.randogeddon.webapp.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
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
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.InputTransformation
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.PopupProperties
import kotlin.math.roundToInt
import net.eratiem.randogeddon.webapp.app.LocalFonts
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.manage.FIELD_HEIGHT

/** Lists longer than this get a search field on top. */
private const val SEARCH_FROM = 10

/** A dropdown's options have their focus ring inside: outside, the list's scrolling would cut it at its ends. */
private val OPTION_RING = (-2).dp

/**
 * The search field on top of a dropdown's list: focused right away, except on a touch screen (its keyboard would
 * cover the list).
 */
@Composable
internal fun DropdownSearch(query: String, onChange: (String) -> Unit) {
  val focus = remember { FocusRequester() }
  FilterField(query, onChange, LocalTexts.current.common.search, Modifier.fillMaxWidth().focusRequester(focus))
  LaunchedEffect(Unit) { if (!Platform.touchScreen()) focus.requestFocus() }
}

/**
 * A compact dropdown: shows the selected option's label, lists all options in a popup (with a search field when
 * there are more than [SEARCH_FROM]). [minHeight]: e.g. a form's field height. [maxLabel]: how wide the selected
 * option's label gets before it is cut. [tab]: shaped as a selected tab on the frame below it ([tabShape], a line of
 * the accent on top), not as a field.
 */
@Composable
fun <T> Select(
  options: List<Pair<T, String>>,
  selected: T,
  onSelect: (T) -> Unit,
  modifier: Modifier = Modifier,
  minHeight: Dp = 0.dp,
  maxLabel: Dp = 160.dp,
  tab: Boolean = false,
) {
  val p = LocalPalette.current
  var open by remember { mutableStateOf(false) }
  var closedAt by remember { mutableLongStateOf(0L) }
  var query by remember { mutableStateOf("") }
  var anchorHeight by remember { mutableStateOf(0) }
  Box(modifier.onSizeChanged { anchorHeight = it.height }) {
    Row(
      // Shaped like the buttons and text fields, or as a tab
      (if (tab) Modifier.heightIn(min = minHeight).focusRing(tabShape).clip(tabShape).background(p.panelAlt).tabLine(p.accent)
      else Modifier.heightIn(min = minHeight).focusRing().clip(RoundedCornerShape(10.dp)).background(p.panelAlt)
        .border(1.dp, p.border, RoundedCornerShape(10.dp)))
        .hand().clickable(role = Role.DropdownList) { if (!justClosed(closedAt)) { open = !open; query = "" } }
        .padding(start = if (tab) 14.dp else 10.dp, end = if (tab) 10.dp else 6.dp, top = 4.dp, bottom = 4.dp),
      verticalAlignment = Alignment.CenterVertically,
    ) {
      Txt(options.firstOrNull { it.first == selected }?.second ?: "", size = if (tab) 13.sp else 12.5.sp, maxLines = 1,
        weight = if (tab) FontWeight.SemiBold else FontWeight.Normal,
        modifier = Modifier.widthIn(max = maxLabel))
      Spacer(Modifier.width(4.dp))
      DrawnIcon(Icon.CHEVRON, p.muted, 14.dp)
    }
    if (open) {
      val searchable = options.size > SEARCH_FROM
      val shown = options.filter { (_, label) -> !searchable || query.isBlank() || label.contains(query.trim(), ignoreCase = true) }
      AppPopup(
        offset = IntOffset(0, anchorHeight + 6),
        onDismissRequest = { open = false; closedAt = Platform.now() },
        properties = PopupProperties(focusable = true),
      ) {
        Column(
          Modifier.widthIn(min = 150.dp, max = 260.dp).card(p, RoundedCornerShape(12.dp)).padding(4.dp),
          verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
          if (searchable) DropdownSearch(query) { query = it }
          Column(Modifier.heightIn(max = 320.dp).scrolling()) {
            if (shown.isEmpty()) Txt(LocalTexts.current.common.nothingFound, size = 13.sp, color = p.muted, modifier = Modifier.padding(10.dp))
            shown.forEach { (value, label) ->
              val active = value == selected
              Txt(
                label, size = 13.sp, maxLines = 1,
                weight = if (active) FontWeight.SemiBold else FontWeight.Normal,
                color = if (active) p.accent else p.text,
                modifier = Modifier.fillMaxWidth().focusRing(RoundedCornerShape(8.dp), gap = OPTION_RING)
                  .clip(RoundedCornerShape(8.dp))
                  .background(if (active) p.accent.copy(alpha = 0.1f) else Color.Transparent)
                  .hand().selectable(active, role = Role.RadioButton) { onSelect(value); open = false }
                  .padding(horizontal = 12.dp, vertical = 7.dp),
              )
            }
          }
        }
      }
    }
  }
}

/**
 * A dropdown with a second line per option, and a search field on top of its list when it has more than
 * [SEARCH_FROM]. [options]: value, label and a second line (e.g. the game, shown as a game chip too unless [chip] is
 * off); the search matches both. Long lists show the first 300 matches: the search finds the rest. With [heading]
 * (its text size) it is part of a heading: just the label and the chevron, no field around them, no second line.
 */
@Composable
fun <T> SearchableSelect(
  options: List<Triple<T, String, String>>,
  selected: T,
  onSelect: (T) -> Unit,
  modifier: Modifier = Modifier,
  chip: Boolean = true,
  placeholder: String = "",
  /** E.g. as tall as the buttons next to it. */
  minHeight: Dp = 0.dp,
  heading: TextUnit? = null,
  /** The label's colour with [heading] (e.g. white on the gradient); the text's otherwise. */
  headingColor: Color? = null,
) {
  val p = LocalPalette.current
  var open by remember { mutableStateOf(false) }
  var closedAt by remember { mutableLongStateOf(0L) }
  var query by remember { mutableStateOf("") }
  var anchorHeight by remember { mutableStateOf(0) }
  val current = options.firstOrNull { it.first == selected }
  Box(modifier.onSizeChanged { anchorHeight = it.height }) {
    if (heading != null) {
      Row(
        Modifier.heightIn(min = minHeight).focusRing().clip(RoundedCornerShape(10.dp))
          .hand().clickable(role = Role.DropdownList) { if (!justClosed(closedAt)) { open = !open; query = "" } }
          .padding(horizontal = 4.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
      ) {
        val color = headingColor ?: p.text
        Txt(current?.second ?: placeholder, size = heading, weight = FontWeight.Bold, maxLines = 1,
          color = if (current == null) color.copy(alpha = 0.7f) else color, modifier = Modifier.weight(1f, fill = false))
        DrawnIcon(Icon.CHEVRON, headingColor?.copy(alpha = 0.85f) ?: p.muted, 16.dp)
      }
    } else Row(
      Modifier.fillMaxWidth().heightIn(min = minHeight).focusRing().clip(RoundedCornerShape(10.dp)).background(p.panelAlt)
        .border(1.dp, p.border, RoundedCornerShape(10.dp))
        .hand().clickable(role = Role.DropdownList) { if (!justClosed(closedAt)) { open = !open; query = "" } }
        .padding(start = 10.dp, end = 8.dp, top = 6.dp, bottom = 6.dp),
      verticalAlignment = Alignment.CenterVertically,
      horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
      if (current != null && chip) GameChip(current.third, size = 24.dp)
      Column(Modifier.weight(1f)) {
        Txt(current?.second ?: placeholder, size = 13.sp, weight = FontWeight.SemiBold, maxLines = 1,
          color = if (current == null) p.muted else p.text)
        if (current != null && current.third.isNotEmpty()) Txt(current.third, size = 11.5.sp, color = p.muted, maxLines = 1)
      }
      DrawnIcon(Icon.CHEVRON, p.muted, 14.dp)
    }
    if (open) {
      val searchable = options.size > SEARCH_FROM
      val shown = options.filter { (_, label, detail) ->
        !searchable || query.isBlank() || label.contains(query.trim(), ignoreCase = true) ||
          detail.contains(query.trim(), ignoreCase = true)
      }.take(300)
      AppPopup(
        offset = IntOffset(0, anchorHeight + 6),
        onDismissRequest = { open = false; closedAt = Platform.now() },
        properties = PopupProperties(focusable = true),
      ) {
        Column(
          Modifier.widthIn(min = 220.dp, max = 320.dp).card(p, RoundedCornerShape(12.dp)).padding(6.dp),
          verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
          if (searchable) DropdownSearch(query) { query = it }
          Column(Modifier.heightIn(max = 280.dp).scrolling()) {
            if (shown.isEmpty()) Txt(LocalTexts.current.common.nothingFound, size = 13.sp, color = p.muted, modifier = Modifier.padding(10.dp))
            shown.forEach { (value, label, detail) ->
              val active = value == selected
              Row(
                Modifier.fillMaxWidth().focusRing(RoundedCornerShape(8.dp), gap = OPTION_RING).clip(RoundedCornerShape(8.dp))
                  .background(if (active) p.accent.copy(alpha = 0.1f) else Color.Transparent)
                  .hand().selectable(active, role = Role.RadioButton) { onSelect(value); open = false }
                  .padding(horizontal = 8.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
              ) {
                if (chip) GameChip(detail, size = 24.dp)
                Column {
                  Txt(label, size = 13.sp, maxLines = 2, weight = if (active) FontWeight.SemiBold else FontWeight.Normal,
                    color = if (active) p.accent else p.text)
                  if (detail.isNotEmpty()) Txt(detail, size = 11.5.sp, color = p.muted, maxLines = 1)
                }
              }
            }
          }
        }
      }
    }
  }
}

/**
 * A slider over the whole numbers of [range]: tap the track or drag the knob; from the keyboard (Tab to it) the arrow
 * keys step, Home and End go to the ends. Each number is a dot on the track while there are few of them.
 */
@Composable
fun StepSlider(value: Int, range: IntRange, onChange: (Int) -> Unit, modifier: Modifier = Modifier) {
  val p = LocalPalette.current
  val change by rememberUpdatedState(onChange)
  val steps = (range.last - range.first).coerceAtLeast(1)
  val fraction = ((value - range.first).toFloat() / steps).coerceIn(0f, 1f)
  BoxWithConstraints(
    modifier.height(28.dp).focusRing(CircleShape).onKeyEvent { event ->
      if (event.type != KeyEventType.KeyDown) return@onKeyEvent false
      val to = when (event.key) {
        Key.DirectionLeft, Key.DirectionDown -> value - 1
        Key.DirectionRight, Key.DirectionUp -> value + 1
        Key.MoveHome -> range.first
        Key.MoveEnd -> range.last
        else -> return@onKeyEvent false
      }.coerceIn(range)
      if (to != value) change(to)
      true
    }.focusable().hand().pointerInput(range.first, range.last) {
      val knob = KNOB.toPx() / 2
      fun pick(x: Float) {
        val f = ((x - knob) / (size.width - 2 * knob)).coerceIn(0f, 1f)
        change(range.first + (f * steps).roundToInt())
      }
      awaitEachGesture {
        val down = awaitFirstDown()
        down.consume()
        pick(down.position.x)
        while (true) {
          val moved = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
          if (!moved.pressed) break
          if (moved.positionChanged()) {
            moved.consume()
            pick(moved.position.x)
          }
        }
      }
    },
    contentAlignment = Alignment.CenterStart,
  ) {
    val travel = maxWidth - KNOB
    Box(Modifier.padding(horizontal = KNOB / 2).fillMaxWidth().height(6.dp).clip(CircleShape).background(p.barBackground)) {
      Box(Modifier.fillMaxWidth(fraction).height(6.dp).clip(CircleShape).background(p.brand))
    }
    if (steps <= 20) {
      for (i in 0..steps) {
        Box(
          Modifier.offset(x = KNOB / 2 - 2.dp + travel * (i.toFloat() / steps)).size(4.dp).clip(CircleShape)
            .background(if (i.toFloat() / steps <= fraction) p.onBrand.copy(alpha = 0.8f) else p.muted.copy(alpha = 0.6f))
        )
      }
    }
    Box(
      Modifier.offset(x = travel * fraction).size(KNOB).shadow(2.dp, CircleShape).clip(CircleShape)
        .background(p.onBrand).border(2.dp, p.accent, CircleShape)
    )
  }
}

private val KNOB = 20.dp

/**
 * A one-line field for a [value] kept outside it: what is typed goes to [onChange] (what [allow] lets through), and a
 * value set from outside (emptied, a step of the arrows, a new form) comes into the field. [onSubmit]: Enter in it
 * (a key a handler in [modifier] takes first, such as the console's, stays its own); [onKey]: other keys pressed in it,
 * `true` when taken. [decorate] draws around the text ([inner]); its `empty` says whether the field shows nothing,
 * `focused` whether it has the focus.
 */
@Composable
private fun OneLineField(
  value: String,
  onChange: (String) -> Unit,
  modifier: Modifier,
  allow: InputTransformation? = null,
  onSubmit: (() -> Unit)? = null,
  onKey: (Key) -> Boolean = { false },
  decorate: @Composable (empty: Boolean, focused: Boolean, inner: @Composable () -> Unit) -> Unit,
) {
  val p = LocalPalette.current
  val state = rememberTextFieldState(value)
  val current by rememberUpdatedState(value)
  val changed by rememberUpdatedState(onChange)
  val submit by rememberUpdatedState(onSubmit)
  val otherKey by rememberUpdatedState(onKey)
  val interaction = remember { MutableInteractionSource() }
  val focused by interaction.collectIsFocusedAsState()
  LaunchedEffect(value) { if (state.text.toString() != value) state.setTextAndPlaceCursorAtEnd(value) }
  LaunchedEffect(state) {
    snapshotFlow { state.text.toString() }.collect { if (it != current) changed(it) }
  }
  BasicTextField(
    state,
    modifier.onPreviewKeyEvent { event ->
      if (event.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
      val send = submit
      if (send != null && (event.key == Key.Enter || event.key == Key.NumPadEnter)) {
        // What was typed last may not have reached [onChange] yet: it does now, before the submit reads it
        val typed = state.text.toString()
        if (typed != current) changed(typed)
        send()
        true
      } else otherKey(event.key)
    },
    inputTransformation = allow,
    textStyle = TextStyle(color = p.text, fontSize = 13.sp * LocalFonts.current.textScale, fontFamily = LocalFonts.current.text),
    lineLimits = TextFieldLineLimits.SingleLine,
    cursorBrush = SolidColor(p.accent),
    interactionSource = interaction,
    decorator = { inner -> decorate(state.text.isEmpty(), focused, inner) },
  )
}

/** A field's frame: its border in the accent colour while it has the focus (a click into it as well as Tab). */
private fun Modifier.fieldFrame(palette: Palette, focused: Boolean): Modifier =
  clip(RoundedCornerShape(10.dp)).background(palette.panelAlt)
    .border(if (focused) 2.dp else 1.dp, if (focused) palette.accent else palette.border, RoundedCornerShape(10.dp))

/**
 * A one-line text field. [clearable] (a search): an × at its end empties it, while there is something in it (the
 * mouse's; from the keyboard, select all and delete). [onSubmit]: what Enter in it does (send the form, start the
 * search).
 */
@Composable
fun FilterField(
  value: String,
  onChange: (String) -> Unit,
  placeholder: String,
  modifier: Modifier = Modifier,
  minHeight: Dp = 0.dp,
  clearable: Boolean = false,
  onSubmit: (() -> Unit)? = null,
) {
  val p = LocalPalette.current
  OneLineField(value, onChange, modifier, onSubmit = onSubmit) { empty, focused, inner ->
    Row(
      Modifier.fillMaxWidth().heightIn(min = minHeight).fieldFrame(p, focused)
        .padding(start = 10.dp, end = if (clearable) 4.dp else 10.dp),
      verticalAlignment = Alignment.CenterVertically,
    ) {
      Box(Modifier.weight(1f).padding(vertical = 7.dp), contentAlignment = Alignment.CenterStart) {
        if (empty) Txt(placeholder, size = 13.sp, color = p.muted)
        inner()
      }
      if (clearable && !empty) {
        Box(
          // Not a stop of its own for Tab, between the field and what follows it
          Modifier.size(22.dp).clip(CircleShape).hand().focusProperties { canFocus = false }.clickable { onChange("") },
          contentAlignment = Alignment.Center,
        ) { DrawnIcon(Icon.CLOSE, p.muted, 10.dp) }
      }
    }
  }
}

/**
 * One of a few choices as buttons side by side (only one is chosen, filled): [options] are value, label and maybe an
 * icon before it.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun <T> Choice(options: List<Triple<T, String, Icon?>>, selected: T, onSelect: (T) -> Unit, modifier: Modifier = Modifier) {
  val p = LocalPalette.current
  FlowRow(modifier, horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
    options.forEach { (value, label, icon) ->
      val active = value == selected
      val shape = RoundedCornerShape(10.dp)
      Row(
        Modifier.heightIn(min = FIELD_HEIGHT).focusRing(shape).clip(shape).background(if (active) p.accent else p.panelAlt)
          .border(1.dp, if (active) p.accent else p.border, shape)
          .hand().selectable(active, role = Role.RadioButton) { if (!active) onSelect(value) }
          .padding(horizontal = 12.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
      ) {
        if (icon != null) DrawnIcon(icon, if (active) p.onBrand else p.text, 14.dp)
        Txt(
          label, size = 12.5.sp, maxLines = 1, color = if (active) p.onBrand else p.text,
          weight = if (active) FontWeight.SemiBold else FontWeight.Normal,
        )
      }
    }
  }
}

/**
 * A field for a whole number in [range], with an arrow up and down inside it (the keyboard's arrow keys do the same).
 * Empty, it shows [placeholder] (the number that applies without one of its own), which is also where the arrows start
 * from. [onSubmit]: what Enter in it does.
 */
@Composable
fun NumberField(
  value: String,
  onChange: (String) -> Unit,
  placeholder: String,
  range: IntRange,
  modifier: Modifier = Modifier,
  minHeight: Dp = 0.dp,
  onSubmit: (() -> Unit)? = null,
) {
  val p = LocalPalette.current
  fun step(by: Int) {
    val from = value.trim().toIntOrNull() ?: placeholder.toIntOrNull()
    onChange((if (from == null) range.first else (from + by)).coerceIn(range).toString())
  }
  // Digits only, no more of them than the range's end has
  val digits = range.last.toString().length
  val allow = remember(digits) {
    InputTransformation {
      if (length > digits || asCharSequence().any { !it.isDigit() }) revertAllChanges()
    }
  }
  val arrowKeys: (Key) -> Boolean = { key ->
    when (key) {
      Key.DirectionUp -> { step(1); true }
      Key.DirectionDown -> { step(-1); true }
      else -> false
    }
  }
  OneLineField(value, onChange, modifier, allow, onSubmit, arrowKeys) { empty, focused, inner ->
    Row(
      Modifier.fillMaxWidth().heightIn(min = minHeight).fieldFrame(p, focused).padding(start = 10.dp, end = 4.dp),
      verticalAlignment = Alignment.CenterVertically,
    ) {
      Box(Modifier.weight(1f).padding(vertical = 7.dp), contentAlignment = Alignment.CenterStart) {
        if (empty) Txt(placeholder, size = 13.sp, color = p.muted)
        inner()
      }
      // The mouse's; the keyboard has its arrow keys in the field (no stops of their own for Tab)
      Column {
        Box(
          Modifier.size(18.dp, 14.dp).rotate(180f).hand().focusProperties { canFocus = false }.clickable { step(1) },
          contentAlignment = Alignment.Center,
        ) {
          DrawnIcon(Icon.CHEVRON, p.muted, 12.dp)
        }
        Box(
          Modifier.size(18.dp, 14.dp).hand().focusProperties { canFocus = false }.clickable { step(-1) },
          contentAlignment = Alignment.Center,
        ) {
          DrawnIcon(Icon.CHEVRON, p.muted, 12.dp)
        }
      }
    }
  }
}

/** Fades content of locked worlds. */
fun Modifier.dimmedIf(dimmed: Boolean): Modifier = if (dimmed) alpha(0.6f) else this

/** A tab's shape: its top corners round, its foot square on the frame below it. */
val tabShape = RoundedCornerShape(topStart = 10.dp, topEnd = 10.dp)

/** The selected tab's mark: a line of [color] along its top. */
fun Modifier.tabLine(color: Color): Modifier = drawBehind { drawRect(color, size = Size(size.width, 2.dp.toPx())) }
