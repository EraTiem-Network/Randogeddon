package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.RandogeddonVersion
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeMode
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.German
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertSame
import kotlin.test.assertTrue

class ExportsTest {
  @Test
  fun `the version is the build's`() {
    assertEquals(RandogeddonVersion.VERSION, version)
  }

  @Test
  fun `every theme is there, by its code, with both names and its font`() {
    val themes = themes()
    assertEquals(Theme.entries.map { it.code }, themes.map { it.id })
    for ((info, theme) in themes.zip(Theme.entries)) {
      assertEquals(English.account.theme(theme), info.nameEn)
      assertEquals(German.account.theme(theme), info.nameDe)
      assertTrue(info.fontFamily.isNotBlank(), info.id)
    }
    val default = themes.first { it.id == defaultTheme() }
    assertEquals(ORIGINAL_FONT_FAMILY, default.fontFamily)
    assertEquals("own", default.group)
    val nes = themes.first { it.id == "nes" }
    assertEquals("Press Start 2P", nes.fontFamily)
    assertEquals(0.75, nes.fontScale)
    assertTrue(nes.fontDisplay)
    assertEquals("xbox-series", themes.first { it.nameEn == "Xbox Series X|S" }.id)
  }

  @Test
  fun `the mode button goes light, dark, automatic`() {
    assertEquals("dark", nextMode("light"))
    assertEquals("auto", nextMode("dark"))
    assertEquals("light", nextMode("auto"))
    assertEquals(ThemeMode.DEFAULT.next.code, nextMode("sideways"))
  }

  @Test
  fun `texts are the language's, by the same names`() {
    val de = texts("de")
    assertEquals("de", de.language)
    assertEquals(German.common.save, de.common.save)
    assertEquals(German.account.modeLabel, de.account.modeLabel)
    assertEquals(German.account.mode(ThemeMode.DARK), de.account.mode("dark"))
    assertEquals(German.account.theme(Theme.OCEAN), de.account.theme("ocean"))
    assertEquals(German.common.failed(503), de.common.failed(503))
    assertEquals("Schließen", de.dialogs.close)
    assertEquals(German.dialogs.close, de.dialogs.close)
    assertEquals("Neu starten", de.panel.restart)
    assertEquals("Close", texts("en").dialogs.close)
    assertEquals("Restart", texts("en").panel.restart)
    assertEquals(English.panel.confirm(restart = true), texts("en").panel.confirm(true))
    assertSame(de, texts("de"))
    assertEquals("de", texts("de-AT").language)
    assertEquals("en", texts("fr").language)
    assertFailsWith<IllegalArgumentException> { de.account.mode("sideways") }
  }

  @Test
  fun `JavaScript sees the texts by their names`() {
    val en: dynamic = texts("en")
    assertEquals(English.account.modeLabel, en.account.modeLabel)
    assertEquals(English.account.mode(ThemeMode.AUTO), en.account.mode("auto"))
    assertEquals(English.common.cancel, en.common.cancel)
    assertEquals(English.dialogs.close, en.dialogs.close)
    assertEquals(English.panel.send, en.panel.send)
    assertEquals(English.sessionAdmin.invitedName("Erin"), en.sessionAdmin.invitedName("Erin"))
    assertEquals(English.spoiler.title, en.spoiler.title)
    assertEquals(English.sessionAdmin.pastSessions, en.sessionAdmin.pastSessions)
    assertEquals(English.tips.dashboard, en.tips.dashboard)
    val admin: dynamic = adminTexts(texts("en"))
    assertEquals(English.users.invite, admin.users.invite)
    assertEquals(English.apworlds.removeCount(2), admin.apworlds.removeCount(2))
    val newSession: dynamic = newSessionTexts(texts("en"))
    assertEquals(English.sessionAdmin.cancelGeneration, newSession.cancelGeneration)
    assertEquals(English.sessionAdmin.lockLocked, newSession.lock("locked"))
    assertEquals(English.tips.lockSwitch, newSessionTips(texts("en")).lockSwitch)
    val theme: dynamic = themes()[0]
    assertEquals("randogeddon", theme.id)
  }
}
