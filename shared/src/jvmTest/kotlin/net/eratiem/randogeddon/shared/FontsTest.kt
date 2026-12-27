package net.eratiem.randogeddon.shared

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class FontsTest {
  @Test
  fun `the font that shows is the theme's, the original, or another theme's`() {
    assertEquals("Press Start 2P", FontChoice.font(Theme.NES, null)?.family)
    assertNull(FontChoice.font(Theme.RANDOGEDDON, null))
    assertNull(FontChoice.font(Theme.NES, FontChoice.ORIGINAL))
    assertEquals("Nunito", FontChoice.font(Theme.NES, "wii")?.family)
    assertEquals("Nunito", FontChoice.font(Theme.RANDOGEDDON, "wii")?.family)
    // What isn't a choice counts as none: the theme's
    assertEquals("Press Start 2P", FontChoice.font(Theme.NES, "nope")?.family)
    assertEquals("Press Start 2P", FontChoice.font(Theme.NES, "randogeddon")?.family)
  }

  @Test
  fun `only nothing, the original and a theme with a font can be stored`() {
    assertTrue(FontChoice.valid(null) && FontChoice.valid(FontChoice.ORIGINAL) && FontChoice.valid("xbox-series"))
    assertTrue(!FontChoice.valid("randogeddon") && !FontChoice.valid("nope") && !FontChoice.valid(""))
    assertTrue(FontChoice.themes.none { it == Theme.DEFAULT } && FontChoice.themes.size == Theme.entries.size - 1)
    // The pixel fonts and the wide one are for headings
    assertEquals(setOf(Theme.NES, Theme.SNES, Theme.PS2), Theme.entries.filter { fontOf(it)?.display == true }.toSet())
  }

  @Test
  fun `where a font shows is as the font is made, all text or the headings only`() {
    val pixel = fontOf(Theme.NES)!!
    val plain = fontOf(Theme.WII)!!
    assertEquals(listOf(true, false, true), FontScope.entries.map { it.headingsOnly(pixel) })
    assertEquals(listOf(false, false, true), FontScope.entries.map { it.headingsOnly(plain) })
    assertEquals(FontScope.AUTO, FontScope.of(null))
    assertEquals(FontScope.AUTO, FontScope.of("true"))
    assertEquals(FontScope.HEADINGS, FontScope.of("headings"))
  }

  @Test
  fun `the bridge gets the font that shows, for the headings or all text by the font and the choice`() {
    assertNull(bridgeFont(Theme.RANDOGEDDON, null, FontScope.AUTO))
    assertNull(bridgeFont(Theme.NES, FontChoice.ORIGINAL, FontScope.ALL))
    assertEquals(BridgeFont("fonts/nes-regular.ttf", null, headingsOnly = true, scale = 0.75f), bridgeFont(Theme.NES, null, FontScope.AUTO))
    assertEquals(false, bridgeFont(Theme.NES, null, FontScope.ALL)?.headingsOnly)
    assertEquals(BridgeFont("fonts/wii-regular.ttf", "fonts/wii-bold.ttf"), bridgeFont(Theme.PS2, "wii", FontScope.AUTO))
    assertEquals(true, bridgeFont(Theme.PS2, "wii", FontScope.HEADINGS)?.headingsOnly)
  }

  @Test
  fun `the letters of a text take the new font one by one, in no order, each at a turn of its own`() {
    val text = "Pick one of your sessions"
    val turns = text.indices.map { letterTurn(text.hashCode(), it, 14) }
    assertTrue(turns.all { it in 0 until 14 })
    // Spread over the turns, not in the letters' order, and the same every time
    assertTrue(turns.toSet().size >= 8, turns.toString())
    assertTrue(turns != turns.sorted() && turns != turns.sortedDescending())
    assertEquals(turns, text.indices.map { letterTurn(text.hashCode(), it, 14) })
    // Another text, another order
    assertTrue(turns != text.indices.map { letterTurn("Pick one of your sessions!".hashCode(), it, 14) })
  }
}
