package net.eratiem.randogeddon.sharedjs

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AppSettings
import net.eratiem.randogeddon.shared.ApworldUpload
import net.eratiem.randogeddon.shared.TimeOut
import net.eratiem.randogeddon.shared.TrackerPackSetting
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.German
import net.eratiem.randogeddon.shared.i18n.fileSize

/** The Administrator sections from the library (0.25.9). */
class AdminTest {
  private val en = texts("en")

  private val usersJson = """[
    {"id": "u-alice", "name": "Alice", "email": "alice@example.org", "administrator": true, "sessions": ["Testrun"]},
    {"id": "u-invited", "email": "newcomer@example.org", "state": "invited"}]"""

  @Test
  fun `the users decode with their pills and facts, the paths and bodies are the old app's`() {
    val users = assertNotNull(decodeAdminUsers(usersJson))
    assertEquals(listOf("Alice", "newcomer@example.org"), users.map { it.label })
    assertTrue(users[1].invited)
    assertEquals("A", users[0].initial)
    assertEquals(English.users.administrator, users[0].pills(en).single().text)
    assertEquals("var(--c-ok)", users[0].pills(en).single().color)
    val own = users[0].facts(en, 1, 0.0).first { it.label == English.users.ownSessionsLabel }
    assertEquals(English.users.noLimit, own.value)
    assertEquals(English.users.subtitle(1, 1), usersSubtitle(en, users))
    assertNull(decodeAdminUsers("{}"))
    assertEquals("/api/admin/users/u-alice/block", adminUserPath("u-alice", "block"))
    assertEquals("""{"email":"bob@example.org","suggestedName":"Bob"}""", userInviteBody(" bob@example.org", "Bob "))
    assertEquals("""{"timeOut":"1d"}""", accountActionBody(defaultTimeOut(), ""))
    assertEquals("""{"reason":"Spam"}""", accountActionBody(null, "Spam"))
    assertEquals("""{}""", sessionLimitBody(null))
    assertEquals("""{"limit":3}""", sessionLimitBody(3))
    assertEquals(English.users.timeOut(TimeOut.HOUR), timeOutChoices(en).first().label)
    assertEquals("1h", timeOutChoices(en).first().value)
    assertTrue(inviteForm(en, "bob@example.org", "", false).ready)
    assertFalse(ownLimitForm(en, "1", 1, false).ready)
  }

  @Test
  fun `the settings are saved only when they changed and fit`() {
    val saved = assertNotNull(
      decodeAppSettings("""{"sessionsPerUser": 1, "gameServers": 0, "idleMinutes": 30, "watchStreams": 20}"""),
    )
    assertEquals("", saved.servers)
    assertFalse(settingsForm(en, saved, "1", "", "30", "20", false).ready)
    val changed = settingsForm(en, saved, "2", "", "30", "20", false)
    assertTrue(changed.ready)
    assertEquals(AppSettings(2, 0, 30, 20), ApiJson.decodeFromString(AppSettings.serializer(), changed.body!!))
    val wrong = settingsForm(en, saved, "2", "0", "30", "20", false)
    assertFalse(wrong.ready)
    assertContentEquals(arrayOf(English.users.oneToHundred), wrong.problems)
    assertEquals("…", versionLines(en, null).first().value)
    assertEquals("1.0", versionLines(en, decodeVersions("""{"tracker": "1.0"}""")).first().value)
  }

  @Test
  fun `a release's chips, an upload's parts and answers`() {
    val info = assertNotNull(
      decodeArchipelagoInfo(
        """{"releases": [{"version": "0.6.2", "games": [{"game": "Hollow Knight", "source": "bundled"},
          {"game": "Testgame", "source": "uploaded", "apworld": "testgame.apworld"}]}, {"version": "0.6.1"}],
          "apworlds": [{"file": "testgame.apworld", "release": "0.6.2", "source": "uploaded", "version": "1.0"},
          {"file": "old.apworld", "release": "0.6.1", "source": "uploaded"}]}""",
      ),
    )
    val view = assertNotNull(releaseView(en, info, null, "", "all"))
    assertEquals("0.6.2", view.version)
    assertContentEquals(arrayOf("Hollow Knight", "Testgame"), view.chips.map { it.title }.toTypedArray())
    assertEquals("var(--c-key)", view.chips[1].color)
    assertTrue(view.chips[1].uploaded)
    assertEquals("bundled:Hollow Knight", view.chips[0].key)
    assertEquals("""{"release":"0.6.2","from":"0.6.1","file":"old.apworld"}""", view.others.single().tryBody("0.6.2"))
    assertEquals(1, assertNotNull(releaseView(en, info, null, "", "bundled")).chips.size)
    assertEquals(listOf(listOf(0, 1)), apworldParts(arrayOf(4, 4)).map { it.toList() })
    val upload = ApiJson.decodeFromString(
      ApworldUpload.serializer(), apworldUploadBody("0.6.2", arrayOf("a.apworld"), arrayOf("QQ=="), false),
    )
    assertEquals("QQ==", upload.files.single().base64)
    val results = assertNotNull(
      decodeApworldResults(en, """{"results": [{"file": "a.apworld", "games": ["A"]},
        {"file": "b.apworld", "conflict": {"sameFile": true}}]}"""),
    )
    assertTrue(results[0].ok)
    assertEquals(English.apworlds.brings("a.apworld", "A"), results[0].line)
    assertTrue(results[1].conflict)
    assertContentEquals(arrayOf(English.apworlds.replacesFile("b.apworld")), results[1].conflictLines)
    assertEquals("var(--c-warn)", adminUploadPillColor("CHECKING"))
    assertEquals(English.apworlds.pillAsking, adminUploadPillTip(en, "ASKING", null))
    assertEquals(German.sessionAdmin.fileUnreadable("x"), adminPickProblem(texts("de"), "x", "unreadable", 1.0))
  }

  @Test
  fun `the icons and the packs`() {
    val list = assertNotNull(
      decodeGameIconList(
        en,
        """{"icons": [{"game": "Hollow Knight", "file": "a.png", "type": "image/png", "width": 16, "height": 16,
          "size": 900, "hash": "a"}], "missing": ["Super Metroid"]}""",
      ),
    )
    assertEquals("HK", list.icons.single().initials)
    assertEquals(English.gameIcons.sized(16, 16, English.fileSize(900L)), list.icons.single().sized)
    assertEquals("Super Metroid", list.missing.single().game)
    assertEquals(English.gameIcons.added("A"), gameIconOutcome(en, "A", """{"icons": []}""")?.text)
    assertEquals(false, gameIconOutcome(en, "A", """{"error": "Too small"}""")?.ok)
    assertContentEquals(arrayOf(128, 64), compactSize(512, 256))
    val detail = adminErrorDetail("""{"message": "x", "detail": "Traceback"}""")
    assertEquals("Not now.\nTraceback", adminWithDetail("Not now.", detail))
    val packs = assertNotNull(
      decodeTrackerPackList(
        """{"packs": [{"id": "p-1.0", "name": "P", "version": "1.0", "suggestion": "Hollow Knight"}],
          "games": ["Hollow Knight"], "release": "0.6.2"}""",
      ),
    )
    val pack = packs.packs.single()
    val card = pack.card(en, packs.games, packs.release)
    assertEquals("Hollow Knight", card.game)
    assertNotNull(card.suggestedTip)
    assertNull(pack.gameBody("Hollow Knight"))
    val setting = TrackerPackSetting.serializer()
    assertEquals(TrackerPackSetting(null, "", false), ApiJson.decodeFromString(setting, pack.gameBody("")!!))
    assertEquals(TrackerPackSetting("Hollow Knight", "", true), ApiJson.decodeFromString(setting, pack.useBody(true)))
    assertEquals("/api/admin/trackerpacks/p-1.0", trackerPackPath("p-1.0"))
    val result = assertNotNull(
      decodeTrackerPackResult(en, """{"file": "p.zip", "conflict": {"id": "p-1.0", "name": "P"}}"""),
    )
    assertEquals("p-1.0", result.conflict?.id)
    assertFalse(result.ended.ok)
  }

  @Test
  fun `the texts are the language's, by the same names`() {
    val de = adminTexts(texts("de"))
    assertEquals(German.users.title, de.users.title)
    assertEquals(German.users.timeOut(TimeOut.WEEK), de.users.timeOut("7d"))
    assertEquals(German.apworlds.removeCount(2), de.apworlds.removeCount(2))
    assertEquals(German.gameIcons.notAnImage, de.gameIcons.notAnImage)
    assertEquals(German.trackerPacks.named("P", null), de.trackerPacks.named("P", null))
    assertEquals(German.tips.invite, de.tips.invite)
    assertEquals("/api/admin/apworlds", adminLimits().apworldsPath)
    assertEquals(64.0 * 1024 * 1024, adminLimits().apworldBytes)
  }
}
