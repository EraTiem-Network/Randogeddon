// Around every page: the top card

/** Around every page: the top card, and what the page says when there is nothing to show. */
export const englishFrame = {
  cantReachServer: "Can't reach the server – trying again…",
  /** A logout that didn't reach the server: the login is still valid. */
  notLoggedOut: "The server can't be reached, so you are still logged in. Please try again.",
  loggedInAs(name: string): string {
    return `You're logged in as ${name}. To sign up with this invitation, log out and open this link again.`;
  },
  noSuchSession(id: string): string {
    return `There is no session ${id}, or you aren't part of it.`;
  },
  allSessions: 'All sessions',
  pickASession: 'Pick a session',
  noSession: 'No session',
  /** The bubble at the panel's button while the user has no session. */
  newSessionQuestion: 'New session?',
  seed(name: string): string {
    return `Seed ${name}`;
  },
  archipelago(version: string): string {
    return `AP ${version}`;
  },
  pickOneOfYourSessions: 'Pick one of your sessions',
  connecting: 'Connecting to the tracker…',
  reconnecting: 'reconnecting…',
  spoilerCompleting: 'spoiler log being completed',
  spoilerCompletingTip:
    'The seed runs. Its spoiler log is worked out once more in the background: first the playthrough, then the ' +
    'paths to every item. The spoiler log gets a tab for each; a hint\'s "next in playthrough" waits for the ' +
    'playthrough.',
  finished: 'finished',
  live: 'live',
  serverOffline: 'server offline',
  /** After the percentage: `of 12,345 checks done` (`total` formatted already). */
  ofChecksDone(checked: string, total: string): string {
    return `${checked} of ${total} checks done`;
  },
  /** The session's hint mode: `hints 10%`, `free hints`, `auto hints only`, … */
  hintMode(pointHints: boolean, costPercent: number, autoHints: boolean, picks = 0): string {
    const own = picks > 0 ? `own hints (${picks})` : null;
    const points = !pointHints ? own : costPercent === 0 ? 'free hints' : `hints ${costPercent}%`;
    if (points !== null && autoHints) return `${points} + auto hints`;
    if (points !== null) return points;
    if (autoHints) return 'auto hints only';
    return 'no hints';
  },
};

export type FrameTexts = typeof englishFrame;

export const germanFrame: FrameTexts = {
  cantReachServer: 'Der Server ist nicht erreichbar – versuche erneut…',
  notLoggedOut: 'Der Server ist nicht erreichbar, du bist also noch angemeldet. Bitte versuch es erneut.',
  loggedInAs(name: string): string {
    return `Du bist als ${name} angemeldet. Um dich mit dieser Einladung zu registrieren, melde dich ab und ` +
      'öffne diesen Link erneut.';
  },
  noSuchSession(id: string): string {
    return `Es gibt keine Session ${id}, oder du bist nicht dabei.`;
  },
  allSessions: 'Alle Sessions',
  pickASession: 'Session wählen',
  noSession: 'Keine Session',
  newSessionQuestion: 'Neue Session?',
  seed(name: string): string {
    return `Seed ${name}`;
  },
  archipelago(version: string): string {
    return `AP ${version}`;
  },
  pickOneOfYourSessions: 'Wähle eine deiner Sessions',
  connecting: 'Verbinde mit dem Tracker…',
  reconnecting: 'verbinde neu…',
  spoilerCompleting: 'Spoiler-Log wird vervollständigt',
  spoilerCompletingTip:
    'Der Seed läuft. Sein Spoiler-Log wird im Hintergrund noch einmal berechnet: zuerst der Lösungsweg, dann ' +
    'die Wege zu jedem Item. Das Spoiler-Log bekommt je einen Tab; „Nächstes im Lösungsweg“ eines Hinweises ' +
    'wartet auf den Lösungsweg.',
  finished: 'beendet',
  live: 'live',
  serverOffline: 'Server offline',
  ofChecksDone(checked: string, total: string): string {
    return `${checked} von ${total} Checks erledigt`;
  },
  hintMode(pointHints: boolean, costPercent: number, autoHints: boolean, picks = 0): string {
    const own = picks > 0 ? `eigene Hinweise (${picks})` : null;
    const points = !pointHints ? own : costPercent === 0 ? 'Hinweise gratis' : `Hinweise ${costPercent} %`;
    if (points !== null && autoHints) return `${points} + Auto-Hinweise`;
    if (points !== null) return points;
    if (autoHints) return 'nur Auto-Hinweise';
    return 'keine Hinweise';
  },
};
