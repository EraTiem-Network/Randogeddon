package net.eratiem.randogeddon.shared

import kotlinx.serialization.Serializable

// A tracker pack's item grid (0.24.11): the pack's item layouts in a slot's panel, each item as PopTracker shows it
// right now. The gateway's reader takes the layouts (its broadcast one, `tracker_broadcast`, and the item content of its
// main one) as trees of [PackItemNode], the items their cells name from the pack's items files ([PackItem]), their
// images on a few sheets ([PackSheet], [PackSprite]) and what `@disabled` stands for (its `settings.json`): all of it in
// [PreparedPack.items], handed to the web app in [SlotPackMap.items]. How each item looks now is PopTracker's alone: its
// `Icon` names the image and the image mods it would draw, read by our Lua from the PopTracker run for the slot
// (PackLogic.kt) and reported by code ([PackItemState], [PopTrackerReport.items], [PackLogic.items]). Randogeddon has
// no item logic of its own: the web app draws the image named with its mods (`web/PackItems.kt`).

/** What a node of an item layout is. */
@Serializable
enum class PackNodeKind {
  /** Its children side by side, from the left. */
  ROW,

  /** Its children below one another, from the top. */
  COLUMN,

  /** A header with its title, its children below it. */
  GROUP,

  /** Tabs: one of its children (each a tab with its title) shown at a time. */
  TABS,

  /** A grid of item cells. */
  GRID,

  /** One item. */
  ITEM,

  /** A text. */
  TEXT,
}

/** A node of a pack's item layout, as the gateway's reader takes it from the pack's layouts files. */
@Serializable
data class PackItemNode(
  val kind: PackNodeKind,
  /** ROW, COLUMN, GROUP: what is in it, in order. TABS: its tabs, each a node with its [title] (a COLUMN). */
  val children: List<PackItemNode> = emptyList(),
  /** GROUP: its header's text. A tab (a child of TABS): its title. TEXT: the text. */
  val title: String? = null,
  /** GRID: its rows; each cell an index into [PackItems.items], -1: a blank cell. */
  val rows: List<List<Int>> = emptyList(),
  /** ITEM: its index into [PackItems.items]; -1: none. */
  val item: Int = -1,
  /** GRID, ITEM: a cell's size, in the pack's pixels. */
  val width: Int = 32,
  val height: Int = 32,
  /** GRID: the space on each side of each cell (a cell's pitch is its size plus twice this); it may be negative. */
  val gapX: Int = 5,
  val gapY: Int = 5,
  /** The space around the node: left, top, right, bottom, in the pack's pixels; empty: none. */
  val margin: List<Int> = emptyList(),
  /** GRID: where a row shorter than the longest lies: -1 left, 0 centred, 1 right. */
  val align: Int = 0,
  /** GRID, ITEM: where the image lies in its cell, across and down: -1 left or top, 0 centred, 1 right or bottom. */
  val imageH: Int = -1,
  val imageV: Int = -1,
)

/** An item the layouts' cells name, as the pack's items files describe it. */
@Serializable
data class PackItem(
  /** The code its cells name: what PopTracker is asked about ([PackItemState] by this code). */
  val code: String,
  /** The name of the pack's item that has the code (the first of its items files); "": none found. */
  val name: String = "",
  /**
   * That item's type in the pack (static, toggle, progressive, progressive_toggle, consumable, composite_toggle,
   * toggle_badged); "": no item of the pack's files has the code.
   */
  val type: String = "",
  /** A toggle_badged item: its base item's index in [PackItems.items]; -1: none. */
  val base: Int = -1,
  /** A staged item: its stages' names ("" where a stage has none), in order. */
  val stages: List<String> = emptyList(),
  /**
   * A progressive item: whether PopTracker's `CurrentStage` counts 0 as off and 1 on as [stages] (true), or from 0 as
   * [stages] (false).
   */
  val allowDisabled: Boolean = true,
  /** A consumable's `max_quantity`; -1: none set. */
  val max: Int = -1,
  /**
   * The overlay text (its count or badge text): where it lies in the cell (-1 left, 0 centred, 1 right), its font size
   * in the pack's pixels, and its background ("": none, else `#rgb`, `#rrggbb`, `#argb` or `#aarrggbb`).
   */
  val overlayAlign: Int = 1,
  val overlaySize: Int = 11,
  val overlayBackground: String = "",
  /**
   * The largest width and height over the item's images, in their own pixels: the aspect ratio it is drawn with; 0: no
   * image known.
   */
  val imageWidth: Int = 0,
  val imageHeight: Int = 0,
)

/** One image sheet of a pack's item images. */
@Serializable
data class PackSheet(
  /**
   * In `pack.json`: its file relative to the pack's directory (`items/0-1a2b3c4d.png`). In a slot's answer: where it is,
   * relative to the page (`api/sessions/{id}/player/{slot}/pack/items/{n}`, `n` its index in [PackItems.sheets]).
   */
  val file: String,
  /** Its media type. */
  val type: String = "image/png",
  /** The start of its SHA-256 in hex: its ETag. */
  val hash: String = "",
  /** Its size in its own pixels. */
  val width: Int = 0,
  val height: Int = 0,
)

/** One item image on a sheet, made smaller where it was larger than it is ever shown. */
@Serializable
data class PackSprite(
  /** Its sheet's index in [PackItems.sheets], and where it is on it: its top-left corner and its size, in pixels. */
  val sheet: Int,
  val x: Int,
  val y: Int,
  val width: Int,
  val height: Int,
  /**
   * The image's own size in the pack, before it was made smaller: an overlay is placed in the base image's own pixels,
   * at its own size.
   */
  val fullWidth: Int,
  val fullHeight: Int,
)

/** A pack's item grid: its two layouts, the items they name, and the items' images. */
@Serializable
data class PackItems(
  /** The pack's broadcast layout (`tracker_broadcast`); `null`: it has none with an item. */
  val compact: PackItemNode? = null,
  /** The item content of its main layout; `null`: none with an item. */
  val all: PackItemNode? = null,
  /** The items the layouts' cells name (and the base items of badged ones), by index. */
  val items: List<PackItem> = emptyList(),
  /** The sheets the item images are on, by index. */
  val sheets: List<PackSheet> = emptyList(),
  /** Each item image by its key (`packImageKey` of its path as the pack writes it, `web/PackItems.kt`). */
  val sprites: Map<String, PackSprite> = emptyMap(),
  /** What `@disabled` stands for in this pack: its mods (its `settings.json`'s `disabled_image_filter`). */
  val disabled: List<String> = listOf("grey"),
)

/** An item as PopTracker has it now (its properties as the pack's Lua reads them). */
@Serializable
data class PackItemState(
  /** PopTracker's `Icon`: the image it shows and its mods (`FILE` or `FILE:mod,mod`); "": none. */
  val icon: String = "",
  /** PopTracker's `Type` ("custom": an item made by the pack's Lua). */
  val type: String = "",
  /** Its `Active`, `CurrentStage` and `AcquiredCount` (false and 0 where PopTracker gives none). */
  val active: Boolean = false,
  val stage: Int = 0,
  val count: Int = 0,
  /** Its badge text and that text's colour (`BadgeText`, `BadgeTextColor`; "": none, the default colour). */
  val badge: String = "",
  val badgeColor: String = "",
)
