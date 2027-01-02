// The Administrators' APWorlds card

/** The panel's APWorlds: the games of each Archipelago release, uploads, tries, removals. */
export const englishApworlds = {
  title: 'Archipelago',
  subtitle: 'the releases the gateway runs, and their games',
  tip:
    'The games each Archipelago release of the gateway can generate and serve: the bundled ones, plus APWorlds. ' +
    "APWorlds uploaded here are kept per release; ones put into the server's custom_worlds/ count for every " +
    'release. An APWorld uploaded for another release can be tried with this one; it may or may not work.',
  notAdded(file: string, error: string): string {
    return `${file} wasn't added because it doesn't load: ${error}`;
  },
  brings(file: string, games: string): string {
    return `${file} brings ${games}`;
  },
  /** `files` (the `n`th of `of` parts of what was picked) being uploaded. */
  uploading(files: string, n: number, of: number): string {
    return of === 1 ? `Uploading ${files}…` : `Uploading ${files} (${n} of ${of})…`;
  },
  /** An upload whose file is in the library already. */
  replacesFile(file: string): string {
    return `${file} is in the library already. Replace it?`;
  },
  /** An upload whose `game` comes from `other` now. */
  replacesGame(file: string, game: string, other: string): string {
    return `${file} brings ${game}, which comes from ${other} now. Replace ${other} with it?`;
  },
  replace: 'Replace',
  skip: 'Skip',
  skipped(file: string): string {
    return `${file} was skipped; nothing changed`;
  },
  /** An uploaded file's pill while it isn't done: its turn hasn't come, it is checked, it waits for an answer. */
  pillWaiting: 'Waiting for its turn',
  pillChecking: 'Uploading, and Archipelago checks it',
  pillAsking: 'Waiting for your answer above',
  /** Takes away what the last upload, try or removal said. */
  clearOutcome: 'Clear',
  removing(files: string): string {
    return `Removing ${files}…`;
  },
  removed(file: string, release: string): string {
    return `${file} removed from Archipelago ${release}`;
  },
  trying(file: string, release: string): string {
    return `Trying ${file} with Archipelago ${release}…`;
  },
  /** After `what` ("Uploading x.apworld…"): the release lists its games again. */
  relisting(what: string): string {
    return `${what} Archipelago lists its games again; that takes a moment.`;
  },
  listing: 'Listing the games of each release…',
  noRelease: 'The gateway reports no Archipelago release.',
  upload: 'upload apworld',
  uploadedTip:
    'The bundled games, and the custom ones: each APWorld with its game and version; its tip says its file name ' +
    'and size.',
  supportedVersions: 'Supported versions',
  gold: 'gold',
  goldMeaning: 'Loaded with this release.',
  orange: 'orange',
  orangeMeaning: 'Uploaded for another release and tried here: untested.',
  red: 'red',
  redMeaning: 'No game loaded from it (see below why).',
  grey: 'grey',
  greyMeaning: "Put into the server's custom_worlds/ by hand; it can't be removed here.",
  noneYet: "None yet: upload one for a game that isn't bundled.",
  /** `files`: the picked ones, by name. */
  removeQuestion(files: string, release: string): string {
    return `Remove ${files}? Their games can't be used for new sessions of Archipelago ${release} then.`;
  },
  yesRemove: 'Yes, remove',
  removeSome: 'remove',
  pickToRemove: "Pick the files to remove (grey ones were placed by hand and can't be removed here).",
  removeCount(n: number): string {
    return `Remove (${n})`;
  },
  selectAll: 'Select all',
  selectNone: 'Select none',
  didntLoad(name: string, reason: string): string {
    return `Didn't load: ${name}: ${reason}`;
  },
  needsFile(games: string): string {
    return `Can't be generated here, because Archipelago needs a ROM the server doesn't have: ${games}`;
  },
  fromOtherReleases: 'From other releases',
  fromRelease(file: string, release: string): string {
    return `${file} (Archipelago ${release})`;
  },
  tryWith(release: string): string {
    return `Try with ${release}`;
  },
  supportedGames(n: number): string {
    return `Supported games (${n})`;
  },
  bundled: 'bundled',
  fromApworld: 'custom games',
  noGame: 'no game',
  from(release: string): string {
    return `from ${release}`;
  },
  needsAp(version: string): string {
    return `needs Archipelago ${version} or newer`;
  },
  olderVersions(n: number): string {
    return `Older versions (${n})`;
  },
  olderTip:
    'An upload that replaces an APWorld keeps the one before: the sessions generated with it stay on it, and a new ' +
    'session can pick it. It can be deleted once no session uses it.',
  usedBy(sessions: string): string {
    return `used by ${sessions}`;
  },
  unused: 'unused',
  deleteVersion: 'delete',
  deleteQuestion(what: string): string {
    return `Delete ${what} for good?`;
  },
  yesDelete: 'Yes, delete',
};

export type ApworldTexts = typeof englishApworlds;

export const germanApworlds: ApworldTexts = {
  title: 'Archipelago',
  subtitle: 'die Releases, die das Gateway ausführt, und ihre Spiele',
  tip:
    'Die Spiele, die jedes Archipelago-Release des Gateways generieren und bereitstellen kann: die ' +
    'mitgelieferten, dazu APWorlds. Hier hochgeladene APWorlds gelten je Release; die im Ordner custom_worlds/ ' +
    'des Servers gelten für jedes Release. Eine für ein anderes Release hochgeladene APWorld kann mit diesem ' +
    'ausprobiert werden; das kann klappen oder nicht.',
  notAdded(file: string, error: string): string {
    return `${file} wurde nicht hinzugefügt, weil sie sich nicht laden lässt: ${error}`;
  },
  brings(file: string, games: string): string {
    return `${file} bringt ${games}`;
  },
  uploading(files: string, n: number, of: number): string {
    return of === 1 ? `Lade ${files} hoch…` : `Lade ${files} hoch (${n} von ${of})…`;
  },
  replacesFile(file: string): string {
    return `${file} ist schon in der Bibliothek. Ersetzen?`;
  },
  replacesGame(file: string, game: string, other: string): string {
    return `${file} bringt ${game}, das jetzt aus ${other} kommt. ${other} dadurch ersetzen?`;
  },
  replace: 'Ersetzen',
  skip: 'Überspringen',
  skipped(file: string): string {
    return `${file} wurde übersprungen; nichts geändert`;
  },
  pillWaiting: 'Wartet, bis sie dran ist',
  pillChecking: 'Wird hochgeladen, Archipelago prüft sie',
  pillAsking: 'Wartet auf deine Antwort oben',
  clearOutcome: 'Leeren',
  removing(files: string): string {
    return `Entferne ${files}…`;
  },
  removed(file: string, release: string): string {
    return `${file} aus Archipelago ${release} entfernt`;
  },
  trying(file: string, release: string): string {
    return `${file} wird mit Archipelago ${release} ausprobiert…`;
  },
  relisting(what: string): string {
    return `${what} Archipelago listet seine Spiele neu auf; das dauert einen Moment.`;
  },
  listing: 'Die Spiele jedes Release werden aufgelistet…',
  noRelease: 'Das Gateway meldet kein Archipelago-Release.',
  upload: 'apworld hochladen',
  uploadedTip:
    'Die mitgelieferten Spiele und die eigenen: jede APWorld mit ihrem Spiel und ihrer Version; ihr Tipp nennt ' +
    'Dateiname und Größe.',
  supportedVersions: 'Unterstützte Versionen',
  gold: 'gold',
  goldMeaning: 'Mit diesem Release geladen.',
  orange: 'orange',
  orangeMeaning: 'Für ein anderes Release hochgeladen und hier ausprobiert: ungetestet.',
  red: 'rot',
  redMeaning: 'Kein Spiel daraus geladen (warum, steht unten).',
  grey: 'grau',
  greyMeaning: 'Von Hand ins custom_worlds/ des Servers gelegt; hier nicht entfernbar.',
  noneYet: 'Noch keine: Lade eine für ein Spiel hoch, das nicht mitgeliefert wird.',
  removeQuestion(files: string, release: string): string {
    return `${files} entfernen? Ihre Spiele sind dann für neue Sessions mit Archipelago ${release} nicht mehr ` +
      'nutzbar.';
  },
  yesRemove: 'Ja, entfernen',
  removeSome: 'entfernen',
  pickToRemove:
    'Wähle die Dateien zum Entfernen (graue wurden von Hand abgelegt und lassen sich hier nicht entfernen).',
  removeCount(n: number): string {
    return `Entfernen (${n})`;
  },
  selectAll: 'Alle auswählen',
  selectNone: 'Keine auswählen',
  didntLoad(name: string, reason: string): string {
    return `Nicht geladen: ${name}: ${reason}`;
  },
  needsFile(games: string): string {
    return `Hier nicht generierbar, weil Archipelago dafür ein ROM braucht, das der Server nicht hat: ${games}`;
  },
  fromOtherReleases: 'Aus anderen Releases',
  fromRelease(file: string, release: string): string {
    return `${file} (Archipelago ${release})`;
  },
  tryWith(release: string): string {
    return `Mit ${release} ausprobieren`;
  },
  supportedGames(n: number): string {
    return `Unterstützte Spiele (${n})`;
  },
  bundled: 'mitgeliefert',
  fromApworld: 'eigene Spiele',
  noGame: 'kein Spiel',
  from(release: string): string {
    return `aus ${release}`;
  },
  needsAp(version: string): string {
    return `braucht Archipelago ${version} oder neuer`;
  },
  olderVersions(n: number): string {
    return `Ältere Versionen (${n})`;
  },
  olderTip:
    'Ersetzt ein Upload eine APWorld, bleibt die bisherige erhalten: Die damit generierten Sessions bleiben dabei, ' +
    'und eine neue Session kann sie auswählen. Löschen lässt sie sich, sobald keine Session sie mehr nutzt.',
  usedBy(sessions: string): string {
    return `genutzt von ${sessions}`;
  },
  unused: 'ungenutzt',
  deleteVersion: 'löschen',
  deleteQuestion(what: string): string {
    return `${what} endgültig löschen?`;
  },
  yesDelete: 'Ja, löschen',
};
