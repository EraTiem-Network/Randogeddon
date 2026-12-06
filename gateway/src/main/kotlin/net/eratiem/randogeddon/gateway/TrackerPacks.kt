package net.eratiem.randogeddon.gateway

import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.Path
import java.nio.file.attribute.BasicFileAttributes
import java.nio.file.attribute.FileTime
import java.security.MessageDigest
import java.util.Base64
import java.util.concurrent.ConcurrentHashMap
import kotlin.coroutines.cancellation.CancellationException
import kotlin.io.path.createDirectories
import kotlin.io.path.deleteRecursively
import kotlin.io.path.isDirectory
import kotlin.io.path.isRegularFile
import kotlin.io.path.listDirectoryEntries
import kotlin.io.path.name
import kotlin.io.path.readText
import kotlin.io.path.writeText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.PackSheet
import net.eratiem.randogeddon.shared.PreparedMap
import net.eratiem.randogeddon.shared.PreparedPack
import net.eratiem.randogeddon.shared.TrackerPackInfo
import net.eratiem.randogeddon.shared.TrackerPackList
import net.eratiem.randogeddon.shared.TrackerPackResult
import net.eratiem.randogeddon.shared.TrackerPackSetting
import net.eratiem.randogeddon.shared.TrackerPackUpload
import net.eratiem.randogeddon.shared.TrackerPackVariant
import net.eratiem.randogeddon.shared.web.packItemCellCount
import org.slf4j.LoggerFactory

private val logger = LoggerFactory.getLogger("net.eratiem.randogeddon.gateway.TrackerPacks")

/** A pack's directory name: what [packId] makes, and nothing a path could do more with. */
private val PACK_ID = Regex("^[A-Za-z0-9][A-Za-z0-9._-]{0,119}$")
private val UNSAFE = Regex("[^A-Za-z0-9._-]+")

/** The largest `pack.json` read (the places of a big pack's maps with their checks: some MB). */
private const val MAX_PREPARED = 64L * 1024 * 1024

/** The pack in use for a game, as PopTracker runs it: its ID, its variant, and which preparation of it ([stamp]). */
data class PackInUse(val id: String, val variant: String, val stamp: String)

/** The file in a run copy that says which preparation of its pack it is of ([PackInUse.stamp], [PACK_READER]). */
private const val COPY_STAMP = ".randogeddon-stamp"

/** The games a tracker pack can be for: those of [release], the newest (new sessions are made with it). */
data class PackGames(val release: String?, val games: List<String>, val problem: String? = null)

/**
 * The tracker packs (PopTracker packs, uploaded in the admin panel): each in a directory of its own under [dir]
 * (`trackerpacks/<id>/`), with its zip as uploaded (`pack.zip`), the map images of its variant in use (`maps/`, under
 * names of our own), the sheets of its item images (`items/`, made by [sprites]) and what the tracker reads
 * (`pack.json`, a [PreparedPack]): its maps with their places and each place's checks as Archipelago's location names,
 * matched with its game's locations ([locations], name to ID), and its item grid ([readItems]). Written
 * when a pack is uploaded, and again when its game or variant changes or an older reader prepared it ([refresh]); each
 * file beside its place first and moved there then, so the tracker reads the one before or this one. One change at a
 * time; at most one pack in use per game.
 */
class TrackerPacks(
  private val dir: Path,
  private val games: suspend () -> PackGames,
  private val locations: suspend (game: String) -> Map<String, Long>,
  private val clock: () -> Long = System::currentTimeMillis,
  /** Makes the sheets of a pack's item images ([PackSprites.bake]); without it a pack's item grid has no pictures. */
  private val sprites: SpriteBaker = NO_SPRITES,
) {
  private val mutex = Mutex()

  private fun folder() = SharedFolder(dir.createDirectories())

  /** What a pack's `pack.json` says of its use, as it was at [modified] and [size]: read again only once it changed. */
  private class Use(val modified: FileTime, val size: Long, val game: String?, val inUse: Boolean, val variant: String)

  private val uses = ConcurrentHashMap<String, Use>()

  /** One run copy written at a time. */
  private val copying = Mutex()

  /**
   * The pack in use for [game] (by the packs' `pack.json`, each read again only once it changed: the slot's map is
   * asked for every few seconds); `null`: none.
   */
  internal suspend fun inUse(game: String): PackInUse? = withContext(Dispatchers.IO) {
    if (!dir.isDirectory()) return@withContext null
    val ids = dir.listDirectoryEntries().filter { PACK_ID.matches(it.name) && Files.isDirectory(it, LinkOption.NOFOLLOW_LINKS) }.map { it.name }.sorted()
    uses.keys.retainAll(ids.toSet())
    for (id in ids) {
      val file = dir.resolve(id).resolve("pack.json")
      val attributes = runCatching { Files.readAttributes(file, BasicFileAttributes::class.java, LinkOption.NOFOLLOW_LINKS) }.getOrNull()
        ?.takeIf { it.isRegularFile } ?: continue
      val use = uses[id]?.takeIf { it.modified == attributes.lastModifiedTime() && it.size == attributes.size() }
        ?: read(id)?.let { Use(attributes.lastModifiedTime(), attributes.size(), it.game, it.inUse, it.variant) }?.also { uses[id] = it }
        ?: continue
      if (use.inUse && use.game == game) return@withContext PackInUse(id, use.variant, "${use.modified.toMillis()}-${use.size}")
    }
    null
  }

  /**
   * The copy PopTracker runs [pack] on ([runCopy]), in [copies]: one per pack, variant, [PACK_READER] and [RUN_COPY],
   * written once and used again while the pack's preparation is the same ([PackInUse.stamp]), written anew once it was
   * prepared again, or an earlier [RUN_COPY] wrote it. The copies of the pack's other variants, preparations and
   * revisions go then. Readable by Archipelago's user, who runs it.
   */
  internal suspend fun runCopy(pack: PackInUse, copies: Path): Path = copying.withLock {
    withContext(Dispatchers.IO) {
      // `~` is in no pack's ID: the copies of one pack are known by their start
      val dest = copies.createDirectories().resolve("${pack.id}~${pack.variant.replace(UNSAFE, "_")}~r$PACK_READER~c$RUN_COPY")
      val stamp = dest.resolve(COPY_STAMP)
      if (stamp.isRegularFile() && runCatching { stamp.readText() }.getOrNull() == pack.stamp) return@withContext dest
      val bytes = folder().read("${pack.id}/pack.zip", MAX_PACK_BYTES)
      val contents = readPack(bytes)
      // The codes its item grid's cells name: PopTracker is asked how each looks
      val items = read(pack.id)?.items?.items.orEmpty().map { it.code }
      runCopy(bytes, contents.root, pack.variant, contents.layout(pack.variant, null).sections, dest, items = items)
      stamp.writeText(pack.stamp)
      processUser?.let { user -> Files.walk(dest).use { paths -> paths.forEach { user.readable(it) } } }
      copies.listDirectoryEntries().filter { it.name.startsWith("${pack.id}~") && it.name != dest.name }.forEach {
        @OptIn(kotlin.io.path.ExperimentalPathApi::class)
        runCatching { it.deleteRecursively() }
      }
      logger.info("Tracker pack {}: PopTracker's copy of variant {} written", pack.id, pack.variant.ifEmpty { "-" })
      dest
    }
  }

  private suspend fun installed(): PackGames = runCatching { games() }.getOrElse { PackGames(null, emptyList(), it.message) }

  /** The packs; the ones an older reader prepared are prepared again first ([refresh]). */
  suspend fun list(): TrackerPackList = mutex.withLock {
    val installed = installed()
    refresh(installed)
    list(installed)
  }

  /**
   * Prepares again each pack an older reader prepared (its [PreparedPack.reader] below [PACK_READER]) from its zip,
   * with its assignment as it is (its game, variant and use): at the gateway's start and each time the packs are
   * listed. Its new file is written only where its checks could be matched (its game's locations read; or there is no
   * game to match with): else, as on any other failure, it keeps the one it has and is tried again the next time. The
   * number prepared again.
   */
  suspend fun refresh(): Int = mutex.withLock { refresh(null) }

  /** [refresh] with the games listed already ([known]); the games are only listed where a pack is to be prepared. */
  private suspend fun refresh(known: PackGames?): Int {
    val stale = withContext(Dispatchers.IO) { packs() }.filter { it.reader < PACK_READER }
    if (stale.isEmpty()) return 0
    val installed = known ?: installed()
    if (installed.games.isEmpty()) {
      // Without the games nothing is matched (nor suggested): kept as they are until they are listed
      logger.warn("{} tracker packs not prepared again yet, kept as they are: the games aren't listed ({})", stale.size, installed.problem ?: "none")
      return 0
    }
    var done = 0
    for (pack in stale) {
      try {
        val bytes = withContext(Dispatchers.IO) { folder().read("${pack.id}/pack.zip", MAX_PACK_BYTES) }
        val contents = withContext(Dispatchers.IO) { readPack(bytes) }
        val prepared = prepare(pack.id, contents, pack.game, pack.variant, pack.inUse, pack.uploadedAt, installed, strict = true)
        done++
        logger.info(
          "Tracker pack {} prepared again (reader {} to {}): {} maps, {} of {} locations placed",
          pack.id, pack.reader, PACK_READER, prepared.maps.size, prepared.placed, prepared.locations ?: "-",
        )
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        logger.warn("Tracker pack {} not prepared again yet, kept as it is (tried again when the packs are listed): {}", pack.id, e.message)
      }
    }
    return done
  }

  private suspend fun list(installed: PackGames): TrackerPackList = TrackerPackList(
    withContext(Dispatchers.IO) { packs() }.map { info(it, installed.games) }, installed.games, installed.release, installed.problem,
  )

  /** Every prepared pack, by name (and ID); a directory without a `pack.json` that reads is left out. */
  internal fun packs(): List<PreparedPack> {
    if (!dir.isDirectory()) return emptyList()
    return dir.listDirectoryEntries()
      .filter { PACK_ID.matches(it.name) && Files.isDirectory(it, LinkOption.NOFOLLOW_LINKS) }
      .mapNotNull { read(it.name) }
      .sortedWith(compareBy({ it.name.lowercase() }, { it.id }))
  }

  /** Pack [id]'s `pack.json`; `null`: there is none (or it doesn't read). */
  private fun read(id: String): PreparedPack? = runCatching {
    ApiJson.decodeFromString(PreparedPack.serializer(), folder().readText("$id/pack.json", MAX_PREPARED))
  }.getOrNull()

  private fun write(pack: PreparedPack) = folder().writeText("${pack.id}/pack.json", ApiJson.encodeToString(PreparedPack.serializer(), pack))

  /**
   * Takes an uploaded pack: checked and read ([readPack]), kept and prepared, not in use. Its game is suggested by its
   * `game_name` (and its checks counted with that game) until the Administrator sets one. One of the same ID is only
   * replaced with [TrackerPackUpload.replace] (its game and variant stay, it is out of use until switched on again).
   */
  suspend fun upload(upload: TrackerPackUpload): TrackerPackResult = mutex.withLock {
    val file = upload.fileName.substringAfterLast('/').substringAfterLast('\\').take(120)
    try {
      val bytes = runCatching { Base64.getDecoder().decode(upload.base64) }.getOrElse { throw TrackerPackProblem("not base64") }
      if (bytes.size > MAX_PACK_BYTES) throw TrackerPackProblem("it is larger than ${MAX_PACK_BYTES / 1024 / 1024} MB")
      val contents = withContext(Dispatchers.IO) { readPack(bytes) }
      val id = packId(contents.manifest)
      val installed = installed()
      val before = withContext(Dispatchers.IO) { read(id) }
      if (before != null && !upload.replace) return@withLock TrackerPackResult(file, conflict = info(before, installed.games))
      val prepared = try {
        withContext(Dispatchers.IO) {
          folder().folder(id)
          folder().write("$id/pack.zip", bytes)
        }
        prepare(id, contents, before?.game?.takeIf { it in installed.games }, before?.variant, inUse = false, clock(), installed)
      } catch (e: Exception) {
        // A new pack half written goes; one replaced keeps what was there
        if (before == null) runCatching { folder().delete(id) }
        throw e
      }
      logger.info("Tracker pack {} ({}) {}", id, file, if (before == null) "added" else "replaced")
      TrackerPackResult(file, pack = info(prepared, installed.games))
    } catch (e: TrackerPackProblem) {
      TrackerPackResult(file, error = e.message)
    }
  }

  /**
   * Sets pack [id]'s game, variant and use: prepared again where its variant or the game its checks are matched with
   * changes (or they weren't matched yet), else only its game and use written. In use, it takes every other pack of its
   * game out of use.
   */
  suspend fun set(id: String, setting: TrackerPackSetting): TrackerPackList = mutex.withLock {
    val pack = withContext(Dispatchers.IO) { requirePack(id) }
    val installed = installed()
    setting.game?.let { if (it !in installed.games) throw TrackerPackProblem("$it is no game of Archipelago ${installed.release ?: ""}".trim()) }
    setting.variant?.let { v -> if (pack.variants.none { it.key == v }) throw TrackerPackProblem("The pack has no variant $v") }
    if (setting.inUse && setting.game == null) throw TrackerPackProblem("A pack is used for a game: choose its game first")
    val variant = setting.variant ?: pack.variant
    val matchWith = setting.game ?: suggestion(pack.gameName, installed.games)
    // The suggested game confirmed (or the use switched) needs nothing matched again; an older reader's pack does
    val again = variant != pack.variant || matchWith != pack.matchedWith || (matchWith != null && pack.locations == null) ||
      pack.reader < PACK_READER
    val updated = if (again) {
      val bytes = withContext(Dispatchers.IO) { folder().read("$id/pack.zip", MAX_PACK_BYTES) }
      prepare(id, withContext(Dispatchers.IO) { readPack(bytes) }, setting.game, variant, setting.inUse, pack.uploadedAt, installed)
    } else {
      pack.copy(game = setting.game, inUse = setting.inUse).also { withContext(Dispatchers.IO) { write(it) } }
    }
    if (updated.inUse) {
      withContext(Dispatchers.IO) {
        packs().filter { it.id != id && it.inUse && it.game == updated.game }.forEach {
          write(it.copy(inUse = false))
          logger.info("Tracker pack {} out of use: {} is in use for {} now", it.id, id, updated.game)
        }
      }
    }
    logger.info("Tracker pack {}: game {}, variant {}, {}", id, updated.game ?: "none", updated.variant.ifEmpty { "-" }, if (updated.inUse) "in use" else "not in use")
    list(installed)
  }

  /** Deletes pack [id] with its directory. */
  suspend fun delete(id: String): TrackerPackList = mutex.withLock {
    withContext(Dispatchers.IO) {
      requirePack(id)
      folder().delete(id)
    }
    logger.info("Tracker pack {} deleted", id)
    list(installed())
  }

  private fun requirePack(id: String): PreparedPack {
    if (!PACK_ID.matches(id)) throw TrackerPackProblem("Not a tracker pack's ID: ${printable(id)}")
    return read(id) ?: throw TrackerPackProblem("There is no tracker pack $id")
  }

  /**
   * Prepares pack [id] from [contents] for [game] (`null`: matched with the suggested one, if any) and [variant]
   * (`null`, or one it doesn't have: the first with maps): its maps' images written (only the ones a map names, of a
   * kind taken and not too large; one that is there already under its name is the same), its item grid with the sheets
   * of its item images (none where they can't be made: a note says why), then its `pack.json`, then the images and
   * sheets it no longer names deleted. Where the game's locations can't be read, its checks aren't matched (a note
   * says why); with [strict] nothing is written then, a [TrackerPackProblem] says why.
   */
  private suspend fun prepare(
    id: String, contents: PackContents, game: String?, variant: String?, inUse: Boolean, uploadedAt: Long, installed: PackGames,
    strict: Boolean = false,
  ): PreparedPack {
    val variants = withContext(Dispatchers.IO) {
      contents.variants.map { TrackerPackVariant(it.key, it.name, it.flags, contents.mapsOf(it.key).size) }
    }
    val chosen = variant?.takeIf { v -> variants.any { it.key == v } } ?: (variants.firstOrNull { it.maps > 0 } ?: variants.first()).key
    val matchWith = game ?: suggestion(contents.manifest.gameName, installed.games)
    val notes = mutableListOf<String>()
    val table = matchWith?.let { g ->
      // A game the newest release doesn't have (or none listed): no Python run that can't but fail
      if (strict && g !in installed.games) throw TrackerPackProblem("$g isn't among the games of Archipelago ${installed.release ?: "(none listed)"}")
      runCatching { locations(g) }.getOrElse {
        if (strict) throw TrackerPackProblem("the locations of $g couldn't be read: ${it.message}")
        notes += "The locations of $g couldn't be read: ${it.message}"
        null
      }
    }
    val pack = withContext(Dispatchers.IO) {
      val layout = contents.layout(chosen, table)
      val wanted = layout.maps.mapNotNull { it.image }.toSet()
      val images = contents.read(wanted, MAX_PACK_IMAGE)
      val folder = folder()
      folder.folder("$id/maps")
      val maps = layout.maps.mapIndexed { i, map ->
        val path = map.image
        val bytes = path?.let { images[it] }
        val info = bytes?.let(::imageInfo)
        val written = when {
          path == null -> null
          !images.containsKey(path) -> null.also { notes += "Map ${map.name}: its image $path can't be read" }
          bytes == null -> null.also { notes += "Map ${map.name}: its image $path is larger than ${MAX_PACK_IMAGE / 1024 / 1024} MB" }
          info == null -> null.also { notes += "Map ${map.name}: its image $path is no PNG, JPEG, WebP or GIF" }
          info.width.toLong() * info.height > MAX_MAP_PIXELS ->
            null.also { notes += "Map ${map.name}: its image is ${info.width} × ${info.height}, more than 25 megapixels" }
          else -> {
            val hash = sha256(bytes).take(16)
            val name = "maps/$i-$hash.${info.ending}"
            if (folder.file("$id/$name") == null) folder.write("$id/$name", bytes)
            name to hash
          }
        }
        PreparedMap(
          map.name, written?.first, info?.type?.takeIf { written != null }, written?.second,
          info?.width?.takeIf { written != null }, info?.height?.takeIf { written != null }, map.size, map.border, map.places,
        )
      }
      // Its item grid, the images on sheets (one that is there already under its name is the same)
      val grid = contents.readItems(chosen)
      val items = grid.items?.let { found ->
        val baked = if (grid.images.isEmpty()) SpriteSheets() else try {
          sprites(contents.bytes, grid.images)
        } catch (e: CancellationException) {
          throw e
        } catch (e: Exception) {
          logger.warn("Tracker pack {}: its item images aren't on sheets: {}", id, e.message)
          notes += "Its item images couldn't be put on sheets (${e.message}): its item grid shows them without pictures"
          SpriteSheets()
        }
        notes += baked.notes
        if (baked.sheets.isNotEmpty()) folder.folder("$id/items")
        val sheets = baked.sheets.mapIndexed { n, sheet ->
          val hash = sha256(sheet.bytes).take(16)
          val name = "items/$n-$hash.png"
          if (folder.file("$id/$name") == null) folder.write("$id/$name", sheet.bytes)
          PackSheet(name, "image/png", hash, sheet.width, sheet.height)
        }
        found.copy(sheets = sheets, sprites = baked.sprites)
      }
      val manifest = contents.manifest
      val prepared = PreparedPack(
        id, manifest.name, manifest.gameName, manifest.uid, manifest.version, variants, game, chosen, inUse, matchWith, maps,
        layout.locations, layout.placed, layout.unmatched, cut((layout.notes + grid.notes + notes).distinct()),
        contents.bytes.size.toLong(), uploadedAt, PACK_READER, layout.tabs, layout.checkSections, items = items,
      )
      write(prepared)
      val kept = maps.mapNotNull { it.image?.removePrefix("maps/") }.toSet()
      folder.files("$id/maps").keys.filter { it !in kept }.forEach { folder.delete("$id/maps/$it") }
      val keptSheets = items?.sheets.orEmpty().map { it.file.removePrefix("items/") }.toSet()
      folder.files("$id/items").keys.filter { it !in keptSheets }.forEach { folder.delete("$id/items/$it") }
      prepared
    }
    return pack
  }
}

/** The installed game named as a pack's `game_name` says: exactly, else ignoring case; `null`: none. */
internal fun suggestion(gameName: String?, games: List<String>): String? {
  val wanted = gameName?.trim()?.ifEmpty { null } ?: return null
  return games.firstOrNull { it == wanted } ?: games.firstOrNull { it.equals(wanted, ignoreCase = true) }
}

/** A pack's directory name: its `package_uid` (else its name) and its version, only `A-Z a-z 0-9 . _ -`. */
internal fun packId(manifest: PackManifest): String {
  fun safe(text: String) = text.replace(UNSAFE, "_").trim('.', '_', '-')
  val base = safe(manifest.uid ?: manifest.name).take(80).ifEmpty { "pack" }
  val version = manifest.version?.let(::safe)?.take(30)?.ifEmpty { null }
  return listOfNotNull(base, version).joinToString("-")
}

private fun info(pack: PreparedPack, games: List<String>) = TrackerPackInfo(
  pack.id, pack.name, pack.gameName, pack.version, pack.variants, pack.game, pack.variant, pack.inUse,
  suggestion(pack.gameName, games), pack.matchedWith, pack.maps.size, pack.maps.count { it.image != null },
  pack.locations, pack.placed, pack.unmatched, pack.notes, pack.size, pack.uploadedAt,
  itemsCompact = packItemCellCount(pack.items?.compact), itemsAll = packItemCellCount(pack.items?.all),
)

private fun sha256(bytes: ByteArray): String =
  MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }
