package net.eratiem.randogeddon.shared

import kotlinx.serialization.Serializable

// A tracker pack is a PopTracker pack (a zip) an Administrator uploaded for a game: its maps and where its locations
// are on them, read as data. Its own logic (its access rules, its Lua) is never run by Randogeddon itself: only
// PopTracker runs it, as a program of its own in the gateway (PackLogic.kt). The gateway keeps each pack under
// `trackerpacks/<id>/` of its data directory (the zip, the map images of the variant in use, the sheets of its item
// images, and `pack.json`: a [PreparedPack]); the tracker reads those files to hand a slot its map and its item grid
// (PackItems.kt).

/** One place on a pack's map: a square that stands for one of the pack's locations, with that location's checks. */
@Serializable
data class PackPlace(
  /** The pack's name of the location (its own, without the locations above it). */
  val name: String,
  /** The names of the locations above it in the pack, joined with `/` (`Overworld/Village`); empty: none. */
  val area: String = "",
  /** The square's centre, in the map image's own pixels (0, 0: its top-left corner). */
  val x: Int,
  val y: Int,
  /** The square's edge, in the map image's own pixels. */
  val size: Int,
  /** The Archipelago locations (their names) this place stands for, in the pack's order of its sections. */
  val checks: List<String>,
)

/**
 * `GET /api/sessions/{id}/player/{slot}/pack`: the map of the tracker pack in use for the slot's game; 404 when its game
 * has none in use. Its places only with the checks the slot really has (a place left without one isn't there). Since
 * 0.24.11 also the pack's item grid ([items]), its sheets at `api/sessions/{id}/player/{slot}/pack/items/{n}`.
 */
@Serializable
data class SlotPackMap(
  /** The pack's name and version, as its `manifest.json` says. */
  val pack: String,
  val version: String? = null,
  /** The pack's maps, in its order. */
  val maps: List<PackMapView> = emptyList(),
  /** The slot's locations (checked ones too) no place on any map stands for, sorted: "not on this map". */
  val unplaced: List<String> = emptyList(),
  /**
   * The pack's item grid ([PreparedPack.items]), each of its sheets' [PackSheet.file] the image's path relative to the
   * page (`api/sessions/{id}/player/{slot}/pack/items/{n}`, `n` its index); `null`: the pack has none (no item layout,
   * or prepared by a reader before 5). How each item looks now comes with the pack's logic ([PackLogic.items]).
   */
  val items: PackItems? = null,
)

/** One map of a [SlotPackMap]. */
@Serializable
data class PackMapView(
  /** The pack's name of the map. */
  val name: String,
  /**
   * Where its image is, relative to the page (`api/sessions/{id}/player/{slot}/pack/maps/{n}`, `n` its index in
   * [SlotPackMap.maps]); `null`: it has none (missing in the pack, of a kind not taken, or too large), and
   * [width] and [height] are `null` too.
   */
  val image: String? = null,
  /** The image's size in its own pixels: the space of the places' [PackPlace.x] and [PackPlace.y]. */
  val width: Int? = null,
  val height: Int? = null,
  /** The squares' edge where a place doesn't give its own (the map's `location_size`), in the image's pixels. */
  val size: Int,
  /** The map's `location_border_thickness`: how far a square's border reaches out of it on each side, in pixels. */
  val border: Int = 0,
  val places: List<PackPlace> = emptyList(),
)

/** A variant of a tracker pack (its `manifest.json`'s `variants`; one without its key `""` when it has none). */
@Serializable
data class TrackerPackVariant(
  /** Its key in the manifest, which is also its folder in the pack; `""`: the pack's root (it names no variants). */
  val key: String,
  /** Its `display_name` (its key where it has none). */
  val name: String,
  val flags: List<String> = emptyList(),
  /** How many maps it has. */
  val maps: Int = 0,
)

/** A map of a [PreparedPack]: as [PackMapView], with its image file in the pack's directory. */
@Serializable
data class PreparedMap(
  val name: String,
  /** Its image's file, relative to the pack's directory (`maps/0-1a2b3c4d.png`); `null`: none. */
  val image: String? = null,
  /** The image's media type (`image/png`), told by its first bytes. */
  val type: String? = null,
  /** The start of the image's SHA-256 in hex: its version, for a browser's cache. */
  val hash: String? = null,
  val width: Int? = null,
  val height: Int? = null,
  val size: Int,
  val border: Int = 0,
  val places: List<PackPlace> = emptyList(),
)

/**
 * A tracker pack as the gateway prepared it (`trackerpacks/<id>/pack.json`): what its manifest says, its assignment
 * (the game, the variant, whether it is in use), the maps of that variant with their places and checks, the counts,
 * what wasn't taken, which of its tabs shows which maps, and its item grid.
 */
@Serializable
data class PreparedPack(
  /** Its directory's name, from the pack's `package_uid` (or name) and version. */
  val id: String,
  /** From its `manifest.json`: `name`, `game_name`, `package_uid`, `package_version`. */
  val name: String,
  val gameName: String? = null,
  val uid: String? = null,
  val version: String? = null,
  val variants: List<TrackerPackVariant> = emptyList(),
  /** The game it is for, once an Administrator set it; `null`: not yet. */
  val game: String? = null,
  /** The variant prepared (its key). */
  val variant: String = "",
  /** Its maps are shown for [game]'s slots (one pack per game at most). */
  val inUse: Boolean = false,
  /** The game its checks were matched with: [game], or before that is set the suggested one; `null`: none. */
  val matchedWith: String? = null,
  val maps: List<PreparedMap> = emptyList(),
  /** How many locations [matchedWith] has in Archipelago; `null`: not known (no game, or they couldn't be read). */
  val locations: Int? = null,
  /** How many of them a place stands for. */
  val placed: Int = 0,
  /** How many of the pack's sections (checks) no Archipelago location was found for. */
  val unmatched: Int = 0,
  /** What wasn't taken, and why (a file that doesn't parse, an image too large, a line of its ID table). */
  val notes: List<String> = emptyList(),
  /** The zip's size, and when it was uploaded (epoch ms). */
  val size: Long = 0,
  val uploadedAt: Long = 0,
  /**
   * The version of the gateway's pack reader that prepared it (0: one before it was written down); a pack prepared by
   * an older one is prepared again by itself.
   */
  val reader: Int = 0,
  /**
   * The tabs of the pack's layouts that show some of [maps], each title once in the layouts' order: what the pack's
   * Lua names when it switches the tab shown (`Tracker:UiHint("ActivateTab", title)`). Empty: none known (no layouts,
   * none with a map, or a reader before 3).
   */
  val tabs: List<PackTab> = emptyList(),
  /**
   * Each Archipelago location (by name) a section stands for, with that section's code as PopTracker names it
   * (`@Location path/Section`): what the pack's own logic says of it is that section's state ([PopTrackerReport]). A
   * section with `ref` stands for the section it names; a location the ID table names several sections for has the
   * first. Empty: none matched, or a reader before 4.
   */
  val checkSections: Map<String, String> = emptyMap(),
  /**
   * The pack's item grid: its broadcast layout and the item content of its main layout, the items their cells name,
   * the sheets of their images (files in the pack's directory) and what `@disabled` stands for. `null`: a reader before
   * 5, or no layout of the pack has an item.
   */
  val items: PackItems? = null,
)

/**
 * A tab of a [PreparedPack]'s layouts (a `tabbed` node's tab) and the maps shown below it, at any depth (nested tabs'
 * too). Only a tab whose maps are named is one: one without a map, or with a map view of every map, isn't listed.
 */
@Serializable
data class PackTab(
  /** Its title, as the pack writes it (and names it in `ActivateTab`). */
  val title: String,
  /** The maps it shows, each once: their [PreparedMap.name], in the order its layout names them. */
  val maps: List<String> = emptyList(),
)

/** A tracker pack in the admin panel's list (`GET /api/admin/trackerpacks`). */
@Serializable
data class TrackerPackInfo(
  val id: String,
  /** As [PreparedPack]. */
  val name: String,
  val gameName: String? = null,
  val version: String? = null,
  val variants: List<TrackerPackVariant> = emptyList(),
  val game: String? = null,
  val variant: String = "",
  val inUse: Boolean = false,
  /** The installed game named like its `game_name` (exactly, else ignoring case); `null`: none. */
  val suggestion: String? = null,
  val matchedWith: String? = null,
  /** How many maps the prepared variant has, and how many of them have an image. */
  val maps: Int = 0,
  val images: Int = 0,
  val locations: Int? = null,
  val placed: Int = 0,
  val unmatched: Int = 0,
  val notes: List<String> = emptyList(),
  val size: Long = 0,
  val uploadedAt: Long = 0,
  /**
   * How many item cells (not blank) its item grid's layouts have: the broadcast layout ([PackItems.compact]) and the
   * main one's item content ([PackItems.all]); 0: none (or a reader before 5).
   */
  val itemsCompact: Int = 0,
  val itemsAll: Int = 0,
)

/** `GET /api/admin/trackerpacks`: the packs, and the games they can be for (of [release], the newest). */
@Serializable
data class TrackerPackList(
  val packs: List<TrackerPackInfo> = emptyList(),
  val games: List<String> = emptyList(),
  val release: String? = null,
  /** The games couldn't be listed (why). */
  val problem: String? = null,
)

/**
 * `POST /api/admin/trackerpacks`: a tracker pack (a zip, base64). [replace]: one of the same ID (the same pack and
 * version) goes; without it, the answer names that one and nothing changes.
 */
@Serializable
data class TrackerPackUpload(val fileName: String, val base64: String, val replace: Boolean = false)

/** What an upload did: the pack taken, or why not; or with [conflict] that one of its ID is there (not replaced). */
@Serializable
data class TrackerPackResult(
  val file: String,
  val pack: TrackerPackInfo? = null,
  val error: String? = null,
  val conflict: TrackerPackInfo? = null,
)

/**
 * `PUT /api/admin/trackerpacks/{id}`: the pack's game (`null`: none yet), its variant (`null`: the first with maps)
 * and whether it is in use (only with a game; it takes another pack of that game out of use). Answered by
 * [TrackerPackList].
 */
@Serializable
data class TrackerPackSetting(val game: String? = null, val variant: String? = null, val inUse: Boolean = false)
