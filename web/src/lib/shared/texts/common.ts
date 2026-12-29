// Words used all over the app

/** Words used all over the app. */
export const englishCommon = {
  save: 'Save',
  cancel: 'Cancel',
  copy: 'Copy',
  /** On a copy's button for a moment after it copied. */
  copied: 'Copied',
  search: 'Search…',
  nothingFound: 'Nothing found',
  logOut: 'Log out',
  allYourSessions: 'All your sessions',
  /** In place of `allYourSessions` for someone with one session: the sessions' page opens it. */
  yourSession: 'Your session',
  serverUnreachable: "The server can't be reached",
  unexpectedAnswer: 'Unexpected answer',
  failed(status: number): string {
    return `Failed (${status})`;
  },
};

export type CommonTexts = typeof englishCommon;

export const germanCommon: CommonTexts = {
  save: 'Speichern',
  cancel: 'Abbrechen',
  copy: 'Kopieren',
  copied: 'Kopiert',
  search: 'Suchen…',
  nothingFound: 'Nichts gefunden',
  logOut: 'Abmelden',
  allYourSessions: 'Alle deine Sessions',
  yourSession: 'Deine Session',
  serverUnreachable: 'Der Server ist nicht erreichbar',
  unexpectedAnswer: 'Unerwartete Antwort',
  failed(status: number): string {
    return `Fehlgeschlagen (${status})`;
  },
};
