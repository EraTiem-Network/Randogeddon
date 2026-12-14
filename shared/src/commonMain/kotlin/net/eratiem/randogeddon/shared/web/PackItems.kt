package net.eratiem.randogeddon.shared.web

import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToLong
import net.eratiem.randogeddon.shared.PackItem
import net.eratiem.randogeddon.shared.PackItemNode
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackItems
import net.eratiem.randogeddon.shared.PackNodeKind
import net.eratiem.randogeddon.shared.PackSprite

// A tracker pack's item grid as the slot panel draws it (PackItems.kt in `shared`): each item the image PopTracker
// names in its `Icon` with the image mods it names, turned into layers (the image and each overlay) with one colour
// matrix each; its overlay text and that text's colour; and where every node, cell and image lies, in the pack's
// pixels. The rules are PopTracker 0.36.0's as found by trying it and reading its docs and source (`imagefilter`,
// `Item::render`, `trackerview`, `layoutnode`, `dock`); none of its code is here. What can be worked out without
// drawing is here, so that it is tested on the JVM.

/** The item grid's measures, in the pack's pixels, and its text colours (ARGB). */
object PackItemMeasures {
  /**
   * A group's header: its height; the space around its content (left, below the header, right, bottom); the space
   * between its children.
   */
  const val GROUP_HEADER = 24f
  const val GROUP_PADDING = 4f
  const val GROUP_SPACING = 4f

  /** The strip of a node's tabs: its height. */
  const val TAB_STRIP = 28f

  /** A text node: the width of a character, its height, and its font's size. */
  const val TEXT_CHAR = 7f
  const val TEXT_HEIGHT = 16f
  const val TEXT_FONT = 11f

  /** An overlay text's colour: a count at its item's most (rgb 31, 255, 31), and any other. */
  const val COLOUR_FULL: Long = 0xFF1FFF1F
  const val COLOUR_TEXT: Long = 0xFFDCDCDC
}

/**
 * The key an item image has in [PackItems.sprites]: [path] as the pack writes it, trimmed, with `/` for `\`, without a
 * leading `./` or `/`, in lower case (packs name a file with a leading `/` or in another letter case than its own).
 */
fun packImageKey(path: String): String {
  var key = path.trim().replace('\\', '/')
  while (true) {
    key = when {
      key.startsWith("./") -> key.substring(2)
      key.startsWith("/") -> key.substring(1)
      else -> break
    }
  }
  return key.lowercase()
}

/** An `Icon` of PopTracker's: the image's file as the pack writes it, and its mods in order (no empty ones). */
data class PackIcon(val file: String, val mods: List<String> = emptyList())

/**
 * [icon] (`FILE` or `FILE:mod,mod,…`) parsed: split at its first `:` only where mods follow, the mods at `,`, each
 * trimmed; an empty one is left out (`FILE:,@disabled` has the one mod `@disabled`).
 */
fun packIconOf(icon: String): PackIcon {
  val cut = icon.indexOf(':')
  if (cut < 0) return PackIcon(icon.trim())
  val mods = icon.substring(cut + 1).split(',').map { it.trim() }.filter { it.isNotEmpty() }
  return PackIcon(icon.substring(0, cut).trim(), mods)
}

/**
 * One image of a cell, drawn in order: first the item's image ([overlay] false), then each overlay over it. [key] is
 * its key in [PackItems.sprites]. [matrix] is its colour matrix: 20 numbers, 4 rows (red, green, blue, alpha) of the
 * factors of r, g, b, a and an offset, row after row, in the order Compose's `ColorMatrix` takes them (the offsets are
 * always 0 here); `null`: drawn as it is.
 */
data class PackLayer(val key: String, val matrix: List<Float>? = null, val overlay: Boolean = false)

/** The mods that stand for the pack's own list of them ([PackItems.disabled]). */
private val DISABLED = setOf("@disabled", "@disable")

/** Luminosity's weights of red, green and blue. */
private const val LUM_R = 0.21f
private const val LUM_G = 0.72f
private const val LUM_B = 0.07f

/** The share of each colour in an average. */
private const val THIRD = 1f / 3f

/**
 * A colour matrix that makes each colour channel `keep · c + wr · r + wg · g + wb · b` and leaves alpha alone, in the
 * order of [PackLayer.matrix].
 */
private fun colourMatrix(wr: Float, wg: Float, wb: Float, keep: Float = 0f): List<Float> {
  val weights = floatArrayOf(wr, wg, wb)
  val m = MutableList(20) { 0f }
  for (row in 0..2) for (column in 0..2) m[row * 5 + column] = weights[column] + if (row == column) keep else 0f
  m[3 * 5 + 3] = 1f
  return m
}

/** Whether an argument names the luminosity's weights (`bt601`, `bt.601`) rather than the average. */
private fun bt601(argument: String?): Boolean = argument?.trim()?.lowercase().let { it == "bt601" || it == "bt.601" }

/** [argument] as a number; [default] where there is none or it isn't one. */
private fun number(argument: String?, default: Float): Float =
  argument?.trim()?.toFloatOrNull()?.takeIf { it.isFinite() } ?: default

/**
 * The colour matrix of the image mod [name] with its [arguments] (each of PopTracker's filters a matrix: `grey`,
 * `gray`, `disable`: luminosity × 2/3; `greyscale`, `grayscale`: the average, or with `bt601` the luminosity, not
 * darkened; `saturation|x|mode`: `c · x + grey · (1 − x)`, x 0.5 by default, grey the average or with `bt601` the
 * luminosity; `brightness|x`: `c · x`, x 0.5 by default; `dim`: brightness 0.5). Alpha is never changed. `null`: any
 * other name (also `none`, `overlay` and `@disabled`, which aren't colour matrices).
 */
internal fun packModMatrix(name: String, arguments: List<String> = emptyList()): List<Float>? = when (name) {
  "grey", "gray", "disable" -> colourMatrix(LUM_R * 2f / 3f, LUM_G * 2f / 3f, LUM_B * 2f / 3f)
  "greyscale", "grayscale" ->
    if (bt601(arguments.getOrNull(0))) colourMatrix(LUM_R, LUM_G, LUM_B) else colourMatrix(THIRD, THIRD, THIRD)
  "saturation" -> {
    val x = number(arguments.getOrNull(0), 0.5f)
    val rest = 1f - x
    if (bt601(arguments.getOrNull(1))) colourMatrix(LUM_R * rest, LUM_G * rest, LUM_B * rest, x)
    else colourMatrix(THIRD * rest, THIRD * rest, THIRD * rest, x)
  }
  "brightness" -> colourMatrix(0f, 0f, 0f, number(arguments.getOrNull(0), 0.5f))
  "dim" -> colourMatrix(0f, 0f, 0f, 0.5f)
  else -> null
}

/**
 * The colour matrix of [first] and then [then] ([first] `null`: none before). Composed as one, the steps aren't
 * clamped to 0..255 in between as PopTracker's filters are one after another: only a brightness above 1 or a
 * saturation above 1 followed by another mod can differ by that.
 */
internal fun composePackMatrix(first: List<Float>?, then: List<Float>): List<Float> {
  if (first == null) return then
  val m = MutableList(20) { 0f }
  for (row in 0..3) {
    for (column in 0..4) {
      var sum = if (column == 4) then[row * 5 + 4] else 0f
      for (k in 0..3) sum += then[row * 5 + k] * first[k * 5 + column]
      m[row * 5 + column] = sum
    }
  }
  return m
}

/**
 * The colour [argb] (`0xAARRGGBB`) through [matrix] (`null`: as it is), each channel rounded and clamped to 0..255 as
 * drawing does.
 */
internal fun applyPackMatrix(matrix: List<Float>?, argb: Long): Long {
  if (matrix == null) return argb
  val input = floatArrayOf(
    ((argb shr 16) and 0xFF).toFloat(), ((argb shr 8) and 0xFF).toFloat(), (argb and 0xFF).toFloat(),
    ((argb shr 24) and 0xFF).toFloat(),
  )
  val out = LongArray(4) { row ->
    var sum = matrix[row * 5 + 4]
    for (k in 0..3) sum += matrix[row * 5 + k] * input[k]
    sum.coerceIn(0f, 255f).roundToLong()
  }
  return (out[3] shl 24) or (out[0] shl 16) or (out[1] shl 8) or out[2]
}

/** The colour matrix of the pack's `@disabled` list ([disabled]) alone: its colour mods in order, its overlays left out. */
private fun disabledMatrix(disabled: List<String>): List<Float>? {
  var matrix: List<Float>? = null
  for (mod in disabled.flatMap { it.split(',') }) {
    val parts = mod.split('|').map { it.trim() }
    packModMatrix(parts[0], parts.drop(1))?.let { matrix = composePackMatrix(matrix, it) }
  }
  return matrix
}

/** [icon]'s layers ([packLayersOf]). */
private fun layersOf(icon: PackIcon, disabled: List<String>): List<PackLayer> {
  if (icon.file.isEmpty()) return emptyList()
  val layers = mutableListOf(PackLayer(packImageKey(icon.file)))
  fun applyMod(mod: String, inDisabled: Boolean) {
    val parts = mod.split('|').map { it.trim() }
    val name = parts[0]
    when {
      // The pack's list in its place; a name of it again inside the list is a no-op (it would never end)
      name in DISABLED -> if (!inDisabled) disabled.flatMap { it.split(',') }.forEach { applyMod(it, true) }
      name == "overlay" -> {
        val path = parts.getOrNull(1).orEmpty()
        if (path.isEmpty()) return
        // Its own filters are names only (anything after a `|` is the next name)
        var matrix: List<Float>? = null
        for (filter in parts.drop(2)) {
          val own = if (filter in DISABLED) disabledMatrix(disabled) else packModMatrix(filter)
          if (own != null) matrix = composePackMatrix(matrix, own)
        }
        layers += PackLayer(packImageKey(path), matrix, overlay = true)
      }
      else -> {
        val matrix = packModMatrix(name, parts.drop(1)) ?: return
        // A mod applies to the image as composed so far: every layer
        for (i in layers.indices) layers[i] = layers[i].copy(matrix = composePackMatrix(layers[i].matrix, matrix))
      }
    }
  }
  icon.mods.forEach { applyMod(it, false) }
  return layers
}

/**
 * What PopTracker draws for the `Icon` [icon]: its image, then each `overlay|path|f1|f2…` over it, each with the colour
 * matrix of the mods that apply to it, left to right. `@disabled` (`@disable`) stands for the pack's [disabled] mods
 * (one inside that list is a no-op); an overlay's own filters are names only and apply to it alone, first; a mod after
 * an overlay applies to every layer so far; an unknown name is a no-op. Empty: [icon] names no image.
 */
fun packLayersOf(icon: String, disabled: List<String>): List<PackLayer> = layersOf(packIconOf(icon), disabled)

/**
 * A colour as packs and PopTracker write one (`#rgb`, `#rrggbb`, `#argb`, `#aarrggbb`), as ARGB (`0xAARRGGBB`, opaque
 * where it gives no alpha); `null`: none, or not one of those.
 */
fun packColourOf(text: String): Long? {
  val hex = text.trim().takeIf { it.startsWith("#") }?.substring(1) ?: return null
  if (hex.any { it !in "0123456789abcdefABCDEF" }) return null
  val full = when (hex.length) {
    3, 4 -> hex.map { "$it$it" }.joinToString("")
    6, 8 -> hex
    else -> return null
  }
  val value = full.toLongOrNull(16) ?: return null
  return if (full.length == 6) 0xFF000000L or value else value
}

/**
 * What a cell shows: its [layers] in order (the first the item's image, the overlays then, [PackLayer.overlay]); its
 * overlay [text] ("": none) in [textColour] (ARGB), at the cell's bottom to the [textAlign] side (-1 left, 0 centred, 1
 * right), [textSize] pack pixels high, on [textBackground] (`null`: none, only a black shadow); the [name] its tooltip
 * shows; and the size whose aspect ratio its image is drawn with ([imageWidth] by [imageHeight]; 0: take the image's
 * own, [packCellImageRect]).
 */
data class PackCell(
  val layers: List<PackLayer>,
  val text: String = "",
  val textColour: Long = PackItemMeasures.COLOUR_TEXT,
  val textAlign: Int = 1,
  val textSize: Int = 11,
  val textBackground: Long? = null,
  val name: String = "",
  val imageWidth: Int = 0,
  val imageHeight: Int = 0,
)

/**
 * [item]'s name for its tooltip, as it is now ([state]): a staged item's stage's name where that stage has one (by
 * [PackItem.allowDisabled]: stage 0 is off, shown as its first stage, and 1 on its stages; else stage 0 on its
 * stages); else its name; else its code.
 */
fun packItemName(item: PackItem, state: PackItemState?): String {
  if (item.stages.isNotEmpty() && state != null) {
    val stage = if (item.allowDisabled) state.stage - 1 else state.stage
    item.stages.getOrNull(max(stage, 0))?.takeIf { it.isNotEmpty() }?.let { return it }
  }
  return item.name.ifEmpty { item.code }
}

/**
 * [item]'s overlay text as it is now ([state]): its count where it isn't 0, else its badge text; in the badge text's
 * colour where that is one, else green for a count at [PackItem.max] (where the pack set one), else light grey.
 */
private fun textOf(item: PackItem, state: PackItemState?): Pair<String, Long> {
  if (state == null) return "" to PackItemMeasures.COLOUR_TEXT
  val text = if (state.count != 0) state.count.toString() else state.badge
  val colour = packColourOf(state.badgeColor)
    ?: if (state.count != 0 && item.max >= 0 && state.count == item.max) PackItemMeasures.COLOUR_FULL
    else PackItemMeasures.COLOUR_TEXT
  return text to colour
}

/**
 * What the cell of [PackItems.items]' item [index] shows, as PopTracker has the items now ([states], by code); `null`:
 * nothing is known of it (no such item, or no state of it), the cell stays empty. A toggle_badged item (one with a
 * [PackItem.base]) is its base item's image and text as the base is now, with, while the badged item is active, its own
 * image (its `Icon` without `@disabled`) over the base's as an overlay; nothing where the base's image isn't known.
 */
fun packCellOf(index: Int, items: PackItems, states: Map<String, PackItemState>): PackCell? {
  val item = items.items.getOrNull(index) ?: return null
  val state = states[item.code] ?: return null
  val base = items.items.getOrNull(item.base)
  if (base == null) {
    val (text, colour) = textOf(item, state)
    return PackCell(
      layers = packLayersOf(state.icon, items.disabled), text = text, textColour = colour,
      textAlign = item.overlayAlign, textSize = item.overlaySize, textBackground = packColourOf(item.overlayBackground),
      name = packItemName(item, state), imageWidth = item.imageWidth, imageHeight = item.imageHeight,
    )
  }
  val baseState = states[base.code]
  val baseLayers = baseState?.let { packLayersOf(it.icon, items.disabled) }.orEmpty()
  val badge = if (!state.active || baseLayers.isEmpty()) emptyList() else {
    val own = packIconOf(state.icon)
    layersOf(own.copy(mods = own.mods.filter { it.substringBefore('|').trim() !in DISABLED }), items.disabled)
      .map { it.copy(overlay = true) }
  }
  val (text, colour) = textOf(base, baseState)
  val sized = base.imageWidth > 0 && base.imageHeight > 0
  return PackCell(
    layers = baseLayers + badge, text = text, textColour = colour,
    textAlign = base.overlayAlign, textSize = base.overlaySize, textBackground = packColourOf(base.overlayBackground),
    name = item.name.ifEmpty { packItemName(base, baseState) },
    imageWidth = if (sized) base.imageWidth else item.imageWidth,
    imageHeight = if (sized) base.imageHeight else item.imageHeight,
  )
}

/**
 * A rectangle, in the pack's pixels from the top-left corner of what it lies in. An image drawn into it shows the part
 * [shownWidth] by [shownHeight] of itself (fractions, from its top-left corner; 1: all of it), the rest clipped.
 */
data class PackRect(
  val x: Float,
  val y: Float,
  val width: Float,
  val height: Float,
  val shownWidth: Float = 1f,
  val shownHeight: Float = 1f,
)

/**
 * Where an image whose aspect ratio is [imageWidth] by [imageHeight] lies in a cell [cellWidth] by [cellHeight]: as tall
 * as the cell (larger or smaller), or as wide where that would be wider than the cell; to the [alignH] side (-1 left, 0
 * centred, 1 right) and the [alignV] side (-1 top, 0 middle, 1 bottom). The whole cell where the ratio isn't known.
 */
fun packImageRect(
  cellWidth: Float, cellHeight: Float, imageWidth: Int, imageHeight: Int, alignH: Int = -1, alignV: Int = -1,
): PackRect {
  if (imageWidth <= 0 || imageHeight <= 0) return PackRect(0f, 0f, cellWidth, cellHeight)
  var width = cellHeight * imageWidth / imageHeight
  var height = cellHeight
  if (width > cellWidth) {
    width = cellWidth
    height = cellWidth * imageHeight / imageWidth
  }
  fun along(free: Float, align: Int) = when {
    align < 0 -> 0f
    align == 0 -> free / 2
    else -> free
  }
  return PackRect(along(cellWidth - width, alignH), along(cellHeight - height, alignV), width, height)
}

/** A sprite's own size (its size on the sheet where none is known). */
private fun PackSprite.fullW(): Int = if (fullWidth > 0) fullWidth else width
private fun PackSprite.fullH(): Int = if (fullHeight > 0) fullHeight else height

/**
 * Where [cell]'s image (its first layer) lies in a cell [cellWidth] by [cellHeight] ([packImageRect]): by the item's
 * aspect ratio ([PackCell.imageWidth], [PackCell.imageHeight]), else its image's own ([sprites]' [PackSprite.fullWidth]
 * and [PackSprite.fullHeight]); [alignH] and [alignV] the node's [PackItemNode.imageH] and [PackItemNode.imageV].
 */
fun packCellImageRect(
  cellWidth: Float,
  cellHeight: Float,
  cell: PackCell,
  sprites: Map<String, PackSprite>,
  alignH: Int = -1,
  alignV: Int = -1,
): PackRect {
  if (cell.imageWidth > 0 && cell.imageHeight > 0) {
    return packImageRect(cellWidth, cellHeight, cell.imageWidth, cell.imageHeight, alignH, alignV)
  }
  val sprite = cell.layers.firstOrNull()?.let { sprites[it.key] }
  return packImageRect(cellWidth, cellHeight, sprite?.fullW() ?: 0, sprite?.fullH() ?: 0, alignH, alignV)
}

/**
 * Where an overlay's image ([overlay]) lies over its base image ([baseSprite], drawn into [base]): at the base's top-left
 * corner, at its own size in the base image's own pixels (so scaled as the base is: its drawn width over its own), clipped
 * to the base ([PackRect.shownWidth], [PackRect.shownHeight] the part of the overlay drawn).
 */
fun packOverlayRect(base: PackRect, baseSprite: PackSprite, overlay: PackSprite): PackRect {
  val own = baseSprite.fullW()
  val scale = if (own > 0) base.width / own else 0f
  val width = overlay.fullW() * scale
  val height = overlay.fullH() * scale
  val shownWidth = min(width, base.width)
  val shownHeight = min(height, base.height)
  return PackRect(
    base.x, base.y, shownWidth, shownHeight,
    if (width > 0f) shownWidth / width else 1f, if (height > 0f) shownHeight / height else 1f,
  )
}

/** A size in the pack's pixels. */
data class PackSize(val width: Float, val height: Float)

/** [node]'s margin: left, top, right, bottom (one number for all four, two for across and down). */
private fun marginOf(node: PackItemNode): List<Float> = when (node.margin.size) {
  0 -> listOf(0f, 0f, 0f, 0f)
  1 -> List(4) { node.margin[0].toFloat() }
  2, 3 -> listOf(node.margin[0], node.margin[1], node.margin[0], node.margin[1]).map { it.toFloat() }
  else -> node.margin.take(4).map { it.toFloat() }
}

/** A text's width: [PackItemMeasures.TEXT_CHAR] a character. */
private fun textWidth(text: String?): Float = (text?.length ?: 0) * PackItemMeasures.TEXT_CHAR

/** A grid's pitch across and down: a cell's size and the gaps on both its sides. */
private fun pitchX(node: PackItemNode): Float = (node.width + 2 * node.gapX).toFloat()
private fun pitchY(node: PackItemNode): Float = (node.height + 2 * node.gapY).toFloat()

/** [node]'s size inside its margin. */
private fun innerSize(node: PackItemNode): PackSize = when (node.kind) {
  PackNodeKind.GRID -> PackSize(
    max(0f, (node.rows.maxOfOrNull { it.size } ?: 0) * pitchX(node)), max(0f, node.rows.size * pitchY(node)),
  )
  PackNodeKind.ITEM -> PackSize(max(0, node.width).toFloat(), max(0, node.height).toFloat())
  PackNodeKind.TEXT -> PackSize(textWidth(node.title), PackItemMeasures.TEXT_HEIGHT)
  PackNodeKind.ROW -> node.children.map(::packNodeSize).let { sizes ->
    PackSize(sizes.sumOf { it.width.toDouble() }.toFloat(), sizes.maxOfOrNull { it.height } ?: 0f)
  }
  PackNodeKind.COLUMN -> node.children.map(::packNodeSize).let { sizes ->
    PackSize(sizes.maxOfOrNull { it.width } ?: 0f, sizes.sumOf { it.height.toDouble() }.toFloat())
  }
  PackNodeKind.GROUP -> node.children.map(::packNodeSize).let { sizes ->
    val content =
      sizes.sumOf { it.height.toDouble() }.toFloat() + PackItemMeasures.GROUP_SPACING * max(0, sizes.size - 1)
    val width = max(sizes.maxOfOrNull { it.width } ?: 0f, textWidth(node.title))
    PackSize(
      width + 2 * PackItemMeasures.GROUP_PADDING,
      PackItemMeasures.GROUP_HEADER + content + 2 * PackItemMeasures.GROUP_PADDING,
    )
  }
  PackNodeKind.TABS -> node.children.map(::packNodeSize).let { sizes ->
    PackSize(sizes.maxOfOrNull { it.width } ?: 0f, PackItemMeasures.TAB_STRIP + (sizes.maxOfOrNull { it.height } ?: 0f))
  }
}

/**
 * [node]'s natural size in the pack's pixels, its margin included: a grid its longest row's cells by its rows, each
 * cell its size and its gaps on both sides (overlapping where they are negative); an item its cell; a row its children
 * side by side, a column below one another; a group its header ([PackItemMeasures.GROUP_HEADER]) and its children below
 * one another, [PackItemMeasures.GROUP_SPACING] apart, [PackItemMeasures.GROUP_PADDING] around them; tabs their strip
 * ([PackItemMeasures.TAB_STRIP]) and room for the largest tab, so that switching tabs doesn't change it; a text
 * [PackItemMeasures.TEXT_CHAR] a character wide and [PackItemMeasures.TEXT_HEIGHT] high.
 */
fun packNodeSize(node: PackItemNode): PackSize {
  val margin = marginOf(node)
  val inner = innerSize(node)
  return PackSize(max(0f, inner.width + margin[0] + margin[2]), max(0f, inner.height + margin[1] + margin[3]))
}

/**
 * Where [node]'s own box lies inside its margin, from the top-left corner of its natural size ([packNodeSize]): a
 * group's header is the top [PackItemMeasures.GROUP_HEADER] of it, a tabs node's strip the top
 * [PackItemMeasures.TAB_STRIP], a text node's text all of it.
 */
fun packContentRect(node: PackItemNode): PackRect {
  val margin = marginOf(node)
  val inner = innerSize(node)
  return PackRect(margin[0], margin[1], inner.width, inner.height)
}

/** A node placed in its parent: its top-left corner from the parent's (its margin included) and its natural size. */
data class PackPlaced(val node: PackItemNode, val x: Float, val y: Float, val size: PackSize)

/**
 * Where [node]'s children lie, from its top-left corner ([packNodeSize], its margin included): a row's side by side, a
 * column's below one another, a group's below its header; of tabs only the tab [tab] (coerced to those there), below the
 * strip. Grids, items and texts have none (their cells: [packCellsOf]).
 */
fun packChildrenOf(node: PackItemNode, tab: Int = 0): List<PackPlaced> {
  val margin = marginOf(node)
  val placed = mutableListOf<PackPlaced>()
  when (node.kind) {
    PackNodeKind.ROW -> {
      var x = margin[0]
      for (child in node.children) {
        val size = packNodeSize(child)
        placed += PackPlaced(child, x, margin[1], size)
        x += size.width
      }
    }
    PackNodeKind.COLUMN, PackNodeKind.GROUP -> {
      val group = node.kind == PackNodeKind.GROUP
      val x = margin[0] + if (group) PackItemMeasures.GROUP_PADDING else 0f
      var y = margin[1] + if (group) PackItemMeasures.GROUP_HEADER + PackItemMeasures.GROUP_PADDING else 0f
      for (child in node.children) {
        val size = packNodeSize(child)
        placed += PackPlaced(child, x, y, size)
        y += size.height + if (group) PackItemMeasures.GROUP_SPACING else 0f
      }
    }
    PackNodeKind.TABS -> node.children.getOrNull(tab.coerceIn(0, max(0, node.children.lastIndex)))?.let {
      placed += PackPlaced(it, margin[0], margin[1] + PackItemMeasures.TAB_STRIP, packNodeSize(it))
    }
    PackNodeKind.GRID, PackNodeKind.ITEM, PackNodeKind.TEXT -> {}
  }
  return placed
}

/** A cell of an item: its index in [PackItems.items], and its top-left corner and size in its node. */
data class PackGridCell(val item: Int, val x: Float, val y: Float, val width: Float, val height: Float)

/**
 * The item cells of a grid or item [node] (blank ones left out), from its top-left corner ([packNodeSize], its margin
 * included): a grid's row after row, each cell its gap in from its pitch's corner, a row shorter than the longest moved
 * by [PackItemNode.align] (-1 left, 0 centred, 1 right); an item's one cell. Any other node: none.
 */
fun packCellsOf(node: PackItemNode): List<PackGridCell> {
  val margin = marginOf(node)
  val width = node.width.toFloat()
  val height = node.height.toFloat()
  return when (node.kind) {
    PackNodeKind.ITEM ->
      if (node.item < 0) emptyList() else listOf(PackGridCell(node.item, margin[0], margin[1], width, height))
    PackNodeKind.GRID -> {
      val columns = node.rows.maxOfOrNull { it.size } ?: 0
      val across = pitchX(node)
      val down = pitchY(node)
      node.rows.flatMapIndexed { r, row ->
        val free = (columns - row.size) * across
        val shift = when {
          node.align < 0 -> 0f
          node.align == 0 -> free / 2
          else -> free
        }
        val y = margin[1] + r * down + node.gapY
        row.mapIndexedNotNull { c, item ->
          if (item < 0) null else PackGridCell(item, margin[0] + shift + c * across + node.gapX, y, width, height)
        }
      }
    }
    else -> emptyList()
  }
}

/**
 * The scale (dp a pack pixel) that fits a node [width] pack pixels wide ([packNodeSize]) into [available] dp: as large
 * as fits, at most [most]; 1 (at most [most]) while either isn't known (0 or less).
 */
fun packFitScale(width: Float, available: Float, most: Float): Float =
  if (width <= 0f || available <= 0f) min(1f, most) else min(available / width, most)

/** How many item cells (not blank) [node] has, all its tabs' included: 0 for none or no node. */
fun packItemCellCount(node: PackItemNode?): Int = when {
  node == null -> 0
  node.kind == PackNodeKind.GRID -> node.rows.sumOf { row -> row.count { it >= 0 } }
  node.kind == PackNodeKind.ITEM -> if (node.item >= 0) 1 else 0
  else -> node.children.sumOf { packItemCellCount(it) }
}
