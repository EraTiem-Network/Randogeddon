package net.eratiem.randogeddon.server.session

import java.lang.invoke.MethodHandles
import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.Path
import java.nio.file.attribute.BasicFileAttributes
import java.nio.file.attribute.FileTime
import net.eratiem.randogeddon.server.config.TrackerConfig
import net.eratiem.randogeddon.server.util.logger
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.GAME_ICON_MAX_BYTES
import net.eratiem.randogeddon.shared.GameIcon
import net.eratiem.randogeddon.shared.GameIconIndex
import org.koin.core.annotation.Single

private val logger = logger(MethodHandles.lookup().lookupClass())

/** An icon's file, as the gateway names them (`<hash>.<ending>`): nothing a path could do more with. */
private val ICON_FILE = Regex("^[0-9a-f]{16,64}\\.(png|jpg|gif|webp)$")

/** The media types an icon is served as: only the images the gateway takes. */
private val ICON_TYPES = setOf("image/png", "image/jpeg", "image/gif", "image/webp")

private const val MAX_INDEX = 4L * 1024 * 1024

/** An icon's picture: its bytes, its media type and its hash (its ETag). */
class IconImage(val bytes: ByteArray, val type: String, val hash: String)

/**
 * The games' icons the gateway keeps, read from its data directory (`gameicons/index.json`, mounted read-only): the
 * index again only once it changed (by its modification time and size). A picture is found by its hash in the index
 * and read by the file name the index gives it, never by a name from a request.
 */
@Single
class GameIconFiles(config: TrackerConfig) {
  private val root: Path = config.dataDir.resolve("gameicons")

  @Volatile private var cached: Triple<FileTime, Long, GameIconIndex>? = null

  /** Every icon there is now; none while there is no index (or it doesn't read). */
  fun all(): List<GameIcon> {
    val file = root.resolve("index.json")
    val attributes = runCatching {
      Files.readAttributes(file, BasicFileAttributes::class.java, LinkOption.NOFOLLOW_LINKS)
    }.getOrNull()?.takeIf { it.isRegularFile && it.size() <= MAX_INDEX } ?: return emptyList<GameIcon>().also { cached = null }
    cached?.takeIf { it.first == attributes.lastModifiedTime() && it.second == attributes.size() }?.let { return it.third.icons }
    val index = runCatching {
      val text = Files.newInputStream(file, LinkOption.NOFOLLOW_LINKS).use { it.readNBytes(MAX_INDEX.toInt()) }.decodeToString()
      ApiJson.decodeFromString(GameIconIndex.serializer(), text)
    }.onFailure { logger.warn("Could not read the game icons' index: {}", it.message) }.getOrDefault(GameIconIndex())
    cached = Triple(attributes.lastModifiedTime(), attributes.size(), index)
    return index.icons
  }

  /**
   * The picture of the icon whose hash is [hash]; `null`: none, or its file isn't a regular one in `gameicons/` of a
   * name and type the gateway gives (a link, one too large).
   */
  fun image(hash: String): IconImage? {
    val icon = all().firstOrNull { it.hash == hash } ?: return null
    if (!ICON_FILE.matches(icon.file) || icon.type !in ICON_TYPES) return null
    val file = root.resolve(icon.file)
    return runCatching {
      if (!Files.isRegularFile(file, LinkOption.NOFOLLOW_LINKS)) return null
      val bytes = Files.newInputStream(file, LinkOption.NOFOLLOW_LINKS).use { it.readNBytes(GAME_ICON_MAX_BYTES + 1) }
      if (bytes.size > GAME_ICON_MAX_BYTES) return null
      IconImage(bytes, icon.type, icon.hash)
    }.getOrNull()
  }
}
