// A session's people, its watchers and its share link; the share link's page
import type { SessionRole } from '../codes.ts';

/** A session's people (in the panel), its watchers (for its players) and its share link. */
export const englishPeople = {
  role(role: SessionRole): string {
    switch (role) {
      case 'player':
        return 'Player';
      case 'manager':
        return 'Session-Manager';
      case 'support':
        return 'Support';
      case 'watcher':
      default:
        return 'Watcher';
    }
  },
  /** `2 watchers`. */
  roleCount(role: SessionRole, n: number): string {
    switch (role) {
      case 'player':
        return n === 1 ? '1 player' : `${n} players`;
      case 'manager':
        return n === 1 ? '1 Session-Manager' : `${n} Session-Managers`;
      case 'support':
        return `${n} support`;
      case 'watcher':
      default:
        return n === 1 ? '1 watcher' : `${n} watchers`;
    }
  },
  /** What a part in the session means (the ⓘ). */
  roleTip(role: SessionRole): string {
    switch (role) {
      case 'player':
        return "Plays one or more of the session's slots.";
      case 'manager':
        return 'Manages the session as you do: its state, game server, console, cheats and people.';
      case 'support':
        return 'Helps the players: gives items, checks locations and free hints, and sees the spoiler log while ' +
          'it runs. Logged in the feed.';
      case 'watcher':
      default:
        return 'Follows the session: dashboard, feed and hints; no slots; the spoiler log once it has finished.';
    }
  },
  title: 'People',
  /** The person panel's: another part for them, e.g. `Make Session-Manager`. */
  makeRole(role: SessionRole): string {
    return `Make ${englishPeople.role(role).toLowerCase().replaceAll('session-manager', 'Session-Manager')}`;
  },
  /** A playing Session-Manager, support or watcher: only playing again (their part taken). */
  onlyPlayer: 'Only player',
  partLabel: 'Role',
  slotsLabel: 'Slots',
  noSlots: 'plays no slot',
  progressLabel: 'Progress',
  playedLabel: 'Played',
  lastSeenLabel: 'Last active',
  nowOnline: 'online now',
  never: 'not yet',
  /** The person panel's note for the last Session-Manager. */
  lastManager: "The session's only Session-Manager: make someone else Session-Manager before removing this role.",
  watchers: 'Watchers',
  nobodyWatches: 'nobody watches yet',
  watching(n: number): string {
    return `${n} watching`;
  },
  invited(address: string, role: SessionRole): string {
    return `Invited ${address} as ${englishPeople.role(role).toLowerCase()}: the link works for 7 days.`;
  },
  isNow(name: string, role: SessionRole): string {
    return `${name} is ${englishPeople.role(role).toLowerCase()} now.`;
  },
  nobodyLeft: 'Nobody left to add',
  someone: 'Someone…',
  or: 'or',
  newAddress: 'A new e-mail address',
  adding: 'Adding…',
  invite: 'Invite',
  add: 'Add',
  inviteTip: 'Only an address that has no account gets an invitation; someone who has one is picked by name.',
  takeAway(role: SessionRole): string {
    return `Remove the role ${englishPeople.role(role)}?`;
  },
  yes: 'Yes',
  remove: 'Remove',
  shareLink: 'Share link',
  shareLinkTip:
    'For a stream, or friends without an account: whoever has the link sees the dashboard, read-only and ' +
    'without a login. No slot passwords, no spoiler log. A new link replaces the old one.',
  off: 'off',
  /** `on since 14 Nov 2026, 18:21, made by Alice`. */
  onSince(date: string, by: string | null): string {
    return `on since ${date}${by !== null ? `, created by ${by}` : ''}`;
  },
  newLink: 'New link',
  makeLink: 'Create link',
  yesOff: 'Yes, off',
  turnOff: 'Turn off',
  shownOnlyNow: 'Shown only once: copy it now. The old link no longer works.',
};

export type PeopleTexts = typeof englishPeople;

export const germanPeople: PeopleTexts = {
  role(role: SessionRole): string {
    switch (role) {
      case 'player':
        return 'Spieler';
      case 'manager':
        return 'Session-Manager';
      case 'support':
        return 'Support';
      case 'watcher':
      default:
        return 'Zuschauer';
    }
  },
  roleCount(role: SessionRole, n: number): string {
    return `${n} ${germanPeople.role(role)}`;
  },
  roleTip(role: SessionRole): string {
    switch (role) {
      case 'player':
        return 'Spielt einen oder mehrere Slots der Session.';
      case 'manager':
        return 'Verwaltet die Session wie du: ihren Zustand, Spielserver, Konsole, Cheats und Personen.';
      case 'support':
        return 'Hilft den Spielern: gibt Items, checkt Orte und vergibt Gratis-Hinweise, und sieht das ' +
          'Spoiler-Log, während sie läuft. Im Feed protokolliert.';
      case 'watcher':
      default:
        return 'Verfolgt die Session: Dashboard, Feed und Hinweise; keine Slots, das Spoiler-Log, sobald sie ' +
          'beendet ist.';
    }
  },
  title: 'Personen',
  makeRole(role: SessionRole): string {
    return `Zum ${germanPeople.role(role)} machen`;
  },
  onlyPlayer: 'Nur Spieler',
  partLabel: 'Rolle',
  slotsLabel: 'Slots',
  noSlots: 'spielt keinen Slot',
  progressLabel: 'Fortschritt',
  playedLabel: 'Gespielt',
  lastSeenLabel: 'Zuletzt aktiv',
  nowOnline: 'gerade online',
  never: 'noch nicht',
  lastManager:
    'Der einzige Session-Manager der Session: Mach zuerst jemand anderen zum Session-Manager, bevor du diese ' +
    'Rolle entziehst.',
  watchers: 'Zuschauer',
  nobodyWatches: 'noch schaut niemand zu',
  watching(n: number): string {
    return n === 1 ? '1 schaut zu' : `${n} schauen zu`;
  },
  invited(address: string, role: SessionRole): string {
    return `${address} als ${germanPeople.role(role)} eingeladen: Der Link funktioniert 7 Tage.`;
  },
  isNow(name: string, role: SessionRole): string {
    return `${name} ist jetzt ${germanPeople.role(role)}.`;
  },
  nobodyLeft: 'Niemand mehr hinzuzufügen',
  someone: 'Jemand…',
  or: 'oder',
  newAddress: 'Eine neue E-Mail-Adresse',
  adding: 'Wird hinzugefügt…',
  invite: 'Einladen',
  add: 'Hinzufügen',
  inviteTip:
    'Nur eine Adresse ohne Konto bekommt eine Einladung; wer schon eins hat, wird über den Namen ausgewählt.',
  takeAway(role: SessionRole): string {
    return `Rolle ${germanPeople.role(role)} entziehen?`;
  },
  yes: 'Ja',
  remove: 'Entfernen',
  shareLink: 'Link zum Teilen',
  shareLinkTip:
    'Für einen Stream oder Freunde ohne Konto: Wer den Link hat, sieht das Dashboard, nur lesend und ohne ' +
    'Anmeldung. Keine Slot-Passwörter, kein Spoiler-Log. Ein neuer Link ersetzt den alten.',
  off: 'aus',
  onSince(date: string, by: string | null): string {
    return `an seit ${date}${by !== null ? `, erstellt von ${by}` : ''}`;
  },
  newLink: 'Neuer Link',
  makeLink: 'Link erstellen',
  yesOff: 'Ja, aus',
  turnOff: 'Ausschalten',
  shownOnlyNow: 'Nur jetzt angezeigt: Kopiere ihn. Der alte Link funktioniert nicht mehr.',
};

/** A share link's page: the dashboard without a login. */
export const englishWatch = {
  linkGone: 'This link no longer works: it was turned off or replaced by a new one.',
  /** `12.3 % of 1,234 checks done · watching, read-only`. */
  progress(percent: string, total: string): string {
    return `${percent} % of ${total} checks done · watching, read-only`;
  },
};

export type WatchTexts = typeof englishWatch;

export const germanWatch: WatchTexts = {
  linkGone: 'Dieser Link funktioniert nicht mehr: Er wurde ausgeschaltet oder durch einen neuen ersetzt.',
  progress(percent: string, total: string): string {
    return `${percent} % von ${total} Checks erledigt · Zuschauer-Ansicht, nur lesend`;
  },
};
