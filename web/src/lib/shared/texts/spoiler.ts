// A session's spoiler log page

/** A session's spoiler log: the full log, its playthrough and its paths. */
export const englishSpoiler = {
  title: 'Spoiler log',
  spheres(n: number): string {
    return n === 1 ? '1 sphere' : `${n} spheres`;
  },
  unreduced:
    'This playthrough lists every progression item in the order it can be collected, not only the ones needed: ' +
    "Archipelago couldn't reduce it, because a game's logic contradicts itself. That game's steps may be off.",
  /** Which lines of the log show: `Lines 301–600 of 12,345` (the numbers formatted already). */
  linesOf(from: string, to: string, total: string): string {
    return `Lines ${from}–${to} of ${total}`;
  },
  earlierLines: 'Earlier lines',
  laterLines: 'Later lines',
  /** The log search's arrows: to the line found before, and after (Shift+Enter, Enter). */
  previousFinding: 'Previous match',
  nextFinding: 'Next match',
  everySlot: 'All slots',
  foldAll: 'Collapse all',
  unfoldAll: 'Expand all',
  playthrough: 'Playthrough',
  playthroughSubtitle:
    'the way through the seed, sphere by sphere: what becomes reachable, and is needed, at each step',
  nothingFor(slot: string): string {
    return `Nothing for ${slot}.`;
  },
  /** The playthrough's search found no step. */
  nothingMatches(query: string): string {
    return `No step matches “${query}”.`;
  },
  searchSteps: 'Item, check or slot…',
  sphereZero: 'Sphere 0 · what everyone starts with',
  sphere(n: number): string {
    return `Sphere ${n}`;
  },
  steps(n: number): string {
    return n === 1 ? '1 step' : `${n} steps`;
  },
  /** A sphere's steps whose location is checked already: `3 / 5 checked`. */
  checked(done: number, of: number): string {
    return `${done} / ${of} checked`;
  },
  /** A step's mark: its location is checked. */
  checkedTip: 'Checked already',
  uncheckedTip: 'Not checked yet',
  /** A World Key: before the slots it opens. */
  opens: 'opens',
  slot: 'Slot',
  item: 'Item',
  check: 'Check',
  /** The search found nothing. */
  none: 'none',
  fullLog: 'Spoiler log as text',
  fullLogSubtitle: 'the whole log as Archipelago wrote it',
  /** The page's tabs: the whole log, and what the log's later levels bring (its playthrough, its paths). */
  tabEverything: 'Everything',
  paths: 'Paths',
  pathsSubtitle: 'the way to every item of the playthrough: the regions passed from the start',
  /** The log as text, a tab of its own beside the views. */
  tabText: 'Text',
  /** What the seed was made with: its settings, each slot's options, what worlds wrote besides. */
  settings: 'Settings',
  settingsSubtitle: "what the seed was made with: its own settings, every slot's options, and what the games noted",
  generalSettings: 'The seed',
  options(n: number): string {
    return n === 1 ? '1 option' : `${n} options`;
  },
  /** A world's own part of the log has more lines than the view shows. */
  moreInRaw: 'There is more of this: the Text tab has all of it.',
  /** Where every item lies. */
  placements: 'Placements',
  placementsSubtitle: 'where every item lies: whose it is, and the slot and check that holds it',
  searchPaths: 'Check or region…',
  regions(n: number): string {
    return n === 1 ? '1 region' : `${n} regions`;
  },
  /** Which rows of a list show: `1–100 of 2,345` (the numbers formatted already). */
  rowsOf(from: string, to: string, total: string): string {
    return `${from}–${to} of ${total}`;
  },
  earlierRows: 'Earlier ones',
  laterRows: 'Later ones',
};

export type SpoilerTexts = typeof englishSpoiler;

export const germanSpoiler: SpoilerTexts = {
  title: 'Spoiler-Log',
  spheres(n: number): string {
    return n === 1 ? '1 Sphäre' : `${n} Sphären`;
  },
  unreduced:
    'Dieser Lösungsweg nennt jedes Fortschritts-Item in der Reihenfolge, in der es erreichbar ist, nicht nur ' +
    'die nötigen: Archipelago konnte ihn nicht kürzen, weil sich die Logik eines Spiels widerspricht. Die ' +
    'Schritte dieses Spiels können abweichen.',
  linesOf(from: string, to: string, total: string): string {
    return `Zeilen ${from}–${to} von ${total}`;
  },
  earlierLines: 'Frühere Zeilen',
  laterLines: 'Spätere Zeilen',
  previousFinding: 'Vorheriger Treffer',
  nextFinding: 'Nächster Treffer',
  everySlot: 'Alle Slots',
  foldAll: 'Alle einklappen',
  unfoldAll: 'Alle aufklappen',
  playthrough: 'Lösungsweg',
  playthroughSubtitle:
    'der Weg durch den Seed, Sphäre für Sphäre: was bei jedem Schritt erreichbar wird und gebraucht wird',
  nothingFor(slot: string): string {
    return `Nichts für ${slot}.`;
  },
  nothingMatches(query: string): string {
    return `Kein Schritt passt zu „${query}“.`;
  },
  searchSteps: 'Item, Check oder Slot…',
  sphereZero: 'Sphäre 0 · womit alle anfangen',
  sphere(n: number): string {
    return `Sphäre ${n}`;
  },
  steps(n: number): string {
    return n === 1 ? '1 Schritt' : `${n} Schritte`;
  },
  checked(done: number, of: number): string {
    return `${done} / ${of} gecheckt`;
  },
  checkedTip: 'Schon gecheckt',
  uncheckedTip: 'Noch nicht gecheckt',
  opens: 'öffnet',
  slot: 'Slot',
  item: 'Item',
  check: 'Check',
  none: 'keine',
  fullLog: 'Spoiler-Log als Text',
  fullLogSubtitle: 'das ganze Log, wie Archipelago es geschrieben hat',
  tabEverything: 'Alles',
  paths: 'Wege',
  pathsSubtitle: 'der Weg zu jedem Item des Lösungswegs: die Regionen vom Start bis dorthin',
  tabText: 'Text',
  settings: 'Einstellungen',
  settingsSubtitle:
    'womit der Seed erstellt wurde: seine Einstellungen, die Optionen jedes Slots und was die Spiele notiert ' +
    'haben',
  generalSettings: 'Der Seed',
  options(n: number): string {
    return n === 1 ? '1 Option' : `${n} Optionen`;
  },
  moreInRaw: 'Davon gibt es mehr: Der Tab Text hat alles.',
  placements: 'Platzierungen',
  placementsSubtitle: 'wo jedes Item liegt: wem es gehört und welcher Slot und Check es hält',
  searchPaths: 'Check oder Region…',
  regions(n: number): string {
    return n === 1 ? '1 Region' : `${n} Regionen`;
  },
  rowsOf(from: string, to: string, total: string): string {
    return `${from}–${to} von ${total}`;
  },
  earlierRows: 'Frühere',
  laterRows: 'Spätere',
};
