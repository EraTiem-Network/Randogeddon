// A session's summary: what the page asks of it, and whether a newer one takes its place
import { decode } from '../json.ts';
import { showHints } from './hints.ts';
import { type SlotData, summary, type SummaryData } from './models.ts';

/** A slot by its number and name (the filters' choices). */
export interface SlotName {
  slot: number;
  name: string;
  game: string;
}

export interface Summary {
  /** What the page calls it: its ID, else its title. */
  name: string;
  sessionId: string | null;
  /** The tracker follows the game server. */
  connected: boolean;
  finished: boolean;
  /** When the session ends by itself, every slot done; `null`: it doesn't (yet). */
  finishesAt: number | null;
  /** Grows with every change (from 0 at each start of the tracker). */
  version: number;
  percent: number;
  total: number;
  /** Point hints are (or were) in play. */
  pointHints: boolean;
  /** So many hints of their own each player has open at a time; 0: none. */
  hintPicks: number;
  showHints: boolean;
  hintsOpen: number;
  hintsTotal: number;
  /** The people's names, and the slots, as the summary has them. */
  people: string[];
  /** The hashes of the avatars of those who have one, by their names. */
  avatars: Record<string, string>;
  players: SlotName[];
  /** Its logic runs: the available counts are current (else greyed, the last known). */
  logicRunning: boolean;
  /** The newest event's ID; `null`: none yet. */
  newestEvent: number | null;
  /** Everything the server said. */
  data: SummaryData;
  /**
   * It is shown instead of `previous`: a newer version of the same count, or one of another start of the tracker or
   * another end (the first answer can arrive after a newer pushed one).
   */
  replaces(previous: Summary | null | undefined): boolean;
  /** *Your connection* is loaded again after `previous`: the seed got its slots, or the session finished. */
  reloadsConnection(previous: Summary | null | undefined): boolean;
  /** `slot`'s own numbers are the same in `other`: its detail needn't be loaded anew. */
  sameSlot(other: Summary | null | undefined, slot: number): boolean;
}

/** The slot `number` of a summary. */
export function slotOf({ players }: SummaryData, number: number): SlotData | null {
  return players.find(({ slot }) => slot === number) ?? null;
}

export function decodeSummary(json: string): Summary | null {
  const data = decode(summary, json);
  if (!data) return null;
  const { sessionId, totals, hints, players, events, startedAt, version, finishedAt } = data;
  return {
    name: sessionId ?? data.title,
    sessionId,
    connected: data.connected,
    finished: finishedAt !== null,
    finishesAt: data.finishesAt,
    version,
    percent: totals.percent,
    total: totals.total,
    pointHints: data.hintSettings.pointHints,
    hintPicks: data.hintSettings.picks,
    showHints: showHints(data),
    hintsOpen: hints.filter(({ found }) => !found).length,
    hintsTotal: hints.length,
    people: data.people.map(({ name }) => name),
    avatars: Object.fromEntries(data.people.flatMap(({ name, avatar }) => (avatar === null ? [] : [[name, avatar]]))),
    players: players.map(({ slot, name, game }) => ({ slot, name, game })),
    logicRunning: data.logic?.status === 'running',
    newestEvent: events.at(-1)?.id ?? null,
    data,
    replaces(previous) {
      if (!previous) return true;
      const before = previous.data;
      return startedAt !== before.startedAt || version >= before.version || finishedAt !== before.finishedAt;
    },
    reloadsConnection(previous) {
      if (!previous) return false;
      return players.length !== previous.data.players.length || finishedAt !== previous.data.finishedAt;
    },
    sameSlot(other, slot) {
      // Read by the same decoder: the same fields in the same order
      return !!other && JSON.stringify(slotOf(other.data, slot)) === JSON.stringify(slotOf(data, slot));
    },
  };
}
