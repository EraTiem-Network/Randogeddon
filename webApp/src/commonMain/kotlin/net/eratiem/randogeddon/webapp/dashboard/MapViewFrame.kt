package net.eratiem.randogeddon.webapp.dashboard

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import net.eratiem.randogeddon.shared.i18n.DialogTexts
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.shared.web.LocationFilter
import net.eratiem.randogeddon.shared.web.SlotMapView
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.ui.Divider
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.Select
import net.eratiem.randogeddon.webapp.ui.Tip
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.focusRing
import net.eratiem.randogeddon.webapp.ui.hand
import net.eratiem.randogeddon.webapp.ui.tabLine
import net.eratiem.randogeddon.webapp.ui.tabShape

// The frame of a slot's Map tab (0.24.12), the same for its three views and both its sizes (the panel, over the
// window): the views as tabs joined to it with the size buttons at the row's end, a strip at its top for what belongs to
// the view shown (the pack's maps, Follow, the filter), the map, a strip at its foot with what the colours mean, and
// under it one line on the view and its logic, then what goes below (the checks on none of the pack's maps).

/** The views' tabs on the frame: their height, their gap, their side room, less where the three don't fit. */
private val TAB_HEIGHT = 34.dp
private val TAB_GAP = 2.dp
private val TAB_PADDING = 14.dp
private val TAB_PADDING_NARROW = 8.dp

/** Between the tabs and the buttons after them, and between the parts of the top strip. */
private val PART_GAP = 8.dp

/** The pack's maps' chips (and the dropdown in their place) and the filter: the top strip's height. */
private val CHIP_HEIGHT = 28.dp
private val CHIP_GAP = 4.dp

/** The dropdown in place of the chips keeps this much room beside Follow and the filter, else the filter goes below. */
private val DROPDOWN_LEAST = 140.dp

/** Between the top strip's two lines, where the filter is on a line of its own. */
private val STRIP_LINE_GAP = 6.dp

private val FRAME_CORNER = 12.dp

/** A view's name on its tab, and what it is (its tip). */
private fun DialogTexts.viewName(view: SlotMapView): String = when (view) {
  SlotMapView.GENERATED -> mapGenerated
  SlotMapView.MIXED -> mapMixed
  SlotMapView.PACK_LOGIC -> mapPackView
}

private fun DialogTexts.viewTip(view: SlotMapView): String = when (view) {
  SlotMapView.GENERATED -> mapGeneratedTip
  SlotMapView.MIXED -> mapMixedTip
  SlotMapView.PACK_LOGIC -> mapPackViewTip
}

/**
 * The map's frame for [view]: the views' tabs on it ([views]; `null`: none, the slot's game has no pack's map) with
 * [tail] at the row's end (the size buttons, the item grid's), the [strip] at its top and the [foot] (each `null`: none)
 * in a ground a shade off the frame's, [area] between them (in the panel as tall as it makes itself, [large] over the
 * window all the room left), then [line] (one line's room always, so nothing moves as it changes) and [below].
 */
@Composable
internal fun MapViewFrame(
  views: List<SlotMapView>?,
  view: SlotMapView,
  large: Boolean,
  tail: @Composable () -> Unit,
  strip: (@Composable () -> Unit)? = null,
  foot: (@Composable () -> Unit)? = null,
  line: String? = null,
  below: @Composable () -> Unit = {},
  area: @Composable () -> Unit,
) {
  val p = LocalPalette.current
  // The strips' ground; the chosen view's tab in it too, so that it runs into the frame
  val ground = p.text.copy(alpha = 0.04f).compositeOver(p.panelAlt)
  val shape = if (views != null) {
    RoundedCornerShape(topStart = 0.dp, topEnd = FRAME_CORNER, bottomEnd = FRAME_CORNER, bottomStart = FRAME_CORNER)
  } else RoundedCornerShape(FRAME_CORNER)
  Column(if (large) Modifier.fillMaxSize() else Modifier.fillMaxWidth()) {
    ViewTabs(views, view, ground, tail)
    // Without tabs the buttons stand a little apart from the frame
    if (views == null) Spacer(Modifier.height(6.dp))
    Column((if (large) Modifier.fillMaxWidth().weight(1f) else Modifier.fillMaxWidth()).clip(shape).background(p.panelAlt)) {
      if (strip != null) {
        Box(Modifier.fillMaxWidth().background(ground).padding(horizontal = 10.dp, vertical = 6.dp)) { strip() }
        Divider()
      }
      Box(if (large) Modifier.fillMaxWidth().weight(1f) else Modifier.fillMaxWidth()) { area() }
      if (foot != null) {
        Divider()
        Box(Modifier.fillMaxWidth().background(ground).padding(horizontal = 10.dp, vertical = 7.dp)) { foot() }
      }
    }
    Txt(line ?: " ", size = 12.sp, color = p.muted, maxLines = 1, modifier = Modifier.padding(start = 2.dp, top = 6.dp))
    Column(Modifier.fillMaxWidth().padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) { below() }
  }
}

/**
 * The views' tabs ([views]; `null`: none) standing on the frame's top, the one shown ([view]) in the strip's [ground],
 * each with what it is as its tip; [tail] at the row's end, in its middle. The tabs are measured first at their own
 * width: where they don't fit beside [tail], they are laid out again with less room at their sides (not wrapped).
 */
@Composable
private fun ViewTabs(views: List<SlotMapView>?, view: SlotMapView, ground: Color, tail: @Composable () -> Unit) {
  val t = LocalTexts.current
  SubcomposeLayout(Modifier.fillMaxWidth()) { constraints ->
    val bounded = constraints.hasBoundedWidth
    val most = constraints.maxWidth
    val gap = PART_GAP.roundToPx()
    val tabGap = TAB_GAP.roundToPx()
    val ends = subcompose("tail") {
      Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp)) { tail() }
    }.map { it.measure(Constraints()) }
    val endWidth = ends.sumOf { it.width }
    fun tabs(key: String, padding: Dp): List<Placeable> = subcompose(key) {
      views.orEmpty().forEach { v ->
        Tip(t.dialogs.viewTip(v)) { ViewTab(t.dialogs.viewName(v), v == view, ground, padding) { MapSource.chooseView(v) } }
      }
    }.map { it.measure(Constraints()) }
    fun widthOf(row: List<Placeable>) = row.sumOf { it.width } + tabGap * (row.size - 1).coerceAtLeast(0)
    var heads = tabs("tabs", TAB_PADDING)
    if (bounded && heads.isNotEmpty() && widthOf(heads) + gap + endWidth > most) heads = tabs("narrow", TAB_PADDING_NARROW)
    val height = (heads + ends).maxOfOrNull { it.height } ?: 0
    val width = if (bounded) most else widthOf(heads) + gap + endWidth
    layout(width, height) {
      var x = 0
      for (head in heads) {
        head.placeRelative(x, height - head.height)
        x += head.width + tabGap
      }
      for (end in ends) end.placeRelative(width - end.width, (height - end.height) / 2)
    }
  }
}

/**
 * A view's tab on the frame below it: the one shown ([active]) in the frame's [ground] with a line of the accent on
 * top, so it runs into the frame; the others faint, their text muted.
 */
@Composable
private fun ViewTab(label: String, active: Boolean, ground: Color, padding: Dp, onClick: () -> Unit) {
  val p = LocalPalette.current
  val hover = remember { MutableInteractionSource() }
  val hovered by hover.collectIsHoveredAsState()
  val back = when {
    active -> ground
    hovered -> p.accent.copy(alpha = 0.12f)
    else -> p.panelAlt.copy(alpha = 0.45f)
  }
  Box(
    Modifier.height(TAB_HEIGHT).focusRing(tabShape).clip(tabShape).background(back)
      .then(if (active) Modifier.tabLine(p.accent) else Modifier)
      .hoverable(hover).hand().selectable(active, role = Role.Tab) { if (!active) onClick() }
      .padding(horizontal = padding),
    contentAlignment = Alignment.Center,
  ) {
    Txt(label, size = 13.sp, weight = if (active) FontWeight.SemiBold else FontWeight.Medium, maxLines = 1, color = if (active) p.text else p.muted)
  }
}

/**
 * The frame's top strip: the pack's maps to pick from ([labels], [index] the one shown; none where there are fewer than
 * two) as chips in a row where they all fit beside [follow], else one dropdown; then [follow] (`null`: none); [filter]
 * at the strip's end, or on a second line where one line is too narrow for all of it. Everything is measured before
 * anything is placed (the chips laid out, not shown, while they don't fit), so no frame shows the chips and then the
 * dropdown.
 */
@Composable
internal fun StripRow(
  labels: List<String>,
  index: Int,
  onPick: (Int) -> Unit,
  follow: (@Composable () -> Unit)?,
  filter: @Composable () -> Unit,
) {
  SubcomposeLayout(Modifier.fillMaxWidth()) { constraints ->
    val bounded = constraints.hasBoundedWidth
    val most = constraints.maxWidth
    val gap = PART_GAP.roundToPx()
    val chipGap = CHIP_GAP.roundToPx()
    val end = subcompose("filter", filter).map { it.measure(Constraints()) }
    val endWidth = end.sumOf { it.width }
    val after = if (follow == null) emptyList<Placeable>() else subcompose("follow", follow).map { it.measure(Constraints()) }
    // Each with the gap before it
    val afterWidth = after.sumOf { it.width + gap }
    val chips = if (labels.size < 2) emptyList<Placeable>() else subcompose("chips") {
      labels.forEachIndexed { i, label -> MapChip(label, i == index) { onPick(i) } }
    }.map { it.measure(Constraints()) }
    val chipsWidth = chips.sumOf { it.width } + chipGap * (chips.size - 1).coerceAtLeast(0)
    val useChips = !bounded || chipsWidth + afterWidth <= most
    val oneLine: Boolean
    val heads: List<Placeable>
    if (useChips) {
      heads = chips
      oneLine = !bounded || chipsWidth + afterWidth + gap + endWidth <= most
    } else {
      // The dropdown: beside Follow and the filter where it keeps its least room there, else beside Follow alone
      val beside = most - afterWidth - gap - endWidth
      oneLine = beside >= DROPDOWN_LEAST.roundToPx()
      val room = (if (oneLine) beside else most - afterWidth).coerceAtLeast(0)
      // The selected label's room: the dropdown's own padding and chevron beside it
      val label = (room.toDp() - 40.dp).coerceAtLeast(60.dp)
      heads = subcompose("dropdown") {
        Select(labels.indices.map { it to labels[it] }, index, onPick, minHeight = CHIP_HEIGHT, maxLabel = label)
      }.map { it.measure(Constraints(maxWidth = room)) }
    }
    val headsWidth = heads.sumOf { it.width } + (if (useChips) chipGap else 0) * (heads.size - 1).coerceAtLeast(0)
    val first = (heads + after).maxOfOrNull { it.height } ?: 0
    val endHeight = end.maxOfOrNull { it.height } ?: 0
    val lineHeight = if (oneLine) maxOf(first, endHeight) else first
    val height = if (oneLine || first == 0) maxOf(lineHeight, endHeight) else first + STRIP_LINE_GAP.roundToPx() + endHeight
    val width = if (bounded) most else headsWidth + afterWidth + gap + endWidth
    layout(width, height) {
      var x = 0
      for (head in heads) {
        head.placeRelative(x, (lineHeight - head.height) / 2)
        x += head.width + chipGap
      }
      x = headsWidth + if (heads.isNotEmpty()) gap else 0
      for (part in after) {
        part.placeRelative(x, (lineHeight - part.height) / 2)
        x += part.width + gap
      }
      val endY = if (oneLine || first == 0) (height - endHeight) / 2 else height - endHeight
      for (part in end) part.placeRelative(width - part.width, endY)
    }
  }
}

/** One of the pack's maps in the top strip: the one shown ([active]) filled in the accent. */
@Composable
private fun MapChip(label: String, active: Boolean, onClick: () -> Unit) {
  val p = LocalPalette.current
  val shape = RoundedCornerShape(8.dp)
  Box(
    Modifier.height(CHIP_HEIGHT).focusRing(shape).clip(shape)
      .background(if (active) p.accent else p.panelAlt)
      .border(1.dp, if (active) p.accent else p.border, shape)
      .hand().selectable(active, role = Role.Tab) { if (!active) onClick() }
      .padding(horizontal = 10.dp),
    contentAlignment = Alignment.Center,
  ) {
    Txt(
      label, size = 12.5.sp, maxLines = 1, color = if (active) p.onBrand else p.text,
      weight = if (active) FontWeight.SemiBold else FontWeight.Normal,
    )
  }
}

/** The map's filter in the top strip, one control: every check, the open ones, those available now. */
@Composable
internal fun FilterChoice(filter: LocationFilter, onChange: (LocationFilter) -> Unit) {
  val t = LocalTexts.current
  val options = LocationFilter.entries.map {
    it to when (it) {
      LocationFilter.ALL -> t.dialogs.mapAll
      LocationFilter.OPEN -> t.dialogs.mapOpen
      LocationFilter.AVAILABLE -> t.dialogs.mapAvailable
    }
  }
  SegmentedChoice(options, filter, onChange, small = true)
}

/** The frame's foot: what the colours mean, wrapped where they don't fit in a line. */
@Composable
internal fun LegendRow(content: @Composable () -> Unit) {
  FlowRow(
    horizontalArrangement = Arrangement.spacedBy(14.dp),
    verticalArrangement = Arrangement.spacedBy(4.dp),
    itemVerticalAlignment = Alignment.CenterVertically,
  ) { content() }
}

/** One of the legend's states: its [mark] (a dot in its colour), its [name] and how many of this map's checks are in it. */
@Composable
internal fun LegendItem(name: String, count: Int, mark: @Composable () -> Unit) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
    mark()
    Txt(buildAnnotatedString {
      withStyle(SpanStyle(color = p.muted)) { append(name) }
      append(" ")
      withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) { append(t.number(count)) }
    }, size = 12.sp)
  }
}
