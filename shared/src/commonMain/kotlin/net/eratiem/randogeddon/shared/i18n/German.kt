package net.eratiem.randogeddon.shared.i18n

import net.eratiem.randogeddon.shared.ThemeMode
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeGroup
import net.eratiem.randogeddon.shared.AutoDelete
import net.eratiem.randogeddon.shared.SessionStatus

/**
 * German, with "du". A group not translated yet can take English's words meanwhile (`… by English.group`); a test
 * lists such groups, so none stays that way unnoticed.
 */
object German : Texts {
  override val language = Language.DE
  override val dashboard: DashboardTexts = GermanDashboard
  override val feed: FeedTexts = GermanFeed
  override val finish: FinishTexts = GermanFinish
  override val dialogs: DialogTexts = GermanDialogs
  override val connection: ConnectionTexts = GermanConnection
  override val people: PeopleTexts = GermanPeople
  override val watch: WatchTexts = GermanWatch
  override val spoiler: SpoilerTexts = GermanSpoiler
  override val panel: PanelTexts = GermanPanel
  override val cheats: CheatTexts = GermanCheats
  override val apworlds: ApworldTexts = GermanApworlds
  override val trackerPacks: TrackerPackTexts = GermanTrackerPacks
  override val gameIcons: GameIconTexts = GermanGameIcons
  override val users: UserAdminTexts = GermanUserAdmin
  override val sessionAdmin: SessionAdminTexts = GermanSessionAdmin
  override val tips: SessionTips = GermanSessionTips
  override val problems: ProblemTexts = GermanProblems
  override val mails: MailTexts = GermanMails
  override val next: NextTexts = GermanNext
  override val login: LoginTexts = GermanLogin

  override val format = object : FormatTexts {
    override val decimalSeparator = ','
    override val groupSeparator = '.'
    override val never = "nie"
    override val justNow = "gerade eben"
    override fun minutesAgo(n: Long) = "vor $n Min."
    override fun hoursAgo(n: Long) = "vor $n Std."
    override fun daysAgo(n: Long) = if (n == 1L) "vor 1 Tag" else "vor $n Tagen"
    override fun hoursMinutes(hours: Long, minutes: Long) = "$hours Std. $minutes Min."
    override fun daysHours(days: Long, hours: Long) = "$days T. $hours Std."
    override fun minutes(n: Long) = "$n Min."
    override val underAMinute = "<1 Min."
  }

  override val common = object : CommonTexts {
    override val save = "Speichern"
    override val cancel = "Abbrechen"
    override val copy = "Kopieren"
    override val copied = "Kopiert"
    override val search = "Suchen…"
    override val nothingFound = "Nichts gefunden"
    override val logOut = "Abmelden"
    override val allYourSessions = "Alle deine Sessions"
    override val yourSession = "Deine Session"
    override val serverUnreachable = "Der Server ist nicht erreichbar"
    override val unexpectedAnswer = "Unerwartete Antwort"
    override fun failed(status: Int) = "Fehlgeschlagen ($status)"
  }

  override val frame = object : FrameTexts {
    override val cantReachServer = "Der Server ist nicht erreichbar – versuche erneut…"
    override val notLoggedOut = "Der Server ist nicht erreichbar, du bist also noch angemeldet. Bitte versuch es erneut."
    override fun loggedInAs(name: String) =
      "Du bist als $name angemeldet. Um dich mit dieser Einladung zu registrieren, melde dich ab und öffne diesen Link erneut."
    override fun noSuchSession(id: String) = "Es gibt keine Session $id, oder du bist nicht dabei."
    override val allSessions = "Alle Sessions"
    override val pickASession = "Session wählen"
    override val noSession = "Keine Session"
    override val newSessionQuestion = "Neue Session?"
    override fun seed(name: String) = "Seed $name"
    override fun archipelago(version: String) = "AP $version"
    override val pickOneOfYourSessions = "Wähle eine deiner Sessions"
    override val connecting = "Verbinde mit dem Tracker…"
    override val reconnecting = "verbinde neu…"
    override val spoilerCompleting = "Spoiler-Log wird vervollständigt"
    override val spoilerCompletingTip =
      "Der Seed läuft. Sein Spoiler-Log wird im Hintergrund noch einmal berechnet: zuerst der Lösungsweg, dann die " +
        "Wege zu jedem Item. Das Spoiler-Log bekommt je einen Tab; „Nächstes im Lösungsweg“ eines Hinweises wartet auf den Lösungsweg."
    override val finished = "beendet"
    override val live = "live"
    override val serverOffline = "Server offline"
    override fun ofChecksDone(checked: String, total: String) = "$checked von $total Checks erledigt"
    override fun hintMode(pointHints: Boolean, costPercent: Int, autoHints: Boolean): String {
      val points = when {
        !pointHints -> null
        costPercent == 0 -> "Hinweise gratis"
        else -> "Hinweise $costPercent %"
      }
      return when {
        points != null && autoHints -> "$points + Auto-Hinweise"
        points != null -> points
        autoHints -> "nur Auto-Hinweise"
        else -> "keine Hinweise"
      }
    }
  }

  override val sessions = object : SessionListTexts {
    override fun status(status: SessionStatus) = when (status) {
      SessionStatus.LIVE -> "live"
      SessionStatus.FINISHING -> "endet"
      SessionStatus.PAUSED -> "pausiert"
      SessionStatus.ENDED -> "beendet"
    }
    override val running = "Laufend"
    override val runningSubtitle = "wähle eine, um ihr Dashboard zu sehen"
    override val finished = "Beendet"
    override val finishedSubtitle = "so, wie sie zu Ende gingen"
    override fun finishedOn(date: String) = "beendet $date"
    override fun since(date: String) = "seit $date"
    override fun yourSlots(slots: String) = "Deine Slots: $slots"
    override fun online(n: Int) = "$n online"
    override fun slots(n: Int) = if (n == 1) "1 Slot" else "$n Slots"
  }

  override val account = object : AccountTexts {
    override val title = "Dein Konto"
    override fun providerAccount(provider: String) = "Über $provider verwaltet"
    override val providerAccountSubtitle = "Name, Passwort, E-Mail-Adresse, Zwei-Faktor-Anmeldung"
    override fun providerAccountHint(provider: String) = "Um dein Konto zu verwalten, besuche $provider:"
    override fun openProvider(provider: String) = "$provider öffnen"
    override val name = "Name"
    override val nameSubtitle = "was die anderen sehen; du meldest dich damit oder mit deiner E-Mail-Adresse an"
    override val yourName = "Dein Name"
    override val nameSaved = "Gespeichert. Laufende Sessions zeigen ihn; beendete behalten den alten Namen."
    override val idTip = "Die ID deines Kontos: Sie unterscheidet dich von jemandem, der deinen Namen früher hatte"
    override fun id(id: String) = "ID $id"
    override fun localId(id: String) = "Lokale ID $id"
    override val password = "Passwort"
    override val changePassword = "Passwort ändern"
    override val passwordChanged = "Geändert. Deine anderen Anmeldungen sind beendet."
    override fun resetLoggedIn(name: String) =
      "Du bist als $name angemeldet. Dieser Link setzt ein neues Passwort für ein Konto, abgemeldet; dein eigenes " +
        "Passwort änderst du unter Dein Konto."
    override val logOutToReset = "Abmelden und neues Passwort setzen"
    override val twoFactor = "Zwei-Faktor-Anmeldung"
    override val twoFactorSubtitleAdministrator = "Administratoren melden sich immer damit an"
    override val twoFactorSubtitle = "ein Code aus einer Authenticator-App nach deinem Passwort"
    override val twoFactorAdministratorsNeedIt =
      "Administrator-Funktionen gibt es erst mit eingeschalteter Zwei-Faktor-Anmeldung."
    override val twoFactorIsOff = "Die Zwei-Faktor-Anmeldung ist aus."
    override val recoveryCodes = "Deine Wiederherstellungscodes"
    override val recoveryCodesHint =
      "Jeder funktioniert einmal anstelle eines Codes, falls du deinen Authenticator verlierst. Sie werden nur jetzt " +
        "angezeigt: Bewahre sie sicher auf."
    override val savedThem = "Ich habe sie gespeichert"
    override val scanThis =
      "Scanne das mit einer Authenticator-App (jede TOTP-App) oder tippe den Schlüssel ab; gib dann den angezeigten Code ein."
    override val turnItOn = "Einschalten"
    override val off = "Aus."
    override val setItUp = "Einrichten"
    override fun on(codesLeft: Int) = "An · noch $codesLeft ${if (codesLeft == 1) "Wiederherstellungscode" else "Wiederherstellungscodes"}"
    override val codeFor = "Ein Code aus deinem Authenticator (oder ein Wiederherstellungscode) für:"
    override val newRecoveryCodes = "Neue Wiederherstellungscodes"
    override val turnItOff = "Ausschalten"
    override val code = "Code"
    override val email = "E-Mail-Adresse"
    override val emailSubtitle = "für die Mails zu deinem Konto; du kannst dich auch damit anmelden"
    override val noAddress = "Noch keine Adresse"
    override fun waitingForConfirmation(address: String) =
      "Wartet auf die Bestätigung von $address: Öffne den Link in der Mail, die dorthin ging."
    override val newAddress = "Neue Adresse"
    override val sendConfirmation = "Bestätigung senden"
    override val confirmationSent = "Ein Link ging an die neue Adresse; deine Adresse ändert sich, wenn du ihn öffnest."
    override fun addressIsNow(address: String) = "Deine Adresse ist jetzt $address."
    override val confirmingAddress = "Deine neue Adresse wird bestätigt…"
    override val yourAccount = "Dein Konto"
    override val languageTitle = "Sprache"
    override val languageSubtitle = "für diese App und die Mails, die wir dir schicken"
    override fun automatic(current: Language) = "Automatisch (${current.label})"
    override val appearanceTitle = "Aussehen"
    override val appearanceSubtitle = "Theme, Modus und Schrift; der Knopf auf der oberen Karte wechselt auch den Modus"
    override fun theme(theme: Theme) = when (theme) {
      Theme.RANDOGEDDON -> "Randogeddon"
      Theme.OCEAN -> "Ozean"
      Theme.FOREST -> "Wald"
      Theme.EMBER -> "Glut"
      Theme.CONTRAST -> "Hoher Kontrast"
      Theme.MIDNIGHT -> "Mitternacht"
      Theme.SAKURA -> "Sakura"
      Theme.TERMINAL -> "Terminal"
      Theme.SEPIA -> "Sepia"
      Theme.NES -> "NES"
      Theme.SNES -> "SNES"
      Theme.N64 -> "N64"
      Theme.GAMECUBE -> "GameCube"
      Theme.WII -> "Wii"
      Theme.WIIU -> "Wii U"
      Theme.SWITCH -> "Switch"
      Theme.SWITCH2 -> "Switch 2"
      Theme.PS1 -> "PlayStation"
      Theme.PS2 -> "PlayStation 2"
      Theme.PS3 -> "PlayStation 3"
      Theme.PS4 -> "PlayStation 4"
      Theme.PS5 -> "PlayStation 5"
      Theme.XBOX -> "Xbox"
      Theme.XBOX360 -> "Xbox 360"
      Theme.XBOX_SERIES -> "Xbox Series X|S"
      Theme.STEAMOS -> "SteamOS"
    }
    override fun themeGroup(group: ThemeGroup) = when (group) {
      ThemeGroup.OWN -> "Randogeddons"
      ThemeGroup.NINTENDO -> "Angelehnt an Nintendos Konsolen"
      ThemeGroup.PLAYSTATION -> "Angelehnt an die PlayStation-Konsolen"
      ThemeGroup.STEAM -> "Angelehnt an SteamOS"
      ThemeGroup.XBOX -> "Angelehnt an die Xbox-Konsolen"
    }
    override val themesNotice = "Die Konsolen- und SteamOS-Themes sind nur an die Farben dieser Systeme angelehnt. Deren Namen sind " +
      "Marken ihrer Inhaber; Randogeddon steht in keiner Verbindung zu Nintendo, Sony, Microsoft oder Valve und wird von ihnen nicht unterstützt."
    override val modeLabel = "Modus"
    override fun mode(mode: ThemeMode) = when (mode) {
      ThemeMode.LIGHT -> "Hell"
      ThemeMode.DARK -> "Dunkel"
      ThemeMode.AUTO -> "Automatisch"
    }
    override val fontLabel = "Schrift"
    override fun fontOfTheme(family: String?) = if (family != null) "Die des Themes ($family)" else "Die des Themes (das Original)"
    override val fontOriginal = "Randogeddons Original"
    override fun fontOf(theme: String, family: String) = "Die von $theme ($family)"
    override val fontScopeLabel = "Schriftmodus"
    override val fontScopeAuto = "Standard der Schrift"
    override val fontScopeAll = "Alles"
    override val fontScopeHeadings = "Nur Überschriften"
    override val bridgeKeys = "Bridge-Schlüssel"
    override val bridgeKeysSubtitle = "die Anmeldungen der Randogeddon Bridge; ein neues Passwort beendet sie auch"
    override fun bridgeKey(made: String, used: String?, until: String) =
      "Erstellt am $made · ${used?.let { "zuletzt genutzt am $it" } ?: "noch nicht genutzt"} · bis $until"
    override val endKey = "Beenden"
    override val deletion = "Dein Konto löschen"
    override val deletionSubtitle = "von selbst, nach deiner letzten Session; deine Sessions behalten deinen Namen"
    override val deleteIt = "Löschen"
    override fun autoDelete(period: AutoDelete) = when (period) {
      AutoDelete.WEEKS_2 -> "2 Wochen nach meiner letzten Session"
      AutoDelete.WEEKS_4 -> "4 Wochen nach meiner letzten Session"
      AutoDelete.MONTHS_3 -> "3 Monate nach meiner letzten Session"
      AutoDelete.MONTHS_6 -> "6 Monate nach meiner letzten Session"
      AutoDelete.YEAR_1 -> "1 Jahr nach meiner letzten Session"
      AutoDelete.NEVER -> "nie"
    }
    override val staysUntilChanged = "Dein Konto bleibt, bis du das änderst."
    override val notWhileRunning = "Nicht, solange eine deiner Sessions läuft."
    override fun deletesOn(date: String) =
      "Derzeit am $date; eine Mail erinnert dich 14 Tage vorher, und eine neue Session verschiebt es."
  }
}
