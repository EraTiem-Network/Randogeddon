package net.eratiem.randogeddon.shared

import kotlinx.serialization.KSerializer
import net.eratiem.randogeddon.shared.i18n.Language
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * The contract with the Elixir tracker (elixir/apps/tracker) for the tracker's API: each file in contract/tracker/ at
 * the repository's root is a sample of one model as [ApiJson] encodes it. Here each sample object is encoded and
 * compared with its file, and the file decoded back to it; the Elixir side reads the requests' files as its routes
 * read them and writes the answers' as its routes write them
 * (elixir/apps/tracker/test/randogeddon/tracker/contract_test.exs). A model the tracker sends or takes gets its sample
 * on both sides, as its routes come over.
 */
class TrackerContractTest {
  /** From this module's directory, as the other tests here read the repository's files. */
  private val folder = File("../contract/tracker")

  private class Sample<T>(val serializer: KSerializer<T>, val value: T)

  private val pending = "pAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9"
  private val password = "a long and quiet harbour at dawn"
  private val ada = "0b3c7f8e-5a1d-4c2b-9e6f-1a2b3c4d5e6f"
  private val bob = "7d1e2f3a-4b5c-4d6e-8f70-8192a3b4c5d6"
  private val cleo = "3c4d5e6f-7a8b-4c9d-8e0f-1a2b3c4d5e6f"

  private val samples: Map<String, Sample<*>> = mapOf(
    // The login: POST /api/login, its next step, POST /api/login/code, GET /api/login/options
    "login_request.json" to Sample(LoginRequest.serializer(), LoginRequest("Ada", password)),
    "login_step.json" to Sample(LoginStep.serializer(), LoginStep(LoginNext.CODE, pending)),
    "code_request.json" to Sample(CodeRequest.serializer(), CodeRequest("123456", pending)),
    "login_options.json" to Sample(LoginOptions.serializer(), LoginOptions("Authentik", passwordReset = true)),
    "login_options_plain.json" to Sample(LoginOptions.serializer(), LoginOptions()),
    // GET /api/me (and /bridge/me)
    "me.json" to Sample(
      Me.serializer(),
      Me(
        name = "Ada", administrator = true, manages = listOf("brave-otter"), language = Language.DE,
        theme = Theme.OCEAN, themeMode = ThemeMode.DARK, font = "original", fontScope = FontScope.ALL,
        createsSessions = true, timeZone = "Europe/Berlin",
      ),
    ),
    // GET /api/account
    "account_view.json" to Sample(
      AccountView.serializer(),
      AccountView(
        id = "0b3c7f8e-5a1d-4c2b-9e6f-1a2b3c4d5e6f", name = "Ada", email = "ada@example.org",
        pendingEmail = "ada@example.net", autoDelete = AutoDelete.MONTHS_6, deletesAt = 1782864000000,
        administrator = true, twoFactor = true, recoveryCodesLeft = 8, language = Language.DE, theme = Theme.OCEAN,
        themeMode = ThemeMode.DARK, font = "forest", fontScope = FontScope.HEADINGS,
      ),
    ),
    // Two-factor login: its setup and the recovery codes
    "totp_setup.json" to Sample(
      TotpSetup.serializer(),
      TotpSetup(
        "JBSWY3DPEHPK3PXP",
        "otpauth://totp/Randogeddon:Ada?secret=JBSWY3DPEHPK3PXP&issuer=Randogeddon&digits=6&period=30",
        "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 9 9\"><path d=\"M4,4h1v1h-1z\"/></svg>",
        listOf("1"),
      ),
    ),
    "recovery_code_list.json" to Sample(
      RecoveryCodeList.serializer(),
      RecoveryCodeList(listOf("abcd-efgh", "ijkm-npqr")),
    ),
    // An invitation: GET /api/invitations/{token}, POST /api/signup
    "invitation_info.json" to Sample(
      InvitationInfo.serializer(),
      InvitationInfo(true, "newbie@example.org", "Newbie"),
    ),
    "invitation_info_refused.json" to Sample(
      InvitationInfo.serializer(),
      InvitationInfo(
        false, problem = "This link was used already: log in with the name you chose", code = Problem.INVITATION_USED,
      ),
    ),
    "signup_request.json" to Sample(
      SignupRequest.serializer(),
      SignupRequest("iAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9", "Newbie", password, AutoDelete.YEAR_1),
    ),
    // A refusal, worded in the request's language
    "api_error_refusal.json" to Sample(
      ApiError.serializer(),
      ApiError("The name Ada is taken", Problem.NAME_TAKEN, mapOf("name" to "Ada")),
    ),
    "api_error_refusal_de.json" to Sample(
      ApiError.serializer(),
      ApiError("Zu viele falsche Versuche für dieses Konto: Warte ein paar Minuten", Problem.TOO_MANY_ATTEMPTS),
    ),
    // Randogeddon Bridge: a new key, a key listed, the downloads
    "bridge_key.json" to Sample(
      BridgeKey.serializer(),
      BridgeKey("rgb_AbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9", 1782864000000),
    ),
    "bridge_key_view.json" to Sample(
      BridgeKeyView.serializer(),
      BridgeKeyView("1a2b3c4d", 1766217600000, 1782864000000, 1766304000000),
    ),
    "bridge_downloads.json" to Sample(
      BridgeDownloads.serializer(),
      BridgeDownloads(
        "0.26.16",
        listOf(
          BridgeDownload("linux", "amd64", "randogeddon-bridge-0.26.16-linux-amd64", 9437184),
          BridgeDownload("windows", "amd64", "randogeddon-bridge-0.26.16-windows-amd64.exe", 9961472),
        ),
        signed = true,
      ),
    ),
    // GET /api/admin/users: one account
    "admin_user.json" to Sample(
      AdminUser.serializer(),
      AdminUser(
        id = "7d1e2f3a-4b5c-4d6e-8f70-8192a3b4c5d6", name = "Bob", email = "bob@example.org",
        state = AccountState.ACTIVE, administrator = false, sessions = listOf("brave-otter"), createdAt = 1766217600000,
        block = AccountBlock(1766304000000, 1766390400000, "Spoilers in the chat", "Ada"), sessionLimit = 2,
        sessionsRunning = 1, autoDelete = AutoDelete.YEAR_1, deletesAt = 1797753600000, password = true,
        singleSignOn = false, twoFactor = true, language = "en",
      ),
    ),
    // A session's people: GET /api/sessions/{id}/people (and .../watchers), one person, the requests that give,
    // change and add a part, the accounts to pick and someone invited
    "session_people.json" to Sample(
      SessionPeople.serializer(),
      SessionPeople(
        listOf(
          SessionPerson(ada, "Ada", SessionRole.MANAGER, listOf("Ada-HK")),
          SessionPerson(cleo, "Cleo", SessionRole.WATCHER, deleted = true),
          SessionPerson(bob, "Bob", SessionRole.PLAYER, listOf("Bob-SM64", "Couch-Coop")),
        ),
        you = ada,
      ),
    ),
    "session_person.json" to Sample(SessionPerson.serializer(), SessionPerson(cleo, "Cleo", SessionRole.SUPPORT)),
    "add_person_request.json" to Sample(
      AddPersonRequest.serializer(),
      AddPersonRequest(SessionRole.WATCHER, email = "cleo@example.org", suggestedName = "Cleo"),
    ),
    "role_request.json" to Sample(RoleRequest.serializer(), RoleRequest(SessionRole.SUPPORT)),
    "watcher_request.json" to Sample(WatcherRequest.serializer(), WatcherRequest(userId = bob)),
    "user_ref.json" to Sample(UserRef.serializer(), UserRef(bob, "Bob")),
    "user_ref_invited.json" to Sample(UserRef.serializer(), UserRef(cleo, email = "cleo@example.org")),
    // A session's share link: on, just made (with its token, shown once), off
    "share_link_view.json" to Sample(ShareLinkView.serializer(), ShareLinkView(true, "Ada", 1766217600000)),
    "share_link_view_new.json" to Sample(
      ShareLinkView.serializer(),
      ShareLinkView(true, "Ada", 1766217600000, "sAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9"),
    ),
    "share_link_view_off.json" to Sample(ShareLinkView.serializer(), ShareLinkView()),
  )

  @Test
  fun `every fixture has its sample and every sample its fixture`() {
    assertTrue(folder.isDirectory, "No folder ${folder.absolutePath}")
    val files = folder.listFiles { _, name -> name.endsWith(".json") }.orEmpty().map { it.name }.toSet()
    assertEquals(samples.keys, files)
  }

  @Test
  fun `each sample encodes as its fixture and the fixture decodes as the sample`() {
    for ((name, sample) in samples) compare(name, sample)
  }

  private fun <T> compare(name: String, sample: Sample<T>) {
    val text = folder.resolve(name).readText()
    assertEquals(ApiJson.parseToJsonElement(text), ApiJson.encodeToJsonElement(sample.serializer, sample.value), name)
    assertEquals(sample.value, ApiJson.decodeFromString(sample.serializer, text), name)
  }
}
