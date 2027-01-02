// The games' pages

export const englishGames = {
  title: 'Games',
  subtitle(count: string, release: string): string {
    return `${count} games with Archipelago ${release}: what each one is, how to set it up, its options and its YAML`;
  },
  search: 'Search a game…',
  /** While the server reads every game once, after an update. */
  loading: 'Loading the games… (the first time after an update takes up to a minute)',
  loadingGame: 'Loading…',
  tryAgain: 'Try again',
  none: 'No game with this name',
  back: 'All games',
  apworld: 'APWorld',
  needsRom: 'ROM missing',
  needsFile(file: string): string {
    return `Can't be generated here: Archipelago needs the file “${file}” for it, and the server doesn't have it.`;
  },
  worldVersion(version: string): string {
    return `Version ${version}`;
  },
  archipelago(release: string): string {
    return `Archipelago ${release}`;
  },
  parts: 'This game',
  part: { about: 'About', guide: 'Setup', options: 'Options', yaml: 'YAML' },
  infoPage: 'Page at archipelago.gg',
  optionsPage: 'Set the options online',
  bugPage: 'Report a bug',
  download: 'Download the APWorld',
  downloadNote(file: string): string {
    return `This game isn't part of Archipelago itself. To generate or play it on your computer, open ${file} with ` +
      'Archipelago installed (a double-click), then restart its launcher.';
  },
  editLinks: 'Edit links',
  addLink: 'Add a link',
  linkTitle: 'Title',
  linkUrl: 'https://…',
  removeLink: 'Remove this link',
  noLinks: 'No links of your own yet',
  saving: 'Saving…',
  noInfo: 'This game has no description.',
  noGuide: 'This game has no setup guide.',
  noOptions: 'This game has no options.',
  noTemplate: 'Archipelago makes no template for this game.',
  document: 'Guide',
  by(authors: string): string {
    return `by ${authors}`;
  },
  fromItsWorld: "Written by the game's developers, in their words.",
  findOption: 'Search an option…',
  default: 'Default',
  fromTo(from: number, to: number): string {
    return `${from} to ${to}`;
  },
  valueCount(count: string): string {
    return `${count} possible values`;
  },
  preset: 'Preset',
  noPreset: 'Default values',
  saveYaml: 'Download',
  yamlNote:
    'Put your name after "name:". For each option, either write one value after the colon, or give several values a ' +
    'number: the higher it is, the more often that value is drawn.',
  howTo: 'How do I take part with a game?',
  steps: [
    ['Pick a game', 'Its page has a setup guide: what you need to own and install.'],
    [
      'Make your YAML',
      'The file with your name, your game and its options. Take the template on the YAML tab and change it in a text ' +
        'editor, or set the options online where the game has a page for it. The Options tab explains each one.',
    ],
    [
      'Hand it in',
      'If the session is put together on the website, you pick your game and options there and need no file. ' +
        'Otherwise give it to whoever creates the session. If that is you: Session Management, New session, then add ' +
        "everyone's YAMLs.",
    ],
    [
      'Play',
      "Once the session is there, its dashboard shows how to connect, and your slot's files to download if your game " +
        'needs any.',
    ],
  ] as [string, string][],
};

export type GamesTexts = typeof englishGames;

export const germanGames: GamesTexts = {
  title: 'Spiele',
  subtitle(count: string, release: string): string {
    return `${count} Spiele mit Archipelago ${release}: worum es geht, Einrichtung, Optionen und YAML`;
  },
  search: 'Spiel suchen…',
  loading: 'Die Spiele werden geladen… (nach einem Update dauert das beim ersten Mal bis zu einer Minute)',
  loadingGame: 'Wird geladen…',
  tryAgain: 'Noch einmal versuchen',
  none: 'Kein Spiel mit diesem Namen',
  back: 'Alle Spiele',
  apworld: 'APWorld',
  needsRom: 'ROM fehlt',
  needsFile(file: string): string {
    return `Hier nicht generierbar: Archipelago braucht dafür die Datei „${file}“, und die hat der Server nicht.`;
  },
  worldVersion(version: string): string {
    return `Version ${version}`;
  },
  archipelago(release: string): string {
    return `Archipelago ${release}`;
  },
  parts: 'Dieses Spiel',
  part: { about: 'Überblick', guide: 'Einrichtung', options: 'Optionen', yaml: 'YAML' },
  infoPage: 'Seite auf archipelago.gg',
  optionsPage: 'Optionen online einstellen',
  bugPage: 'Fehler melden',
  download: 'APWorld herunterladen',
  downloadNote(file: string): string {
    return `Dieses Spiel gehört nicht zu Archipelago selbst. Um es auf deinem Rechner zu generieren oder zu spielen, ` +
      `öffne ${file} bei installiertem Archipelago per Doppelklick und starte danach den Launcher neu.`;
  },
  editLinks: 'Links bearbeiten',
  addLink: 'Link hinzufügen',
  linkTitle: 'Titel',
  linkUrl: 'https://…',
  removeLink: 'Diesen Link entfernen',
  noLinks: 'Noch keine eigenen Links',
  saving: 'Wird gespeichert…',
  noInfo: 'Zu diesem Spiel gibt es keine Beschreibung.',
  noGuide: 'Zu diesem Spiel gibt es keine Anleitung.',
  noOptions: 'Dieses Spiel hat keine Optionen.',
  noTemplate: 'Für dieses Spiel erstellt Archipelago keine Vorlage.',
  document: 'Anleitung',
  by(authors: string): string {
    return `von ${authors}`;
  },
  fromItsWorld: 'Geschrieben von den Entwicklern des Spiels, in deren Worten.',
  findOption: 'Option suchen…',
  default: 'Standard',
  fromTo(from: number, to: number): string {
    return `${from} bis ${to}`;
  },
  valueCount(count: string): string {
    return `${count} mögliche Werte`;
  },
  preset: 'Voreinstellung',
  noPreset: 'Standardwerte',
  saveYaml: 'Herunterladen',
  yamlNote:
    'Trag hinter „name:“ deinen Namen ein. Bei jeder Option schreibst du entweder einen Wert hinter den Doppelpunkt ' +
    'oder gibst mehreren Werten eine Zahl: Je höher sie ist, desto öfter wird der Wert gezogen.',
  howTo: 'Wie mache ich mit einem Spiel mit?',
  steps: [
    ['Spiel aussuchen', 'Auf seiner Seite steht, was du besitzen und installieren musst.'],
    [
      'YAML erstellen',
      'Die Datei mit deinem Namen, deinem Spiel und seinen Optionen. Nimm die Vorlage aus dem Tab „YAML“ und passe ' +
        'sie im Texteditor an, oder stell die Optionen online ein, wenn es für das Spiel eine Seite dafür gibt. Was ' +
        'jede Option bewirkt, steht im Tab „Optionen“.',
    ],
    [
      'Abgeben',
      'Wird die Session gemeinsam auf der Website vorbereitet, wählst du Spiel und Optionen dort und brauchst keine ' +
        'Datei. Sonst gib sie der Person, die die Session erstellt. Bist du das selbst, geh in der ' +
        'Session-Verwaltung auf „Neue Session“ und füge dort die YAMLs von allen hinzu.',
    ],
    [
      'Spielen',
      'Sobald es die Session gibt, steht in ihrem Dashboard, wie du dich verbindest. Braucht dein Spiel eigene ' +
        'Dateien, lädst du sie dort herunter.',
    ],
  ],
};
