package net.eratiem.randogeddon.sharedjs

import java.io.File
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import net.eratiem.randogeddon.shared.AccountView
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.BridgeKeyView
import net.eratiem.randogeddon.shared.ForgotHint
import net.eratiem.randogeddon.shared.InvitationInfo
import net.eratiem.randogeddon.shared.LoginNext
import net.eratiem.randogeddon.shared.LoginOptions
import net.eratiem.randogeddon.shared.LoginStep
import net.eratiem.randogeddon.shared.Me
import net.eratiem.randogeddon.shared.RecoveryCodeList
import net.eratiem.randogeddon.shared.ResetView
import net.eratiem.randogeddon.shared.SessionEntry
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.TotpSetup
import net.eratiem.randogeddon.shared.web.homeTarget
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The web app's e2e fixtures of the login, the sessions' page and *Your account* (web/e2e/fixtures/) are what the
 * server sends: each decodes with ApiJson, and also with no unknown key allowed, as in [WatchFixturesTest].
 */
class AppFixturesTest {
  private val strict = Json(ApiJson) { ignoreUnknownKeys = false }
  private val dir = File("../web/e2e/fixtures")

  private fun <T> decode(name: String, serializer: KSerializer<T>): T {
    val text = File(dir, name).readText()
    ApiJson.decodeFromString(serializer, text)
    return strict.decodeFromString(serializer, text)
  }

  @Test
  fun `who is logged in and their sessions decode, and the sessions' page lists them`() {
    val me = decode("me.json", Me.serializer())
    assertEquals("Alice", me.name)
    val sessions = decode("sessions.json", ListSerializer(SessionEntry.serializer()))
    assertEquals(listOf("Testrun", "Nightrun", "Watchrun", "Fridayrun"), sessions.map { it.id })
    assertTrue(me.manages.all { id -> sessions.any { it.id == id && it.myRole == SessionRole.MANAGER } })
    // Two running sessions with slots of hers: the page lists them, even on arriving
    assertNull(homeTarget(sessions, arriving = true))
    assertEquals("Testrun", homeTarget(sessions.take(1), arriving = false))
  }

  @Test
  fun `the account, its bridge keys and its second factor decode`() {
    val account = decode("account.json", AccountView.serializer())
    assertEquals("Alice", account.name)
    assertEquals(2, decode("bridge-keys.json", ListSerializer(BridgeKeyView.serializer())).size)
    val setup = decode("totp-setup.json", TotpSetup.serializer())
    assertTrue(setup.rows.isNotEmpty() && setup.rows.all { it.length == setup.rows.size })
    assertEquals(8, decode("recovery-codes.json", RecoveryCodeList.serializer()).codes.size)
  }

  @Test
  fun `the login's answers decode`() {
    assertEquals("Testprovider", decode("login-options.json", LoginOptions.serializer()).singleSignOn)
    assertEquals(LoginNext.CODE, decode("login-step-code.json", LoginStep.serializer()).next)
    assertEquals(LoginNext.SETUP, decode("login-step-setup.json", LoginStep.serializer()).next)
    val invitation = decode("invitation.json", InvitationInfo.serializer())
    assertTrue(invitation.valid)
    assertEquals("Testplayer", invitation.suggestedName)
    assertTrue(decode("forgot-hint.json", ForgotHint.serializer()).address.isNotEmpty())
    assertEquals("Bob", decode("reset-view.json", ResetView.serializer()).name)
  }
}
