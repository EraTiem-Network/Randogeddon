package net.eratiem.randogeddon.server.session

import java.lang.invoke.MethodHandles
import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.Path
import java.nio.file.attribute.FileTime
import java.util.concurrent.ConcurrentHashMap
import kotlin.io.path.isDirectory
import kotlin.io.path.listDirectoryEntries
import kotlin.io.path.name
import net.eratiem.randogeddon.server.config.TrackerConfig
import net.eratiem.randogeddon.server.util.logger
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.PackItems
import net.eratiem.randogeddon.shared.PackMapView
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.PopTrackerReport
import net.eratiem.randogeddon.shared.PreparedPack
import net.eratiem.randogeddon.shared.SlotPackMap
import org.koin.core.annotation.Single

private val logger = logger(MethodHandles.lookup().lookupClass())

/** A pack's directory name, as the gateway makes them. */
private val PACK_ID = Regex("^[A-Za-z0-9][A-Za-z0-9._-]{0,119}$")

/** A map image's file in its pack's directory, as the gateway names them: in `maps/`, nothing more. */
private val IMAGE_FILE = Regex("^maps/[A-Za-z0-9][A-Za-z0-9._-]*$")

/** An item image sheet's file in its pack's directory, as the gateway names them: in `items/`, nothing more. */
private val SHEET_FILE = Regex("^items/[A-Za-z0-9][A-Za-z0-9._-]*$")

/** The largest `pack.json` read, the largest map image and the largest item image sheet (the gateway makes none larger). */
private const val MAX_PREPARED = 64L * 1024 * 1024
private const val MAX_IMAGE = 32L * 1024 * 1024
private const val MAX_SHEET = 16L * 1024 * 1024

/** A tracker pack as the tracker read it: its directory and its prepared file. */
class LoadedPack(val dir: Path, val pack: PreparedPack)

/** A map's image or an item image sheet: its bytes, its media type, and its hash (its ETag). */
class PackImage(val bytes: ByteArray, val type: String, val hash: String)

/**
 * What a slot has of its game: the game, and the names of all its locations (checked ones and the ones left);
 * [finished]: its session is finished (no game server runs for it any more); [locked]: the slot is still locked (its
 * key not found: the pack's own logic isn't asked for it); [items]: its last known items, as its PopTracker last
 * reported them ([lastItemsOf]; a finished session's from its archive), `null`: none known.
 */
data class SlotLocations(
  val game: String,
  val names: Set<String>,
  val finished: Boolean = false,
  val locked: Boolean = false,
  val items: PopTrackerReport? = null,
)

/**
 * The tracker packs the gateway prepared, read from its data directory (`trackerpacks/<id>/pack.json`, mounted
 * read-only): each file again only once it changed (by its modification time and size), so a slot's map costs no
 * call to the gateway. A map's image is read from its pack's directory by the name the pack's file gives it, never by a
 * name from a request.
 */
@Single
class TrackerPackFiles(config: TrackerConfig) {
  private val root: Path = config.dataDir.resolve("trackerpacks")

  private class Read(val modified: FileTime, val size: Long, val pack: PreparedPack?)

  private val read = ConcurrentHashMap<String, Read>()

  /** Every pack there is now (one whose file doesn't read is left out). */
  fun all(): List<LoadedPack> {
    val dirs = runCatching {
      if (!root.isDirectory()) emptyList()
      else root.listDirectoryEntries().filter { PACK_ID.matches(it.name) && Files.isDirectory(it, LinkOption.NOFOLLOW_LINKS) }
    }.getOrDefault(emptyList())
    read.keys.retainAll(dirs.map { it.name }.toSet())
    return dirs.mapNotNull { dir -> load(dir)?.let { LoadedPack(dir, it) } }.sortedBy { it.pack.id }
  }

  /** The pack in use for [game]; `null`: none. */
  fun inUse(game: String): LoadedPack? = all().firstOrNull { it.pack.inUse && it.pack.game == game }

  private fun load(dir: Path): PreparedPack? {
    val file = dir.resolve("pack.json")
    val attributes = runCatching {
      Files.readAttributes(file, java.nio.file.attribute.BasicFileAttributes::class.java, LinkOption.NOFOLLOW_LINKS)
    }.getOrNull()?.takeIf { it.isRegularFile && it.size() <= MAX_PREPARED } ?: return null.also { read.remove(dir.name) }
    read[dir.name]?.takeIf { it.modified == attributes.lastModifiedTime() && it.size == attributes.size() }?.let { return it.pack }
    val pack = runCatching {
      val text = Files.newInputStream(file, LinkOption.NOFOLLOW_LINKS).use { it.readNBytes(MAX_PREPARED.toInt()) }.decodeToString()
      ApiJson.decodeFromString(PreparedPack.serializer(), text).takeIf { it.id == dir.name }
    }.onFailure { logger.warn("Could not read the tracker pack {}: {}", dir.name, it.message) }.getOrNull()
    read[dir.name] = Read(attributes.lastModifiedTime(), attributes.size(), pack)
    return pack
  }

  /**
   * The image of [loaded]'s map [index]; `null`: no such map, it has none, or its file isn't a regular one in the
   * pack's `maps/` (a name that leads elsewhere, a link, one too large).
   */
  fun image(loaded: LoadedPack, index: Int): PackImage? {
    val map = loaded.pack.maps.getOrNull(index) ?: return null
    val name = map.image?.takeIf { IMAGE_FILE.matches(it) } ?: return null
    return file(loaded, name, "maps", MAX_IMAGE)?.let { PackImage(it, map.type ?: "application/octet-stream", map.hash ?: name) }
  }

  /**
   * [loaded]'s item image sheet [index] ([PackItems.sheets]); `null`: no such sheet, the pack has no item layouts, or
   * its file isn't a regular one in the pack's `items/` (a name that leads elsewhere, a link, one too large).
   */
  fun sheet(loaded: LoadedPack, index: Int): PackImage? {
    val sheet = loaded.pack.items?.sheets?.getOrNull(index) ?: return null
    val name = sheet.file.takeIf { SHEET_FILE.matches(it) } ?: return null
    return file(loaded, name, "items", MAX_SHEET)?.let { PackImage(it, sheet.type, sheet.hash.ifEmpty { name }) }
  }

  /** The bytes of [name] in [loaded]'s directory, only a regular file (no link) in its [dir] and of [max] bytes at most. */
  private fun file(loaded: LoadedPack, name: String, dir: String, max: Long): ByteArray? {
    val root = loaded.dir.normalize()
    val file = root.resolve(name).normalize()
    if (!file.startsWith(root.resolve(dir))) return null
    return runCatching {
      if (!Files.isRegularFile(file, LinkOption.NOFOLLOW_LINKS)) return null
      val bytes = Files.newInputStream(file, LinkOption.NOFOLLOW_LINKS).use { it.readNBytes((max + 1).toInt()) }
      bytes.takeIf { it.size <= max }
    }.getOrNull()
  }
}

/**
 * [pack]'s map for a slot that has the locations [names]: each place with only the checks among them (a place left
 * without one isn't there), each map's image at [imageOf] its index, and the slot's locations no place stands for; with
 * the pack's item layouts as its file has them ([PreparedPack.items], `null`: none), each image sheet at [sheetOf] its
 * index.
 */
fun slotPackMap(pack: PreparedPack, names: Set<String>, sheetOf: (Int) -> String, imageOf: (Int) -> String): SlotPackMap {
  val placed = mutableSetOf<String>()
  val maps = pack.maps.mapIndexed { i, map ->
    val places = map.places.mapNotNull { place ->
      place.checks.filter { it in names }.takeIf { it.isNotEmpty() }?.let { place.copy(checks = it) }
    }
    places.forEach { placed += it.checks }
    val image = map.image != null
    PackMapView(
      map.name, imageOf(i).takeIf { image }, map.width.takeIf { image }, map.height.takeIf { image }, map.size, map.border, places,
    )
  }
  val items = pack.items?.let { items -> items.copy(sheets = items.sheets.mapIndexed { i, sheet -> sheet.copy(file = sheetOf(i)) }) }
  return SlotPackMap(pack.name, pack.version, maps, names.filter { it !in placed }.sorted(), items = items)
}

/**
 * The locations of a slot by its details (an archive's): the ones left, and the checked ones by the items they held
 * (each checked location's item went to some slot, itself too, and is kept with the location's name). A checked
 * location whose item no slot's list holds (none is known) would be missing: then it is neither on the map nor listed.
 */
fun slotLocationsOf(detail: PlayerDetail): SlotLocations {
  val checked = detail.sentItems.map { it.location }.toSet()
  return SlotLocations(detail.game, detail.missing.toSet() + checked)
}
