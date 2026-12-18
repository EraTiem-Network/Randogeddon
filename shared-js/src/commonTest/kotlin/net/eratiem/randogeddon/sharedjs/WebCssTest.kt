package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.fontOf
import net.eratiem.randogeddon.shared.palettes
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class WebCssTest {
  private val css = themesCss()

  /** The block of [selector] in themes.css: its declarations, by name. */
  private fun block(selector: String): Map<String, String> {
    val start = css.indexOf("$selector {")
    assertTrue(start >= 0, "no $selector")
    assertEquals(start, css.lastIndexOf("$selector {"), "$selector twice")
    val body = css.substring(css.indexOf('{', start) + 1, css.indexOf('}', start))
    return body.split(';').map { it.trim() }.filter { it.isNotEmpty() }
      .associate { it.substringBefore(':').trim() to it.substringAfter(':').trim() }
  }

  @Test
  fun `names are the palette's properties in kebab case`() {
    assertEquals("--c-background", cssVariable("background"))
    assertEquals("--c-panel-alt", cssVariable("panelAlt"))
    assertEquals("--c-bar-background", cssVariable("barBackground"))
    assertEquals("--c-on-brand", cssVariable("onBrand"))
    assertEquals("--c-text-muted", cssVariable("textMuted"))
  }

  @Test
  fun `colours are hex, with their alpha only when they are see-through`() {
    assertEquals("#f5f4fa", cssColour(0xFFF5F4FA))
    assertEquals("#000000", cssColour(0xFF000000))
    assertEquals("#2b22601a", cssColour(0x1A2B2260))
    assertEquals("#00000066", cssColour(0x66000000))
  }

  @Test
  fun `every theme has a block per mode with every colour of its palette`() {
    for (theme in Theme.entries) {
      val (light, dark) = palettes(theme)
      for ((mode, palette) in listOf("light" to light, "dark" to dark)) {
        val declared = block(":root[data-theme=\"${theme.code}\"][data-mode=\"$mode\"]")
        val colours = cssColours(palette)
        assertEquals(20 + palette.hues.size, colours.size, "${theme.code} $mode")
        for ((name, colour) in colours) assertEquals(colour, declared[name], "${theme.code} $mode $name")
        assertEquals(mode, declared["color-scheme"])
        assertEquals(palette.hues.size, declared.keys.count { it.startsWith("--c-hue-") })
        val names = declared.keys.filter { it.startsWith("--") }
        for (name in names) assertTrue(Regex("--[a-z]+(-[a-z0-9]+)*").matches(name), "${theme.code} $mode: $name")
        for ((_, colour) in colours) assertTrue(Regex("#[0-9a-f]{6}([0-9a-f]{2})?").matches(colour), colour)
      }
    }
    assertEquals(Theme.entries.size * 2, Regex("""\[data-mode="(light|dark)"\]""").findAll(css).count())
  }

  @Test
  fun `the light palette's background and the dark one's are the theme's`() {
    val light = block(":root[data-theme=\"randogeddon\"][data-mode=\"light\"]")
    val dark = block(":root[data-theme=\"randogeddon\"][data-mode=\"dark\"]")
    assertEquals("#f5f4fa", light["--c-background"])
    assertEquals("#07070c", dark["--c-background"])
    assertEquals("#7c5cff", light["--c-brand-end"])
  }

  @Test
  fun `every theme names its font, the default theme the original`() {
    for (theme in Theme.entries) {
      val fonts = block(":root[data-theme=\"${theme.code}\"]")
      val family = fontOf(theme)?.family
      val stack = fonts.getValue("--font-theme")
      if (family == null) assertEquals("\"$ORIGINAL_FONT_FAMILY\", sans-serif", stack)
      else assertEquals("\"$family\", \"$ORIGINAL_FONT_FAMILY\", sans-serif", stack)
    }
    assertEquals("0.75", block(":root[data-theme=\"nes\"]")["--font-theme-scale"])
    assertEquals("1", block(":root[data-theme=\"ocean\"]")["--font-theme-scale"])
  }

  @Test
  fun `fonts css has every theme font's files and not the default theme's`() {
    val fonts = fontsCss()
    for (theme in Theme.entries) {
      val font = fontOf(theme) ?: continue
      assertTrue("font-family: \"${font.family}\";" in fonts, font.family)
      assertTrue("url(\"${font.regularFile}\")" in fonts, font.regularFile)
      font.boldFile?.let { assertTrue("url(\"$it\")" in fonts, it) }
    }
    assertFalse("randogeddon-" in fonts)
    assertEquals(Theme.entries.count { fontOf(it) != null }, Regex("""font-weight: 400;""").findAll(fonts).count())
    assertEquals(
      Regex("""@font-face""").findAll(fonts).count(), Regex("""font-display: swap;""").findAll(fonts).count()
    )
  }
}
