package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import net.eratiem.randogeddon.shared.AutoDelete
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.SessionStatus
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.German
import net.eratiem.randogeddon.shared.i18n.Language
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** What the login, the top card, the sessions' page and *Your account* take from the library. */
class AppTest {
  private val en = texts("en")
  private val token = "AbCdEfGh_ij-KLmn0123"

  private val sessionsJson = """
    [
      {"id": "Testrun", "seedName": "1", "title": "Thursday Testrun", "status": "live", "createdAt": 1000,
       "mySlots": ["Alice"], "myRole": "player", "slots": 3, "percent": 30.0, "online": 1, "somethingNew": 1},
      {"id": "Fridayrun", "seedName": "2", "title": "Friday Run", "status": "ended", "createdAt": 1000,
       "finishedAt": 2000, "mySlots": ["Alice"], "myRole": "player", "slots": 2, "percent": 100.0},
      {"id": "Otherrun", "seedName": "3", "title": "Other", "status": "live"}
    ]
  """.trimIndent()

  private val sessions = assertNotNull(decodeSessions(sessionsJson))
  private val me = assertNotNull(decodeMe("""{"name": "Alice", "theme": "ocean", "themeMode": "dark"}"""))

  private fun json(text: String): JsonObject = Json.parseToJsonElement(text).jsonObject

  @Test
  fun `every hash is the old app's page`() {
    assertEquals("home", parseRoute("").kind)
    assertEquals("home", parseRoute("#/").kind)
    assertEquals("dashboard", parseRoute("#/Testrun").kind)
    assertEquals("Testrun", parseRoute("#/Testrun").id)
    assertEquals("dashboard", parseRoute("#/Testrun/anything").kind)
    assertEquals("spoiler", parseRoute("#/Testrun/spoiler").kind)
    assertFalse(parseRoute("#/Testrun/spoiler").fromAdmin)
    assertTrue(parseRoute("#/manage/Testrun/spoiler").fromAdmin)
    assertEquals("manage", parseRoute("#/admin").kind)
    assertNull(parseRoute("#/manage").id)
    assertEquals("+new", parseRoute("#/manage/new").id)
    assertEquals("settings", parseRoute("#/settings").kind)
    assertEquals("settings", parseRoute("#/settings/more").kind)
    assertEquals(token, parseRoute("#/invite/$token").token)
    assertEquals("email", parseRoute("#/email/$token").kind)
    assertEquals("reset", parseRoute("#/reset/$token").kind)
    assertEquals("watch", parseRoute("#/watch/$token").kind)
    for (hash in listOf("#/login/$token", "#/login-problem", "#/invite", "#/reset/a%2Fb", "#/..")) {
      assertEquals("home", parseRoute(hash).kind, hash)
    }
    assertEquals("#/Testrun", dashboardHash("Testrun"))
    assertEquals("#/manage", panelHash(null))
    assertEquals("#/manage/Testrun", panelHash("Testrun"))
    assertTrue(loginLink("#/login/$token"))
    assertTrue(loginLink("#/login-problem"))
    assertFalse(loginLink("#/settings"))
    assertTrue(loginProblemLink("#/login-problem"))
  }

  @Test
  fun `who is logged in and their sessions decode with their defaults`() {
    assertEquals("Alice", me.name)
    assertFalse(me.administrator)
    assertEquals("ocean", me.theme)
    assertEquals("dark", me.themeMode)
    assertNull(me.language)
    assertEquals("auto", me.fontScope)
    assertNull(decodeMe("""{"nobody": true}"""))
    assertEquals(listOf("Testrun", "Fridayrun", "Otherrun"), sessions.map { it.id })
    assertEquals("ended", sessions[1].status)
    assertFalse(sessions[1].running)
    assertNull(sessions[2].myRole)
    assertNull(decodeSessions("{}"))
    // One running session with her slot: it opens by itself when she arrives, not when she asks for the list
    assertEquals("Testrun", homeTarget(sessions, arriving = true))
    assertNull(homeTarget(sessions, arriving = false))
    assertTrue(knownSession(sessions, "Otherrun"))
    assertFalse(knownSession(sessions, "Nightrun"))
    assertEquals(en.common.allYourSessions, toSessions(en, sessions))
  }

  @Test
  fun `the top card switches between her sessions`() {
    val home = hero(en, me, sessions, null, home = true)
    assertTrue(home.switches)
    assertEquals(listOf("", "Testrun", "Fridayrun"), home.options.map { it.value })
    assertEquals(English.frame.allSessions, home.options[0].label)
    assertEquals("live · 30.0% · Alice", home.options[1].detail)
    assertEquals(English.frame.pickOneOfYourSessions, home.line)
    assertFalse(home.newSessionHint)
    // Watching another one: it is in the switch too, and no line
    val watching = hero(en, me, sessions, "Otherrun", home = false)
    assertEquals(listOf("", "Testrun", "Fridayrun", "Otherrun"), watching.options.map { it.value })
    assertNull(watching.line)
    // No session at all, but she may create one: the bubble, on the sessions' page only
    val creator = assertNotNull(decodeMe("""{"name": "Bob", "createsSessions": true}"""))
    assertTrue(hero(en, creator, emptyArray(), null, home = true).newSessionHint)
    assertFalse(hero(en, creator, emptyArray(), null, home = false).newSessionHint)
    assertFalse(hero(en, creator, null, null, home = true).newSessionHint)
    assertEquals(English.frame.noSession, hero(en, creator, emptyArray(), null, home = true).heading)
    assertNull(panelTarget(me, sessions, "Testrun"))
  }

  @Test
  fun `the sessions' page groups her own, running first`() {
    val groups = sessionGroups(sessions, en)
    assertEquals(listOf(English.sessions.running, English.sessions.finished), groups.map { it.title })
    val card = groups[0].cards.single()
    assertEquals("Thursday Testrun", card.title)
    assertEquals("live", card.status)
    assertEquals("var(--c-ok)", card.statusColor)
    assertEquals("30.0%", card.percent)
    assertEquals(0.3, card.fraction)
    assertEquals("Your slots: Alice · 1 online", card.people)
    assertTrue(card.place.startsWith("Testrun · since "))
    assertEquals("var(--c-muted)", groups[1].cards.single().statusColor)
    assertEquals(3, pickerColumns(2000.0))
  }

  @Test
  fun `the account decodes, and its choices are worded`() {
    val account = assertNotNull(decodeAccount("""{"id": "1", "name": "Alice", "autoDelete": "never"}"""))
    assertEquals("never", account.autoDelete)
    assertFalse(account.twoFactor)
    assertEquals(English.account.staysUntilChanged, deletionLine(en, account))
    assertEquals(listOf("2w", "4w", "3m", "6m", "1y", "never"), autoDeleteChoices(en).map { it.value })
    assertEquals("Never", signupDeleteChoices(en).last().label)
    assertEquals("Nie", signupDeleteChoices(texts("de")).last().label)
    assertEquals(listOf("", "en", "de"), languageChoices(en, "de-AT").map { it.value })
    assertEquals(English.account.automatic(Language.DE), languageChoices(en, "de").first().label)
    assertEquals("", fontChoices(en, "ocean").first().value)
    assertEquals("original", fontChoices(en, "ocean")[1].value)
    assertTrue(fontScopeOffered("ocean", null))
    assertFalse(fontScopeOffered("randogeddon", null))
    val groups = themeGroups(en)
    assertEquals("randogeddon", groups.first().themes.first())
    assertEquals(themes().size, groups.sumOf { it.themes.size })
    val swatch = themeSwatch("ocean", dark = true)
    assertTrue(swatch.background.startsWith("#"))
    assertEquals(6, swatch.colors.size)
    assertEquals(en.account.nameSubtitle, English.account.nameSubtitle)
    assertTrue(nameReady("Alice_2", "Alice"))
    assertNotNull(nameProblem(en, "a", "Alice"))
    assertTrue(emailReady("alice@example.org"))
    val keys = assertNotNull(decodeBridgeKeys("""[{"id": "k", "createdAt": 0, "expiresAt": 0}]"""))
    assertTrue(keys.single().line(en).contains("not used yet"))
    val setupJson = """{"secret": "ABCDEFGH", "uri": "u", "svg": "s", "rows": ["10", "01"]}"""
    val setup = assertNotNull(decodeTotpSetup(setupJson))
    assertEquals("ABCD EFGH", setup.secret)
    assertEquals(listOf("10", "01"), setup.rows.toList())
    assertEquals(listOf("a", "b"), decodeRecoveryCodes("""{"codes": ["a", "b"]}""")?.toList())
    assertEquals("alice@example.org", decodeConfirmedEmail("""{"email": "alice@example.org"}"""))
    assertEquals("Europe/Berlin", timeZoneToTell("Europe/Berlin", null))
    assertTrue("ap-feed-visible" in forgottenSettings())
  }

  @Test
  fun `the login's answers decode`() {
    val step = assertNotNull(decodeLoginStep("""{"next": "setup", "pending": "p"}"""))
    assertEquals("setup", step.next)
    assertEquals("p", step.pending)
    assertNull(decodeLoginStep(""))
    val options = decodeLoginOptions("""{"singleSignOn": "Testprovider", "passwordReset": true}""")
    assertEquals("Testprovider", options.singleSignOn)
    assertTrue(options.passwordReset)
    val none = decodeLoginOptions("not json")
    assertNull(none.singleSignOn)
    assertFalse(none.passwordReset)
    val invitation = assertNotNull(decodeInvitation("""{"valid": false, "problem": "Used already"}"""))
    assertFalse(invitation.valid)
    assertEquals("Used already", invitation.problem)
    assertEquals("a•••@e•••.org", decodeForgotHint("""{"address": "a•••@e•••.org"}"""))
    assertEquals("Bob", decodeResetName("""{"name": "Bob"}"""))
    assertEquals(12, passwordMinLength())
    assertEquals(3, nameMinLength())
    assertEquals(32, nameMaxLength())
    assertEquals(254, accountMaxLength())
  }

  @Test
  fun `the requests' bodies are the API's`() {
    val login = json(loginBody("Alice", "secret secret"))
    assertEquals("Alice", login["username"]?.jsonPrimitive?.content)
    assertEquals("secret secret", login["password"]?.jsonPrimitive?.content)
    assertEquals("p", json(codeBody("123456", "p"))["pending"]?.jsonPrimitive?.content)
    assertEquals("p", json(pendingBody("p"))["pending"]?.jsonPrimitive?.content)
    assertEquals(token, json(linkBody(token))["token"]?.jsonPrimitive?.content)
    assertEquals(token, json(tokenBody(token))["token"]?.jsonPrimitive?.content)
    val signup = json(signupBody(token, "Testplayer", "pw", "3m"))
    assertEquals("3m", signup["autoDelete"]?.jsonPrimitive?.content)
    assertEquals("Testplayer", signup["name"]?.jsonPrimitive?.content)
    assertEquals("old", json(passwordChangeBody("old", "new"))["current"]?.jsonPrimitive?.content)
    assertEquals("Alice", json(forgotBody("Alice"))["account"]?.jsonPrimitive?.content)
    assertEquals("a@b.c", json(forgotSendBody("Alice", "a@b.c"))["email"]?.jsonPrimitive?.content)
    assertEquals("pw", json(resetBody(token, "pw"))["password"]?.jsonPrimitive?.content)
    assertEquals("Bob", json(nameBody("Bob"))["name"]?.jsonPrimitive?.content)
    assertEquals("a@b.c", json(emailBody("a@b.c"))["email"]?.jsonPrimitive?.content)
    assertEquals("de", json(languageBody("de"))["language"]?.jsonPrimitive?.content)
    assertEquals("ocean", json(themeBody("ocean", "dark"))["theme"]?.jsonPrimitive?.content)
    assertEquals("dark", json(themeBody("ocean", "dark"))["mode"]?.jsonPrimitive?.content)
    assertEquals("headings", json(fontBody("nes", "headings"))["scope"]?.jsonPrimitive?.content)
    assertEquals("1y", json(autoDeleteBody("1y"))["autoDelete"]?.jsonPrimitive?.content)
    assertEquals("Europe/Berlin", json(timeZoneBody("Europe/Berlin"))["zone"]?.jsonPrimitive?.content)
  }

  @Test
  fun `a refusal is worded as the app words it, and an ended login is told apart`() {
    val wrong = """{"message": "Wrong name or password.", "code": "WRONG_LOGIN"}"""
    assertEquals("Wrong name or password.", serverMessage(wrong))
    assertEquals(
      German.problems.text(Problem.WRONG_LOGIN, emptyMap()),
      errorText(texts("de"), 401, wrong),
    )
    assertEquals(English.common.failed(502), errorText(en, 502, "<html>"))
    assertEquals("As the server says", errorText(en, 400, """{"message": "As the server says"}"""))
    assertNull(serverMessage("<html>"))
    assertTrue(passwordRefused("""{"message": "Too short", "code": "PASSWORD_TOO_SHORT"}"""))
    assertFalse(passwordRefused(wrong))
    assertTrue(loginEnded(401, """{"message": "Not logged in", "code": "NOT_LOGGED_IN"}"""))
    assertFalse(loginEnded(401, wrong))
    assertFalse(loginEnded(403, """{"message": "Not logged in", "code": "NOT_LOGGED_IN"}"""))
  }

  @Test
  fun `the texts have the login's, the sessions' and the account's groups`() {
    assertEquals(English.login.logIn, en.login.logIn)
    assertEquals(German.login.sso("Testprovider"), texts("de").login.sso("Testprovider"))
    assertEquals(English.sessions.status(SessionStatus.PAUSED), en.sessions.status("paused"))
    assertEquals(English.account.autoDelete(AutoDelete.WEEKS_2), en.account.autoDelete("2w"))
    assertEquals(English.frame.loggedInAs("Alice"), en.frame.loggedInAs("Alice"))
    assertEquals(English.panel.title, en.panel.title)
    assertEquals(listOf("en", "de"), languages().map { it.value })
  }
}
