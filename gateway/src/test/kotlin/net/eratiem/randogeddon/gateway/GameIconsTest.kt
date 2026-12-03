package net.eratiem.randogeddon.gateway

import java.awt.image.BufferedImage
import java.io.ByteArrayOutputStream
import java.nio.file.Files
import java.nio.file.attribute.PosixFilePermissions
import java.util.Base64
import javax.imageio.ImageIO
import kotlin.io.path.exists
import kotlin.io.path.listDirectoryEntries
import kotlin.io.path.name
import kotlin.io.path.readBytes
import kotlin.io.path.writeText
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.coroutines.runBlocking
import net.eratiem.randogeddon.shared.GAME_ICON_MAX_BYTES
import net.eratiem.randogeddon.shared.GameIconRemoval
import net.eratiem.randogeddon.shared.GameIconUpload

/** Real images made with ImageIO, and things that only look like one. */
internal fun image(format: String, width: Int, height: Int): ByteArray = ByteArrayOutputStream().also {
  val type = if (format == "png") BufferedImage.TYPE_INT_ARGB else BufferedImage.TYPE_INT_RGB
  val picture = BufferedImage(width, height, type)
  for (x in 0 until width) for (y in 0 until height) picture.setRGB(x, y, (x * 7 + y * 13) or 0xFF000000.toInt())
  check(ImageIO.write(picture, format, it))
}.toByteArray()

/** A lossless WebP's header (`VP8L`), with as many bytes after it as its RIFF size says ([extra] more beyond that). */
internal fun webp(width: Int, height: Int, extra: Int = 0): ByteArray {
  val bits = (width - 1) or ((height - 1) shl 14)
  val chunk = byteArrayOf(0x2F, bits.toByte(), (bits shr 8).toByte(), (bits shr 16).toByte(), (bits shr 24).toByte(), 0, 0, 0)
  val body = "WEBP".toByteArray() + "VP8L".toByteArray() + le32(chunk.size) + chunk
  return "RIFF".toByteArray() + le32(body.size) + body + ByteArray(extra)
}

private fun le32(v: Int) = byteArrayOf(v.toByte(), (v shr 8).toByte(), (v shr 16).toByte(), (v shr 24).toByte())

class GameIconsTest {
  private val dir = Files.createTempDirectory("data").resolve("gameicons")
  private val icons = GameIcons(dir) { 1_000L }

  private fun upload(game: String, bytes: ByteArray) =
    runBlocking { icons.upload(GameIconUpload(game, Base64.getEncoder().encodeToString(bytes))) }

  @Test
  fun `PNG, JPEG, GIF and WebP are taken, each named by its hash`() {
    for ((game, bytes) in listOf(
      "Hollow Knight" to image("png", 64, 48), "Celeste" to image("jpg", 32, 32),
      "Terraria" to image("gif", 16, 20), "Ori" to webp(100, 50),
    )) {
      val result = upload(game, bytes)
      assertNull(result.error, game)
      val icon = assertNotNull(result.icons.firstOrNull { it.game == game })
      assertTrue(Regex("^[0-9a-f]{32}\\.(png|jpg|gif|webp)$").matches(icon.file), icon.file)
      assertContentEquals(bytes, dir.resolve(icon.file).readBytes())
      assertEquals(icon.hash, icon.file.substringBefore('.'))
    }
    val listed = runBlocking { icons.list() }.icons
    assertEquals(listOf("Celeste", "Hollow Knight", "Ori", "Terraria"), listed.map { it.game })
    assertEquals(listOf("image/jpeg", "image/png", "image/webp", "image/gif"), listed.map { it.type })
    assertEquals(64 to 48, listed[1].width to listed[1].height)
    assertEquals(1_000L, listed[1].uploadedAt)
  }

  @Test
  fun `what isn't an image, or not a whole one, or too large or small, isn't taken`() {
    val svg = """<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>""".toByteArray()
    val png = image("png", 32, 32)
    val refused = mapOf(
      "an SVG" to svg,
      "HTML" to "<html><script>alert(1)</script></html>".toByteArray(),
      "a PNG's signature before HTML" to png.copyOf(16) + "<script>alert(1)</script>".toByteArray(),
      "a PNG cut off" to png.copyOf(png.size - 5),
      "a PNG with a script after its end" to png + "<script>alert(1)</script>".toByteArray(),
      "a JPEG cut off" to image("jpg", 32, 32).let { it.copyOf(it.size - 2) },
      "a GIF cut off" to image("gif", 32, 32).let { it.copyOf(it.size - 1) },
      "a WebP with more than its RIFF size" to webp(32, 32, extra = 3),
      "too small" to image("png", 15, 64),
      "too large" to webp(2049, 100),
      "too large the other way" to image("gif", 16, 2049),
      "nothing" to ByteArray(0),
    )
    for ((what, bytes) in refused) {
      val result = upload("Celeste", bytes)
      assertNotNull(result.error, what)
      assertTrue(result.icons.isEmpty(), what)
    }
    assertNotNull(upload("Celeste", ByteArray(GAME_ICON_MAX_BYTES + 1)).error)
    assertEquals("It is not base64", runBlocking { icons.upload(GameIconUpload("Celeste", "%%%")) }.error)
    // Nothing was written but the empty index
    assertTrue(!dir.exists() || dir.listDirectoryEntries().all { it.name == "index.json" })
    // The largest edges are taken
    assertNull(upload("Celeste", webp(2048, 16)).error)
  }

  @Test
  fun `a game's name must be one`() {
    val png = image("png", 16, 16)
    assertEquals("Name the game", upload("  ", png).error)
    assertNotNull(upload("A".repeat(201), png).error)
    assertNotNull(upload("Bad\nName", png).error)
    assertEquals("Spaced", upload("  Spaced ", png).icons.single().game)
  }

  @Test
  fun `a new icon replaces a game's, and its old file goes`() {
    val first = upload("Celeste", image("png", 32, 32)).icons.single()
    val second = upload("Celeste", image("png", 40, 40)).icons.single()
    assertFalse(first.file == second.file)
    assertFalse(dir.resolve(first.file).exists())
    assertTrue(dir.resolve(second.file).exists())
    assertEquals(40, second.width)
  }

  @Test
  fun `two games may have the same picture, replacing or removing one keeps the other's file`() {
    val png = image("png", 32, 32)
    upload("Celeste", png)
    val shared = upload("Celeste Classic", png).icons.first { it.game == "Celeste Classic" }
    upload("Celeste", image("gif", 32, 32))
    assertTrue(dir.resolve(shared.file).exists())
    runBlocking { icons.remove(GameIconRemoval("Celeste")) }
    assertTrue(dir.resolve(shared.file).exists())
  }

  @Test
  fun `an icon is removed with its file, a game without one can't be`() {
    val icon = upload("Celeste", image("png", 32, 32)).icons.single()
    val after = runBlocking { icons.remove(GameIconRemoval("Celeste")) }
    assertTrue(after.icons.isEmpty())
    assertFalse(dir.resolve(icon.file).exists())
    assertFailsWith<GameIconProblem> { runBlocking { icons.remove(GameIconRemoval("Celeste")) } }
  }

  @Test
  fun `a missing folder is made at the start, the gateway's own, and is no icons`() {
    assertFalse(dir.exists())
    assertNull(icons.prepare())
    assertTrue(Files.isDirectory(dir))
    assertEquals("rwxr-x---", PosixFilePermissions.toString(Files.getPosixFilePermissions(dir)))
    assertEquals(Files.getOwner(dir.parent), Files.getOwner(dir))
    assertTrue(runBlocking { icons.list() }.icons.isEmpty())
  }

  @Test
  fun `an empty folder, a stray file in it or an index that doesn't read are no icons, and an upload still works`() {
    Files.createDirectories(dir)
    assertTrue(runBlocking { icons.list() }.icons.isEmpty())
    dir.resolve("stray.txt").writeText("left here")
    Files.createDirectory(dir.resolve("a folder"))
    dir.resolve("index.json").writeText("{ not json")
    assertTrue(runBlocking { icons.list() }.icons.isEmpty())
    assertNull(upload("Celeste", image("png", 32, 32)).error)
    assertEquals(listOf("Celeste"), runBlocking { icons.list() }.icons.map { it.game })
  }

  @Test
  fun `the icons are there again after a restart`() {
    upload("Celeste", image("png", 32, 32))
    val again = GameIcons(dir)
    assertNull(again.prepare())
    assertEquals(listOf("Celeste"), runBlocking { again.list() }.icons.map { it.game })
  }

  @Test
  fun `a folder that can't be made is reported at the start and fails the list, not quietly empty`() {
    Files.createDirectories(dir.parent)
    dir.writeText("a file where the folder should be")
    assertTrue(icons.prepare()!!.contains("can't be made"))
    assertFailsWith<Exception> { runBlocking { icons.list() } }
  }

  @Test
  fun `a folder the gateway can't write is reported at the start`() {
    Files.createDirectories(dir)
    Files.setPosixFilePermissions(dir, PosixFilePermissions.fromString("r-xr-x---"))
    try {
      // Root writes anyway: nothing to report then
      if (Files.isWritable(dir)) return
      assertTrue(icons.prepare()!!.contains("can't be written"))
    } finally {
      Files.setPosixFilePermissions(dir, PosixFilePermissions.fromString("rwxr-x---"))
    }
  }
}
