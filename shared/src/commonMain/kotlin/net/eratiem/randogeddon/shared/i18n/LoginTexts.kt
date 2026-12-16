package net.eratiem.randogeddon.shared.i18n

import net.eratiem.randogeddon.shared.AutoDelete

/**
 * The login and its forms, before the app (the old web app has them in index.html's page.js, in its own words there):
 * the login with the two-factor code or its setup, the sign-up of an invitation, a new password from *Your account*,
 * a forgotten password and its link.
 */
interface LoginTexts {
  val nameOrEmail: String
  val password: String
  val logIn: String
  // The second factor
  val yourCode: String
  val code: String
  val codeHint: String
  val twoFactor: String
  val turnItOn: String
  val setupHint: String
  val recoveryCodes: String
  val copy: String
  val savedThem: String
  val recoveryHint: String
  // The sign-up
  val welcome: String
  val name: String
  val passwordAgain: String
  val deleteByItself: String
  /** A choice of [deleteByItself]: `2 weeks after my last session`, …, `Never`. */
  fun autoDelete(period: AutoDelete): String
  val signUp: String
  /** The sign-up's greeting: the invitation went to [address]. */
  fun invited(address: String): String
  // A new password (from *Your account*)
  val newPassword: String
  val currentPassword: String
  val newPasswordAgain: String
  val otherLoginsEnd: String
  val changePassword: String
  val cancel: String
  // What went wrong
  val tooMany: String
  fun failed(status: Int): String
  val didntWork: String
  val unreachable: String
  val differ: String
  val copied: String
  /** The provider's button: Administrators log in with [provider]. */
  fun sso(provider: String): String
  /** A password field's eye. */
  val show: String
  val hide: String
  val passwordRules: String
  // A forgotten password
  val forgot: String
  val forgotTitle: String
  val forgotHint: String
  val next: String
  val backToLogin: String
  val verifyTitle: String
  val email: String
  /** The account's [address], partly hidden. */
  fun verifyHint(address: String): String
  val sendLink: String
  val sentTitle: String
  val sentHint: String
  /** The reset link's greeting: the account [name]. */
  fun resetFor(name: String): String
  val allLoginsEnd: String
  val setPassword: String
  val goneTitle: String
  val goneHint: String
  val askAgain: String
  val passwordSet: String
  val passwordSetHint: String
  val toLogin: String
}

internal object EnglishLogin : LoginTexts {
  override val nameOrEmail = "Name or e-mail"
  override val password = "Password"
  override val logIn = "Log in"
  override val yourCode = "Your code"
  override val code = "Code"
  override val codeHint = "The 6 digits your authenticator app shows for Randogeddon, or one of your recovery codes."
  override val twoFactor = "Two-factor login"
  override val turnItOn = "Turn it on"
  override val setupHint = "Administrators log in with a second factor. Scan this with an authenticator app (any " +
    "TOTP app), or type the key in, then enter the code it shows."
  override val recoveryCodes = "Recovery codes"
  override val copy = "Copy"
  override val savedThem = "I have saved them"
  override val recoveryHint = "Each works once, in place of a code, if you lose your authenticator. Keep them " +
    "somewhere safe: they are shown only now."
  override val welcome = "Welcome to Randogeddon"
  override val name = "Name"
  override val passwordAgain = "Password again"
  override val deleteByItself = "Delete my account by itself"
  override fun autoDelete(period: AutoDelete) = when (period) {
    AutoDelete.WEEKS_2 -> "2 weeks after my last session"
    AutoDelete.WEEKS_4 -> "4 weeks after my last session"
    AutoDelete.MONTHS_3 -> "3 months after my last session"
    AutoDelete.MONTHS_6 -> "6 months after my last session"
    AutoDelete.YEAR_1 -> "1 year after my last session"
    AutoDelete.NEVER -> "Never"
  }
  override val signUp = "Sign up"
  override fun invited(address: String) =
    "You're invited as $address. Choose the name the others see, and your password."
  override val newPassword = "New password"
  override val currentPassword = "Current password"
  override val newPasswordAgain = "New password again"
  override val otherLoginsEnd = "Your other logins end; this one stays."
  override val changePassword = "Change password"
  override val cancel = "Cancel"
  override val tooMany = "Too many attempts. Please wait a minute."
  override fun failed(status: Int) = "That didn't work ($status)."
  override val didntWork = "That didn't work."
  override val unreachable = "The server can't be reached."
  override val differ = "The two passwords differ."
  override val copied = "Copied."
  override fun sso(provider: String) = "Administrators: log in with $provider"
  override val show = "Show password"
  override val hide = "Hide password"
  override val passwordRules = "At least 12 characters; not your name, a repeated pattern or a common password. A " +
    "few unrelated words or a password manager's work best."
  override val forgot = "Forgot your password?"
  override val forgotTitle = "Forgot your password?"
  override val forgotHint =
    "Your account's name or e-mail address. A link to set a new password goes to the account's address."
  override val next = "Next"
  override val backToLogin = "Back to the login"
  override val verifyTitle = "Your e-mail address"
  override val email = "E-mail address"
  override fun verifyHint(address: String) = "The account's address is $address. Type it in full: if it is the " +
    "account's, a link to set a new password goes there."
  override val sendLink = "Send the link"
  override val sentTitle = "Check your mail"
  override val sentHint = "If that is the account's address, a mail with a link is on its way. The link works for 15 " +
    "minutes, once. Nothing there after a few minutes? Look in the spam folder, or ask again."
  override fun resetFor(name: String) = "For $name: choose your new password."
  override val allLoginsEnd = "Every login of your account ends; a two-factor login stays on."
  override val setPassword = "Set the password"
  override val goneTitle = "This link no longer works"
  override val goneHint = "A link works for 15 minutes and once, and a newer mail replaces it. Ask for a new one."
  override val askAgain = "Ask for a new link"
  override val passwordSet = "Your password is set"
  override val passwordSetHint = "Every login of your account has ended. Log in with your new password."
  override val toLogin = "To the login"
}

internal object GermanLogin : LoginTexts {
  override val nameOrEmail = "Name oder E-Mail"
  override val password = "Passwort"
  override val logIn = "Anmelden"
  override val yourCode = "Dein Code"
  override val code = "Code"
  override val codeHint =
    "Die 6 Ziffern, die deine Authenticator-App für Randogeddon zeigt, oder einer deiner Wiederherstellungscodes."
  override val twoFactor = "Zwei-Faktor-Anmeldung"
  override val turnItOn = "Einschalten"
  override val setupHint = "Administratoren melden sich mit einem zweiten Faktor an. Scanne das mit einer " +
    "Authenticator-App (jede TOTP-App) oder tippe den Schlüssel ab, und gib dann den angezeigten Code ein."
  override val recoveryCodes = "Wiederherstellungscodes"
  override val copy = "Kopieren"
  override val savedThem = "Ich habe sie gespeichert"
  override val recoveryHint = "Jeder funktioniert einmal anstelle eines Codes, falls du deinen Authenticator " +
    "verlierst. Bewahre sie sicher auf: Sie werden nur jetzt angezeigt."
  override val welcome = "Willkommen bei Randogeddon"
  override val name = "Name"
  override val passwordAgain = "Passwort wiederholen"
  override val deleteByItself = "Mein Konto von selbst löschen"
  override fun autoDelete(period: AutoDelete) = when (period) {
    AutoDelete.WEEKS_2 -> "2 Wochen nach meiner letzten Session"
    AutoDelete.WEEKS_4 -> "4 Wochen nach meiner letzten Session"
    AutoDelete.MONTHS_3 -> "3 Monate nach meiner letzten Session"
    AutoDelete.MONTHS_6 -> "6 Monate nach meiner letzten Session"
    AutoDelete.YEAR_1 -> "1 Jahr nach meiner letzten Session"
    AutoDelete.NEVER -> "Nie"
  }
  override val signUp = "Registrieren"
  override fun invited(address: String) =
    "Du bist als $address eingeladen. Wähle den Namen, den die anderen sehen, und dein Passwort."
  override val newPassword = "Neues Passwort"
  override val currentPassword = "Aktuelles Passwort"
  override val newPasswordAgain = "Neues Passwort wiederholen"
  override val otherLoginsEnd = "Deine anderen Anmeldungen enden; diese bleibt."
  override val changePassword = "Passwort ändern"
  override val cancel = "Abbrechen"
  override val tooMany = "Zu viele Versuche. Bitte warte eine Minute."
  override fun failed(status: Int) = "Das hat nicht geklappt ($status)."
  override val didntWork = "Das hat nicht geklappt."
  override val unreachable = "Der Server ist nicht erreichbar."
  override val differ = "Die beiden Passwörter sind verschieden."
  override val copied = "Kopiert."
  override fun sso(provider: String) = "Administratoren: mit $provider anmelden"
  override val show = "Passwort zeigen"
  override val hide = "Passwort verbergen"
  override val passwordRules = "Mindestens 12 Zeichen; nicht dein Name, kein wiederholtes Muster und kein gängiges " +
    "Passwort. Ein paar Wörter ohne Zusammenhang oder eines vom Passwort-Manager eignen sich am besten."
  override val forgot = "Passwort vergessen?"
  override val forgotTitle = "Passwort vergessen?"
  override val forgotHint = "Der Name oder die E-Mail-Adresse deines Kontos. Ein Link, mit dem du ein neues Passwort " +
    "setzt, geht an die Adresse des Kontos."
  override val next = "Weiter"
  override val backToLogin = "Zurück zur Anmeldung"
  override val verifyTitle = "Deine E-Mail-Adresse"
  override val email = "E-Mail-Adresse"
  override fun verifyHint(address: String) = "Die Adresse des Kontos ist $address. Gib sie vollständig ein: Ist es " +
    "die des Kontos, geht ein Link für ein neues Passwort dorthin."
  override val sendLink = "Link senden"
  override val sentTitle = "Schau in dein Postfach"
  override val sentHint = "Ist das die Adresse des Kontos, ist eine Mail mit einem Link unterwegs. Der Link " +
    "funktioniert 15 Minuten lang, einmal. Nach ein paar Minuten nichts da? Schau im Spam-Ordner nach oder frag erneut."
  override fun resetFor(name: String) = "Für $name: Wähle dein neues Passwort."
  override val allLoginsEnd = "Alle Anmeldungen deines Kontos enden; eine Zwei-Faktor-Anmeldung bleibt eingeschaltet."
  override val setPassword = "Passwort setzen"
  override val goneTitle = "Dieser Link funktioniert nicht mehr"
  override val goneHint =
    "Ein Link funktioniert 15 Minuten lang und einmal, und eine neuere Mail ersetzt ihn. Frag nach einem neuen."
  override val askAgain = "Neuen Link anfordern"
  override val passwordSet = "Dein Passwort ist gesetzt"
  override val passwordSetHint = "Alle Anmeldungen deines Kontos sind beendet. Melde dich mit deinem neuen Passwort an."
  override val toLogin = "Zur Anmeldung"
}
