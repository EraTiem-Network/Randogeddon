package net.eratiem.randogeddon.shared.web.manage.admin

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.AccountBlock
import net.eratiem.randogeddon.shared.AccountState
import net.eratiem.randogeddon.shared.AdminUser
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AppSettings
import net.eratiem.randogeddon.shared.ApworldConflict
import net.eratiem.randogeddon.shared.ApworldFile
import net.eratiem.randogeddon.shared.ApworldResult
import net.eratiem.randogeddon.shared.ApworldUpload
import net.eratiem.randogeddon.shared.ArchipelagoInfo
import net.eratiem.randogeddon.shared.AutoDelete
import net.eratiem.randogeddon.shared.FailedLoad
import net.eratiem.randogeddon.shared.GameInfo
import net.eratiem.randogeddon.shared.GameSource
import net.eratiem.randogeddon.shared.InviteRequest
import net.eratiem.randogeddon.shared.RandogeddonVersion
import net.eratiem.randogeddon.shared.ReleaseInfo
import net.eratiem.randogeddon.shared.TimeOut
import net.eratiem.randogeddon.shared.TrackerPackInfo
import net.eratiem.randogeddon.shared.TrackerPackSetting
import net.eratiem.randogeddon.shared.TrackerPackVariant
import net.eratiem.randogeddon.shared.UploadedYaml
import net.eratiem.randogeddon.shared.Versions
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.fileSize

/** The Administrator sections (0.25.9): what the old app's manage/AdminUsers.kt and the others show, check and send. */
class AdminSectionsTest {
  private val t = English
  private val u = English.users
  private val date: (Long) -> String = { "day $it" }

  @Test
  fun `an invitation needs an address and a name that would do`() {
    assertTrue(inviteForm(t, " alice@example.org ", "", busy = false).ready)
    assertFalse(inviteForm(t, "alice@", "", busy = false).ready)
    assertFalse(inviteForm(t, "alice@example.org", "", busy = true).ready)
    val badName = inviteForm(t, "alice@example.org", "Al", busy = false)
    assertFalse(badName.ready)
    assertTrue(badName.nameProblem!!.isNotEmpty())
    assertEquals(
      InviteRequest("alice@example.org", "Alice"),
      ApiJson.decodeFromString(InviteRequest.serializer(), userInviteBody(" alice@example.org ", " Alice ")),
    )
    assertEquals(
      InviteRequest("bob@example.org"),
      ApiJson.decodeFromString(InviteRequest.serializer(), userInviteBody("bob@example.org", " ")),
    )
    assertTrue(addressReady("new@example.org", "old@example.org", busy = false))
    assertFalse(addressReady("old@example.org", "old@example.org", busy = false))
  }

  @Test
  fun `an account's panel lists everything with its label, n_a for what it lacks`() {
    val invited = AdminUser("u-2", email = "erin@example.org", state = AccountState.INVITED, invitationExpiresAt = 50)
    val facts = userFacts(t, invited, default = 2, now = 100, date = date).associate { it.label to it.value }
    assertEquals(u.notAvailable, facts[u.nameLabel])
    assertEquals(u.linkExpired, facts[u.invitationLabel])
    assertEquals(u.notAvailable, facts[u.ownSessionsLabel])
    assertEquals(listOf(NamedPill(u.invitedPill, "accent")), userPills(t, invited))
    val bob = AdminUser(
      "u-1", name = "Bob", email = "bob@example.org", password = true, twoFactor = true, language = "de", createdAt = 7,
      sessionsRunning = 1, autoDelete = AutoDelete.of("2w"),
      block = AccountBlock(1, until = 9, reason = "Spam", by = "Alice"),
    )
    val shown = userFacts(t, bob, default = 3, now = 100, date = date)
    assertEquals(UserFact(u.idLabel, "u-1", copy = true), shown[2])
    val values = shown.associate { it.label to it.value }
    assertEquals(u.sessionsOf(1, 3) + " ${u.theDefault}", values[u.ownSessionsLabel])
    assertEquals("Deutsch", values[u.languageLabel])
    assertEquals(u.passwordLogin, values[u.loginLabel])
    assertEquals("${u.timedOutUntil("day 9")} ${u.keptOutBy("Alice")}", values[u.accessLabel])
    assertEquals(UserFact("", u.keptOutFor("Spam")), shown.last())
    assertEquals(listOf(NamedPill(u.timedOutPill, "warn")), userPills(t, bob))
    assertEquals(u.subtitle(1, 1), usersSubtitle(t, listOf(invited, bob)))
  }

  @Test
  fun `the limits and the settings are checked as typed`() {
    assertEquals(LimitForm(3, ready = true, problem = null), ownLimitForm(t, "3", current = null, busy = false))
    assertFalse(ownLimitForm(t, "3", current = 3, busy = false).ready)
    assertEquals(u.zeroToTwenty, ownLimitForm(t, "21", current = null, busy = false).problem)
    assertNull(ownLimitForm(t, "", current = null, busy = false).problem)
    val fields = settingsFields(AppSettings(1, 0, 30, 20))
    assertEquals(SettingsFields("1", "", "30", "20"), fields)
    assertEquals(AppSettings(1, 0, 30, 20), settingsForm(t, fields).settings)
    val wrong = settingsForm(t, SettingsFields("", "101", "", "0"))
    assertNull(wrong.settings)
    assertEquals(listOf(u.oneToHundred, u.oneToThousand), wrong.problems)
    assertNull(reasonProblem(t, "x".repeat(200)))
    assertTrue(reasonProblem(t, "x".repeat(201))!!.isNotEmpty())
    assertEquals("1d", TimeOut.DAY.code)
    assertEquals(TimeOut.WEEKS_2, timeOutOf("14d"))
    assertEquals("""{"timeOut":"3h","reason":"Spam"}""", accountActionBody(TimeOut.HOURS_3, " Spam "))
    assertEquals("{}", accountActionBody(null, " "))
    assertEquals("/api/admin/users/u-1/session-limit", adminUserPath("u-1", "session-limit"))
  }

  @Test
  fun `the versions show what is known`() {
    assertEquals(listOf("…", "…", RandogeddonVersion.VERSION, "…"), versionLines(t, null).map { it.second })
    assertEquals(
      listOf("1", u.notReachable, RandogeddonVersion.VERSION, u.notReachable),
      versionLines(t, Versions("1")).map { it.second },
    )
  }

  private val info = ArchipelagoInfo(
    releases = listOf(
      ReleaseInfo(
        "0.6.2",
        games = listOf(
          GameInfo("Hollow Knight", GameSource.BUNDLED),
          GameInfo("Celeste", GameSource.UPLOADED, apworld = "celeste.apworld"),
        ),
        failed = listOf(FailedLoad("broken.apworld", "No module")),
      ),
      ReleaseInfo("0.6.1"),
    ),
    apworlds = listOf(
      ApworldFile("celeste.apworld", "0.6.2", GameSource.UPLOADED, size = 2048, version = "1.0"),
      ApworldFile("empty.apworld", "0.6.2", GameSource.UPLOADED),
      ApworldFile("other.apworld", "0.6.1", GameSource.UPLOADED),
    ),
  )

  @Test
  fun `a release shows its games by name, its uploaded files and the others' to try`() {
    val view = releaseView(t, info, null, "", null)!!
    assertEquals(listOf(ReleasePill("0.6.2", true), ReleasePill("0.6.1", false)), view.pills)
    assertEquals(listOf("Celeste", "empty.apworld", "Hollow Knight"), view.chips.map { it.title })
    assertEquals("key", view.chips[0].color)
    assertEquals("celeste.apworld – ${t.fileSize(2048)}", view.chips[0].tip)
    assertEquals("trap", view.chips[1].color)
    assertEquals("muted", view.chips[2].color)
    assertEquals(listOf("celeste.apworld", "empty.apworld"), view.uploaded)
    assertEquals(listOf("other.apworld"), view.others.map { it.file.file })
    assertEquals(1, view.failed.size)
    assertEquals(listOf("Hollow Knight"), releaseView(t, info, null, "", true)!!.chips.map { it.title })
    assertEquals(listOf("Celeste"), releaseView(t, info, null, "celeste.ap", false)!!.chips.map { it.title })
    val older = releaseView(t, info, "0.6.1", "", false)!!
    assertFalse(older.noneYet)
    assertEquals(listOf("celeste.apworld", "empty.apworld"), older.others.map { it.file.file })
    assertTrue(releaseView(t, info.copy(apworlds = emptyList()), null, "", false)!!.noneYet)
    assertNull(releaseView(t, ArchipelagoInfo(), null, "", null))
  }

  @Test
  fun `uploads go in as few requests as the size allows, and what they bring is said`() {
    val big = APWORLD_BATCH_BASE64 / 2
    assertEquals(listOf(listOf(0, 1), listOf(2)), apworldParts(listOf(big, big, 1)))
    assertEquals(listOf(listOf(0), listOf(1)), apworldParts(listOf(APWORLD_BATCH_BASE64, 1)))
    val body = ApiJson.decodeFromString(
      ApworldUpload.serializer(), apworldUploadBody("0.6.2", listOf(UploadedYaml("a.apworld", "QUJD")), replace = true),
    )
    assertEquals("QUJD", body.files.single().base64)
    assertTrue(body.replace)
    assertEquals(
      true to t.apworlds.brings("a.apworld", "A, B"), apworldLine(t, ApworldResult("a.apworld", listOf("A", "B"))),
    )
    assertEquals(
      false to t.apworlds.notAdded("a.apworld", "No"), apworldLine(t, ApworldResult("a.apworld", error = "No")),
    )
    val conflict = ApworldResult("a.apworld", conflict = ApworldConflict(true, "A", "b.apworld"))
    assertEquals(
      listOf(t.apworlds.replacesFile("a.apworld"), t.apworlds.replacesGame("a.apworld", "A", "b.apworld")),
      apworldConflictLines(t, conflict),
    )
    assertEquals(t.sessionAdmin.fileUnreadable("x"), pickProblemText(t, "x", "unreadable", 1))
    assertEquals(
      t.sessionAdmin.fileTooLarge("x", t.fileSize(APWORLD_PICK_BYTES)),
      pickProblemText(t, "x", "too-large", APWORLD_PICK_BYTES),
    )
    assertEquals("ok", uploadPillColor(UploadState.ADDED))
    assertEquals(t.apworlds.pillWaiting, uploadPillTip(t, UploadState.WAITING, null))
  }

  @Test
  fun `a pack's card offers its game, its variants and its use`() {
    val pack = TrackerPackInfo(
      "hk-1.0", "HK Pack", gameName = "Hollow Knight", version = "1.0", suggestion = "Hollow Knight",
      variants = listOf(TrackerPackVariant("", "Standard"), TrackerPackVariant("items", "Items only")),
      matchedWith = "Hollow Knight", maps = 2, images = 2, locations = 100, placed = 80, unmatched = 3,
      notes = listOf("one", "two"),
    )
    val card = packCard(t, pack, listOf("Celeste", "Hollow Knight"), "0.6.2")
    assertEquals("Hollow Knight", card.game)
    assertEquals(
      listOf("" to t.trackerPacks.chooseGame, "Celeste" to "Celeste", "Hollow Knight" to "Hollow Knight"), card.games,
    )
    assertEquals(t.trackerPacks.suggestedTip("Hollow Knight"), card.suggestedTip)
    assertEquals(2, card.variants.size)
    assertTrue(card.inUseEnabled)
    assertNull(card.warning)
    assertEquals(
      listOf(t.trackerPacks.maps(2, 2), t.trackerPacks.places(80, 100), t.trackerPacks.notes(2)),
      card.lines.map { it.text },
    )
    assertEquals("one\ntwo", card.lines.last().tip)
    assertNull(packGameSetting(pack, "Hollow Knight"))
    assertEquals(TrackerPackSetting("Celeste", "", false), packGameSetting(pack, "Celeste"))
    assertEquals(TrackerPackSetting("Hollow Knight", "", true), packUseSetting(pack, true))
    assertEquals(TrackerPackSetting(null, "items", false), packVariantSetting(pack, "items"))
    val none = packCard(t, pack.copy(suggestion = null, gameName = null, matchedWith = null), emptyList(), null)
    assertFalse(none.inUseEnabled)
    assertEquals(t.trackerPacks.namesNoGame, none.warning)
    assertEquals(TrackerPackSetting(null, "", false), packGameSetting(pack.copy(game = "Celeste", inUse = true), ""))
    assertEquals("/api/admin/trackerpacks/hk-1.0", trackerPackPath("hk-1.0"))
    assertEquals("Not now.\nTraceback", withDetail("Not now.", "Traceback"))
    assertEquals("Not now.", withDetail("Not now.", " "))
  }
}
