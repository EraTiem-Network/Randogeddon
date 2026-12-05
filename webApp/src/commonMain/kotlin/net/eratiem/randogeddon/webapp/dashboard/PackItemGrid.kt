package net.eratiem.randogeddon.webapp.dashboard

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.DisableSelection
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.coerceAtLeast
import androidx.compose.ui.unit.coerceAtMost
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import kotlin.math.max
import kotlin.math.roundToInt
import kotlinx.coroutines.launch
import net.eratiem.randogeddon.shared.PackItemNode
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackItems
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackNodeKind
import net.eratiem.randogeddon.shared.i18n.ago
import net.eratiem.randogeddon.shared.web.PackItemMeasures
import net.eratiem.randogeddon.shared.web.PackRect
import net.eratiem.randogeddon.shared.web.packCellImageRect
import net.eratiem.randogeddon.shared.web.packCellOf
import net.eratiem.randogeddon.shared.web.packCellsOf
import net.eratiem.randogeddon.shared.web.packChildrenOf
import net.eratiem.randogeddon.shared.web.packContentRect
import net.eratiem.randogeddon.shared.web.packFitScale
import net.eratiem.randogeddon.shared.web.packNodeSize
import net.eratiem.randogeddon.shared.web.packOverlayRect
import net.eratiem.randogeddon.webapp.app.LocalFonts
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.focusRing
import net.eratiem.randogeddon.webapp.ui.hand
import net.eratiem.randogeddon.webapp.ui.rememberNow
import net.eratiem.randogeddon.webapp.ui.tabLine

// A tracker pack's item grid with the slot's map (0.24.11): the pack's item layouts, each item drawn as PopTracker says
// it looks now (its `Icon`: the image and its mods, PackLogic.items). Where everything lies and how each cell looks is
// `:shared`'s (`web/PackItems.kt`); here it is only placed and drawn. Dark in every theme: packs draw their icons for
// PopTracker's dark window.

/** The grid's surface, a group's header, the tab strip and its chosen tab: dark in every theme. */
private val SURFACE = Color(0xFF212121)
private val HEADER = Color(0xFF2F2F2F)
private val STRIP = Color(0xFF292929)
private val TAB_ON = Color(0xFF3A3A3A)

/** Its texts: headers, texts and the chosen tab light, the other tabs dimmer. */
private val LIGHT = Color(0xFFE8E8E8)
private val DIM = Color(0xFFA8A8A8)

/** An empty cell's faint outline (nothing known of it, or its image not there): the layout shows before anything is known. */
private val EMPTY_CELL = Color(0x26FFFFFF)

/** The room around the grid inside its surface. */
private val SURFACE_PAD = 8.dp

/** The room kept beside the grid for a scroll bar, where it scrolls (over the window). */
internal val ITEMS_SCROLL_ROOM = 10.dp

/** Below the large map, the grid takes this share of the height at most. */
internal const val ITEMS_BELOW_SHARE = 0.4f

/** Beside the large map: the grid's column at least, and never more than this share of the width. */
private val BESIDE_LEAST = 260.dp
private const val BESIDE_SHARE = 0.4f

/** The least scale the layout is drawn at beside the large map: a layout smaller there goes below the map. */
private const val BESIDE_LEAST_SCALE = 0.75f

/** The largest scale (dp a pack pixel) the grid is drawn at: in the panel, and with the large map. */
internal object ItemGridMost {
  const val PANEL = 1.5f
  const val BESIDE = 1.25f
}

/** Whether a pack has an item grid: a layout with an item. */
internal fun hasItemGrid(items: PackItems?): Boolean = items != null && (items.compact != null || items.all != null)

/** The layout shown: the compact one ([compact]) or all of the main one, the other where the pack has only that. */
private fun itemRoot(items: PackItems, compact: Boolean): PackItemNode? =
  if (compact) items.compact ?: items.all else items.all ?: items.compact

/**
 * The grid's column beside the large map, within the room [width] there is: as wide as the layout shown needs at the
 * largest scale beside the map, [BESIDE_LEAST] at least, never more than [BESIDE_SHARE] of [width].
 */
internal fun itemsColumnWidth(items: PackItems, width: Dp): Dp {
  val root = itemRoot(items, MapSource.compactItems) ?: return BESIDE_LEAST.coerceAtMost(width * BESIDE_SHARE)
  val wanted = (packNodeSize(root).width * ItemGridMost.BESIDE).dp + SURFACE_PAD * 2 + ITEMS_SCROLL_ROOM
  return wanted.coerceAtLeast(BESIDE_LEAST).coerceAtMost(width * BESIDE_SHARE)
}

/**
 * Whether the grid goes beside the large map in an area [width] by [height]: where it is wider than high and the
 * layout shown is drawn at [BESIDE_LEAST_SCALE] at least in its column ([itemsColumnWidth]); else it goes below the map,
 * across the width, where a wide layout is drawn larger. Follows the layout chosen ([MapSource.compactItems]).
 */
internal fun itemsBesideMap(items: PackItems, width: Dp, height: Dp): Boolean {
  if (width <= height) return false
  val root = itemRoot(items, MapSource.compactItems) ?: return true
  val inside = itemsColumnWidth(items, width) - SURFACE_PAD * 2 - ITEMS_SCROLL_ROOM
  return packFitScale(packNodeSize(root).width, inside.value, ItemGridMost.BESIDE) >= BESIDE_LEAST_SCALE
}

/**
 * The pack's item grid: a head line (the switch between its two layouts where it has both, [MapSource.compactItems];
 * a line where the items aren't PopTracker's now: as it last saw them, or why nothing is known), then the layout on its
 * dark surface, centred, as large as fits its width up to [most] dp a pack pixel. Its sheets are loaded once a path
 * (with the maps' images); while they load, the cells are empty.
 */
@Composable
internal fun PackItemGrid(items: PackItems, state: SlotMapState, most: Float, modifier: Modifier = Modifier) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val compact = MapSource.compactItems
  val root = itemRoot(items, compact) ?: return
  val layout = if (root === items.compact) "compact" else "all"
  LaunchedEffect(items) {
    for (sheet in items.sheets) {
      if (state.sheets[sheet.file] != null) continue
      launch { MapImages.load(sheet.file)?.let { state.sheets[sheet.file] = it } }
    }
  }
  Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    val both = items.compact != null && items.all != null
    val line = itemsLine(state)
    if (both || line != null) {
      FlowRow(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
        verticalArrangement = Arrangement.spacedBy(6.dp),
        itemVerticalAlignment = Alignment.CenterVertically,
      ) {
        if (both) Segments(listOf(true to t.dialogs.itemsCompact, false to t.dialogs.itemsAll), compact, MapSource::chooseItemsLayout)
        line?.let { Txt(it, size = 12.sp, color = p.muted) }
      }
    }
    BoxWithConstraints(Modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
      val natural = remember(root) { packNodeSize(root) }
      val scale = packFitScale(natural.width, (maxWidth - SURFACE_PAD * 2).value, most)
      Box(Modifier.clip(RoundedCornerShape(12.dp)).background(SURFACE).padding(SURFACE_PAD)) {
        ItemTree(root, layout, items, state, scale)
      }
    }
  }
}

/**
 * The grid's line: nothing while the items are PopTracker's now; as it last saw them and when, where they are known
 * from before; else why nothing is known (the slot still locked, PopTracker starting, busy, failed, not on this server
 * or not reached, else not running with the game server asleep). Nothing before the first answer.
 */
@Composable
private fun itemsLine(state: SlotMapState): String? {
  val t = LocalTexts.current
  val now = rememberNow(state.itemsAt)
  // No answer (a failure): as with the game server asleep
  val status = state.logic?.status ?: PackLogicStatus.SERVER_NOT_RUNNING
  return when {
    state.itemsLive -> null
    state.items != null -> t.dialogs.itemsLastKnown(t.ago(state.itemsAt ?: now, now))
    !state.answered -> null
    status == PackLogicStatus.STARTING || status == PackLogicStatus.RUNNING -> t.dialogs.itemsStarting
    status in SAID_BY_LOGIC_LINE -> t.dialogs.mapPackLogic(status)
    else -> t.dialogs.itemsNotKnown
  }
}

/** The statuses the grid's line says as the map's logic line does: locked, busy, failed, not on this server, not reached. */
private val SAID_BY_LOGIC_LINE = setOf(
  PackLogicStatus.SLOT_LOCKED, PackLogicStatus.BUSY, PackLogicStatus.FAILED, PackLogicStatus.NO_POPTRACKER,
  PackLogicStatus.GATEWAY_UNAVAILABLE,
)

/** The cell under the pointer (or tapped): its item's index, the canvas it is on, and where the pointer is in the tree (px). */
private data class HoverAt(val item: Int, val source: String, val x: Float, val y: Float)

/** What the grid's canvases set while the pointer is on a cell; only the note reads it. */
@Stable
private class ItemHover {
  var at by mutableStateOf<HoverAt?>(null)
}

/** What every node of the tree draws from: the pack's items, their states now (by code), the slot's map state. */
@Stable
private class ItemContext(
  val items: PackItems,
  val states: Map<String, PackItemState>,
  val state: SlotMapState,
  val hover: ItemHover,
)

/** The layout [root] at [scale], and the note of the cell under the pointer. [layout]: its key in the tabs' paths. */
@Composable
private fun ItemTree(root: PackItemNode, layout: String, items: PackItems, state: SlotMapState, scale: Float) {
  val hover = remember { ItemHover() }
  val states = state.items.orEmpty()
  val context = remember(items, states, state) { ItemContext(items, states, state, hover) }
  Box {
    ItemNode(root, layout, scale, Offset.Zero, context)
    HoverNote(hover, items, states)
  }
}

/** A pack font size ([PackItemMeasures.TEXT_FONT] by default) at [scale], as text. */
@Composable
private fun packFont(scale: Float, size: Float = PackItemMeasures.TEXT_FONT): TextUnit =
  with(LocalDensity.current) { (size * scale).dp.toSp() }

/**
 * A node of the layout at [scale] (dp a pack pixel), its margin included, and below it its children where `:shared`
 * places them ([packChildrenOf]). [path]: where it is in the tree (a tabs node keeps its tab chosen by it); [origin]: its
 * top-left corner in the tree (dp).
 */
@Composable
private fun ItemNode(node: PackItemNode, path: String, scale: Float, origin: Offset, context: ItemContext) {
  val size = remember(node) { packNodeSize(node) }
  val tab = if (node.kind == PackNodeKind.TABS) context.state.itemTabs[path] ?: 0 else 0
  val placed = remember(node, tab) { packChildrenOf(node, tab) }
  val box = remember(node) { packContentRect(node) }
  Box(Modifier.size((size.width * scale).dp, (size.height * scale).dp)) {
    when (node.kind) {
      PackNodeKind.GRID, PackNodeKind.ITEM -> ItemCells(node, path, scale, origin, context)
      PackNodeKind.TEXT -> NodeText(node.title.orEmpty(), box, scale)
      PackNodeKind.GROUP -> GroupHeader(node.title.orEmpty(), box, scale)
      PackNodeKind.TABS -> TabStrip(node, tab, box, scale) { context.state.itemTabs[path] = it }
      PackNodeKind.ROW, PackNodeKind.COLUMN -> {}
    }
    placed.forEachIndexed { i, child ->
      val childPath = if (node.kind == PackNodeKind.TABS) "$path/t$tab" else "$path/$i"
      key(childPath) {
        Box(Modifier.offset((child.x * scale).dp, (child.y * scale).dp)) {
          ItemNode(child.node, childPath, scale, Offset(origin.x + child.x * scale, origin.y + child.y * scale), context)
        }
      }
    }
  }
}

/** A text node's text, light, in its box. */
@Composable
private fun NodeText(text: String, box: PackRect, scale: Float) {
  Box(
    Modifier.offset((box.x * scale).dp, (box.y * scale).dp).size((box.width * scale).dp, (box.height * scale).dp),
    contentAlignment = Alignment.CenterStart,
  ) {
    Txt(text, size = packFont(scale), color = LIGHT, maxLines = 1)
  }
}

/** A group's header: the top of its box, a little lighter than the surface, its title in light text. */
@Composable
private fun GroupHeader(title: String, box: PackRect, scale: Float) {
  Box(
    Modifier.offset((box.x * scale).dp, (box.y * scale).dp)
      .size((box.width * scale).dp, (PackItemMeasures.GROUP_HEADER * scale).dp)
      .background(HEADER, RoundedCornerShape((4 * scale).dp))
      .padding(horizontal = (6 * scale).dp),
    contentAlignment = Alignment.CenterStart,
  ) {
    Txt(title, size = packFont(scale), color = LIGHT, weight = FontWeight.SemiBold, maxLines = 1)
  }
}

/**
 * A tabs node's strip: the top of its box, each tab's title (its number where it has none), the chosen one ([chosen])
 * lighter with the accent's line on top; the only thing on the grid to click. Scrolled across where they don't fit.
 */
@Composable
private fun TabStrip(node: PackItemNode, chosen: Int, box: PackRect, scale: Float, onChoose: (Int) -> Unit) {
  val p = LocalPalette.current
  val active = chosen.coerceIn(0, max(0, node.children.lastIndex))
  val shape = RoundedCornerShape(topStart = (6 * scale).dp, topEnd = (6 * scale).dp)
  Row(
    Modifier.offset((box.x * scale).dp, (box.y * scale).dp)
      .size((box.width * scale).dp, (PackItemMeasures.TAB_STRIP * scale).dp)
      .background(STRIP)
      .horizontalScroll(rememberScrollState()),
  ) {
    node.children.forEachIndexed { i, tab ->
      val on = i == active
      Box(
        Modifier.fillMaxHeight().focusRing(shape).clip(shape).background(if (on) TAB_ON else Color.Transparent)
          .then(if (on) Modifier.tabLine(p.accent) else Modifier)
          .hand().selectable(on, role = Role.Tab) { if (!on) onChoose(i) }
          .padding(horizontal = (8 * scale).dp),
        contentAlignment = Alignment.Center,
      ) {
        Txt(
          tab.title?.takeIf { it.isNotBlank() } ?: "${i + 1}", size = packFont(scale), color = if (on) LIGHT else DIM,
          weight = if (on) FontWeight.SemiBold else FontWeight.Medium, maxLines = 1,
        )
      }
    }
  }
}

/**
 * A grid's (or an item's) cells, all on one canvas (a layout can have hundreds): each cell's layers (`:shared`'s
 * [packCellOf]) from the sheets, its image where [packCellImageRect] puts it and its overlays where [packOverlayRect]
 * does, each through its colour matrix; then its text at its bottom (bold, its size, a black shadow, its background
 * where it has one). A cell nothing is known of, or whose image isn't there (yet), is a faint outline. The pointer on a
 * cell sets the note ([ItemHover]); a tap does on a touch screen.
 */
@Composable
private fun ItemCells(node: PackItemNode, path: String, scale: Float, origin: Offset, context: ItemContext) {
  val items = context.items
  val cells = remember(node) { packCellsOf(node) }
  val shown = remember(cells, items, context.states) { cells.map { packCellOf(it.item, items, context.states) } }
  val filters = remember(shown) {
    shown.map { cell ->
      cell?.layers?.map { layer -> layer.matrix?.let { ColorFilter.colorMatrix(ColorMatrix(it.toFloatArray())) } }.orEmpty()
    }
  }
  // The cells' texts are laid out once a change of their states or of the scale (the measurer keeps none of its own)
  val measurer = rememberTextMeasurer(cacheSize = 0)
  val fonts = LocalFonts.current
  val local = LocalDensity.current
  val labels = remember(shown, scale, local, fonts) {
    val shadow = local.density * scale
    shown.map { cell ->
      if (cell == null || cell.text.isEmpty()) null
      else measurer.measure(
        cell.text,
        TextStyle(
          color = Color(cell.textColour), fontSize = with(local) { (cell.textSize * scale).dp.toSp() },
          fontWeight = FontWeight.Bold, fontFamily = fonts.text,
          shadow = Shadow(Color.Black, Offset(shadow, shadow), blurRadius = shadow),
        ),
        softWrap = false,
        maxLines = 1,
      )
    }
  }
  val size = remember(node) { packNodeSize(node) }
  val sheets = context.state.sheets
  val hover = context.hover
  Canvas(
    Modifier.size((size.width * scale).dp, (size.height * scale).dp).pointerInput(cells, scale, origin) {
      awaitPointerEventScope {
        while (true) {
          val event = awaitPointerEvent()
          val change = event.changes.firstOrNull() ?: continue
          // A mouse leaving takes its note; a finger lifted leaves the note of the cell it tapped
          if (event.type == PointerEventType.Exit) {
            if (change.type != PointerType.Touch && hover.at?.source == path) hover.at = null
            continue
          }
          val k = scale * density
          val x = change.position.x / k
          val y = change.position.y / k
          // Cells can overlap (negative gaps): the one drawn last is on top
          val i = cells.indexOfLast { x >= it.x && x < it.x + it.width && y >= it.y && y < it.y + it.height }
          hover.at = if (i < 0) hover.at?.takeIf { it.source != path }
          else HoverAt(cells[i].item, path, origin.x * density + change.position.x, origin.y * density + change.position.y)
        }
      }
    },
  ) {
    val k = scale * density
    val stroke = max(1f, density)
    cells.forEachIndexed cells@{ i, at ->
      val left = at.x * k
      val top = at.y * k
      val width = at.width * k
      val height = at.height * k
      fun outline() = drawRect(
        EMPTY_CELL, Offset(left + stroke / 2, top + stroke / 2),
        Size(max(0f, width - stroke), max(0f, height - stroke)), style = Stroke(stroke),
      )
      val cell = shown[i]
      if (cell == null) {
        outline()
        return@cells
      }
      val base = packCellImageRect(at.width, at.height, cell, items.sprites, node.imageH, node.imageV)
      val baseSprite = cell.layers.firstOrNull()?.let { items.sprites[it.key] }
      var drawn = false
      cell.layers.forEachIndexed layers@{ j, layer ->
        // A key without a sprite, or its sheet not loaded (yet): nothing of this layer
        val sprite = items.sprites[layer.key] ?: return@layers
        val image = items.sheets.getOrNull(sprite.sheet)?.let { sheets[it.file] } ?: return@layers
        val rect = if (layer.overlay) packOverlayRect(base, baseSprite ?: return@layers, sprite) else base
        drawImage(
          image,
          srcOffset = IntOffset(sprite.x, sprite.y),
          srcSize = IntSize(
            max(1, (sprite.width * rect.shownWidth).roundToInt()), max(1, (sprite.height * rect.shownHeight).roundToInt()),
          ),
          dstOffset = IntOffset((left + rect.x * k).roundToInt(), (top + rect.y * k).roundToInt()),
          dstSize = IntSize(max(1, (rect.width * k).roundToInt()), max(1, (rect.height * k).roundToInt())),
          colorFilter = filters[i].getOrNull(j),
          filterQuality = FilterQuality.Medium,
        )
        if (!layer.overlay) drawn = true
      }
      if (!drawn) outline()
      // Its text at its bottom, a pack pixel in from the side it is on
      val label = labels[i] ?: return@cells
      val textWidth = label.size.width.toFloat()
      val textHeight = label.size.height.toFloat()
      val x = when {
        cell.textAlign < 0 -> left + k
        cell.textAlign == 0 -> left + (width - textWidth) / 2
        else -> left + width - k - textWidth
      }
      val y = top + height - textHeight
      cell.textBackground?.let { drawRect(Color(it), Offset(x, y), Size(textWidth, textHeight)) }
      drawText(label, topLeft = Offset(x, y))
    }
  }
}

/**
 * The note of the cell under the pointer (or tapped): its name as it is now, and for a count how many (of how many where
 * the pack sets a most); none for a cell without a name. Beside the pointer, kept in the window: below it, or above it
 * where it doesn't fit below.
 */
@Composable
private fun HoverNote(hover: ItemHover, items: PackItems, states: Map<String, PackItemState>) {
  val at = hover.at ?: return
  val p = LocalPalette.current
  val t = LocalTexts.current
  val item = items.items.getOrNull(at.item) ?: return
  val name = packCellOf(at.item, items, states)?.name ?: item.name
  if (name.isEmpty()) return
  // A badged item counts as its base does (its text is the base's)
  val counted = items.items.getOrNull(item.base) ?: item
  val count = states[counted.code]?.takeIf { it.count != 0 || counted.type == "consumable" }?.count
  val gap = with(LocalDensity.current) { 14.dp.roundToPx() }
  Popup(
    popupPositionProvider = NotePlace(IntOffset(at.x.roundToInt(), at.y.roundToInt()), gap),
    onDismissRequest = { hover.at = null },
  ) {
    // A window of its own: out of the page's text selection (as the app's other popups)
    DisableSelection {
      val shape = RoundedCornerShape(8.dp)
      Column(
        Modifier.widthIn(max = 280.dp).clip(shape).background(p.panel).border(1.dp, p.border, shape)
          .padding(horizontal = 10.dp, vertical = 6.dp),
      ) {
        Txt(name, size = 12.5.sp, weight = FontWeight.SemiBold)
        count?.let { Txt(t.dialogs.itemCount(it, counted.max), size = 12.sp, color = p.muted) }
      }
    }
  }
}

/** Where the note goes: [gap] right of and below the pointer ([at], from the tree's corner), kept inside the window. */
private class NotePlace(private val at: IntOffset, private val gap: Int) : PopupPositionProvider {
  override fun calculatePosition(
    anchorBounds: IntRect,
    windowSize: IntSize,
    layoutDirection: LayoutDirection,
    popupContentSize: IntSize,
  ): IntOffset {
    val x = (anchorBounds.left + at.x + gap).coerceAtMost(windowSize.width - popupContentSize.width).coerceAtLeast(0)
    val below = anchorBounds.top + at.y + gap
    val above = anchorBounds.top + at.y - gap - popupContentSize.height
    val y = when {
      below + popupContentSize.height <= windowSize.height -> below
      above >= 0 -> above
      else -> (windowSize.height - popupContentSize.height).coerceAtLeast(0)
    }
    return IntOffset(x, y)
  }
}
