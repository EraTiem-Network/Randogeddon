package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeColors
import net.eratiem.randogeddon.shared.palettes
import kotlin.test.Test
import kotlin.test.assertEquals

/** themes.css has every colour ThemeColors has: one added there and not in [cssColours] fails here. */
class WebCssPaletteTest {
  @Test
  fun `every colour property of the palette is a CSS variable`() {
    val properties = ThemeColors::class.java.declaredFields
      .filter { it.type == java.lang.Long.TYPE }
      .map { cssVariable(it.name) }
    val palette = palettes(Theme.DEFAULT).first
    val hues = palette.hues.indices.map { "--c-hue-$it" }
    assertEquals((properties + hues).sorted(), cssColours(palette).map { it.first }.sorted())
  }
}
