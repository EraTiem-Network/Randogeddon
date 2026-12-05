package net.eratiem.randogeddon.gateway

import kotlin.math.roundToInt
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import net.eratiem.randogeddon.shared.PackItem
import net.eratiem.randogeddon.shared.PackItemNode
import net.eratiem.randogeddon.shared.PackItems
import net.eratiem.randogeddon.shared.PackNodeKind
import net.eratiem.randogeddon.shared.web.packImageKey
import net.eratiem.randogeddon.shared.web.packItemCellCount

// A pack's items and item layouts read as data (reader 5): its items files (`Tracker:AddItems("…")`, else the JSON
// files that look like one) and its layouts' two item views, the broadcast layout (`tracker_broadcast`) and the item
// content of its main one, as trees of [PackItemNode]; the items their cells name ([PackItem]) and the images to put on
// sheets ([SpriteImage], [PackSprites]). How PopTracker lays them out is taken from its documentation and its source's
// behaviour (`layoutnode`, `trackerview`, `dock`): no code of it is used. Nothing of the pack runs.

/** How deep a layout's nodes are taken at most (deeper ones are left out). */
private const val MAX_ITEM_DEPTH = 40

/** The most nodes and grid cells one tree may have: a layout over either is left out (and noted). */
private const val MAX_TREE_NODES = 20_000
private const val MAX_TREE_CELLS = 5_000

/** The most items ([PackItem]) a pack's trees may name: a cell naming one more is blank. */
private const val MAX_PACK_ITEMS = 4_000

/** How many image files named in the pack's Lua (for the items its Lua makes) get a sprite at most. */
private const val MAX_LUA_IMAGES = 300

/** The largest item image taken, in bytes and in pixels (a larger one gets no sprite: pack_sprites.py's limits). */
internal const val MAX_ITEM_IMAGE = 8L * 1024 * 1024
internal const val MAX_ITEM_PIXELS = 16_000_000L

/** `item_size` 0 to 7 as PopTracker takes them (`layoutnode`): pixels from 8 to 128; 8 and above are pixels. */
private val ITEM_SIZES = intArrayOf(8, 16, 24, 32, 48, 64, 96, 128)

/** An `item` node's size until its item's images are known: the item's natural size ([fixNatural]). */
private const val NATURAL = -1

/** A node's margin where it gives none: an item grid's, an array's outside another array (PopTracker's 5). */
private val DEFAULT_MARGIN = listOf(5, 5, 5, 5)

/** The main window's root layouts, the first a layouts file defines is taken; the broadcast view's. */
private val MAIN_ROOTS = listOf("tracker_default", "tracker_horizontal", "tracker_vertical")
private val BROADCAST_ROOTS = listOf("tracker_broadcast")

/** An image file the pack's Lua names in a string, for the items its Lua makes (their `Icon`). */
private val IMAGE_FILE = Regex("""\.(png|gif|jpe?g|webp)$""", RegexOption.IGNORE_CASE)

/** What [readItems] found: the item grid without its sheets, the images to put on them, the notes, and counts. */
internal class PackItemsRead(
  /** `null`: no layout of the pack has an item cell. */
  val items: PackItems?,
  /** The images a cell may show (each key once), found in the pack and of a kind and size taken. */
  val images: List<SpriteImage>,
  val notes: List<String>,
  /** The items of the pack's items files. */
  val itemsRead: Int = 0,
  /** The trees' cell codes (each once) an item of the pack's files has, and those none has. */
  val codesResolved: Int = 0,
  val codesUnresolved: Int = 0,
  /** The images wanted (each key once), and how many of them were found and taken. */
  val imagesWanted: Int = 0,
  val imagesFound: Int = 0,
)

/** An item of the pack's items files, as far as the item grid needs it. */
private class ItemDef(
  val name: String,
  val type: String,
  /** Its own codes, then its stages' (in order). */
  val codes: List<String>,
  /** Its stages' names ("" for one without), in order. */
  val stages: List<String>,
  val allowDisabled: Boolean,
  val max: Int,
  val overlayAlign: Int,
  val overlaySize: Int,
  val overlayBackground: String,
  /** A toggle_badged item's `base_item` code. */
  val baseItem: String?,
  /**
   * Its images' paths as the pack writes them: its own, its stages' and its composite images' ([images]); and the ones
   * its mods lay over them ([overlays], `overlay|path`).
   */
  val images: List<String>,
  val overlays: List<String>,
)

/**
 * The items and item layouts of [variant]: its items files' items in load order (a code is the first item's that has
 * it among its own or its stages' codes, exactly), the broadcast layout and the main layout's item content as trees
 * (the first root name defined with an item cell; where several layouts files define it, the definition whose tree has
 * the most item cells, on a tie the last), the items their cells name
 * (and the base items of badged ones), what `@disabled` stands for (`settings.json`), and every image a cell may show
 * (its item's, the overlays its mods name, and the image files the pack's Lua names) with the largest cell it is shown
 * in. The images' own sizes come from their headers ([imageInfo]).
 */
internal fun PackContents.readItems(variant: String): PackItemsRead {
  val notes = mutableListOf<String>()
  val unparsedBefore = unparsed().keys.toSet()

  val defs = mutableListOf<ItemDef>()
  for (file in filesOf(variant, PackFileKind.ITEMS, notes, ::looksLikeItems)) {
    (json(file) as? JsonArray)?.forEach { entry -> (entry as? JsonObject)?.let(::itemOf)?.let { defs += it } }
  }
  val byCode = HashMap<String, ItemDef>()
  defs.forEach { def -> def.codes.forEach { byCode.putIfAbsent(it, def) } }

  // Each layouts file's layouts, and all of them by name as `layout` nodes find them (a later file's replaces one)
  val perFile = filesOf(variant, PackFileKind.LAYOUTS, notes, ::looksLikeLayouts).mapNotNull { file -> json(file)?.let(::layoutsIn) }
  val layouts = linkedMapOf<String, JsonObject>().apply { perFile.forEach { putAll(it) } }
  val missingKeys = linkedSetOf<String>()

  /**
   * The tree of the first of [roots] a layouts file defines with an item cell: of the definitions of that name (several
   * where the pack's Lua adds one of several layouts files at run time), the one whose tree has the most item cells, on
   * a tie the last in the files' order.
   */
  fun tree(roots: List<String>, label: String): TreeBuilder? {
    for (name in roots) {
      var best: TreeBuilder? = null
      for (root in perFile.mapNotNull { it[name] }) {
        var built = TreeBuilder(layouts, skipMapTabs = true).also { it.build(root, name) }
        // Every item of it is in tabs with a map: those tabs then, without their maps
        if (built.result == null && built.over == null && built.mapTabs > 0) built = TreeBuilder(layouts, skipMapTabs = false).also { it.build(root, name) }
        missingKeys += built.missing
        if (built.over != null) {
          notes += "Its $label $name is left out: ${built.over}"
          continue
        }
        val cells = packItemCellCount(built.result)
        if (cells > 0 && cells >= packItemCellCount(best?.result)) best = built
      }
      if (best != null) return best
    }
    return null
  }
  val allTree = tree(MAIN_ROOTS, "main layout")
  val compactTree = tree(BROADCAST_ROOTS, "broadcast layout")
  if (missingKeys.isNotEmpty()) {
    notes += "Its layouts name layouts no layouts file has: ${missingKeys.take(5).joinToString(", ")}" +
      (if (missingKeys.size > 5) " and ${missingKeys.size - 5} more" else "")
  }

  // One list of items for both trees, by their cells' codes
  val codes = mutableListOf<String>()
  val index = HashMap<String, Int>()
  var dropped = 0
  fun register(code: String): Int {
    index[code]?.let { return it }
    if (codes.size >= MAX_PACK_ITEMS) {
      dropped++
      return -1
    }
    codes += code
    return (codes.size - 1).also { index[code] = it }
  }
  val all = allTree?.let { built -> built.result!!.remap { register(built.codes[it]) } }
  val compact = compactTree?.let { built -> built.result!!.remap { register(built.codes[it]) } }?.takeIf { it != all }
  if (dropped > 0) notes += "Its item layouts name more than $MAX_PACK_ITEMS items: $dropped cells are left blank"
  unparsed().filterKeys { it !in unparsedBefore }.forEach { (file, why) -> notes += "$file doesn't parse, left out: $why" }
  if (all == null && compact == null) return PackItemsRead(null, emptyList(), notes, itemsRead = defs.size)

  val cellCodes = codes.size
  val unresolved = codes.filter { it !in byCode }
  if (unresolved.isNotEmpty()) {
    notes += "${unresolved.size} codes of its item layouts are no item of its items files (an item its Lua makes, or none): " +
      unresolved.take(5).joinToString(", ") + if (unresolved.size > 5) ", …" else ""
  }
  // A badged item's cell shows its base item's image too
  val bases = HashMap<Int, Int>()
  for (i in 0 until cellCodes) {
    val def = byCode[codes[i]] ?: continue
    if (def.type == "toggle_badged") def.baseItem?.let { base -> register(base).takeIf { it >= 0 }?.let { bases[i] = it } }
  }

  // The largest cell each item is shown in, and whether an `item` node shows it at its own size
  val boxes = HashMap<Int, IntArray>()
  val natural = HashSet<Int>()
  fun grow(item: Int, width: Int, height: Int) {
    val box = boxes.getOrPut(item) { intArrayOf(0, 0) }
    box[0] = maxOf(box[0], width)
    box[1] = maxOf(box[1], height)
  }
  fun walk(node: PackItemNode) {
    when (node.kind) {
      PackNodeKind.GRID -> node.rows.forEach { row -> row.filter { it >= 0 }.forEach { grow(it, node.width, node.height) } }
      PackNodeKind.ITEM -> when {
        node.item < 0 -> {}
        node.width == NATURAL -> natural.add(node.item)
        else -> grow(node.item, node.width, node.height)
      }
      else -> node.children.forEach(::walk)
    }
  }
  listOfNotNull(all, compact).forEach(::walk)
  bases.forEach { (badged, base) ->
    boxes[badged]?.let { grow(base, it[0], it[1]) }
    if (badged in natural) natural += base
  }

  // Each image once, by its key: its path as the pack writes it and the largest box it is shown in
  class Wanted(val path: String, var width: Int = 0, var height: Int = 0, var natural: Boolean = false, val lua: Boolean = false)
  val wanted = linkedMapOf<String, Wanted>()
  for (i in codes.indices) {
    val def = byCode[codes[i]] ?: continue
    for (path in def.images + def.overlays) {
      val image = wanted.getOrPut(packImageKey(path)) { Wanted(path) }
      boxes[i]?.let {
        image.width = maxOf(image.width, it[0])
        image.height = maxOf(image.height, it[1])
      }
      if (i in natural) image.natural = true
    }
  }
  // The images the pack's Lua names (an item its Lua makes shows one of them): those in the pack, without a box
  var fromLua = 0
  for ((path, lua) in texts.toSortedMap()) {
    if (!isLua(path) || elsewhere(path, variant) || fromLua >= MAX_LUA_IMAGES) continue
    for (match in LUA_STRING.findAll(withoutLuaComments(lua))) {
      val named = match.groupValues[1].ifEmpty { match.groupValues[2] }
      if (!IMAGE_FILE.containsMatchIn(named.trim()) || packImageKey(named) in wanted || find(named, variant) == null) continue
      wanted[packImageKey(named)] = Wanted(named, lua = true)
      if (++fromLua >= MAX_LUA_IMAGES) break
    }
  }

  // Their files, and their sizes from their headers
  val files = wanted.mapValues { (_, image) -> find(image.path, variant) }
  val bytes = read(files.values.filterNotNull().toSet(), MAX_ITEM_IMAGE)
  val sizes = HashMap<String, ImageInfo>()
  val images = mutableListOf<SpriteImage>()
  val refused = mutableListOf<String>()
  for ((key, image) in wanted) {
    val file = files[key]
    val content = file?.let { bytes[it] }
    val info = content?.let(::imageInfo)
    val why = when {
      file == null -> "not in the pack"
      !bytes.containsKey(file) -> "can't be read"
      content == null -> "larger than ${MAX_ITEM_IMAGE / 1024 / 1024} MB"
      info == null -> "no PNG, JPEG, WebP or GIF"
      info.width.toLong() * info.height > MAX_ITEM_PIXELS -> "${info.width} × ${info.height}, more than 16 megapixels"
      else -> null
    }
    if (why != null) {
      // An image the Lua names is only a guess: no note for it
      if (!image.lua) refused += "${image.path} ($why)"
      continue
    }
    sizes[key] = info!!
    // An item shown at its own size is shrunk no further than to 128 pixels (twice 64)
    val width = if (image.width > 0 && image.natural) maxOf(image.width, 64) else image.width
    val height = if (image.height > 0 && image.natural) maxOf(image.height, 64) else image.height
    images += SpriteImage(key, root + file!!, width, height)
  }
  if (refused.isNotEmpty()) {
    notes += "${refused.size} item images get no picture (missing, of a kind not taken, or too large): " +
      refused.take(3).joinToString("; ") + if (refused.size > 3) "; …" else ""
  }

  /** The largest width and height over [def]'s own images, as their headers say; 0 where none is known. */
  fun sizeOf(def: ItemDef?): Pair<Int, Int> {
    val known = def?.images.orEmpty().mapNotNull { sizes[packImageKey(it)] }
    return (known.maxOfOrNull { it.width } ?: 0) to (known.maxOfOrNull { it.height } ?: 0)
  }
  val items = codes.mapIndexed { i, code ->
    val def = byCode[code] ?: return@mapIndexed PackItem(code)
    val (width, height) = sizeOf(def)
    PackItem(
      code, def.name, def.type, bases[i] ?: -1, def.stages, def.allowDisabled, def.max, def.overlayAlign, def.overlaySize,
      def.overlayBackground, width, height,
    )
  }
  /** An `item` node at its item's own size: its largest image's (a badged one's base item's where it has none), else 32. */
  fun fixNatural(node: PackItemNode): PackItemNode = when {
    node.kind == PackNodeKind.ITEM && node.width == NATURAL -> {
      val item = items.getOrNull(node.item)
      val base = item?.base?.let { items.getOrNull(it) }
      val (width, height) = when {
        item != null && item.imageWidth > 0 -> item.imageWidth to item.imageHeight
        base != null && base.imageWidth > 0 -> base.imageWidth to base.imageHeight
        else -> 32 to 32
      }
      node.copy(width = width, height = height)
    }
    node.children.isEmpty() -> node
    else -> node.copy(children = node.children.map(::fixNatural))
  }

  return PackItemsRead(
    PackItems(compact?.let(::fixNatural), all?.let(::fixNatural), items, disabled = disabledOf(variant)),
    images, notes,
    itemsRead = defs.size,
    codesResolved = cellCodes - unresolved.size,
    codesUnresolved = unresolved.size,
    imagesWanted = wanted.size,
    imagesFound = images.size,
  )
}

/**
 * What `@disabled` stands for in [variant]: its `settings.json`'s `disabled_image_filter` (mods separated by commas),
 * the variant's file over the root's; `grey` where neither says.
 */
private fun PackContents.disabledOf(variant: String): List<String> {
  val files = listOfNotNull(find("settings.json", variant), find("settings.json", "")).distinct()
  val filter = files.firstNotNullOfOrNull { file ->
    ((json(file) as? JsonObject)?.get("disabled_image_filter") as? JsonPrimitive)?.takeIf { it.isString }?.content
  } ?: return listOf("grey")
  return filter.split(',').map { it.trim() }.filter { it.isNotEmpty() }
}

// ------------------------------------------------------------------------------------------------------------- items

/** An items file: a list of objects, each with a `type` and codes or images, none of them a location. */
private fun looksLikeItems(element: JsonElement): Boolean = element is JsonArray && element.isNotEmpty() && element.all {
  it is JsonObject && it.packText("type") != null && ("codes" in it || "img" in it || "stages" in it || "images" in it) &&
    "children" !in it && "sections" !in it && "map_locations" !in it
}

/** An item of an items file; `null` for one without a `type`. */
private fun itemOf(fields: JsonObject): ItemDef? {
  val type = fields.packText("type") ?: return null
  val images = mutableListOf<String>()
  val overlays = mutableListOf<String>()
  /** The images of [part] (the item, a stage, a composite image): `img`, `disabled_img`, and the overlays of their mods. */
  fun imagesOf(part: JsonObject) {
    listOfNotNull(part.packText("img"), part.packText("disabled_img")).forEach { images += it }
    listOf("img_mods", "disabled_img_mods").forEach { overlays += overlaysIn(modsOf(part[it])) }
  }
  imagesOf(fields)
  val stages = (fields["stages"] as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
  stages.forEach(::imagesOf)
  (fields["images"] as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }.forEach(::imagesOf)
  val size = (fields.packNumber("overlay_font_size")?.roundToInt()?.takeIf { it != 0 } ?: fields.packNumber("badge_font_size")?.roundToInt())
  return ItemDef(
    name = fields.packText("name").orEmpty(),
    type = type,
    codes = (codesOf(fields["codes"]) + stages.flatMap { codesOf(it["codes"]) }).distinct(),
    stages = stages.map { it.packText("name").orEmpty() },
    allowDisabled = fields.flag("allow_disabled") ?: true,
    max = fields.packNumber("max_quantity")?.roundToInt()?.takeIf { it >= 0 } ?: -1,
    overlayAlign = when (fields.packText("overlay_align")?.lowercase()) {
      "left" -> -1
      "center", "centre", "middle" -> 0
      else -> 1
    },
    overlaySize = when {
      size == null || size == 0 -> 11
      size < 0 -> (11 + size).coerceAtLeast(1)
      else -> size
    },
    overlayBackground = fields.packText("overlay_background").orEmpty(),
    baseItem = fields.packText("base_item"),
    images = images.distinct(),
    overlays = overlays.distinct(),
  )
}

/** Codes as an items file writes them: one string of codes separated by commas (or a list of them), each trimmed. */
private fun codesOf(element: JsonElement?): List<String> = when (element) {
  is JsonNull -> emptyList()
  is JsonPrimitive -> element.content.split(',')
  is JsonArray -> element.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p !is JsonNull }?.content }.flatMap { it.split(',') }
  else -> emptyList()
}.map { it.trim() }.filter { it.isNotEmpty() }

/** Image mods as a pack writes them: a string (`mod,mod`), or a list of them. */
private fun modsOf(element: JsonElement?): String = when (element) {
  is JsonNull -> ""
  is JsonPrimitive -> element.content
  is JsonArray -> element.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p !is JsonNull }?.content }.joinToString(",")
  else -> ""
}

/**
 * The images the `overlay|path|…` mods of [mods] lay over an image (PopTracker's `imagefilter`: `,` between mods, `|`
 * before their arguments).
 */
internal fun overlaysIn(mods: String): List<String> = mods.split(',').mapNotNull { mod ->
  val parts = mod.split('|')
  parts.getOrNull(1)?.trim()?.takeIf { parts[0].trim().lowercase() == "overlay" && it.isNotEmpty() }
}

/** A flag, also written as a string (`"true"`, `"false"`). */
private fun JsonObject.flag(key: String): Boolean? = (this[key] as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content?.trim()?.lowercase()?.let {
  when (it) {
    "true" -> true
    "false" -> false
    else -> null
  }
}

// ----------------------------------------------------------------------------------------------------------- layouts

/**
 * One tree of a layout as [PackItemNode]s: [build] takes its root, [node] the item content below it, with the codes of
 * its cells numbered in [codes] (mapped onto the pack's list afterwards: [PackItemNode.remap]). With [skipMapTabs] a tab
 * whose content holds a `map` node is left out (its items belong to the map view).
 */
private class TreeBuilder(private val layouts: Map<String, JsonObject>, private val skipMapTabs: Boolean) {
  val codes = mutableListOf<String>()
  private val index = HashMap<String, Int>()
  var result: PackItemNode? = null
  /** Why the tree is left out (a limit); `null`: it isn't. */
  var over: String? = null
  /** How many tabs were left out for their maps. */
  var mapTabs = 0
  /** The `layout` keys no layouts file has. */
  val missing = linkedSetOf<String>()
  private var nodes = 0
  private var cells = 0
  private var looked = 0
  private val mapsIn = HashMap<String, Boolean>()

  fun build(root: JsonObject, name: String) {
    result = node(root, setOf(name), 0, inArray = false)?.takeIf { it.hasItems() && over == null }
  }

  private fun numbered(code: String): Int = index.getOrPut(code) { codes.size.also { codes += code } }

  private fun nodes(element: JsonElement?, inside: Set<String>, depth: Int, inArray: Boolean): List<PackItemNode> = when (element) {
    is JsonArray -> element.mapNotNull { (it as? JsonObject)?.let { child -> node(child, inside, depth, inArray) } }
    is JsonObject -> listOfNotNull(node(element, inside, depth, inArray))
    else -> emptyList()
  }

  /**
   * [fields] as a node: `itemgrid` a GRID, `item` an ITEM, `array` a ROW or COLUMN, `dock` nested ROWs and COLUMNs,
   * `container` and `canvas` their content, `group` a GROUP, `tabbed` TABS, `layout` the layout its `key` names (not one
   * it is inside of already), `text` a TEXT; a map, the recent pins and anything else nothing. [inArray]: its parent is
   * an `array` (whose child array has no margin of its own then). `null` too for a node without an item cell below it.
   */
  private fun node(fields: JsonObject, inside: Set<String>, depth: Int, inArray: Boolean): PackItemNode? {
    if (over != null || depth > MAX_ITEM_DEPTH) return null
    if (++nodes > MAX_TREE_NODES) {
      over = "more than $MAX_TREE_NODES nodes"
      return null
    }
    val margin = fields.numbers("margin")?.let(::marginOf)
    return when (fields.packText("type")?.lowercase()) {
      "itemgrid" -> grid(fields, margin)
      "item" -> item(fields, margin)
      "array" -> {
        val kind = if (fields.packText("orientation")?.lowercase() == "horizontal") PackNodeKind.ROW else PackNodeKind.COLUMN
        box(kind, nodes(fields["content"], inside, depth + 1, inArray = true), margin ?: if (inArray) emptyList() else DEFAULT_MARGIN)
      }
      "dock" -> dock(fields, inside, depth, margin)
      "container", "canvas" -> box(PackNodeKind.COLUMN, nodes(fields["content"], inside, depth + 1, inArray = false), margin)
      "group" -> nodes(fields["content"], inside, depth + 1, inArray = false).takeIf { it.any { child -> child.hasItems() } }?.let {
        PackItemNode(PackNodeKind.GROUP, it, title = fields.packText("header"), margin = margin.orEmpty())
      }
      "tabbed" -> tabs(fields, inside, depth, margin)
      "layout" -> {
        val key = fields.packText("key") ?: return null
        if (key in inside) return null
        val target = layouts[key] ?: return null.also { missing += key }
        val content = node(target, inside + key, depth + 1, inArray) ?: return null
        if (margin.isNullOrEmpty()) content else box(PackNodeKind.COLUMN, listOf(content), margin)
      }
      "text" -> PackItemNode(PackNodeKind.TEXT, title = (fields["text"] as? JsonPrimitive)?.takeIf { it.isString }?.content?.take(200).orEmpty(), margin = margin.orEmpty())
      else -> null
    }
  }

  /**
   * An item grid: its rows of codes (`""`: a blank cell), its cells' size (`item_size`: 0 to 7 from the table, else
   * pixels; `item_width`, `item_height` over it; 32 × 32 where none is given), the space on each side of each cell
   * (`item_margin`, 5 by default), where a shorter row lies (`h_alignment`) and the image in its cell.
   */
  private fun grid(fields: JsonObject, margin: List<Int>?): PackItemNode? {
    val rows = (fields["rows"] as? JsonArray).orEmpty().map { row ->
      (row as? JsonArray).orEmpty().map { cell ->
        if (++cells > MAX_TREE_CELLS && over == null) over = "more than $MAX_TREE_CELLS cells"
        val code = (cell as? JsonPrimitive)?.takeIf { it !is JsonNull }?.content.orEmpty()
        if (code.isEmpty()) -1 else numbered(code)
      }
    }
    if (over != null || rows.none { row -> row.any { it >= 0 } }) return null
    var (width, height) = fields.numbers("item_size")?.let(::itemSize) ?: (32 to 32)
    fields.packNumber("item_width")?.roundToInt()?.takeIf { it > 0 }?.let { width = it }
    fields.packNumber("item_height")?.roundToInt()?.takeIf { it > 0 }?.let { height = it }
    val (gapX, gapY) = fields.numbers("item_margin")?.let(::pairOf) ?: (5 to 5)
    return PackItemNode(
      PackNodeKind.GRID, rows = rows, width = width, height = height, gapX = gapX, gapY = gapY, margin = margin ?: DEFAULT_MARGIN,
      align = when (fields.packText("h_alignment")?.lowercase()) {
        "left" -> -1
        "right" -> 1
        else -> 0
      },
      imageH = alignment(fields.packText("item_h_alignment"), "right"),
      imageV = alignment(fields.packText("item_v_alignment"), "bottom"),
    )
  }

  /** One item: its size `width` and `height` (both over 0), else `item_size`, else its images' own ([NATURAL] for now). */
  private fun item(fields: JsonObject, margin: List<Int>?): PackItemNode? {
    val code = (fields["item"] as? JsonPrimitive)?.takeIf { it.isString }?.content?.ifEmpty { null } ?: return null
    val width = fields.packNumber("width")?.roundToInt() ?: 0
    val height = fields.packNumber("height")?.roundToInt() ?: 0
    val (w, h) = if (width > 0 && height > 0) width to height else fields.numbers("item_size")?.let(::itemSize) ?: (NATURAL to NATURAL)
    if (++cells > MAX_TREE_CELLS && over == null) over = "more than $MAX_TREE_CELLS cells"
    return PackItemNode(
      PackNodeKind.ITEM, item = numbered(code), width = w, height = h, margin = margin.orEmpty(),
      imageH = alignment(fields.packText("item_h_alignment") ?: fields.packText("h_alignment"), "right"),
      imageV = alignment(fields.packText("item_v_alignment") ?: fields.packText("v_alignment"), "bottom"),
    )
  }

  /**
   * A dock's children as nested rows and columns: each docked child (`dock` left, right, top or bottom; up and down as
   * top and bottom) takes its side of everything after it; the children without `dock` share the rest, side by side
   * where every docked one is left or right, else below one another (PopTracker's `dock`).
   */
  private fun dock(fields: JsonObject, inside: Set<String>, depth: Int, margin: List<Int>?): PackItemNode? {
    val children = when (val content = fields["content"]) {
      is JsonArray -> content.mapNotNull { it as? JsonObject }
      is JsonObject -> listOf(content)
      else -> emptyList()
    }
    val docked = mutableListOf<Pair<String, PackItemNode?>>()
    val rest = mutableListOf<PackItemNode>()
    for (child in children) {
      val side = when (child.packText("dock")?.lowercase()) {
        "left" -> "left"
        "right" -> "right"
        "top", "up" -> "top"
        "bottom", "down" -> "bottom"
        else -> null
      }
      val converted = node(child, inside, depth + 1, inArray = false)
      if (side == null) {
        converted?.let { rest += it }
      } else {
        docked += side to converted
      }
    }
    val across = docked.all { it.first == "left" || it.first == "right" }
    var inner = box(if (across) PackNodeKind.ROW else PackNodeKind.COLUMN, rest, null)
    for ((side, node) in docked.asReversed()) {
      if (node == null) continue
      val now = inner
      inner = when {
        now == null -> node
        side == "left" -> joined(PackNodeKind.ROW, node, now)
        side == "right" -> joined(PackNodeKind.ROW, now, node)
        side == "top" -> joined(PackNodeKind.COLUMN, node, now)
        else -> joined(PackNodeKind.COLUMN, now, node)
      }
    }
    return inner?.let { box(PackNodeKind.COLUMN, listOf(it), margin) }
  }

  /** A `tabbed` node's tabs with items, each a COLUMN with its title (one tab left: its content alone). */
  private fun tabs(fields: JsonObject, inside: Set<String>, depth: Int, margin: List<Int>?): PackItemNode? {
    val tabs = (fields["tabs"] as? JsonArray).orEmpty().mapNotNull { entry ->
      val tab = entry as? JsonObject ?: return@mapNotNull null
      if (skipMapTabs && holdsMap(tab["content"], inside, depth + 1)) {
        mapTabs++
        return@mapNotNull null
      }
      val content = nodes(tab["content"], inside, depth + 1, inArray = false)
      if (content.none { it.hasItems() }) null else PackItemNode(PackNodeKind.COLUMN, content, title = tab.packText("title").orEmpty())
    }
    return when (tabs.size) {
      0 -> null
      1 -> box(PackNodeKind.COLUMN, tabs.single().children, margin)
      else -> PackItemNode(PackNodeKind.TABS, tabs, margin = margin.orEmpty())
    }
  }

  /** Whether a `map` node is below [element] (through content, tabs and layouts), within bounds. */
  private fun holdsMap(element: JsonElement?, inside: Set<String>, depth: Int): Boolean {
    if (depth > MAX_ITEM_DEPTH || ++looked > MAX_TREE_NODES * 5) return false
    return when (element) {
      is JsonArray -> element.any { holdsMap(it, inside, depth + 1) }
      is JsonObject -> when (element.packText("type")?.lowercase()) {
        "map" -> true
        "layout" -> element.packText("key")?.takeIf { it !in inside }?.let { key ->
          mapsIn[key] ?: layouts[key]?.let { holdsMap(it, inside + key, depth + 1) }?.also { mapsIn[key] = it }
        } ?: false
        else -> holdsMap(element["content"], inside, depth + 1) ||
          (element["tabs"] as? JsonArray).orEmpty().any { (it as? JsonObject)?.let { tab -> holdsMap(tab["content"], inside, depth + 1) } == true }
      }
      else -> false
    }
  }
}

/** [children] as a [kind] with [margin]; `null` where none has an item cell, the one child alone where it has no margin. */
private fun box(kind: PackNodeKind, children: List<PackItemNode>, margin: List<Int>?): PackItemNode? {
  if (children.none { it.hasItems() }) return null
  val own = margin.orEmpty()
  if (children.size == 1 && own.isEmpty()) return children.single()
  return PackItemNode(kind, children, margin = own)
}

/** [first] and [second] side by side ([kind]), a plain row or column of the same kind taken apart into them. */
private fun joined(kind: PackNodeKind, first: PackItemNode, second: PackItemNode): PackItemNode {
  fun parts(node: PackItemNode) = if (node.kind == kind && node.margin.isEmpty() && node.title == null) node.children else listOf(node)
  return PackItemNode(kind, parts(first) + parts(second))
}

private fun PackItemNode.hasItems(): Boolean = when (kind) {
  PackNodeKind.GRID -> rows.any { row -> row.any { it >= 0 } }
  PackNodeKind.ITEM -> item >= 0
  else -> children.any { it.hasItems() }
}

/** The node with each item index mapped by [to] (blank cells stay blank). */
private fun PackItemNode.remap(to: (Int) -> Int): PackItemNode = copy(
  children = children.map { it.remap(to) },
  rows = rows.map { row -> row.map { if (it < 0) -1 else to(it) } },
  item = if (item < 0) -1 else to(item),
)

/** Numbers as layouts write them: `5`, `"5"`, `"8,4"`, `"1,2,3,4"` or a list; `null`: not given, or not numbers. */
private fun JsonObject.numbers(key: String): List<Int>? {
  val parts = when (val value = this[key]) {
    is JsonNull, null -> return null
    is JsonPrimitive -> value.content.split(',')
    is JsonArray -> value.map { (it as? JsonPrimitive)?.content ?: return null }
    else -> return null
  }
  return parts.map { it.trim().toDoubleOrNull()?.takeIf { d -> d.isFinite() }?.roundToInt() ?: return null }.ifEmpty { null }
}

/** One number for both, or two. */
private fun pairOf(numbers: List<Int>): Pair<Int, Int> = numbers[0] to (numbers.getOrNull(1) ?: numbers[0])

/** An `item_size`: 0 to 7 from PopTracker's table, 8 and above as pixels; a negative one as the default 32. */
private fun itemSize(numbers: List<Int>): Pair<Int, Int> {
  fun one(value: Int) = when {
    value in 0..7 -> ITEM_SIZES[value]
    value > 7 -> value
    else -> 32
  }
  val (width, height) = pairOf(numbers)
  return one(width) to one(height)
}

/** A margin: one number for each side, `x,y`, or left, top, right, bottom; empty where it is none. */
private fun marginOf(numbers: List<Int>): List<Int> {
  val sides = when (numbers.size) {
    1 -> List(4) { numbers[0] }
    2, 3 -> listOf(numbers[0], numbers[1], numbers.getOrElse(2) { numbers[0] }, numbers[1])
    else -> numbers.take(4)
  }
  return if (sides.all { it == 0 }) emptyList() else sides
}

/** 1 for [end] (`right`, `bottom`), 0 centred, else -1 (left or top, also where unset). */
private fun alignment(value: String?, end: String): Int = when (value?.lowercase()) {
  end -> 1
  "center", "centre", "middle" -> 0
  else -> -1
}
