package net.eratiem.randogeddon.gateway

import kotlin.io.path.absolutePathString
import kotlin.time.Duration.Companion.minutes
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.add
import kotlinx.serialization.json.addJsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import net.eratiem.randogeddon.shared.PackSprite
import org.slf4j.LoggerFactory

private val logger = LoggerFactory.getLogger("net.eratiem.randogeddon.gateway.PackSprites")

// A pack's item images on a few PNG sheets: the gateway is a native image without image decoding, so a script of its
// own (`archipelago/pack_sprites.py`, beside list_games.py in each Archipelago release's directory) makes them with
// Archipelago's Python and its Pillow, as Archipelago's user, reading the images straight from the pack's zip.

/** How long pack_sprites.py may take. */
private val SPRITES_TIME = 2.minutes

/** The most sheets taken, the largest edge one may have, and the most a sheet's file and the answer are read of. */
private const val MAX_SHEETS = 8
private const val MAX_SHEET_EDGE = 2048
private const val MAX_SHEET_BYTES = 32L * 1024 * 1024
private const val MAX_SPRITES_ANSWER = 8L * 1024 * 1024

/** How many of the script's notes are kept, and how long each. */
private const val MAX_SPRITE_NOTES = 20
private const val MAX_NOTE = 300

/**
 * One image a pack's item cells may show, to put on a sheet: its key (`packImageKey` of its path as the pack writes
 * it), its entry in the pack's zip ([member], `/` between folders), and the largest cell it is shown in, in the pack's
 * pixels (0: none known; it is made no larger than 128 then).
 */
data class SpriteImage(val key: String, val member: String, val width: Int = 0, val height: Int = 0)

/** A sheet made: its PNG's bytes and its size in pixels. */
class SpriteSheet(val bytes: ByteArray, val width: Int, val height: Int)

/** The sheets of a pack's item images, each image's place on them by its key, and what couldn't be put on them. */
class SpriteSheets(
  val sheets: List<SpriteSheet> = emptyList(),
  val sprites: Map<String, PackSprite> = emptyMap(),
  val notes: List<String> = emptyList(),
)

/**
 * Makes the sheets of [images] from a pack's zip ([PackSprites.bake]; the tests' stand-in makes none). An exception says
 * why there are none: the pack is prepared without them then.
 */
typealias SpriteBaker = suspend (zip: ByteArray, images: List<SpriteImage>) -> SpriteSheets

/** A baker that makes no sheets: where no Archipelago's Python is given to make them (the pack's notes say so). */
val NO_SPRITES: SpriteBaker = { _, _ -> throw IllegalStateException("no Archipelago release is given to make them") }

/**
 * Runs pack_sprites.py of the newest Archipelago release: as Archipelago's user ([startProcess]), in a temporary
 * directory of its own ([processTempDir]) that holds the job, a copy of the pack's zip (only read by it) and its
 * answer, for at most [SPRITES_TIME]. Its answer (`sprites.json`, the sheets) is read as anything that user wrote: only
 * regular files, size-limited, and every number of it checked against the sheet it names ([spritesOf]).
 */
class PackSprites(private val archipelago: Archipelago) {
  suspend fun bake(zip: ByteArray, images: List<SpriteImage>): SpriteSheets = withContext(Dispatchers.IO) {
    if (images.isEmpty()) return@withContext SpriteSheets()
    val release = archipelago.versions().firstOrNull() ?: error("no Archipelago release is installed")
    val home = archipelago.home(release)
    val work = processTempDir("sprites")
    var started: Process? = null
    try {
      val folder = SharedFolder(work)
      val pack = work.resolve("pack.zip")
      folder.write(pack.fileName.toString(), zip)
      // Archipelago's user reads it, and changes nothing of it
      processUser?.readable(pack)
      val job = buildJsonObject {
        put("zip", pack.absolutePathString())
        putJsonArray("images") {
          images.forEach { image ->
            addJsonObject {
              put("key", image.key)
              put("member", image.member)
              if (image.width > 0 && image.height > 0) {
                putJsonArray("box") {
                  add(image.width)
                  add(image.height)
                }
              } else {
                put("box", JsonNull)
              }
            }
          }
        }
      }
      folder.writeText("job.json", job.toString())
      processUser?.readable(work.resolve("job.json"))
      val out = work.resolve("out")
      val proc = startProcess(listOf(archipelago.python, "pack_sprites.py", work.resolve("job.json").absolutePathString(), out.absolutePathString()), home)
      started = proc
      val stopped = proc.endAfter(SPRITES_TIME)
      // Only its end is of use (the error)
      val lines = ArrayDeque<String>()
      proc.eachLine { line ->
        lines += line
        if (lines.size > 20) lines.removeFirst()
      }
      val code = proc.waitFor()
      if (stopped.get()) error("making them took longer than ${SPRITES_TIME.inWholeMinutes} minutes")
      if (code != 0) {
        val last = lines.joinToString("\n").trim().lines().takeLast(3)
        logger.info("pack_sprites.py: {}", last.joinToString(" | ") { oneLine(it) })
        error("pack_sprites.py failed (${printable(last.lastOrNull())})")
      }
      // Written by Archipelago's user: only regular files are read, never through a link
      val answer = folder.readText("out/sprites.json", MAX_SPRITES_ANSWER)
      spritesOf(answer, images.map { it.key }.toSet()) { n -> runCatching { folder.read("out/sheet-$n.png", MAX_SHEET_BYTES) }.getOrNull() }
    } finally {
      started?.takeIf { it.isAlive }?.endTree()
      deleteTree(work)
    }
  }
}

/**
 * pack_sprites.py's answer ([answer], its `sprites.json`) with its sheets ([sheet] reads sheet `n`'s file): parsed
 * leniently, nothing of it trusted. A sheet is taken where its file is a PNG of at most [MAX_SHEET_EDGE] on each side
 * (its size as its header says); a sprite where its key is one of [keys] and it lies on a sheet taken, within it, with a
 * size of its own; the sheets are numbered anew without the ones not taken. Its notes, a few and each cut short.
 */
internal fun spritesOf(answer: String, keys: Set<String>, sheet: (Int) -> ByteArray?): SpriteSheets {
  val fields = runCatching { PackJson.parseToJsonElement(answer) }.getOrNull() as? JsonObject
    ?: error("pack_sprites.py's answer doesn't parse")
  val listed = (fields["sheets"] as? JsonArray).orEmpty().take(MAX_SHEETS)
  val sheets = mutableListOf<SpriteSheet>()
  // Each listed sheet's index among those taken
  val taken = HashMap<Int, Int>()
  for (n in listed.indices) {
    val bytes = sheet(n) ?: continue
    val info = imageInfo(bytes)?.takeIf { it.type == "image/png" && it.width <= MAX_SHEET_EDGE && it.height <= MAX_SHEET_EDGE } ?: continue
    taken[n] = sheets.size
    sheets += SpriteSheet(bytes, info.width, info.height)
  }
  val sprites = linkedMapOf<String, PackSprite>()
  var refused = 0
  (fields["sprites"] as? JsonObject).orEmpty().forEach { (key, value) ->
    if (key !in keys) return@forEach
    val at = value as? JsonObject
    fun int(name: String) = (at?.get(name) as? JsonPrimitive)?.takeIf { !it.isString }?.intOrNull
    val index = int("sheet")?.let { taken[it] }
    val x = int("x")
    val y = int("y")
    val width = int("width")
    val height = int("height")
    val fullWidth = int("fullWidth")
    val fullHeight = int("fullHeight")
    val on = index?.let { sheets[it] }
    if (on == null || x == null || y == null || width == null || height == null || fullWidth == null || fullHeight == null ||
      x < 0 || y < 0 || width < 1 || height < 1 || x.toLong() + width > on.width || y.toLong() + height > on.height ||
      fullWidth < 1 || fullHeight < 1
    ) {
      refused++
      return@forEach
    }
    sprites[key] = PackSprite(index, x, y, width, height, fullWidth, fullHeight)
  }
  // Only sheets something lies on (the others' bytes aren't kept)
  val used = sprites.values.map { it.sheet }.toSortedSet()
  val renumbered = used.withIndex().associate { (i, n) -> n to i }
  val notes = (fields["notes"] as? JsonArray).orEmpty()
    .mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content?.let { note -> withoutControls(note.take(MAX_NOTE), ' ') } }
  return SpriteSheets(
    used.map { sheets[it] },
    sprites.mapValues { (_, sprite) -> sprite.copy(sheet = renumbered.getValue(sprite.sheet)) },
    notes.take(MAX_SPRITE_NOTES) + listOfNotNull(
      "… and ${notes.size - MAX_SPRITE_NOTES} more of the image sheets' notes".takeIf { notes.size > MAX_SPRITE_NOTES },
      "$refused images' places on the sheets don't hold together: left out".takeIf { refused > 0 },
    ),
  )
}
