package net.eratiem.randogeddon.shared.i18n

import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.PasswordRules
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.Problem.*
import net.eratiem.randogeddon.shared.Refusal
import net.eratiem.randogeddon.shared.SessionIds
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.UserNames

/** The server's refusals, worded: every [Problem] with its values ([args], by name). */
interface ProblemTexts {
  fun text(problem: Problem, args: Map<String, String>): String

  /** What the tracker says on the dashboard while it can't follow the game server ([refused]: it was turned away). */
  fun trackerError(refused: Boolean, detail: String): String
}

fun ProblemTexts.text(refusal: Refusal): String = text(refusal.problem, refusal.args)

/** The value [key] of [args]; empty if it's missing (a text never fails over it). */
private fun Map<String, String>.v(key: String): String = this[key].orEmpty()

/** Roles named in a list (`manager,support`), worded by [people]. */
private fun roles(people: PeopleTexts, codes: String, or: String): String =
  codes.split(',').mapNotNull { code -> SessionRole.entries.firstOrNull { it.code == code } }
    .joinToString(" $or ") { people.role(it) }

private fun action(cheats: CheatTexts, name: String): String =
  CheatAction.entries.firstOrNull { it.name == name }?.let { cheats.action(it) } ?: name

internal object EnglishProblems : ProblemTexts {
  override fun trackerError(refused: Boolean, detail: String) =
    if (refused) "The game server refused the tracker: $detail" else "The tracker can't reach the game server: $detail"

  override fun text(problem: Problem, args: Map<String, String>): String {
    fun a(key: String) = args.v(key)
    return when (problem) {
      NOT_POSSIBLE -> "Not possible"
      NOT_LOGGED_IN -> "Not logged in"
      NOT_PART -> "${a("name")} is not part of session ${a("id")}"
      ONLY_ADMINISTRATORS -> "Only Administrators can do this"
      ONLY_ROLES -> "Only the session's ${roles(EnglishPeople, a("roles"), "or")} can do this"
      NEEDS_TWO_FACTOR -> "Administrators need two-factor login: set it up under Your account first"
      ADMINISTRATOR_USE_SSO -> "Administrators log in with ${a("provider")}: log out and use its button"
      ADMINISTRATOR_PASSWORD -> "Administrators log in with ${a("provider")}"
      GATEWAY_ANSWERED -> "The gateway answered ${a("status")}"
      GATEWAY_REFUSED -> "The gateway refused it"
      GATEWAY_UNREACHABLE -> "The gateway can't be reached"
      OUTPUT -> "It didn't work:"
      OTHER_SITE -> "Refused: the request came from another site's page"
      WRONG_LOGIN -> "Wrong name or password"
      WRONG_CODE -> "That code isn't right"
      CODE_MISMATCH -> "That code isn't right: check the authenticator's clock, or scan again"
      LOGIN_EXPIRED -> "The login has expired: log in again"
      LINK_GONE -> "This link no longer works: ask for a new one"
      TWO_FACTOR_ON -> "Two-factor login is on already"
      SET_UP_FIRST -> "Set it up first"
      ADMINISTRATORS_NEED_TWO_FACTOR -> "Administrators need two-factor login"
      NO_SSO -> "No single sign-on here"
      WRONG_TOKEN -> "Wrong token"
      NO_SUBJECT -> "No subject"
      SSO_EXPIRED -> "The login has expired: start it again"
      SSO_FAILED -> "The login didn't work: start it again"
      SSO_LINKED_ELSEWHERE -> "${a("name")} is linked to another login"
      SSO_NOT_ADMINISTRATOR -> "Only Randogeddon's Administrators log in this way; players log in with their name and password"
      SSO_CANCELLED -> "The login was cancelled"
      SSO_NOT_HERE -> "The login didn't start here: start it again"
      SSO_UNREACHABLE -> "The login didn't work: ${a("provider")} can't be reached"
      NAME_OR_ADDRESS -> "Type your account's name or e-mail address (at most ${a("max")} characters)"
      ADDRESS_INVITED -> "${a("address")} is invited already (send the link again instead)"
      ADDRESS_OF -> "${a("address")} is the address of ${a("name")}"
      ADDRESS_HAS_ACCOUNT -> "That address has an account: pick them by name"
      NO_ADDRESS -> "No address"
      ADDRESS_OTHER_ACCOUNT -> "${a("address")} belongs to another account"
      ADDRESS_OTHER_ACCOUNT_NOW -> "${a("address")} belongs to another account now"
      INVITATION_UNKNOWN -> "This link doesn't work: it was replaced by a newer one, or never existed"
      INVITATION_USED -> "This link was used already: log in with the name you chose"
      INVITATION_EXPIRED -> "This link has expired: ask an Administrator for a new one"
      SIGNED_UP_ALREADY -> "You signed up already: log in"
      LINK_DOESNT_WORK -> "This link doesn't work"
      NAME_TAKEN -> "The name ${a("name")} is taken"
      ACCOUNT_GONE -> "The account is gone"
      WRONG_PASSWORD -> "The current password is wrong"
      SAME_ADDRESS -> "That's your address already"
      MAIL_FAILED -> "The mail to ${a("address")} couldn't be sent (${a("reason")}); try again"
      INVITATION_FAILED -> "The invitation to ${a("address")} couldn't be sent (${a("reason")}); try again"
      CONFIRMATION_GONE -> "This link no longer works: ask for a new one in your settings"
      DELETED_WITH_SSO -> "Your account is deleted when your ${a("provider")} account is"
      NO_ACCOUNT -> "No such account"
      SIGNED_UP -> "${a("name")} signed up already"
      NOT_AN_ADDRESS -> "Not an e-mail address: ${a("address")}"
      NAME_TOO_SHORT -> "The name needs at least ${UserNames.MIN_LENGTH} characters"
      NAME_TOO_LONG -> "The name can have at most ${UserNames.MAX_LENGTH} characters"
      NAME_CHARACTERS -> "The name may only contain letters (A–Z, a–z), digits and _"
      NAME_RESERVED -> "That name is reserved"
      NAME_UNWANTED -> "That name isn't allowed here: pick another one"
      PASSWORD_TOO_SHORT -> "The password needs at least ${PasswordRules.MIN_LENGTH} characters"
      PASSWORD_TOO_LONG -> "The password can have at most ${PasswordRules.MAX_LENGTH} characters"
      PASSWORD_HAS_NAME -> "The password contains your name or e-mail address: choose a longer phrase of unrelated words, or " +
        "let a password manager make one"
      PASSWORD_TOO_SIMPLE -> "The password is too easy to guess (a repeat, a run of keys, or a common word with digits): " +
        "choose a longer phrase of unrelated words, or let a password manager make one"
      MANAGED_BY_SSO -> "Your ${a("provider")} account holds this: change it there"
      BRIDGE_KEY_GONE -> "This key has ended or expired: create a new one under Your connection"
      ID_TOO_SHORT -> "The session ID needs at least ${SessionIds.MIN_LENGTH} characters"
      ID_TOO_LONG -> "The session ID can have at most ${SessionIds.MAX_LENGTH} characters"
      ID_LETTER_FIRST -> "The session ID must start with a letter (a–z)"
      ID_CHARACTERS -> "The session ID may only contain a–z, 0–9 and -"
      ID_TRAILING_DASH -> "The session ID must not end with -"
      ID_DOUBLE_DASH -> "The session ID must not contain --"
      ID_RESERVED -> "${a("id")} is reserved"
      ID_UNWANTED -> "That session ID isn't allowed here: pick another one"
      ID_TAKEN -> "There is a session ${a("id")} already"
      NO_SESSION -> "No session ${a("id")}"
      ONLY_ADMINISTRATORS_CREATE -> "Only Administrators create sessions here"
      ONLY_ADMINISTRATORS_REOPEN -> "Only Administrators reopen sessions here"
      NO_SUCH_FONT -> "There is no such font"
      NO_SUCH_TIME_ZONE -> "There is no such time zone"
      ACCOUNT_TIMED_OUT -> "An Administrator has timed your account out until ${a("until")}." + a("reason").let { if (it.isEmpty()) "" else " Reason: $it" }
      ACCOUNT_SUSPENDED -> "An Administrator has suspended your account." + a("reason").let { if (it.isEmpty()) "" else " Reason: $it" }
      NOT_YOUR_OWN -> "Not your own account"
      ADMINISTRATOR_ELSEWHERE -> "${a("name")} is an Administrator: their account is managed where they log in"
      NOT_SIGNED_UP_YET -> "${a("name")} hasn't signed up yet: an invitation can only be deleted"
      NOT_KEPT_OUT -> "${a("name")} isn't timed out or suspended"
      REASON_TOO_LONG -> "The reason: at most ${a("max")} characters"
      CREATOR_AT_LIMIT -> "${a("name")} created this session and already has ${a("running")} running (limit ${a("limit")}); an Administrator can reopen it"
      SESSION_LIMIT -> "You already have ${a("running")} running sessions of your own (limit ${a("limit")}): finish one first"
      SERVERS_IN_USE -> "All ${a("capacity")} game servers are in use; finish or stop a session first"
      NO_SLOTS -> "No slots: upload the player YAMLs"
      NOT_IN_YAMLS -> "Not in the YAMLs: ${a("names")}"
      NO_SUCH_USERS -> "No such users: ${a("ids")}"
      NO_RELEASE -> "The gateway has no Archipelago release"
      RELEASE_UNSUPPORTED -> "Archipelago ${a("version")} isn't supported here (${a("versions")})"
      ONE_OPEN -> "At least one slot has to start open"
      RANDOM_TWO_SLOTS -> "Random locks need at least 2 slots"
      RANDOM_MAX_OPEN -> "With ${a("slots")} slots, at most ${a("max")} can start open for random locks"
      MIXED_RANGE -> "With ${a("sure")} slots open for sure and ${a("chance")} left to chance, between ${a("least")} and " +
        "${a("most")} can start open"
      SYNC_LOCK_ALONE -> "SyncLock ${a("n")} has only one slot: a SyncLock needs at least two, or none"
      KEYS_RANGE -> "${a("least")} to ${a("most")} keys isn't possible: between 1 and ${a("max")}, the least not above the most"
      GENERATION_FAILED -> "Generation failed. Perhaps a game isn't supported by this Archipelago release, or a YAML has an " +
        "option it doesn't know. Generate.py said:"
      GENERATION_SUSPECTS -> "Generation failed, possibly because of:\n${a("suspects")}\n\nGenerate.py said:"
      GENERATION_LOCK_FILLERS -> "Generation failed: the other worlds have too few filler items for the keys. Each " +
        "locked world's key takes the place of one filler item of another world. Lock fewer worlds, or add worlds " +
        "with more filler items. Generate.py said:"
      GENERATION_ALL_LOCKED -> "Generation failed: no world would start open. At least one world has to start open, " +
        "where the first keys can be found. Generate.py said:"
      SESSION_FINISHED -> "The session is finished"
      NO_CHEAT_HINTS -> "This session doesn't allow cheat hints"
      NO_SLOT -> "No slot ${a("slot")}"
      SLOT_ALL_CHECKED -> "${a("slot")} has checked every location already"
      NOT_AN_ITEM -> "${a("value")} isn't one of ${a("slot")}'s items"
      NOT_A_LOCATION -> "${a("value")} isn't one of ${a("slot")}'s open locations"
      NO_UNHINTED_COPY -> "Every ${a("value")} of ${a("slot")} is checked or hinted already"
      ALREADY_HINTED -> "${a("value")} in ${a("slot")} is hinted already"
      SERVER_NOT_RUNNING -> "The game server isn't running"
      LOGIC_NOT_RUNNING -> "The session's logic isn't running: it runs while the game server is awake"
      LOGIC_NO_ANSWER -> "The session's logic gave no answer for this check: its slot's world may not fit the seed, or the " +
        "logic stopped meanwhile"
      BLOCKED_FULL_BUSY -> "A full lookup of this session is still being worked out: try again when it is done"
      CHEAT_PICKS_ACTION -> "Several at once only for items and locations, not: ${action(EnglishCheats, a("action"))}"
      TOO_MANY_PICKS -> "At most ${a("max")} items or locations in one cheat"
      CHEAT_COPIES -> "${a("value")}: between 1 and ${a("max")} copies at once"
      ALREADY_FINISHED -> "${a("id")} is finished already"
      NOT_FINISHED -> "${a("id")} isn't finished"
      COMPLETED_NO_REOPEN -> "${a("id")} was completed (100 %); a completed session can't be reopened"
      TOO_OLD_TO_REOPEN -> "${a("id")} finished more than ${a("days")} days ago"
      PLAYERS_WITH_SLOTS -> "Players are set through the slots"
      ADMINISTRATOR_EVERYWHERE -> "${a("name")} is an Administrator and reaches every session"
      WHOM -> "Pick an account or enter an e-mail address"
      HAS_PART -> "${a("name")} already has a role in ${a("id")}"
      NO_PART -> "They have no role to remove"
      KEEP_MANAGER -> "A session keeps at least one Session-Manager: make someone else Session-Manager first"
      SLOT_WITHOUT_PLAYER -> "Every slot needs a player or must be hosted: ${a("slots")}"
      OWN_MANAGER -> "You can't remove your own Session-Manager role: another Session-Manager or an Administrator can"
      NOT_WATCHING -> "They aren't watching"
      NOT_A_WATCHER -> "${a("name")} isn't a watcher"
      NO_FILE -> "No such file"
      SUPPORT_CANT -> "Support can give items, check locations and give hints, but not: ${action(EnglishCheats, a("action"))}"
      SESSIONS_PER_USER -> "Sessions per user: 0 to ${a("max")}"
      GAME_SERVERS -> "Game servers at once: none (no limit) or 1 to ${a("max")}"
      IDLE_MINUTES -> "Sleep after: 0 (never) to ${a("max")} minutes"
      WATCH_STREAMS -> "Share-link streams per address: none (no limit) or 1 to ${a("max")}"
      CANCEL_TOO_LATE -> "Too late to cancel: the seed is there and the session is being set up"
      PLAYTHROUGH_NOT_YET -> "The spoiler log's playthrough is still being worked out: a hint can name the next copy in it once it is done"
      ONLY_ADMINISTRATORS_SEED -> "Only Administrators make a session from a seed generated elsewhere"
      SEED_TOO_LARGE -> "Larger than 64 MB"
      SEED_GONE -> "The uploaded seed isn't kept any more: choose its file again"
      SEED_IN_USE -> "This seed has a session already"
      GENERATION_TOO_LONG -> "Generating took longer than ${a("minutes")} minutes and was stopped (a big multiworld fills " +
        "on one core): try again with fewer slots, or ask an Administrator for more time (GENERATION_MINUTES)."
      APWORLD_TOO_LARGE -> "Larger than 64 MB"
      TRACKER_PACK_TOO_LARGE -> "Larger than 64 MB"
      NO_TRACKER_PACK -> "No tracker pack for this"
      GAME_ICON_TOO_LARGE -> "Larger than 4 MB"
      NO_GAME_ICON -> "No icon for this game"
      GATEWAY_TOO_OLD -> "The gateway (${a("gateway")}) doesn't have this yet: it is older than the tracker (${a("tracker")}). " +
        "Deploy the gateway's image of the tracker's version."
      GAME_ICONS_FAILED -> "The game icons failed: see the tracker's and the gateway's logs"
      CREATING_ALREADY -> "You are creating a session already: wait until it is generated, or cancel it"
      TOO_MANY_YAMLS -> "At most ${a("max")} YAML files for one session"
      TOO_MANY_SLOTS -> "At most ${a("max")} slots in one session"
      TOO_MANY_MAILS -> "Too many mails in a short time: try again later"
      TOO_MANY_ATTEMPTS -> "Too many wrong attempts for this account: wait a few minutes"
      REQUEST_TOO_LARGE -> "The request is too large (at most ${a("max")})"
      TOO_MANY_KEYS -> "At most ${a("max")} bridge keys at once: end one you no longer use (Your account)"
      REOPEN_TO_START -> "The session is finished; reopen it to start the game server"
      EMPTY_COMMAND -> "Empty command"
      COMMAND_CONTROL -> "A command is one line, without control characters"
      SPOILER_LATER -> "The spoiler log is shown once the session is finished"
      NO_SPOILER -> "No spoiler log for ${a("id")}"
      SHARE_LINK_GONE -> "This link no longer works"
      TOO_MANY_SEARCHES -> "Searching too fast: wait a moment"
      TOO_FAST -> "Too many requests in a short time: wait a moment"
      QUERY_LENGTH -> "Search for ${a("min")} to ${a("max")} characters"
      YAML_FILE -> "${a("file")}: not a .yaml or .yml file"
      YAML_EMPTY -> "${a("file")}: empty"
      YAML_NOT_PLAYER -> "${a("file")}: not a player YAML"
      YAML_NO_NAME -> "${a("file")}: no name"
      YAML_NAME_CHARACTERS -> "${a("file")}: a slot's name can't be . or .., nor have line breaks or control characters"
      YAML_NO_GAME -> "${a("file")}: no game for ${a("name")}"
      YAML_WORLD_LOCKS -> "${a("file")}: ${a("name")} is or could become a World Locks or Lockageddon slot (its game, or a " +
        "trigger of it, names one of them); tick \"starts locked\" instead"
      YAML_DUPLICATE -> "${a("n")} slots are called ${a("name")} (${a("files")}); names must be unique"
      NO_APWORLD -> "No APWorld for ${a("game")} in Archipelago ${a("version")}: upload it under APWorlds"
      YAML_NAME_TOO_LONG -> "${a("file")}: the name ${a("name")} is longer than ${a("max")} characters; Archipelago " +
        "would cut it, and the slot would no longer be found by its name. Shorten it"
      YAML_NAME_PLACEHOLDER -> "${a("file")}: the name ${a("name")} has a brace, %%, %player% or %number%; " +
        "Archipelago reads braces as placeholders (such as {player} or {number}) and fails on a lone one, and fills " +
        "in the others, so the slot would no longer be found by its name. Write the name out in full without them"
      YAML_LOCKS_SLOT -> "${a("file")}: the name ${a("name")} is the locks' slot's: a session with locks has a Lockageddon " +
        "slot (World Locks' was Locks), and Archipelago takes each name once (whatever its case). Rename the slot"
    }
  }
}

internal object GermanProblems : ProblemTexts {
  override fun trackerError(refused: Boolean, detail: String) =
    if (refused) "Der Spielserver hat den Tracker abgewiesen: $detail" else "Der Tracker erreicht den Spielserver nicht: $detail"

  override fun text(problem: Problem, args: Map<String, String>): String {
    fun a(key: String) = args.v(key)
    return when (problem) {
      NOT_POSSIBLE -> "Nicht möglich"
      NOT_LOGGED_IN -> "Nicht angemeldet"
      NOT_PART -> "${a("name")} ist nicht in Session ${a("id")} dabei"
      ONLY_ADMINISTRATORS -> "Das können nur Administratoren"
      ONLY_ROLES -> "Das können nur ${roles(GermanPeople, a("roles"), "oder")} der Session"
      NEEDS_TWO_FACTOR -> "Administratoren brauchen die Zwei-Faktor-Anmeldung: Richte sie zuerst unter Dein Konto ein"
      ADMINISTRATOR_USE_SSO -> "Administratoren melden sich mit ${a("provider")} an: Melde dich ab und nutze dessen Knopf"
      ADMINISTRATOR_PASSWORD -> "Administratoren melden sich mit ${a("provider")} an"
      GATEWAY_ANSWERED -> "Das Gateway antwortete ${a("status")}"
      GATEWAY_REFUSED -> "Das Gateway hat es abgelehnt"
      GATEWAY_UNREACHABLE -> "Das Gateway ist nicht erreichbar"
      OUTPUT -> "Das hat nicht geklappt:"
      OTHER_SITE -> "Abgelehnt: Die Anfrage kam von der Seite einer anderen Website"
      WRONG_LOGIN -> "Falscher Name oder falsches Passwort"
      WRONG_CODE -> "Dieser Code stimmt nicht"
      CODE_MISMATCH -> "Dieser Code stimmt nicht: Prüfe die Uhr des Authenticators oder scanne erneut"
      LOGIN_EXPIRED -> "Die Anmeldung ist abgelaufen: Melde dich erneut an"
      LINK_GONE -> "Dieser Link funktioniert nicht mehr: Frag nach einem neuen"
      TWO_FACTOR_ON -> "Die Zwei-Faktor-Anmeldung ist schon an"
      SET_UP_FIRST -> "Richte sie zuerst ein"
      ADMINISTRATORS_NEED_TWO_FACTOR -> "Administratoren brauchen die Zwei-Faktor-Anmeldung"
      NO_SSO -> "Hier gibt es kein Single Sign-on"
      WRONG_TOKEN -> "Falscher Token"
      NO_SUBJECT -> "Kein Subject"
      SSO_EXPIRED -> "Die Anmeldung ist abgelaufen: Starte sie erneut"
      SSO_FAILED -> "Die Anmeldung hat nicht geklappt: Starte sie erneut"
      SSO_LINKED_ELSEWHERE -> "${a("name")} ist mit einer anderen Anmeldung verknüpft"
      SSO_NOT_ADMINISTRATOR ->
        "So melden sich nur die Administratoren von Randogeddon an; Spieler melden sich mit Name und Passwort an"
      SSO_CANCELLED -> "Die Anmeldung wurde abgebrochen"
      SSO_NOT_HERE -> "Die Anmeldung wurde nicht hier gestartet: Starte sie erneut"
      SSO_UNREACHABLE -> "Die Anmeldung hat nicht geklappt: ${a("provider")} ist nicht erreichbar"
      NAME_OR_ADDRESS -> "Gib den Namen oder die E-Mail-Adresse deines Kontos ein (höchstens ${a("max")} Zeichen)"
      ADDRESS_INVITED -> "${a("address")} ist schon eingeladen (sende stattdessen den Link erneut)"
      ADDRESS_OF -> "${a("address")} ist die Adresse von ${a("name")}"
      ADDRESS_HAS_ACCOUNT -> "Zu dieser Adresse gibt es ein Konto: Wähle die Person über den Namen"
      NO_ADDRESS -> "Keine Adresse"
      ADDRESS_OTHER_ACCOUNT -> "${a("address")} gehört zu einem anderen Konto"
      ADDRESS_OTHER_ACCOUNT_NOW -> "${a("address")} gehört inzwischen zu einem anderen Konto"
      INVITATION_UNKNOWN -> "Dieser Link funktioniert nicht: Er wurde durch einen neueren ersetzt oder gab es nie"
      INVITATION_USED -> "Dieser Link wurde schon benutzt: Melde dich mit dem gewählten Namen an"
      INVITATION_EXPIRED -> "Dieser Link ist abgelaufen: Frag einen Administrator nach einem neuen"
      SIGNED_UP_ALREADY -> "Du bist schon registriert: Melde dich an"
      LINK_DOESNT_WORK -> "Dieser Link funktioniert nicht"
      NAME_TAKEN -> "Der Name ${a("name")} ist vergeben"
      ACCOUNT_GONE -> "Das Konto gibt es nicht mehr"
      WRONG_PASSWORD -> "Das aktuelle Passwort ist falsch"
      SAME_ADDRESS -> "Das ist schon deine Adresse"
      MAIL_FAILED -> "Die Mail an ${a("address")} konnte nicht gesendet werden (${a("reason")}); versuch es erneut"
      INVITATION_FAILED -> "Die Einladung an ${a("address")} konnte nicht gesendet werden (${a("reason")}); versuch es erneut"
      CONFIRMATION_GONE -> "Dieser Link funktioniert nicht mehr: Frag in deinen Einstellungen nach einem neuen"
      DELETED_WITH_SSO -> "Dein Konto wird gelöscht, wenn dein ${a("provider")}-Konto gelöscht wird"
      NO_ACCOUNT -> "Dieses Konto gibt es nicht"
      SIGNED_UP -> "${a("name")} ist schon registriert"
      NOT_AN_ADDRESS -> "Keine E-Mail-Adresse: ${a("address")}"
      NAME_TOO_SHORT -> "Der Name braucht mindestens ${UserNames.MIN_LENGTH} Zeichen"
      NAME_TOO_LONG -> "Der Name darf höchstens ${UserNames.MAX_LENGTH} Zeichen haben"
      NAME_CHARACTERS -> "Der Name darf nur Buchstaben (A–Z, a–z), Ziffern und _ enthalten"
      NAME_RESERVED -> "Dieser Name ist reserviert"
      NAME_UNWANTED -> "Dieser Name ist hier nicht erlaubt: Wähle einen anderen"
      PASSWORD_TOO_SHORT -> "Das Passwort braucht mindestens ${PasswordRules.MIN_LENGTH} Zeichen"
      PASSWORD_TOO_LONG -> "Das Passwort darf höchstens ${PasswordRules.MAX_LENGTH} Zeichen haben"
      PASSWORD_HAS_NAME -> "Das Passwort enthält deinen Namen oder deine E-Mail-Adresse: Wähle einen längeren Satz aus " +
        "Wörtern, die nichts miteinander zu tun haben, oder lass einen Passwort-Manager eins erzeugen"
      PASSWORD_TOO_SIMPLE -> "Das Passwort ist zu leicht zu erraten (eine Wiederholung, eine Tastenfolge oder ein gängiges " +
        "Wort mit Ziffern): Wähle einen längeren Satz aus Wörtern, die nichts miteinander zu tun haben, oder lass einen " +
        "Passwort-Manager eins erzeugen"
      MANAGED_BY_SSO -> "Das verwaltet dein ${a("provider")}-Konto: Ändere es dort"
      BRIDGE_KEY_GONE -> "Dieser Schlüssel ist beendet oder abgelaufen: Erstelle unter Deine Verbindung einen neuen"
      ID_TOO_SHORT -> "Die Session-ID braucht mindestens ${SessionIds.MIN_LENGTH} Zeichen"
      ID_TOO_LONG -> "Die Session-ID darf höchstens ${SessionIds.MAX_LENGTH} Zeichen haben"
      ID_LETTER_FIRST -> "Die Session-ID muss mit einem Buchstaben (a–z) beginnen"
      ID_CHARACTERS -> "Die Session-ID darf nur a–z, 0–9 und - enthalten"
      ID_TRAILING_DASH -> "Die Session-ID darf nicht mit - enden"
      ID_DOUBLE_DASH -> "Die Session-ID darf kein -- enthalten"
      ID_RESERVED -> "${a("id")} ist reserviert"
      ID_UNWANTED -> "Diese Session-ID ist hier nicht erlaubt: Wähle eine andere"
      ID_TAKEN -> "Es gibt schon eine Session ${a("id")}"
      NO_SESSION -> "Keine Session ${a("id")}"
      ONLY_ADMINISTRATORS_CREATE -> "Hier erstellen nur Administratoren Sessions"
      ONLY_ADMINISTRATORS_REOPEN -> "Hier öffnen nur Administratoren Sessions wieder"
      NO_SUCH_FONT -> "Diese Schrift gibt es nicht"
      NO_SUCH_TIME_ZONE -> "Diese Zeitzone gibt es nicht"
      ACCOUNT_TIMED_OUT -> "Ein Administrator hat dein Konto bis ${a("until")} gesperrt." + a("reason").let { if (it.isEmpty()) "" else " Grund: $it" }
      ACCOUNT_SUSPENDED -> "Ein Administrator hat dein Konto gesperrt." + a("reason").let { if (it.isEmpty()) "" else " Grund: $it" }
      NOT_YOUR_OWN -> "Nicht dein eigenes Konto"
      ADMINISTRATOR_ELSEWHERE -> "${a("name")} ist Administrator: Das Konto wird dort verwaltet, wo sich Administratoren anmelden"
      NOT_SIGNED_UP_YET -> "${a("name")} ist noch nicht registriert: Eine Einladung lässt sich nur löschen"
      NOT_KEPT_OUT -> "${a("name")} ist nicht gesperrt"
      REASON_TOO_LONG -> "Der Grund: höchstens ${a("max")} Zeichen"
      CREATOR_AT_LIMIT -> "${a("name")} hat diese Session erstellt und hat schon ${a("running")} laufende (Limit ${a("limit")}); ein Administrator kann sie wieder öffnen"
      SESSION_LIMIT -> "Du hast schon ${a("running")} eigene laufende Sessions (Limit ${a("limit")}): Beende zuerst eine"
      SERVERS_IN_USE -> "Alle ${a("capacity")} Spielserver sind belegt; beende oder stoppe zuerst eine Session"
      NO_SLOTS -> "Keine Slots: Lade die YAMLs der Spieler hoch"
      NOT_IN_YAMLS -> "Nicht in den YAMLs: ${a("names")}"
      NO_SUCH_USERS -> "Diese Benutzer gibt es nicht: ${a("ids")}"
      NO_RELEASE -> "Das Gateway hat kein Archipelago-Release"
      RELEASE_UNSUPPORTED -> "Archipelago ${a("version")} wird hier nicht unterstützt (${a("versions")})"
      ONE_OPEN -> "Mindestens ein Slot muss offen starten"
      RANDOM_TWO_SLOTS -> "Zufällige Sperren brauchen mindestens 2 Slots"
      RANDOM_MAX_OPEN -> "Bei ${a("slots")} Slots können mit zufälligen Sperren höchstens ${a("max")} offen starten"
      MIXED_RANGE -> "Mit ${a("sure")} sicher offenen Slots und ${a("chance")} dem Zufall überlassenen können zwischen " +
        "${a("least")} und ${a("most")} offen starten"
      SYNC_LOCK_ALONE -> "SyncLock ${a("n")} hat nur einen Slot: Eine SyncLock braucht mindestens zwei oder keinen"
      KEYS_RANGE -> "${a("least")} bis ${a("most")} Schlüssel gehen nicht: zwischen 1 und ${a("max")}, der kleinste nicht über dem größten"
      GENERATION_FAILED -> "Das Generieren ist fehlgeschlagen. Vielleicht unterstützt dieses Archipelago-Release ein Spiel " +
        "nicht, oder eine YAML hat eine Option, die es nicht kennt. Generate.py sagte:"
      GENERATION_SUSPECTS -> "Das Generieren ist fehlgeschlagen, möglicherweise wegen:\n${a("suspects")}\n\nGenerate.py sagte:"
      GENERATION_LOCK_FILLERS -> "Das Generieren ist fehlgeschlagen: Die anderen Welten haben zu wenige Füll-Items für " +
        "die Schlüssel. Der Schlüssel jeder gesperrten Welt nimmt den Platz eines Füll-Items einer anderen Welt ein. " +
        "Sperre weniger Welten oder nimm Welten mit mehr Füll-Items dazu. Generate.py sagte:"
      GENERATION_ALL_LOCKED -> "Das Generieren ist fehlgeschlagen: Keine Welt würde offen starten. Mindestens eine " +
        "Welt muss offen starten, damit die ersten Schlüssel gefunden werden können. Generate.py sagte:"
      SESSION_FINISHED -> "Die Session ist beendet"
      NO_CHEAT_HINTS -> "Diese Session erlaubt keine Cheat-Hinweise"
      NO_SLOT -> "Kein Slot ${a("slot")}"
      SLOT_ALL_CHECKED -> "${a("slot")} hat schon jeden Ort gecheckt"
      NOT_AN_ITEM -> "${a("value")} ist keins der Items von ${a("slot")}"
      NOT_A_LOCATION -> "${a("value")} ist keiner der offenen Orte von ${a("slot")}"
      NO_UNHINTED_COPY -> "Jedes ${a("value")} von ${a("slot")} ist schon gecheckt oder als Hinweis bekannt"
      ALREADY_HINTED -> "Zu ${a("value")} in ${a("slot")} gibt es schon einen Hinweis"
      SERVER_NOT_RUNNING -> "Der Spielserver läuft nicht"
      LOGIC_NOT_RUNNING -> "Die Logik der Session läuft nicht: Sie läuft, solange der Spielserver wach ist"
      LOGIC_NO_ANSWER -> "Die Logik der Session hat für diesen Check keine Antwort gegeben: Die Welt seines Slots passt " +
        "vielleicht nicht zum Seed, oder die Logik hat inzwischen angehalten"
      BLOCKED_FULL_BUSY -> "Eine vollständige Abfrage dieser Session wird noch ausgearbeitet: Versuch es noch einmal, " +
        "wenn sie fertig ist"
      CHEAT_PICKS_ACTION -> "Mehrere auf einmal nur für Items und Orte, nicht: ${action(GermanCheats, a("action"))}"
      TOO_MANY_PICKS -> "Höchstens ${a("max")} Items oder Orte in einem Cheat"
      CHEAT_COPIES -> "${a("value")}: zwischen 1 und ${a("max")} Stück auf einmal"
      ALREADY_FINISHED -> "${a("id")} ist schon beendet"
      NOT_FINISHED -> "${a("id")} ist nicht beendet"
      COMPLETED_NO_REOPEN -> "${a("id")} war komplett (100 %); eine komplette Session kann nicht wieder geöffnet werden"
      TOO_OLD_TO_REOPEN -> "${a("id")} ist vor mehr als ${a("days")} Tagen beendet worden"
      PLAYERS_WITH_SLOTS -> "Spieler werden über die Slots festgelegt"
      ADMINISTRATOR_EVERYWHERE -> "${a("name")} ist Administrator und erreicht jede Session"
      WHOM -> "Wähle ein Konto oder gib eine E-Mail-Adresse ein"
      HAS_PART -> "${a("name")} hat in ${a("id")} schon eine Rolle"
      NO_PART -> "Da gibt es keine Rolle zu entziehen"
      KEEP_MANAGER -> "Eine Session behält mindestens einen Session-Manager: Mach zuerst jemand anderen zum Session-Manager"
      SLOT_WITHOUT_PLAYER -> "Jeder Slot braucht einen Spieler oder muss gehostet sein: ${a("slots")}"
      OWN_MANAGER -> "Deine eigene Session-Manager-Rolle kannst du nicht abgeben; das kann ein anderer Session-Manager oder ein Administrator"
      NOT_WATCHING -> "Die Person schaut nicht zu"
      NOT_A_WATCHER -> "${a("name")} ist kein Zuschauer"
      NO_FILE -> "Diese Datei gibt es nicht"
      SUPPORT_CANT -> "Support kann Items geben, Orte checken und Hinweise geben, aber nicht: ${action(GermanCheats, a("action"))}"
      SESSIONS_PER_USER -> "Sessions pro Benutzer: 0 bis ${a("max")}"
      GAME_SERVERS -> "Spielserver gleichzeitig: keine Angabe (ohne Grenze) oder 1 bis ${a("max")}"
      IDLE_MINUTES -> "Schlafen nach: 0 (nie) bis ${a("max")} Minuten"
      WATCH_STREAMS -> "Streams per Freigabe-Link je Adresse: keine Angabe (ohne Grenze) oder 1 bis ${a("max")}"
      CANCEL_TOO_LATE -> "Zu spät zum Abbrechen: Der Seed ist da und die Session wird eingerichtet"
      PLAYTHROUGH_NOT_YET -> "Der Lösungsweg des Spoiler-Logs wird noch berechnet: Ein Hinweis kann die nächste Kopie darin nennen, sobald er fertig ist"
      ONLY_ADMINISTRATORS_SEED -> "Nur Administratoren erstellen eine Session aus einem woanders generierten Seed"
      SEED_TOO_LARGE -> "Größer als 64 MB"
      SEED_GONE -> "Der hochgeladene Seed liegt nicht mehr vor: wähle seine Datei erneut"
      SEED_IN_USE -> "Zu diesem Seed gibt es schon eine Session"
      GENERATION_TOO_LONG -> "Das Generieren hat länger als ${a("minutes")} Minuten gedauert und wurde abgebrochen (eine große " +
        "Multiworld wird auf einem Kern gefüllt): Versuche es mit weniger Slots, oder bitte einen Administrator um mehr " +
        "Zeit (GENERATION_MINUTES)."
      APWORLD_TOO_LARGE -> "Größer als 64 MB"
      TRACKER_PACK_TOO_LARGE -> "Größer als 64 MB"
      NO_TRACKER_PACK -> "Kein Tracker-Pack dafür"
      GAME_ICON_TOO_LARGE -> "Größer als 4 MB"
      NO_GAME_ICON -> "Kein Symbol für dieses Spiel"
      GATEWAY_TOO_OLD -> "Das Gateway (${a("gateway")}) kann das noch nicht: es ist älter als der Tracker (${a("tracker")}). " +
        "Das Image des Gateways in der Version des Trackers bereitstellen."
      GAME_ICONS_FAILED -> "Die Spielsymbole sind fehlgeschlagen: siehe die Logs des Trackers und des Gateways"
      CREATING_ALREADY -> "Du erstellst gerade schon eine Session: Warte, bis sie generiert ist, oder brich sie ab"
      TOO_MANY_YAMLS -> "Höchstens ${a("max")} YAML-Dateien für eine Session"
      TOO_MANY_SLOTS -> "Höchstens ${a("max")} Slots in einer Session"
      TOO_MANY_MAILS -> "Zu viele Mails in kurzer Zeit: Versuch es später noch einmal"
      TOO_MANY_ATTEMPTS -> "Zu viele falsche Versuche für dieses Konto: Warte ein paar Minuten"
      REQUEST_TOO_LARGE -> "Die Anfrage ist zu groß (höchstens ${a("max")})"
      TOO_MANY_KEYS -> "Höchstens ${a("max")} Bridge-Schlüssel gleichzeitig: Beende einen, den du nicht mehr nutzt (Dein Konto)"
      REOPEN_TO_START -> "Die Session ist beendet; öffne sie wieder, um den Spielserver zu starten"
      EMPTY_COMMAND -> "Leerer Befehl"
      COMMAND_CONTROL -> "Ein Befehl ist eine Zeile, ohne Steuerzeichen"
      SPOILER_LATER -> "Das Spoiler-Log wird gezeigt, sobald die Session beendet ist"
      NO_SPOILER -> "Kein Spoiler-Log für ${a("id")}"
      SHARE_LINK_GONE -> "Dieser Link funktioniert nicht mehr"
      TOO_MANY_SEARCHES -> "Zu schnell gesucht: Warte einen Moment"
      TOO_FAST -> "Zu viele Anfragen in kurzer Zeit: Warte einen Moment"
      QUERY_LENGTH -> "Suche nach ${a("min")} bis ${a("max")} Zeichen"
      YAML_FILE -> "${a("file")}: keine .yaml- oder .yml-Datei"
      YAML_EMPTY -> "${a("file")}: leer"
      YAML_NOT_PLAYER -> "${a("file")}: keine Spieler-YAML"
      YAML_NO_NAME -> "${a("file")}: kein Name"
      YAML_NAME_CHARACTERS -> "${a("file")}: Der Name eines Slots kann nicht . oder .. sein und keine Zeilenumbrüche oder Steuerzeichen enthalten"
      YAML_NO_GAME -> "${a("file")}: kein Spiel für ${a("name")}"
      YAML_WORLD_LOCKS -> "${a("file")}: ${a("name")} ist ein World-Locks- oder Lockageddon-Slot oder könnte einer werden " +
        "(sein Spiel oder einer seiner Trigger nennt eines von beiden); hake stattdessen \"startet gesperrt\" an"
      YAML_DUPLICATE -> "${a("n")} Slots heißen ${a("name")} (${a("files")}); Namen müssen eindeutig sein"
      NO_APWORLD -> "Keine APWorld für ${a("game")} in Archipelago ${a("version")}: Lade sie unter APWorlds hoch"
      YAML_NAME_TOO_LONG -> "${a("file")}: Der Name ${a("name")} ist länger als ${a("max")} Zeichen; Archipelago würde " +
        "ihn kürzen, und der Slot wäre unter seinem Namen nicht mehr zu finden. Kürze ihn"
      YAML_NAME_PLACEHOLDER -> "${a("file")}: Der Name ${a("name")} enthält eine geschweifte Klammer, %%, %player% " +
        "oder %number%; Archipelago liest Klammern als Platzhalter (wie {player} oder {number}) und scheitert an " +
        "einer einzelnen, und es füllt die anderen aus, sodass der Slot unter seinem Namen nicht mehr zu finden wäre. " +
        "Schreib den Namen ohne sie voll aus"
      YAML_LOCKS_SLOT -> "${a("file")}: Der Name ${a("name")} ist der des Locks-Slots: Eine Session mit Sperren hat " +
        "einen Lockageddon-Slot (der von World Locks hieß Locks), und Archipelago nimmt jeden Namen nur einmal (egal in welcher " +
        "Schreibweise). Benenne den Slot um"
    }
  }
}
