package net.eratiem.randogeddon.sharedjs

import java.io.File
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import net.eratiem.randogeddon.shared.AccountState
import net.eratiem.randogeddon.shared.AdminUser
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AppSettings
import net.eratiem.randogeddon.shared.ArchipelagoInfo
import net.eratiem.randogeddon.shared.GameIconAdminList
import net.eratiem.randogeddon.shared.GameSource
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.TrackerPackList
import net.eratiem.randogeddon.shared.Versions
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.web.manage.admin.releaseView
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The web app's e2e fixtures of the Administrator sections (web/e2e/fixtures/admin-*.json, 0.25.9) are what the
 * server sends: each decodes with ApiJson, and also with no unknown key allowed, as in [ManageFixturesTest]; the games
 * are the session's (summary.json).
 */
class AdminFixturesTest {
  private val strict = Json(ApiJson) { ignoreUnknownKeys = false }
  private val dir = File("../web/e2e/fixtures")

  private fun <T> decode(name: String, serializer: KSerializer<T>): T {
    val text = File(dir, name).readText()
    ApiJson.decodeFromString(serializer, text)
    return strict.decodeFromString(serializer, text)
  }

  private val games = decode("summary.json", Summary.serializer()).players.map { it.game }.toSet()

  @Test
  fun `the users are an Administrator, an account, one kept out and one invited`() {
    val users = decode("admin-users.json", ListSerializer(AdminUser.serializer()))
    assertEquals(listOf("Alice", "Bob", "Testplayer", null), users.map { it.name })
    assertTrue(users[0].administrator)
    assertNull(users[2].block?.until)
    assertEquals(AccountState.INVITED, users[3].state)
    assertTrue(users.all { it.email!!.endsWith("@example.org") })
    assertEquals(AppSettings(1, 8, 30, 0), decode("admin-settings.json", AppSettings.serializer()))
    assertNotNull(decode("admin-versions.json", Versions.serializer()).gateway)
  }

  @Test
  fun `the APWorlds have a bundled, an uploaded, a manual one and another release's`() {
    val info = decode("admin-apworlds.json", ArchipelagoInfo.serializer())
    assertEquals(listOf("0.6.2", "0.6.1"), info.releases.map { it.version })
    assertEquals(setOf(GameSource.UPLOADED, GameSource.MANUAL), info.apworlds.map { it.source }.toSet())
    val view = assertNotNull(releaseView(English, info, null, "", null))
    assertEquals(listOf("oldgame.apworld"), view.others.map { it.file.file })
    assertEquals(listOf("testgame.apworld"), view.uploaded)
    assertTrue(info.releases[0].games.filter { it.source == GameSource.BUNDLED }.all { it.game in games })
  }

  @Test
  fun `the icons and the packs are the session's games`() {
    val icons = decode("admin-gameicons.json", GameIconAdminList.serializer())
    assertTrue(games.containsAll(icons.missing + icons.icons.map { it.game }))
    val packs = decode("admin-trackerpacks.json", TrackerPackList.serializer())
    assertTrue(games.containsAll(packs.games))
    assertTrue(packs.packs.any { it.inUse } && packs.packs.any { it.game == null && it.suggestion != null })
  }
}
