package net.eratiem.randogeddon.gateway

import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.Path
import java.security.MessageDigest
import java.util.Base64
import kotlin.io.path.createDirectories
import kotlin.io.path.isDirectory
import kotlin.io.path.listDirectoryEntries
import kotlin.io.path.name
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.PreparedMap
import net.eratiem.randogeddon.shared.PreparedPack
import net.eratiem.randogeddon.shared.TrackerPackInfo
import net.eratiem.randogeddon.shared.TrackerPackList
import net.eratiem.randogeddon.shared.TrackerPackResult
import net.eratiem.randogeddon.shared.TrackerPackSetting
import net.eratiem.randogeddon.shared.TrackerPackUpload
import net.eratiem.randogeddon.shared.TrackerPackVariant
import org.slf4j.LoggerFactory

private val logger = LoggerFactory.getLogger("net.eratiem.randogeddon.gateway.TrackerPacks")

/** A pack's directory name: what [packId] makes, and nothing a path could do more with. */
private val PACK_ID = Regex("^[A-Za-z0-9][A-Za-z0-9._-]{0,119}$")
private val UNSAFE = Regex("[^A-Za-z0-9._-]+")

/** The largest `pack.json` read (the places of a big pack's maps with their checks: some MB). */
private const val MAX_PREPARED = 64L * 1024 * 1024

/** The games a tracker pack can be for: those of [release], the newest (new sessions are made with it). */
data class PackGames(val release: String?, val games: List<String>, val problem: String? = null)

/**
 * The tracker packs (PopTracker packs, uploaded in the admin panel): each in a directory of its own under [dir]
 * (`trackerpacks/<id>/`), with its zip as uploaded (`pack.zip`), the map images of its variant in use (`maps/`, under
 * names of our own) and what the tracker reads (`pack.json`, a [PreparedPack]): its maps with their places and each
 * place's checks as Archipelago's location names, matched with its game's locations ([locations], name to ID). Written
 * when a pack is uploaded, and again when its game or variant changes; each file beside its place first and moved there
 * then, so the tracker reads the one before or this one. One change at a time; at most one pack in use per game.
 */
class TrackerPacks(
  private val dir: Path,
  private val games: suspend () -> PackGames,
  private val locations: suspend (game: String) -> Map<String, Long>,
  private val clock: () -> Long = System::currentTimeMillis,
) {
  private val mutex = Mutex()

  private fun folder() = SharedFolder(dir.createDirectories())

  private suspend fun installed(): PackGames = runCatching { games() }.getOrElse { PackGames(null, emptyList(), it.message) }

  suspend fun list(): TrackerPackList = list(installed())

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
    // The suggested game confirmed (or the use switched) needs nothing matched again
    val again = variant != pack.variant || matchWith != pack.matchedWith || (matchWith != null && pack.locations == null)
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
   * kind taken and not too large; one that is there already under its name is the same), then its `pack.json`, then
   * the images it no longer names deleted.
   */
  private suspend fun prepare(
    id: String, contents: PackContents, game: String?, variant: String?, inUse: Boolean, uploadedAt: Long, installed: PackGames,
  ): PreparedPack {
    val variants = withContext(Dispatchers.IO) {
      contents.variants.map { TrackerPackVariant(it.key, it.name, it.flags, contents.mapsOf(it.key).size) }
    }
    val chosen = variant?.takeIf { v -> variants.any { it.key == v } } ?: (variants.firstOrNull { it.maps > 0 } ?: variants.first()).key
    val matchWith = game ?: suggestion(contents.manifest.gameName, installed.games)
    val notes = mutableListOf<String>()
    val table = matchWith?.let { g ->
      runCatching { locations(g) }.getOrElse {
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
      val manifest = contents.manifest
      val prepared = PreparedPack(
        id, manifest.name, manifest.gameName, manifest.uid, manifest.version, variants, game, chosen, inUse, matchWith, maps,
        layout.locations, layout.placed, layout.unmatched, cut(layout.notes + notes), contents.bytes.size.toLong(), uploadedAt,
      )
      write(prepared)
      val kept = maps.mapNotNull { it.image?.removePrefix("maps/") }.toSet()
      folder.files("$id/maps").keys.filter { it !in kept }.forEach { folder.delete("$id/maps/$it") }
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
)

private fun sha256(bytes: ByteArray): String =
  MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }
