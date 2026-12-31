// A finished session played again, and the animation at its end

export const englishReplay = {
  title: 'Replay',
  views: 'View',
  orbit: 'Orbit',
  race: 'Race',
  dashboard: 'Dashboard',
  play: 'Play',
  pause: 'Pause',
  restart: 'From the start',
  close: 'Close the replay',
  /** The timeline, for assistive tools. */
  position: 'Where the replay is',
  length: 'The whole session in',
  minutes(n: number): string {
    return `${n} min`;
  },
  dayOf(day: number, days: number): string {
    return `Day ${day} of ${days}`;
  },
  checksOf(checked: string, total: string): string {
    return `${checked} of ${total} checks`;
  },
  loading: 'Loading the replay…',
  failed: 'The replay could not be loaded.',
  again: 'Try again',
  nothing: 'Nothing was recorded of this session.',
  goal: 'Goal',
  released: 'Released',
  locked: 'Locked',
  feed: 'What happened',
  /** A progression item whose name isn't known. */
  anItem: 'a progression item',
  /** `{slot} is unlocked`. */
  opened: '{slot} is unlocked',
  /** The orbit's picture, for assistive tools. */
  picture(percent: string): string {
    return `Every slot with its progress; the session is at ${percent}`;
  },
};

export type ReplayTexts = typeof englishReplay;

export const germanReplay: ReplayTexts = {
  title: 'Replay',
  views: 'Ansicht',
  orbit: 'Orbit',
  race: 'Rennen',
  dashboard: 'Dashboard',
  play: 'Abspielen',
  pause: 'Pause',
  restart: 'Von vorn',
  close: 'Replay schließen',
  position: 'Stelle im Replay',
  length: 'Die ganze Session in',
  minutes(n: number): string {
    return `${n} Min.`;
  },
  dayOf(day: number, days: number): string {
    return `Tag ${day} von ${days}`;
  },
  checksOf(checked: string, total: string): string {
    return `${checked} von ${total} Checks`;
  },
  loading: 'Replay wird geladen…',
  failed: 'Das Replay konnte nicht geladen werden.',
  again: 'Nochmal versuchen',
  nothing: 'Von dieser Session wurde nichts aufgezeichnet.',
  goal: 'Ziel',
  released: 'Freigegeben',
  locked: 'Gesperrt',
  feed: 'Was passiert ist',
  anItem: 'ein Progression-Item',
  opened: '{slot} ist entsperrt',
  picture(percent: string): string {
    return `Alle Slots mit ihrem Fortschritt; die Session steht bei ${percent}`;
  },
};
