// *Your account*
import type { AutoDelete, Theme, ThemeGroup, ThemeMode } from '../codes.ts';
import { LANGUAGE, type Lang } from '../language.ts';

/**
 * *Your account*: name, password, two-factor login, e-mail address, language, appearance, deletion; for Administrators
 * with single sign-on the provider's account instead of the first four and the deletion.
 */
export const englishAccount = {
  title: 'Your account',
  // The provider's account (single sign-on)
  providerAccount(provider: string): string {
    return `Managed via ${provider}`;
  },
  providerAccountSubtitle: 'name, password, e-mail address, two-factor login',
  providerAccountHint(provider: string): string {
    return `To manage your account, visit ${provider}:`;
  },
  openProvider(provider: string): string {
    return `Open ${provider}`;
  },
  // The avatar
  avatar: 'Avatar',
  avatarSubtitle: 'your picture beside your name, for everyone who sees you here',
  avatarHint: 'Checked automatically on this server before anyone sees it.',
  avatarBlocked: 'An Administrator has switched avatars off for your account.',
  avatarUpload: 'Choose a picture',
  avatarReplace: 'Choose another picture',
  avatarRemove: 'Remove',
  avatarSaved: 'Saved: everyone sees your new avatar.',
  avatarRemoved: 'Removed: your initial shows again.',
  avatarTooLarge: 'Larger than 30 MB: choose a smaller picture.',
  avatarUnreadable: "This picture can't be read: choose another one.",
  avatarCrop: 'Crop your avatar',
  avatarCropHint: 'Drag the picture or use the arrow keys; zoom with the wheel, two fingers or + and -.',
  avatarZoom: 'Zoom',
  avatarPreview: 'Result',
  avatarOther: 'Other picture',
  avatarChecking: 'Checking…',
  // The name
  name: 'Name',
  nameSubtitle: 'what the others see; you log in with it or with your e-mail address',
  yourName: 'Your name',
  nameSaved: 'Saved. The running sessions show it; finished ones keep the old name.',
  idTip: "Your account's ID: it tells you apart from someone who had your name before",
  id(id: string): string {
    return `ID ${id}`;
  },
  /** The account's ID here, beside the provider's account. */
  localId(id: string): string {
    return `Local ID ${id}`;
  },
  // The password
  password: 'Password',
  changePassword: 'Change password',
  passwordChanged: 'Changed. Your other logins have ended.',
  /** A forgotten password's link (`#/reset/<token>`) opened while logged in as `name`: it is used logged out. */
  resetLoggedIn(name: string): string {
    return `You're logged in as ${name}. This link sets a new password for an account while logged out; your ` +
      'own password you can change in Your account.';
  },
  /** The button beside `resetLoggedIn`: logs out and opens the link's form. */
  logOutToReset: 'Log out and set a new password',
  // Two-factor login
  twoFactor: 'Two-factor login',
  twoFactorSubtitleAdministrator: 'Administrators always log in with it',
  twoFactorSubtitle: 'a code from an authenticator app after your password',
  twoFactorAdministratorsNeedIt: 'Administrator functions unlock once two-factor login is on.',
  twoFactorIsOff: 'Two-factor login is off.',
  recoveryCodes: 'Your recovery codes',
  recoveryCodesHint:
    'Each works once, in place of a code, if you lose your authenticator. They are shown only now: keep them ' +
    'safe.',
  savedThem: 'I have saved them',
  scanThis: 'Scan this with an authenticator app (any TOTP app), or type the key in; then enter the code it shows.',
  turnItOn: 'Turn it on',
  off: 'Off.',
  setItUp: 'Set it up',
  on(codesLeft: number): string {
    return `On · ${codesLeft} recovery ${codesLeft === 1 ? 'code' : 'codes'} left`;
  },
  codeFor: 'A code from your authenticator (or a recovery code) for:',
  newRecoveryCodes: 'New recovery codes',
  turnItOff: 'Turn it off',
  code: 'Code',
  // The e-mail address
  email: 'E-mail address',
  emailSubtitle: 'for the mails about your account; you can log in with it too',
  noAddress: 'No address yet',
  waitingForConfirmation(address: string): string {
    return `Waiting for the confirmation of ${address}: open the link in the mail sent there.`;
  },
  newAddress: 'New address',
  sendConfirmation: 'Send confirmation',
  confirmationSent: 'A link went to the new address; your address changes when you open it.',
  addressIsNow(address: string): string {
    return `Your address is ${address} now.`;
  },
  confirmingAddress: 'Confirming your new address…',
  yourAccount: 'Your account',
  // The language
  languageTitle: 'Language',
  languageSubtitle: 'used for this app and the mails we send to you',
  /** The choice that follows the browser, which speaks `current` now. */
  automatic(current: Lang): string {
    return `Automatic (${LANGUAGE[current].label})`;
  },
  // The appearance
  appearanceTitle: 'Appearance',
  soundTitle: 'Sound',
  soundSubtitle: 'on the dashboard, in this browser',
  momentSound: 'Play a sound when a slot is unlocked, done or released',
  appearanceSubtitle: 'theme, mode and font; the button on the top card also switches the mode',
  theme(theme: Theme): string {
    switch (theme) {
      case 'randogeddon':
        return 'Randogeddon';
      case 'ocean':
        return 'Ocean';
      case 'forest':
        return 'Forest';
      case 'ember':
        return 'Ember';
      case 'contrast':
        return 'High contrast';
      case 'midnight':
        return 'Midnight';
      case 'sakura':
        return 'Sakura';
      case 'terminal':
        return 'Terminal';
      case 'sepia':
        return 'Sepia';
      case 'nes':
        return 'NES';
      case 'snes':
        return 'SNES';
      case 'n64':
        return 'N64';
      case 'gamecube':
        return 'GameCube';
      case 'wii':
        return 'Wii';
      case 'wiiu':
        return 'Wii U';
      case 'switch':
        return 'Switch';
      case 'switch2':
        return 'Switch 2';
      case 'ps1':
        return 'PlayStation';
      case 'ps2':
        return 'PlayStation 2';
      case 'ps3':
        return 'PlayStation 3';
      case 'ps4':
        return 'PlayStation 4';
      case 'ps5':
        return 'PlayStation 5';
      case 'xbox':
        return 'Xbox';
      case 'xbox360':
        return 'Xbox 360';
      case 'xbox-series':
        return 'Xbox Series X|S';
      case 'steamos':
        return 'SteamOS';
    }
  },
  /** The heading over a group's theme cards. */
  themeGroup(group: ThemeGroup): string {
    switch (group) {
      case 'own':
        return "Randogeddon's";
      case 'nintendo':
        return "Inspired by Nintendo's consoles";
      case 'playstation':
        return 'Inspired by the PlayStation consoles';
      case 'steam':
        return 'Inspired by SteamOS';
      case 'xbox':
        return 'Inspired by the Xbox consoles';
    }
  },
  /** Under the cards: the console themes are only inspired, the names are trademarks. */
  themesNotice:
    "The console and SteamOS themes are only inspired by those systems' colours. Their names are trademarks of " +
    'their owners; Randogeddon is not affiliated with or endorsed by Nintendo, Sony, Microsoft or Valve.',
  modeLabel: 'Mode',
  mode(mode: ThemeMode): string {
    switch (mode) {
      case 'light':
        return 'Light';
      case 'dark':
        return 'Dark';
      case 'auto':
        return 'Automatic';
    }
  },
  /** The font choice: the chosen theme's (`family`; `null`: it has none of its own), the original, another theme's. */
  fontLabel: 'Font',
  fontOfTheme(family: string | null): string {
    return family !== null ? `The theme's (${family})` : "The theme's (the original)";
  },
  fontOriginal: "Randogeddon's original",
  fontOf(theme: string, family: string): string {
    return `${theme}'s (${family})`;
  },
  /**
   * Where the font shows: as the theme's font is made (a font for headings: there only), everywhere, in the headings.
   */
  fontScopeLabel: 'Font mode',
  fontScopeAuto: "Font's default",
  fontScopeAll: 'Everything',
  fontScopeHeadings: 'Headings only',
  // Randogeddon Bridge's keys
  bridgeKeys: 'Bridge keys',
  bridgeKeysSubtitle: "Randogeddon Bridge's logins; a new password ends them too",
  /** One key: when it was made, last used (`null`: not yet) and until when it works. */
  bridgeKey(made: string, used: string | null, until: string): string {
    return `Created ${made} · ${used !== null ? `last used ${used}` : 'not used yet'} · until ${until}`;
  },
  endKey: 'End',
  // Deleting the account
  deletion: 'Deleting your account',
  deletionSubtitle: 'by itself, after your last session; your sessions keep your name',
  deleteIt: 'Delete it',
  /** An auto-deletion period in the choice: `never`, `3 months after my last session`. */
  autoDelete(period: AutoDelete): string {
    switch (period) {
      case '2w':
        return '2 weeks after my last session';
      case '4w':
        return '4 weeks after my last session';
      case '3m':
        return '3 months after my last session';
      case '6m':
        return '6 months after my last session';
      case '1y':
        return '1 year after my last session';
      case 'never':
      default:
        return 'never';
    }
  },
  staysUntilChanged: 'Your account stays until you change this.',
  notWhileRunning: 'Not while one of your sessions runs.',
  deletesOn(date: string): string {
    return `Currently on ${date}; a mail reminds you 14 days before, and a new session postpones it.`;
  },
};

export type AccountTexts = typeof englishAccount;

export const germanAccount: AccountTexts = {
  title: 'Dein Konto',
  providerAccount(provider: string): string {
    return `Über ${provider} verwaltet`;
  },
  providerAccountSubtitle: 'Name, Passwort, E-Mail-Adresse, Zwei-Faktor-Anmeldung',
  providerAccountHint(provider: string): string {
    return `Um dein Konto zu verwalten, besuche ${provider}:`;
  },
  openProvider(provider: string): string {
    return `${provider} öffnen`;
  },
  avatar: 'Avatar',
  avatarSubtitle: 'dein Bild neben deinem Namen, für alle, die dich hier sehen',
  avatarHint: 'Wird automatisch auf diesem Server geprüft, bevor es jemand sieht.',
  avatarBlocked: 'Ein Administrator hat Avatare für dein Konto abgeschaltet.',
  avatarUpload: 'Bild auswählen',
  avatarReplace: 'Anderes Bild auswählen',
  avatarRemove: 'Entfernen',
  avatarSaved: 'Gespeichert: Alle sehen deinen neuen Avatar.',
  avatarRemoved: 'Entfernt: Es zeigt sich wieder dein Anfangsbuchstabe.',
  avatarTooLarge: 'Größer als 30 MB: Nimm ein kleineres Bild.',
  avatarUnreadable: 'Das Bild lässt sich nicht lesen: Nimm ein anderes.',
  avatarCrop: 'Avatar zuschneiden',
  avatarCropHint: 'Zieh das Bild oder nutze die Pfeiltasten; zoome mit dem Mausrad, zwei Fingern oder + und -.',
  avatarZoom: 'Zoom',
  avatarPreview: 'Ergebnis',
  avatarOther: 'Anderes Bild',
  avatarChecking: 'Wird geprüft…',
  name: 'Name',
  nameSubtitle: 'was die anderen sehen; du meldest dich damit oder mit deiner E-Mail-Adresse an',
  yourName: 'Dein Name',
  nameSaved: 'Gespeichert. Laufende Sessions zeigen ihn; beendete behalten den alten Namen.',
  idTip: 'Die ID deines Kontos: Sie unterscheidet dich von jemandem, der deinen Namen früher hatte',
  id(id: string): string {
    return `ID ${id}`;
  },
  localId(id: string): string {
    return `Lokale ID ${id}`;
  },
  password: 'Passwort',
  changePassword: 'Passwort ändern',
  passwordChanged: 'Geändert. Deine anderen Anmeldungen sind beendet.',
  resetLoggedIn(name: string): string {
    return `Du bist als ${name} angemeldet. Dieser Link setzt ein neues Passwort für ein Konto, abgemeldet; ` +
      'dein eigenes Passwort änderst du unter Dein Konto.';
  },
  logOutToReset: 'Abmelden und neues Passwort setzen',
  twoFactor: 'Zwei-Faktor-Anmeldung',
  twoFactorSubtitleAdministrator: 'Administratoren melden sich immer damit an',
  twoFactorSubtitle: 'ein Code aus einer Authenticator-App nach deinem Passwort',
  twoFactorAdministratorsNeedIt: 'Administrator-Funktionen gibt es erst mit eingeschalteter Zwei-Faktor-Anmeldung.',
  twoFactorIsOff: 'Die Zwei-Faktor-Anmeldung ist aus.',
  recoveryCodes: 'Deine Wiederherstellungscodes',
  recoveryCodesHint:
    'Jeder funktioniert einmal anstelle eines Codes, falls du deinen Authenticator verlierst. Sie werden nur ' +
    'jetzt angezeigt: Bewahre sie sicher auf.',
  savedThem: 'Ich habe sie gespeichert',
  scanThis:
    'Scanne das mit einer Authenticator-App (jede TOTP-App) oder tippe den Schlüssel ab; gib dann den ' +
    'angezeigten Code ein.',
  turnItOn: 'Einschalten',
  off: 'Aus.',
  setItUp: 'Einrichten',
  on(codesLeft: number): string {
    return `An · noch ${codesLeft} ${codesLeft === 1 ? 'Wiederherstellungscode' : 'Wiederherstellungscodes'}`;
  },
  codeFor: 'Ein Code aus deinem Authenticator (oder ein Wiederherstellungscode) für:',
  newRecoveryCodes: 'Neue Wiederherstellungscodes',
  turnItOff: 'Ausschalten',
  code: 'Code',
  email: 'E-Mail-Adresse',
  emailSubtitle: 'für die Mails zu deinem Konto; du kannst dich auch damit anmelden',
  noAddress: 'Noch keine Adresse',
  waitingForConfirmation(address: string): string {
    return `Wartet auf die Bestätigung von ${address}: Öffne den Link in der Mail, die dorthin ging.`;
  },
  newAddress: 'Neue Adresse',
  sendConfirmation: 'Bestätigung senden',
  confirmationSent: 'Ein Link ging an die neue Adresse; deine Adresse ändert sich, wenn du ihn öffnest.',
  addressIsNow(address: string): string {
    return `Deine Adresse ist jetzt ${address}.`;
  },
  confirmingAddress: 'Deine neue Adresse wird bestätigt…',
  yourAccount: 'Dein Konto',
  languageTitle: 'Sprache',
  languageSubtitle: 'für diese App und die Mails, die wir dir schicken',
  automatic(current: Lang): string {
    return `Automatisch (${LANGUAGE[current].label})`;
  },
  appearanceTitle: 'Aussehen',
  soundTitle: 'Ton',
  soundSubtitle: 'auf dem Dashboard, in diesem Browser',
  momentSound: 'Ton abspielen, wenn ein Slot entsperrt, fertig oder freigegeben ist',
  appearanceSubtitle: 'Theme, Modus und Schrift; der Knopf auf der oberen Karte wechselt auch den Modus',
  theme(theme: Theme): string {
    switch (theme) {
      case 'randogeddon':
        return 'Randogeddon';
      case 'ocean':
        return 'Ozean';
      case 'forest':
        return 'Wald';
      case 'ember':
        return 'Glut';
      case 'contrast':
        return 'Hoher Kontrast';
      case 'midnight':
        return 'Mitternacht';
      case 'sakura':
        return 'Sakura';
      case 'terminal':
        return 'Terminal';
      case 'sepia':
        return 'Sepia';
      case 'nes':
        return 'NES';
      case 'snes':
        return 'SNES';
      case 'n64':
        return 'N64';
      case 'gamecube':
        return 'GameCube';
      case 'wii':
        return 'Wii';
      case 'wiiu':
        return 'Wii U';
      case 'switch':
        return 'Switch';
      case 'switch2':
        return 'Switch 2';
      case 'ps1':
        return 'PlayStation';
      case 'ps2':
        return 'PlayStation 2';
      case 'ps3':
        return 'PlayStation 3';
      case 'ps4':
        return 'PlayStation 4';
      case 'ps5':
        return 'PlayStation 5';
      case 'xbox':
        return 'Xbox';
      case 'xbox360':
        return 'Xbox 360';
      case 'xbox-series':
        return 'Xbox Series X|S';
      case 'steamos':
        return 'SteamOS';
    }
  },
  themeGroup(group: ThemeGroup): string {
    switch (group) {
      case 'own':
        return 'Randogeddons';
      case 'nintendo':
        return 'Angelehnt an Nintendos Konsolen';
      case 'playstation':
        return 'Angelehnt an die PlayStation-Konsolen';
      case 'steam':
        return 'Angelehnt an SteamOS';
      case 'xbox':
        return 'Angelehnt an die Xbox-Konsolen';
    }
  },
  themesNotice:
    'Die Konsolen- und SteamOS-Themes sind nur an die Farben dieser Systeme angelehnt. Deren Namen sind Marken ' +
    'ihrer Inhaber; Randogeddon steht in keiner Verbindung zu Nintendo, Sony, Microsoft oder Valve und wird von ' +
    'ihnen nicht unterstützt.',
  modeLabel: 'Modus',
  mode(mode: ThemeMode): string {
    switch (mode) {
      case 'light':
        return 'Hell';
      case 'dark':
        return 'Dunkel';
      case 'auto':
        return 'Automatisch';
    }
  },
  fontLabel: 'Schrift',
  fontOfTheme(family: string | null): string {
    return family !== null ? `Die des Themes (${family})` : 'Die des Themes (das Original)';
  },
  fontOriginal: 'Randogeddons Original',
  fontOf(theme: string, family: string): string {
    return `Die von ${theme} (${family})`;
  },
  fontScopeLabel: 'Schriftmodus',
  fontScopeAuto: 'Standard der Schrift',
  fontScopeAll: 'Alles',
  fontScopeHeadings: 'Nur Überschriften',
  bridgeKeys: 'Bridge-Schlüssel',
  bridgeKeysSubtitle: 'die Anmeldungen der Randogeddon Bridge; ein neues Passwort beendet sie auch',
  bridgeKey(made: string, used: string | null, until: string): string {
    return `Erstellt am ${made} · ` +
      (used !== null ? `zuletzt genutzt am ${used}` : 'noch nicht genutzt') +
      ` · bis ${until}`;
  },
  endKey: 'Beenden',
  deletion: 'Dein Konto löschen',
  deletionSubtitle: 'von selbst, nach deiner letzten Session; deine Sessions behalten deinen Namen',
  deleteIt: 'Löschen',
  autoDelete(period: AutoDelete): string {
    switch (period) {
      case '2w':
        return '2 Wochen nach meiner letzten Session';
      case '4w':
        return '4 Wochen nach meiner letzten Session';
      case '3m':
        return '3 Monate nach meiner letzten Session';
      case '6m':
        return '6 Monate nach meiner letzten Session';
      case '1y':
        return '1 Jahr nach meiner letzten Session';
      case 'never':
      default:
        return 'nie';
    }
  },
  staysUntilChanged: 'Dein Konto bleibt, bis du das änderst.',
  notWhileRunning: 'Nicht, solange eine deiner Sessions läuft.',
  deletesOn(date: string): string {
    return `Derzeit am ${date}; eine Mail erinnert dich 14 Tage vorher, und eine neue Session verschiebt es.`;
  },
};
