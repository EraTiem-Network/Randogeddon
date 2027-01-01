// The Administrators' tracker packs card

/** The panel's tracker packs: PopTracker packs for the games' maps, their upload, game, variant, use and deletion. */
export const englishTrackerPacks = {
  title: 'Tracker packs',
  subtitle: "the games' own maps, from PopTracker packs",
  tip:
    'A tracker pack is a PopTracker pack (a zip) for one game: its maps and where its locations are on them. A ' +
    "slot of that game then shows those maps, coloured by the pack's own logic; where that isn't there, by " +
    "Randogeddon's. Packs are the games' own material, made by others: upload " +
    'only one you may use. A pack is used once its game is set and it is switched on, one per game.',
  upload: 'upload pack',
  uploading(file: string): string {
    return `Uploading ${file}…`;
  },
  /** An upload's pill while it isn't done: it is checked, or waits for the answer to replace. */
  pillChecking: 'Uploading, and the gateway reads it',
  pillAsking: 'Waiting for your answer above',
  added(name: string): string {
    return `${name} added: set its game and switch it on below`;
  },
  notAdded(file: string, error: string): string {
    return `${file} wasn't added: ${error}`;
  },
  /** An upload of a pack (and version) that is there already. */
  replaces(name: string): string {
    return `${name} is here already. Replace it? It is out of use then until you switch it on again.`;
  },
  replace: 'Replace',
  skip: 'Skip',
  skipped(file: string): string {
    return `${file} was skipped; nothing changed`;
  },
  clearOutcome: 'Clear',
  listing: 'Listing the tracker packs and the games…',
  noneYet: "None yet: upload a game's PopTracker pack (a zip) to show its maps.",
  /** A pack's name and version, as one line. */
  named(name: string, version: string | null): string {
    return version === null ? name : `${name} ${version}`;
  },
  game: 'Game',
  chooseGame: 'choose a game',
  /** Next to the game the pack names itself for, until it is confirmed. */
  suggested: 'suggested',
  suggestedTip(gameName: string): string {
    return `The pack calls itself a pack for ${gameName}: that game is chosen until you confirm it (switching ` +
      'the pack on does) or choose another.';
  },
  /** The pack names a game that isn't installed, or none. */
  notInstalled(gameName: string): string {
    return `The pack names ${gameName}, which the gateway doesn't have: choose its game.`;
  },
  namesNoGame: 'The pack names no game: choose its game.',
  variant: 'Variant',
  /** How many of the game's `all` checks the pack has a place for. */
  places(placed: number, all: number): string {
    return `places ${placed} of ${all} checks`;
  },
  placesTip(unmatched: number): string {
    return "How many of the game's checks are on its maps; the others are listed beside the map as not on it. " +
      (
        unmatched === 0
          ? 'Every check of the pack found its location.'
          : `${unmatched} of the pack's checks found no location of the game.`
      );
  },
  /** The game's checks couldn't be counted (its locations weren't read: the notes say why). */
  notCounted: 'checks not counted (see the notes)',
  noAutotracking: "doesn't follow Archipelago",
  noAutotrackingTip:
    "This variant has no Archipelago autotracking (its flag “ap”), so the pack's own logic never runs. Its maps are " +
    "coloured by the session's logic. Another variant may have it.",
  maps(n: number, images: number): string {
    if (n === 1 && images === 1) return '1 map';
    if (images === n) return `${n} maps`;
    return `${n} maps, ${images} with an image`;
  },
  /** How many item cells its item grid has in its compact layout and in all of its main one (only those above 0). */
  itemGrid(compact: number, all: number): string {
    const items = (n: number): string => n === 1 ? '1 item' : `${n} items`;
    return 'Item grid: ' +
      (
        compact > 0 && all > 0
          ? `${items(compact)} in the compact layout, ${all} in all`
          : compact > 0
          ? `${items(compact)} in the compact layout`
          : `${items(all)} in all`
      );
  },
  inUse: 'in use',
  inUseTip:
    "Its maps are shown for its game's slots. Switching it on confirms its game, and switches off another pack " +
    'of that game.',
  notes(n: number): string {
    return n === 1 ? '1 note' : `${n} notes`;
  },
  delete: 'delete',
  deleteQuestion(name: string): string {
    return `Delete ${name}? Its game's slots show no map of it then.`;
  },
  yesDelete: 'Yes, delete',
  /** While a pack is prepared again (its game or variant changed) or deleted. */
  working(name: string): string {
    return `${name} is prepared…`;
  },
  gamesOf(release: string): string {
    return `the games of Archipelago ${release}`;
  },
};

export type TrackerPackTexts = typeof englishTrackerPacks;

export const germanTrackerPacks: TrackerPackTexts = {
  title: 'Tracker-Packs',
  subtitle: 'die eigenen Karten der Spiele, aus PopTracker-Packs',
  tip:
    'Ein Tracker-Pack ist ein PopTracker-Pack (ein Zip) für ein Spiel: seine Karten und wo seine Orte darauf ' +
    'liegen. Ein Slot dieses Spiels zeigt dann diese Karten, gefärbt nach der eigenen Logik des Packs; wo es die ' +
    'nicht gibt, nach der von Randogeddon. Packs sind ' +
    'Material der Spiele, von anderen gemacht: Lade nur eines hoch, das du nutzen darfst. Ein Pack wird ' +
    'genutzt, sobald sein Spiel gesetzt und es eingeschaltet ist, eines je Spiel.',
  upload: 'Pack hochladen',
  uploading(file: string): string {
    return `Lade ${file} hoch…`;
  },
  pillChecking: 'Wird hochgeladen, das Gateway liest es',
  pillAsking: 'Wartet auf deine Antwort oben',
  added(name: string): string {
    return `${name} hinzugefügt: Setze unten sein Spiel und schalte es ein`;
  },
  notAdded(file: string, error: string): string {
    return `${file} wurde nicht hinzugefügt: ${error}`;
  },
  replaces(name: string): string {
    return `${name} ist schon da. Ersetzen? Es ist dann nicht in Gebrauch, bis du es wieder einschaltest.`;
  },
  replace: 'Ersetzen',
  skip: 'Überspringen',
  skipped(file: string): string {
    return `${file} wurde übersprungen; nichts geändert`;
  },
  clearOutcome: 'Leeren',
  listing: 'Die Tracker-Packs und die Spiele werden aufgelistet…',
  noneYet: 'Noch keine: Lade das PopTracker-Pack (ein Zip) eines Spiels hoch, um seine Karten zu zeigen.',
  named(name: string, version: string | null): string {
    return version === null ? name : `${name} ${version}`;
  },
  game: 'Spiel',
  chooseGame: 'Spiel wählen',
  suggested: 'vorgeschlagen',
  suggestedTip(gameName: string): string {
    return `Das Pack nennt sich ein Pack für ${gameName}: Dieses Spiel ist gewählt, bis du es bestätigst (das ` +
      'Einschalten tut das) oder ein anderes wählst.';
  },
  notInstalled(gameName: string): string {
    return `Das Pack nennt ${gameName}, das das Gateway nicht hat: Wähle sein Spiel.`;
  },
  namesNoGame: 'Das Pack nennt kein Spiel: Wähle sein Spiel.',
  variant: 'Variante',
  places(placed: number, all: number): string {
    return `zeigt ${placed} von ${all} Checks`;
  },
  placesTip(unmatched: number): string {
    return 'Wie viele Checks des Spiels auf seinen Karten liegen; die übrigen stehen neben der Karte als nicht ' +
      'darauf. ' +
      (
        unmatched === 0
          ? 'Jeder Check des Packs hat seinen Ort gefunden.'
          : `${unmatched} Checks des Packs haben keinen Ort des Spiels gefunden.`
      );
  },
  notCounted: 'Checks nicht gezählt (siehe die Hinweise)',
  noAutotracking: 'folgt Archipelago nicht',
  noAutotrackingTip:
    'Diese Variante kann Archipelago nicht mitverfolgen (ihr fehlt das Flag „ap“), deshalb läuft die eigene Logik des ' +
    'Packs nie. Seine Karten färbt die Logik der Session. Vielleicht kann es eine andere Variante.',
  maps(n: number, images: number): string {
    if (n === 1 && images === 1) return '1 Karte';
    if (images === n) return `${n} Karten`;
    return `${n} Karten, ${images} mit Bild`;
  },
  itemGrid(compact: number, all: number): string {
    const items = (n: number): string => n === 1 ? '1 Item' : `${n} Items`;
    return 'Item-Raster: ' +
      (
        compact > 0 && all > 0
          ? `${items(compact)} im kompakten Layout, ${all} insgesamt`
          : compact > 0
          ? `${items(compact)} im kompakten Layout`
          : `${items(all)} insgesamt`
      );
  },
  inUse: 'in Gebrauch',
  inUseTip:
    'Seine Karten werden für die Slots seines Spiels gezeigt. Das Einschalten bestätigt sein Spiel und schaltet ' +
    'ein anderes Pack dieses Spiels aus.',
  notes(n: number): string {
    return n === 1 ? '1 Hinweis' : `${n} Hinweise`;
  },
  delete: 'löschen',
  deleteQuestion(name: string): string {
    return `${name} löschen? Die Slots seines Spiels zeigen dann keine Karte davon.`;
  },
  yesDelete: 'Ja, löschen',
  working(name: string): string {
    return `${name} wird vorbereitet…`;
  },
  gamesOf(release: string): string {
    return `die Spiele von Archipelago ${release}`;
  },
};
