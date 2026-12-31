// The Administrators' users card
import type { TimeOut } from '../codes.ts';

/** The panel's users (Administrators): invitations, the accounts; and the settings for everyone. */
export const englishUserAdmin = {
  title: 'Users',
  subtitle(accounts: number, invited: number): string {
    return `${accounts} ${accounts === 1 ? 'account' : 'accounts'}${invited > 0 ? `, ${invited} invited` : ''}`;
  },
  email: 'E-mail address',
  suggestedName: 'Suggested name',
  invite: 'Invite',
  invited(address: string): string {
    return `Invited ${address}: the link works for 7 days.`;
  },
  invitedPill: 'invited',
  administrator: 'Administrator',
  noSession: 'no session',
  linkExpired: 'the link has expired',
  linkWorksUntil(date: string): string {
    return `the link works until ${date}`;
  },
  deletedOn(date: string): string {
    return `will be deleted on ${date}`;
  },
  autoDeletion(period: string): string {
    return `auto-deletion: ${period}`;
  },
  // An account's information panel: its labels, and what the values say
  nameLabel: 'Name',
  emailLabel: 'E-mail',
  idLabel: 'ID',
  stateLabel: 'State',
  active: 'active',
  groupLabel: 'Group',
  userGroup: 'User',
  loginLabel: 'Login',
  passwordLogin: 'password',
  /** After an address that came from the provider: whether `provider` calls it verified. */
  emailVerifiedBy(provider: string, verified: boolean): string {
    return verified ? `verified in ${provider}` : `not verified in ${provider}`;
  },
  /** The login through the provider (`provider`: its name, e.g. Authentik). */
  ssoLogin(provider: string | null): string {
    return provider !== null ? `SSO (${provider})` : 'SSO';
  },
  twoFactorLabel: 'Two-factor',
  on: 'on',
  off: 'off',
  languageLabel: 'Language',
  browserLanguage: "the browser's",
  madeLabel: 'Created',
  invitationLabel: 'Invitation',
  deletionLabel: 'Deletion',
  sessionsLabel: 'Sessions',
  /** What an account doesn't have (an invited one's name, a deletion that isn't planned). */
  notAvailable: 'n/a',
  sendAgain: 'Send again',
  newLinkWent(address: string): string {
    return `A new link went to ${address}; the old one stops working.`;
  },
  otherAddress: 'Other address',
  sendThere: 'Send the link there',
  linkWentTo(address: string): string {
    return `A new link went to ${address}.`;
  },
  /** What runs now (after a deploy): the tracker, the gateway, this page, the Archipelago releases. */
  versions: 'Versions',
  versionsSubtitle: 'currently running',
  trackerVersion: 'Tracker',
  gatewayVersion: 'Gateway',
  pageVersion: 'This page',
  releasesLabel: 'Archipelago',
  notReachable: 'not reachable',
  settings: 'Settings',
  settingsSubtitle: 'for everyone',
  sessionsPerUser: 'Sessions per user (default)',
  sessionsPerUserTip:
    'How many running sessions of their own a user may have at once (0 to 20; 0: only Administrators create ' +
    'sessions). Only sessions they created count, not ones they manage for others. An account can get its own ' +
    'limit in its panel; this default applies to all others. Administrators have no limit; the number of game ' +
    'servers applies to everyone.',
  gameServers: 'Game servers at once',
  gameServersTip:
    'How many game servers may run at the same time, of all sessions together (empty: no limit). Each one needs ' +
    "memory on the gateway (a few hundred MB); a finished session's doesn't run. Applies to Administrators too.",
  oneToHundred: '1 to 100, or empty for no limit',
  idleMinutes: 'Sleep after (minutes)',
  idleMinutesTip:
    'A game server without players for this long stops, and starts again by itself when a player connects (if ' +
    "fewer run than may at once). Hosted slots don't count as players. 0: never. An Administrator can keep a " +
    'session running in its panel.',
  minecraftIdleMinutes: 'Minecraft sleeps after (minutes)',
  minecraftIdleMinutesTip:
    'A hosted Minecraft server without players for this long stops, and starts again when someone joins it. Its ' +
    'world stays. While someone plays on it, its session stays awake too. 0: never.',
  zeroToDay: '0 to 1440 minutes',
  watchStreams: 'Share-link streams per address',
  watchStreamsTip:
    'How many live dashboards opened by share links one address may hold at the same time (empty: no limit). ' +
    'Everyone behind one internet connection shares an address: raise it for an event where many watch from the ' +
    'same network. More than that get the dashboard without live updates.',
  oneToThousand: '1 to 1000, or empty for no limit',
  /** In an account's panel: its running sessions against its limit, and its own number. */
  ownSessionsLabel: 'Self-created sessions',
  sessionsOf(running: number, limit: number): string {
    return `${running} running, limit ${limit}`;
  },
  theDefault: '(default)',
  noLimit: 'no limit',
  ownLimit: 'Self-created sessions limit',
  useDefault: 'Use default',
  limitSaved(name: string): string {
    return `Saved for ${name}.`;
  },
  saved: 'Saved.',
  zeroToTwenty: '0 to 20',
  // Keeping an account out, deleting it
  timedOutPill: 'timed out',
  suspendedPill: 'suspended',
  accessLabel: 'Access',
  mayLogIn: 'can log in',
  timedOutUntil(date: string): string {
    return `timed out until ${date}`;
  },
  suspended: 'suspended until lifted',
  /** After the state: who did it, and why if they said. */
  keptOutBy(name: string): string {
    return `by ${name}`;
  },
  keptOutFor(reason: string): string {
    return `Reason: ${reason}`;
  },
  reason: 'Reason (optional; shown to them)',
  timeOut(time: TimeOut): string {
    switch (time) {
      case '1h':
        return '1 hour';
      case '3h':
        return '3 hours';
      case '6h':
        return '6 hours';
      case '12h':
        return '12 hours';
      case '1d':
        return '1 day';
      case '2d':
        return '2 days';
      case '3d':
        return '3 days';
      case '7d':
        return '1 week';
      case '14d':
        return '2 weeks';
      case '30d':
        return '30 days';
    }
  },
  timeOutButton: 'Time out',
  suspendButton: 'Suspend',
  letInButton: 'Let in again',
  // The avatar
  avatarLabel: 'Avatar',
  avatarBlockedBy(since: string, by: string): string {
    return `uploads switched off since ${since} by ${by}`;
  },
  removeAvatar: 'Remove avatar',
  avatarRemoved(name: string): string {
    return `${name}'s avatar is removed.`;
  },
  blockAvatar: 'No more avatars',
  avatarBlockedDone(name: string): string {
    return `${name} can't upload avatars any more.`;
  },
  allowAvatar: 'Allow avatars again',
  avatarAllowed(name: string): string {
    return `${name} can upload an avatar again.`;
  },
  avatarTip:
    'Avatars are checked automatically. "Remove avatar" takes one away that slipped through; "No more avatars" also ' +
    'keeps the account from uploading another.',
  deleteButton: 'Delete account',
  reallyDelete(name: string): string {
    return `Really delete ${name}? Their sessions keep their name. This can't be undone.`;
  },
  deleteNow: 'Delete now',
  timedOutDone(name: string): string {
    return `${name} is timed out and was told by mail.`;
  },
  suspendedDone(name: string): string {
    return `${name} is suspended and was told by mail.`;
  },
  letInDone(name: string): string {
    return `${name} can log in again and was told by mail.`;
  },
  keptOutTip:
    "A timed-out or suspended account can't log in, and its logins (Randogeddon Bridge's too) end at once. Its " +
    'sessions go on and its games stay connected. A time-out ends by itself.',
  managedElsewhere: 'Administrators are managed where they log in.',
};

export type UserAdminTexts = typeof englishUserAdmin;

export const germanUserAdmin: UserAdminTexts = {
  title: 'Benutzer',
  subtitle(accounts: number, invited: number): string {
    return `${accounts} ${accounts === 1 ? 'Konto' : 'Konten'}${invited > 0 ? `, ${invited} eingeladen` : ''}`;
  },
  email: 'E-Mail-Adresse',
  suggestedName: 'Namensvorschlag',
  invite: 'Einladen',
  invited(address: string): string {
    return `${address} eingeladen: Der Link funktioniert 7 Tage.`;
  },
  invitedPill: 'eingeladen',
  administrator: 'Administrator',
  noSession: 'keine Session',
  linkExpired: 'der Link ist abgelaufen',
  linkWorksUntil(date: string): string {
    return `der Link funktioniert bis ${date}`;
  },
  deletedOn(date: string): string {
    return `wird am ${date} gelöscht`;
  },
  autoDeletion(period: string): string {
    return `automatisch löschen: ${period}`;
  },
  nameLabel: 'Name',
  emailLabel: 'E-Mail',
  idLabel: 'ID',
  stateLabel: 'Status',
  active: 'aktiv',
  groupLabel: 'Gruppe',
  userGroup: 'Benutzer',
  loginLabel: 'Anmeldung',
  passwordLogin: 'Passwort',
  emailVerifiedBy(provider: string, verified: boolean): string {
    return verified ? `in ${provider} bestätigt` : `in ${provider} nicht bestätigt`;
  },
  ssoLogin(provider: string | null): string {
    return provider !== null ? `SSO (${provider})` : 'SSO';
  },
  twoFactorLabel: 'Zwei-Faktor',
  on: 'an',
  off: 'aus',
  languageLabel: 'Sprache',
  browserLanguage: 'die des Browsers',
  madeLabel: 'Erstellt',
  invitationLabel: 'Einladung',
  deletionLabel: 'Löschung',
  sessionsLabel: 'Sessions',
  notAvailable: 'k. A.',
  sendAgain: 'Erneut senden',
  newLinkWent(address: string): string {
    return `Ein neuer Link ging an ${address}; der alte funktioniert nicht mehr.`;
  },
  otherAddress: 'Andere Adresse',
  sendThere: 'Den Link dorthin senden',
  linkWentTo(address: string): string {
    return `Ein neuer Link ging an ${address}.`;
  },
  versions: 'Versionen',
  versionsSubtitle: 'aktuell laufend',
  trackerVersion: 'Tracker',
  gatewayVersion: 'Gateway',
  pageVersion: 'Diese Seite',
  releasesLabel: 'Archipelago',
  notReachable: 'nicht erreichbar',
  settings: 'Einstellungen',
  settingsSubtitle: 'für alle',
  sessionsPerUser: 'Sessions pro Benutzer (Standard)',
  sessionsPerUserTip:
    'Wie viele eigene laufende Sessions ein Benutzer gleichzeitig haben darf (0 bis 20; 0: nur Administratoren ' +
    'erstellen Sessions). Es zählen nur selbst erstellte Sessions, nicht die, die jemand für andere verwaltet. ' +
    'Ein Konto kann in seinem Fenster ein eigenes Limit bekommen; dieser Standard gilt für alle anderen. ' +
    'Administratoren haben kein Limit; die Zahl der Spielserver gilt für alle.',
  gameServers: 'Spielserver gleichzeitig',
  gameServersTip:
    'Wie viele Spielserver gleichzeitig laufen dürfen, über alle Sessions zusammen (leer: ohne Grenze). Jeder ' +
    'braucht Speicher auf dem Gateway (ein paar hundert MB); der einer beendeten Session läuft nicht. Gilt auch ' +
    'für Administratoren.',
  oneToHundred: '1 bis 100, oder leer für ohne Grenze',
  idleMinutes: 'Schlafen nach (Minuten)',
  idleMinutesTip:
    'Ein Spielserver, der so lange ohne Spieler ist, stoppt und startet von selbst wieder, sobald sich jemand ' +
    'verbindet (wenn weniger laufen, als gleichzeitig dürfen). Gehostete Slots zählen nicht als Spieler. 0: ' +
    'nie. Ein Administrator kann eine Session in ihrem Fenster weiterlaufen lassen.',
  minecraftIdleMinutes: 'Minecraft schläft nach (Minuten)',
  minecraftIdleMinutesTip:
    'Ein gehosteter Minecraft-Server, der so lange ohne Spieler ist, stoppt und startet wieder, sobald jemand ' +
    'beitritt. Seine Welt bleibt erhalten. Solange jemand darauf spielt, bleibt auch seine Session wach. 0: nie.',
  zeroToDay: '0 bis 1440 Minuten',
  watchStreams: 'Streams per Freigabe-Link je Adresse',
  watchStreamsTip:
    'Wie viele per Freigabe-Link geöffnete Live-Dashboards eine Adresse gleichzeitig halten darf (leer: ohne ' +
    'Grenze). Alle hinter einem Internetanschluss teilen sich eine Adresse: Erhöhe den Wert für eine ' +
    'Veranstaltung, bei der viele aus demselben Netz zuschauen. Wer darüber liegt, bekommt das Dashboard ohne ' +
    'Live-Aktualisierung.',
  oneToThousand: '1 bis 1000, oder leer für ohne Grenze',
  ownSessionsLabel: 'Selbst erstellte Sessions',
  sessionsOf(running: number, limit: number): string {
    return `${running} laufend, Limit ${limit}`;
  },
  theDefault: '(Standard)',
  noLimit: 'kein Limit',
  ownLimit: 'Limit selbst erstellter Sessions',
  useDefault: 'Standard verwenden',
  limitSaved(name: string): string {
    return `Für ${name} gespeichert.`;
  },
  saved: 'Gespeichert.',
  zeroToTwenty: '0 bis 20',
  timedOutPill: 'Auszeit',
  suspendedPill: 'gesperrt',
  accessLabel: 'Zugang',
  mayLogIn: 'kann sich anmelden',
  timedOutUntil(date: string): string {
    return `Auszeit bis ${date}`;
  },
  suspended: 'gesperrt bis zur Aufhebung',
  keptOutBy(name: string): string {
    return `von ${name}`;
  },
  keptOutFor(reason: string): string {
    return `Grund: ${reason}`;
  },
  reason: 'Grund (optional; wird der Person mitgeteilt)',
  timeOut(time: TimeOut): string {
    switch (time) {
      case '1h':
        return '1 Stunde';
      case '3h':
        return '3 Stunden';
      case '6h':
        return '6 Stunden';
      case '12h':
        return '12 Stunden';
      case '1d':
        return '1 Tag';
      case '2d':
        return '2 Tage';
      case '3d':
        return '3 Tage';
      case '7d':
        return '1 Woche';
      case '14d':
        return '2 Wochen';
      case '30d':
        return '30 Tage';
    }
  },
  timeOutButton: 'Auszeit geben',
  suspendButton: 'Sperren',
  letInButton: 'Wieder zulassen',
  avatarLabel: 'Avatar',
  avatarBlockedBy(since: string, by: string): string {
    return `Hochladen abgeschaltet seit ${since} von ${by}`;
  },
  removeAvatar: 'Avatar entfernen',
  avatarRemoved(name: string): string {
    return `Der Avatar von ${name} ist entfernt.`;
  },
  blockAvatar: 'Keine Avatare mehr',
  avatarBlockedDone(name: string): string {
    return `${name} kann keine Avatare mehr hochladen.`;
  },
  allowAvatar: 'Avatare wieder erlauben',
  avatarAllowed(name: string): string {
    return `${name} kann wieder einen Avatar hochladen.`;
  },
  avatarTip:
    'Avatare werden automatisch geprüft. „Avatar entfernen“ nimmt einen weg, der durchgerutscht ist; „Keine Avatare ' +
    'mehr“ verhindert auch, dass das Konto einen neuen hochlädt.',
  deleteButton: 'Konto löschen',
  reallyDelete(name: string): string {
    return `${name} wirklich löschen? Die Sessions behalten den Namen. Das lässt sich nicht rückgängig machen.`;
  },
  deleteNow: 'Jetzt löschen',
  timedOutDone(name: string): string {
    return `${name} hat eine Auszeit und wurde per Mail informiert.`;
  },
  suspendedDone(name: string): string {
    return `${name} ist gesperrt und wurde per Mail informiert.`;
  },
  letInDone(name: string): string {
    return `${name} kann sich wieder anmelden und wurde per Mail informiert.`;
  },
  keptOutTip:
    'Ein Konto mit Auszeit oder Sperre kann sich nicht anmelden, und seine Anmeldungen (auch die von ' +
    'Randogeddon Bridge) enden sofort. Seine Sessions laufen weiter, und seine Spiele bleiben verbunden. Eine ' +
    'Auszeit endet von selbst.',
  managedElsewhere: 'Administratoren werden dort verwaltet, wo sie sich anmelden.',
};
