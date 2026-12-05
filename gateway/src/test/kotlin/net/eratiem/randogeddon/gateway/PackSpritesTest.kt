package net.eratiem.randogeddon.gateway

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue
import kotlinx.coroutines.runBlocking
import net.eratiem.randogeddon.shared.PackSprite

/** pack_sprites.py's answer as the gateway takes it (the script itself has its own tests: archipelago/tests). */
class PackSpritesTest {
  private val keys = setOf("images/a.png", "images/b.png", "images/c.png", "images/d.png")

  @Test
  fun `sprites are taken where they lie within a sheet taken, the sheets numbered anew`() {
    val answer = """
      {"sheets": [{"file": "sheet-0.png", "width": 64, "height": 64}, {"file": "sheet-1.png"}, {"file": "sheet-2.png"}],
       "sprites": {
         "images/a.png": {"sheet": 0, "x": 0, "y": 0, "width": 32, "height": 16, "fullWidth": 300, "fullHeight": 150},
         "images/b.png": {"sheet": 1, "x": 0, "y": 0, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8},
         "images/c.png": {"sheet": 2, "x": 4, "y": 4, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8},
         "images/d.png": {"sheet": 0, "x": 40, "y": 0, "width": 32, "height": 8, "fullWidth": 32, "fullHeight": 8},
         "elsewhere.png": {"sheet": 0, "x": 0, "y": 0, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8}
       },
       "notes": ["images/e.png: not taken (UnidentifiedImageError)"]}
    """.trimIndent()
    // Sheet 1 is no PNG: what lies on it goes, and sheet 2 becomes the second
    val sheets = spritesOf(answer, keys) { n -> listOf(png(64, 64), "no png".encodeToByteArray(), png(16, 16)).getOrNull(n) }
    assertEquals(listOf(64 to 64, 16 to 16), sheets.sheets.map { it.width to it.height })
    assertEquals(
      mapOf(
        "images/a.png" to PackSprite(0, 0, 0, 32, 16, 300, 150),
        "images/c.png" to PackSprite(1, 4, 4, 8, 8, 8, 8),
      ),
      sheets.sprites,
    )
    // d reaches out of its sheet (40 + 32 > 64), b lies on the sheet not taken
    assertTrue(sheets.notes.any { "2 images' places" in it }, sheets.notes.toString())
    assertTrue(sheets.notes.any { "UnidentifiedImageError" in it }, sheets.notes.toString())
  }

  @Test
  fun `an answer that doesn't parse is an error, numbers of the wrong kind and sheets too large are refused`() {
    assertFailsWith<IllegalStateException> { spritesOf("not json", keys) { null } }
    val answer = """
      {"sheets": [{"file": "sheet-0.png"}, {"file": "sheet-1.png"}],
       "sprites": {
         "images/a.png": {"sheet": 0, "x": "0", "y": 0, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8},
         "images/b.png": {"sheet": 0, "x": -1, "y": 0, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8},
         "images/c.png": {"sheet": 1, "x": 0, "y": 0, "width": 8, "height": 8, "fullWidth": 8, "fullHeight": 8},
         "images/d.png": {"sheet": 0, "x": 0, "y": 0, "width": 8, "height": 8, "fullWidth": 0, "fullHeight": 8}
       },
       "notes": [${(1..30).joinToString(",") { "\"note $it\"" }}]}
    """.trimIndent()
    val sheets = spritesOf(answer, keys) { n -> listOf(png(16, 16), png(4096, 16)).getOrNull(n) }
    assertEquals(emptyMap(), sheets.sprites)
    // No sprite on it: no sheet either
    assertEquals(emptyList(), sheets.sheets.map { it.width })
    assertEquals(22, sheets.notes.size)
    assertTrue(sheets.notes.any { "10 more" in it }, sheets.notes.toString())
  }

  @Test
  fun `without an image nothing runs, and without a release no sheets are made`() {
    val none = PackSprites(Archipelago(kotlin.io.path.createTempDirectory("no-release"), "python3"))
    assertTrue(runBlocking { none.bake(ByteArray(0), emptyList()) }.sheets.isEmpty())
    val failed = assertFailsWith<IllegalStateException> { runBlocking { none.bake(ByteArray(0), listOf(SpriteImage("a.png", "a.png"))) } }
    assertTrue("no Archipelago release" in failed.message.orEmpty(), failed.message)
  }
}
