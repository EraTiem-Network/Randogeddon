package net.eratiem.randogeddon.gateway

import net.eratiem.randogeddon.shared.SeedUpload
import java.io.ByteArrayOutputStream
import java.nio.file.Files
import java.util.Base64
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream
import kotlin.io.path.createDirectories
import kotlin.io.path.createFile
import kotlin.io.path.deleteIfExists
import kotlin.io.path.writeText
import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

class UploadedSeedsTest {
  private fun zip(vararg files: Pair<String, String>): ByteArray = ByteArrayOutputStream().also { bytes ->
    ZipOutputStream(bytes).use { zip ->
      files.forEach { (name, content) ->
        zip.putNextEntry(ZipEntry(name))
        zip.write(content.toByteArray())
        zip.closeEntry()
      }
    }
  }.toByteArray()

  private fun refused(bytes: ByteArray): String {
    val out = Files.createTempFile("seed", ".zip")
    try {
      return assertFailsWith<SeedProblem> { cleanSeedZip(bytes, out) }.message.orEmpty()
    } finally {
      out.deleteIfExists()
    }
  }

  @Test
  fun `a seed zip is written anew with the files it has`() {
    val out = Files.createTempFile("seed", ".zip")
    val entries = cleanSeedZip(
      zip(
        "AP_123.archipelago" to "multidata", "AP_123_Spoiler.txt" to "spoiler",
        "AP_123_P1_Alice.aplttp" to "patch", "AP_123_P2_Bob (1).apz5" to "patch two",
      ),
      out,
    )
    assertEquals(2, entries.files)
    assertEquals("ap_123_spoiler.txt", entries.spoiler)
    ZipFile(out.toFile()).use { written ->
      assertEquals(
        listOf("AP_123.archipelago", "AP_123_P1_Alice.aplttp", "AP_123_P2_Bob (1).apz5", "AP_123_Spoiler.txt"),
        written.entries().toList().map { it.name }.sorted(),
      )
      assertEquals("patch two", written.getInputStream(written.getEntry("AP_123_P2_Bob (1).apz5")).readBytes().decodeToString())
    }
    // Without a spoiler log and without files for players
    assertEquals(SeedEntries("ap_9.archipelago", null, 0), cleanSeedZip(zip("AP_9.archipelago" to "m"), out))
    out.deleteIfExists()
  }

  @Test
  fun `what isn't a seed's file is refused, with the reason`() {
    val seed = "AP_1.archipelago" to "m"
    // Paths out of it, folders, and names Archipelago doesn't give
    for (name in listOf("../AP_1.txt", "AP_dir/AP_1.txt", "/AP_1.txt", "AP_a\\b.txt", "notes.txt", "AP_x:stream", "AP_1.", ".AP_hidden")) {
      assertTrue("isn't a file of a seed" in refused(zip(seed, name to "x")), name)
    }
    assertTrue("isn't a file of a seed" in refused(zip(seed, "AP_folder/" to "")))
    // The same name twice (also for a file system that doesn't tell upper and lower case apart)
    assertTrue("twice" in refused(zip(seed, "AP_1_P1.apz5" to "a", "AP_1_p1.APZ5" to "b")))
    assertTrue("no .archipelago" in refused(zip("AP_1_Spoiler.txt" to "s")))
    assertTrue("more than one .archipelago" in refused(zip(seed, "AP_2.archipelago" to "m")))
    assertTrue("more than one spoiler" in refused(zip(seed, "AP_1_Spoiler.txt" to "s", "AP_2_Spoiler.txt" to "s")))
    assertTrue("isn't a zip file" in refused("not a zip at all".toByteArray()))
    assertTrue("isn't a zip file" in refused(ByteArray(0)))
    assertTrue("more than $MAX_SEED_FILES files" in refused(zip(seed, *(1..MAX_SEED_FILES).map { "AP_1_P$it.txt" to "" }.toTypedArray())))
  }

  @Test
  fun `an upload that broke off is refused as no seed's zip`() {
    // Within an entry
    val noise = ByteArray(200_000).also { Random(1).nextBytes(it) }
    val bytes = ByteArrayOutputStream().also { out ->
      ZipOutputStream(out).use { zip ->
        zip.putNextEntry(ZipEntry("AP_1.archipelago")); zip.write(noise); zip.closeEntry()
      }
    }.toByteArray()
    assertTrue("isn't a zip file Archipelago made" in refused(bytes.copyOf(bytes.size / 2)))
    // Between two entries: what is before reads as a zip, but its directory at the end is missing
    val whole = zip("AP_1.archipelago" to "multidata", "AP_1_P1_Alice.aplttp" to "patch")
    val signature = byteArrayOf(0x50, 0x4B, 0x01, 0x02)
    val directory = (0 until whole.size - 3).first { i -> signature.indices.all { whole[i + it] == signature[it] } }
    assertTrue("isn't a zip file Archipelago made" in refused(whole.copyOf(directory)))
  }

  @Test
  fun `a spoiler log larger than one is read whole is refused`() {
    val bytes = ByteArrayOutputStream().also { out ->
      ZipOutputStream(out).use { zip ->
        zip.putNextEntry(ZipEntry("AP_1.archipelago")); zip.write("m".toByteArray()); zip.closeEntry()
        zip.putNextEntry(ZipEntry("AP_1_Spoiler.txt"))
        val chunk = ByteArray(1024 * 1024) { 'a'.code.toByte() }
        repeat((MAX_SEED_SPOILER / chunk.size).toInt()) { zip.write(chunk) }
        zip.write('a'.code)
        zip.closeEntry()
      }
    }.toByteArray()
    assertTrue("spoiler log is larger than" in refused(bytes))
  }

  @Test
  fun `only a release the gateway has reads a seed`() {
    val root = Files.createTempDirectory("archipelago")
    root.resolve("0.6.8").createDirectories().resolve("MultiServer.py").createFile()
    val data = Files.createTempDirectory("data")
    val seeds = UploadedSeeds(Archipelago(root, "sh"), SessionDirs(data), data)
    val bytes = Base64.getEncoder().encodeToString(zip("AP_1.archipelago" to "m"))
    for (release in listOf("0.6.8/../0.6.8", "./0.6.8", "..", "0.6.9")) {
      val problem = assertFailsWith<SeedProblem>(release) { seeds.take(SeedUpload("AP_1.zip", bytes, release)) }
      assertTrue("isn't here" in problem.message.orEmpty(), release)
    }
  }

  @Test
  fun `a seed with a Lockageddon or a World Locks slot is refused, any other is taken`() {
    val root = Files.createTempDirectory("archipelago")
    val home = root.resolve("0.6.8").createDirectories()
    home.resolve("MultiServer.py").createFile()
    val data = Files.createTempDirectory("data")
    val seeds = UploadedSeeds(Archipelago(root, "sh"), SessionDirs(data), data)
    val bytes = Base64.getEncoder().encodeToString(zip("AP_1.archipelago" to "m"))
    // What seed_info.py would answer, written by a stand-in
    fun slotsAre(game: String) = home.resolve("seed_info.py").writeText(
      """echo '{"seed_name":"123","version":"0.6.8","slots":[{"slot":1,"name":"Alice","game":"APQuest"},""" +
        """{"slot":2,"name":"Locks","game":"$game"}]}' > "${'$'}2"""",
    )
    for (game in listOf("Lockageddon", "World Locks")) {
      slotsAre(game)
      val problem = assertFailsWith<SeedProblem>(game) { seeds.take(SeedUpload("AP_1.zip", bytes, "0.6.8")) }
      assertTrue("it has a $game slot (Locks): locks only work for a seed generated here" == problem.message, problem.message)
    }
    slotsAre("Hollow Knight")
    assertEquals(listOf("Alice", "Locks"), seeds.take(SeedUpload("AP_1.zip", bytes, "0.6.8")).slots.map { it.name })
  }
}
