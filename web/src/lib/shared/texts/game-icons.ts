// The Administrators' game icons card

/** The panel's game icons: a picture per game in place of its initials, their upload, replacement and removal. */
export const englishGameIcons = {
  title: 'Game icons',
  subtitle: 'a picture per game, in place of its initials',
  tip:
    "A game's icon is shown wherever the game is: in the slot rows, the dialogs, the feed and the game picker; " +
    'a game without one shows its initials. PNG, JPEG, GIF or WebP, up to 4 MB and 2048 pixels each way: it is ' +
    "made 128 pixels on its longer side before it is uploaded. Icons are the games' own pictures: upload only " +
    'one you may use.',
  /** Above the games of sessions that have no icon yet. */
  missing: 'Games of sessions without an icon',
  noneMissing: 'Every game of the sessions has an icon.',
  noneYet: 'No icons yet: upload one for a game below.',
  listing: 'The icons are listed…',
  /** A game typed in by hand (one that isn't in a session yet). */
  otherGame: 'Another game',
  gameName: "The game's name, as the sessions have it",
  upload: 'Upload',
  replace: 'Replace',
  remove: 'Remove',
  removeQuestion(game: string): string {
    return `Remove the icon of ${game}? Its initials are shown again.`;
  },
  yesRemove: 'Yes, remove',
  uploading(game: string): string {
    return `Uploading the icon of ${game}…`;
  },
  added(game: string): string {
    return `The icon of ${game} is taken`;
  },
  notAdded(game: string, error: string): string {
    return `The icon of ${game} was not taken: ${error}`;
  },
  removed(game: string): string {
    return `The icon of ${game} is removed`;
  },
  /** The browser couldn't read the picked picture as an image. */
  notAnImage: "The browser can't read it as an image",
  /** An icon's size in pixels and bytes. */
  sized(width: number, height: number, bytes: string): string {
    return `${width} × ${height}, ${bytes}`;
  },
};

export type GameIconTexts = typeof englishGameIcons;

export const germanGameIcons: GameIconTexts = {
  title: 'Spielsymbole',
  subtitle: 'ein Bild je Spiel, statt seiner Initialen',
  tip:
    'Das Symbol eines Spiels steht überall, wo das Spiel steht: in den Slot-Zeilen, den Dialogen, dem Verlauf ' +
    'und der Spielauswahl; ein Spiel ohne zeigt seine Initialen. PNG, JPEG, GIF oder WebP, bis 4 MB und 2048 ' +
    'Pixel in jede Richtung: Vor dem Hochladen wird es auf 128 Pixel an seiner längeren Seite gebracht. Symbole ' +
    'sind Bilder der Spiele: Lade nur eines hoch, das du nutzen darfst.',
  missing: 'Spiele der Sessions ohne Symbol',
  noneMissing: 'Jedes Spiel der Sessions hat ein Symbol.',
  noneYet: 'Noch keine Symbole: Lade unten eines für ein Spiel hoch.',
  listing: 'Die Symbole werden aufgelistet…',
  otherGame: 'Ein anderes Spiel',
  gameName: 'Der Name des Spiels, wie die Sessions ihn haben',
  upload: 'Hochladen',
  replace: 'Ersetzen',
  remove: 'Entfernen',
  removeQuestion(game: string): string {
    return `Das Symbol von ${game} entfernen? Dann stehen wieder seine Initialen da.`;
  },
  yesRemove: 'Ja, entfernen',
  uploading(game: string): string {
    return `Lade das Symbol von ${game} hoch…`;
  },
  added(game: string): string {
    return `Das Symbol von ${game} ist übernommen`;
  },
  notAdded(game: string, error: string): string {
    return `Das Symbol von ${game} wurde nicht übernommen: ${error}`;
  },
  removed(game: string): string {
    return `Das Symbol von ${game} ist entfernt`;
  },
  notAnImage: 'Der Browser kann es nicht als Bild lesen',
  sized(width: number, height: number, bytes: string): string {
    return `${width} × ${height}, ${bytes}`;
  },
};
