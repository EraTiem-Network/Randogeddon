package net.eratiem.randogeddon.gateway

import java.nio.file.FileAlreadyExistsException
import java.nio.file.Files
import java.nio.file.NotDirectoryException
import java.nio.file.Path
import java.nio.file.attribute.PosixFilePermissions
import java.security.MessageDigest
import java.util.Base64
import kotlin.io.path.createDirectories
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import net.eratiem.randogeddon.shared.GAME_ICON_MAX_BYTES
import net.eratiem.randogeddon.shared.GAME_ICON_MAX_EDGE
import net.eratiem.randogeddon.shared.GAME_ICON_MIN_EDGE
import net.eratiem.randogeddon.shared.GAME_NAME_MAX
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.GameIcon
import net.eratiem.randogeddon.shared.GameIconIndex
import net.eratiem.randogeddon.shared.GameIconRemoval
import net.eratiem.randogeddon.shared.GameIconResult
import net.eratiem.randogeddon.shared.GameIconUpload
import org.slf4j.LoggerFactory

private val logger = LoggerFactory.getLogger("net.eratiem.randogeddon.gateway.GameIcons")

/** The game icons' folder: the gateway's to write, its group's (the tracker reads it as the same uid) to read. */
private const val FOLDER_MODE = "rwxr-x---"

/** The largest `index.json` read. */
private const val MAX_INDEX = 4L * 1024 * 1024

/** An icon that isn't taken, or a change that can't be made: the reason, for the admin panel. */
class GameIconProblem(message: String) : Exception(message)

/**
 * The games' icons (uploaded in the admin panel), under [dir] (`gameicons/`): each in a file named by the gateway after
 * its content's hash (`<hash>.<ending>`, nothing from the upload), and `index.json` (a [GameIconIndex]) naming each
 * game's. An icon is taken only as a PNG, JPEG, GIF or WebP told by its bytes ([imageInfo]: never an SVG, which could
 * carry scripts, nor anything else under an image's name), whole ([complete]), of at most [GAME_ICON_MAX_BYTES] and
 * [GAME_ICON_MIN_EDGE] to [GAME_ICON_MAX_EDGE] pixels each way. Every file is written beside its place first and moved
 * there then, so the tracker reads the one before or this one. One change at a time.
 */
class GameIcons(private val dir: Path, private val clock: () -> Long = System::currentTimeMillis) {
  private val mutex = Mutex()

  private fun folder() = SharedFolder(made())

  /** [dir], made where it is missing: the gateway's own, which only it writes and its group (the tracker's user) reads. */
  private fun made(): Path {
    if (!Files.isDirectory(dir)) {
      dir.parent?.createDirectories()
      val created = runCatching { Files.createDirectory(dir) }
        .onFailure { if (it !is FileAlreadyExistsException) throw it }.isSuccess
      if (!Files.isDirectory(dir)) throw NotDirectoryException(dir.toString())
      // Its rights set after it is made: a mode given to createDirectory is cut by the process's umask (077: rwx------)
      if (created) {
        runCatching { Files.setPosixFilePermissions(dir, PosixFilePermissions.fromString(FOLDER_MODE)) }
          .onFailure { if (it !is UnsupportedOperationException) throw it }
      }
    }
    return dir
  }

  /**
   * At the gateway's start: [dir] made where it is missing, and whether the gateway can read and write it; `null`: it
   * can, else why not (logged with the folder's owner and rights, for the admin panel too).
   */
  fun prepare(): String? {
    val problem = try {
      made()
      when {
        !Files.isReadable(dir) || !Files.isExecutable(dir) -> "can't be read"
        !Files.isWritable(dir) -> "can't be written"
        else -> null
      }
    } catch (e: Exception) {
      "can't be made (${e.javaClass.simpleName}: ${e.message})"
    }
    if (problem == null) {
      logger.info("Game icons in {} ({} {}): {} icons", dir, owner(), mode(), runCatching { read().icons.size }.getOrDefault(0))
    } else {
      logger.error("Game icons: {} {} by the gateway's user ({} {}): give it to the gateway's user (uid 1000), mode {}", dir, problem, owner(), mode(), FOLDER_MODE)
    }
    return problem?.let { "$dir $it" }
  }

  private fun owner() = runCatching { Files.getOwner(dir).name }.getOrDefault("?")
  private fun mode() = runCatching { PosixFilePermissions.toString(Files.getPosixFilePermissions(dir)) }.getOrDefault("?")

  /** Every icon, by game. */
  suspend fun list(): GameIconIndex = withContext(Dispatchers.IO) { read() }

  /** The index; none while there is no `index.json` yet. One that doesn't read is logged and taken as none. */
  private fun read(): GameIconIndex {
    val folder = folder()
    if (folder.file("index.json") == null) return GameIconIndex()
    return runCatching {
      ApiJson.decodeFromString(GameIconIndex.serializer(), folder.readText("index.json", MAX_INDEX))
    }.onFailure { logger.warn("Could not read {}: {}", dir.resolve("index.json"), it.toString()) }.getOrDefault(GameIconIndex())
  }

  private fun write(index: GameIconIndex) =
    folder().writeText("index.json", ApiJson.encodeToString(GameIconIndex.serializer(), GameIconIndex(index.icons.sortedBy { it.game.lowercase() })))

  /** Takes [upload] as its game's icon (replacing the one it had), or says why not; the icons as they are after it. */
  suspend fun upload(upload: GameIconUpload): GameIconResult = mutex.withLock {
    try {
      val game = gameName(upload.game)
      if (upload.base64.length > GAME_ICON_MAX_BYTES / 3 * 4 + 4) throw tooLarge()
      val bytes = runCatching { Base64.getDecoder().decode(upload.base64) }.getOrElse { throw GameIconProblem("It is not base64") }
      val icon = check(game, bytes)
      val index = withContext(Dispatchers.IO) {
        val before = read()
        folder().write(icon.file, bytes)
        val after = GameIconIndex(before.icons.filter { it.game != game } + icon)
        write(after)
        // The one replaced goes, unless another game has the very same picture
        before.icons.firstOrNull { it.game == game }?.file?.takeIf { old -> old != icon.file && after.icons.none { it.file == old } }
          ?.let { runCatching { folder().delete(it) } }
        after
      }
      logger.info("Game icon of {}: {} ({}x{}, {} bytes)", game, icon.file, icon.width, icon.height, icon.size)
      GameIconResult(index.icons.sortedBy { it.game.lowercase() })
    } catch (e: GameIconProblem) {
      GameIconResult(withContext(Dispatchers.IO) { read() }.icons, error = e.message)
    }
  }

  /** Removes game [removal]'s icon (its file too, unless another game has it); the icons after. */
  suspend fun remove(removal: GameIconRemoval): GameIconIndex = mutex.withLock {
    withContext(Dispatchers.IO) {
      val before = read()
      val icon = before.icons.firstOrNull { it.game == removal.game }
        ?: throw GameIconProblem("${printable(removal.game)} has no icon")
      val after = GameIconIndex(before.icons - icon)
      write(after)
      if (after.icons.none { it.file == icon.file }) runCatching { folder().delete(icon.file) }
      logger.info("Game icon of {} removed", icon.game)
      after
    }
  }

  /** [bytes] as [game]'s icon: checked, and named by its hash; or the reason it isn't taken. */
  internal fun check(game: String, bytes: ByteArray): GameIcon {
    if (bytes.size > GAME_ICON_MAX_BYTES) throw tooLarge()
    val info = imageInfo(bytes) ?: throw GameIconProblem("It is no PNG, JPEG, GIF or WebP image")
    if (!complete(bytes, info.type)) throw GameIconProblem("The image is incomplete or damaged")
    if (info.width !in GAME_ICON_MIN_EDGE..GAME_ICON_MAX_EDGE || info.height !in GAME_ICON_MIN_EDGE..GAME_ICON_MAX_EDGE) {
      throw GameIconProblem(
        "It is ${info.width}x${info.height} pixels: from $GAME_ICON_MIN_EDGE to $GAME_ICON_MAX_EDGE each way are taken",
      )
    }
    val hash = MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }.take(32)
    return GameIcon(game, "$hash.${info.ending}", info.type, info.width, info.height, bytes.size, hash, clock())
  }

  private fun tooLarge() = GameIconProblem("It is larger than ${GAME_ICON_MAX_BYTES / 1024 / 1024} MB")
}

/** [name] as a game's name: trimmed, not empty, not too long, nothing unprintable; else why not. */
internal fun gameName(name: String): String {
  val game = name.trim()
  if (game.isEmpty()) throw GameIconProblem("Name the game")
  if (game.length > GAME_NAME_MAX) throw GameIconProblem("A game's name has at most $GAME_NAME_MAX characters")
  if (game.any { it.isISOControl() }) throw GameIconProblem("A game's name has no control characters")
  return game
}

/**
 * Whether [bytes], an image of [type] by its header, holds together to its end: a PNG's last chunk is `IEND`, a JPEG
 * ends with its EOI marker (`FF D9`), a GIF with its trailer (`3B`), a WebP's RIFF size is the file's. What follows an
 * image's end (a script or an archive appended) or a cut-off file is not taken.
 */
internal fun complete(bytes: ByteArray, type: String): Boolean {
  val n = bytes.size
  fun at(i: Int) = bytes[i].toInt() and 0xFF
  return when (type) {
    "image/png" -> n >= 20 && String(bytes, n - 8, 4, Charsets.ISO_8859_1) == "IEND" && pngChunks(bytes)
    "image/jpeg" -> n >= 4 && at(n - 2) == 0xFF && at(n - 1) == 0xD9
    "image/gif" -> n >= 14 && at(n - 1) == 0x3B
    "image/webp" -> n >= 12 && (at(4) or (at(5) shl 8) or (at(6) shl 16) or (at(7) shl 24)).toLong() + 8 == n.toLong()
    else -> false
  }
}

/** A PNG's chunks, after its signature, follow each other by their lengths to `IEND`, the last one, at its end. */
private fun pngChunks(bytes: ByteArray): Boolean {
  var at = 8
  while (at + 12 <= bytes.size) {
    val length = ((bytes[at].toLong() and 0xFF) shl 24) or ((bytes[at + 1].toLong() and 0xFF) shl 16) or
      ((bytes[at + 2].toLong() and 0xFF) shl 8) or (bytes[at + 3].toLong() and 0xFF)
    val type = String(bytes, at + 4, 4, Charsets.ISO_8859_1)
    val next = at + 12 + length
    if (next > bytes.size) return false
    if (type == "IEND") return next == bytes.size.toLong()
    at = next.toInt()
  }
  return false
}
