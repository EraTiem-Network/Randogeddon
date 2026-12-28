// A slot's panel: its detail, its head and numbers, its connections, the ranges of its lists
import { colour, hue } from '../colours.ts';
import { initials } from '../game-chips.ts';
import { itemColour } from '../items.ts';
import { body, decode, integer, list, object, string } from '../json.ts';
import type { Texts } from '../texts/index.ts';
import type { RangeOf } from './feed.ts';
import { type ConnectionData, detail, type DetailData, receivedItem, sentItem } from './models.ts';
import { type Fact, fact, type Pill, sum } from './parts.ts';
import { finishablePill } from './people.ts';
import { type Bars, bars, progressOf, progressPills } from './progress.ts';
import { slotOf, type Summary } from './summary.ts';

/** A connection of a game client: `world` (whose, in a person's log), when it started, open still, its line. */
export interface Connection {
  world: string;
  start: number;
  open: boolean;
  line: string;
  time: string;
}

/** A slot's detail (`…/player/{slot}`). */
export interface PlayerDetail {
  slot: number;
  name: string;
  game: string;
  initials: string;
  hue: string;
  /** Its available checks are the pack's (by the slot's choice where both logics know them). */
  byPack: boolean;
  /** The pack's count is current. */
  packLive: boolean;
  /** Its available checks aren't known (and not the pack's). */
  availableUnknown: boolean;
  /** Every location is checked. */
  allDone: boolean;
  /** Why its logic's rebuild doesn't fit the seed (empty: without why); `null`: it fits. */
  logicMismatch: string | null;
  /**
   * How many rows its lists have unfiltered: its checks available now, the rest of its remaining ones, its items sent
   * and received.
   */
  availableTotal: number;
  restTotal: number;
  sentTotal: number;
  receivedTotal: number;
  connectionCount: number;
  /** Which logic counts its available checks where both know them: `PACK` or `OURS`; `null`: nothing to choose. */
  availableBy: string | null;
  /** This viewer may change that. */
  availableByChangeable: boolean;
  /** Everything the server said. */
  data: DetailData;
  /** Its connections, newest first. */
  connections(t: Texts, now: number): Connection[];
}

export function decodePlayerDetail(json: string): PlayerDetail | null {
  const data = decode(detail, json);
  if (!data) return null;
  const { slot, name, game, missing, sessions, packAvailableLocations, availableBy } = data;
  const byPack = packAvailableLocations !== null && availableBy !== 'OURS';
  const listed = new Set(byPack ? packAvailableLocations : data.availableLocations);
  return {
    slot,
    name,
    game,
    initials: initials(game),
    hue: hue(game),
    byPack,
    packLive: data.availablePack === true,
    availableUnknown: data.available === null && !byPack,
    allDone: missing.length === 0,
    logicMismatch: data.logicMismatch,
    availableTotal: listed.size,
    restTotal: missing.filter((location) => !listed.has(location)).length,
    sentTotal: data.sentItems.length,
    receivedTotal: data.items.length,
    connectionCount: sessions.length,
    availableBy,
    availableByChangeable: data.availableByChangeable,
    data,
    connections: (t, now) => sessions.toReversed().map((one) => connection(one, name, t, now)),
  };
}

function connection({ start, end, implicit }: ConnectionData, world: string, t: Texts, now: number): Connection {
  return {
    world,
    start,
    open: end === null,
    line: t.dialogs.connection(implicit, t.clock(start), end === null ? null : t.clock(end)),
    time: t.duration((end ?? now) - start),
  };
}

/** To a tenth, as the tracker gives it (halves to the even one); 100 only once every one is checked. */
function percentOf(checked: number, total: number): number {
  if (total <= 0) return 0;
  if (checked >= total) return 100;
  const tenths = (1000 * checked) / total;
  const floor = Math.floor(tenths);
  const even = tenths - floor === 0.5 ? floor + (floor % 2) : Math.round(tenths);
  return Math.min(even / 10, 99.9);
}

/** A slot's panel's head and numbers. */
export interface PlayerPanel {
  heading: string;
  bars: Bars;
  /** Its finishable pill (from its summary, where at hand), then its numbers. */
  pills: Pill[];
  facts: Fact[];
}

/** The panel of `detail`; `summary`: for what the detail doesn't say (finishable, point hints). */
export function playerPanel(
  { data }: PlayerDetail,
  summary: Summary | null | undefined,
  t: Texts,
  now: number,
  logicRunning: boolean,
): PlayerPanel {
  const d = t.dialogs;
  const { game, checked, total, sessions, hintPoints } = data;
  const progress = progressOf(data);
  const world = summary && slotOf(summary.data, data.slot);
  const finishable = world && finishablePill(world, t, logicRunning);
  const online = sessions.at(-1)?.end === null;
  const facts = [
    fact(d.played, t.duration(sum(sessions, ({ start, end }) => (end ?? now) - start))),
    fact(d.sessions, `${sessions.length}`),
    fact(d.status, online ? d.online : d.offline, online ? 'ok' : 'muted'),
  ];
  if (hintPoints !== null && summary?.pointHints !== false) facts.push(fact(d.hintPoints, `${hintPoints}`));
  return {
    heading: d.slotHeading(game, checked, total, t.decimal(percentOf(checked, total))),
    bars: bars(progress, t),
    pills: [...(finishable ? [finishable] : []), ...progressPills(progress, t, logicRunning)],
    facts,
  };
}

/** The body of `PUT …/player/{slot}/available-by`: `by` `PACK` or `OURS`. */
export function availableByBody(by: string): string {
  return body({ by: by === 'OURS' ? 'OURS' : 'PACK' });
}

/** A range of a slot's checks (`…/checks`). */
export function decodeCheckRange(json: string): RangeOf<string> | null {
  const range = decode(object({ total: integer, from: integer, checks: list(string) }), json);
  return range && { total: range.total, from: range.from, rows: range.checks };
}

/** An item a slot's location held or it received: in its kind's colour (CSS), whom to or from, where. */
export interface Item {
  item: string;
  who: string;
  /** Empty: from the server. */
  location: string;
  color: string;
}

const itemRange = { total: integer, from: integer };

/** A range of what a slot's locations held: each item, whom it went to, and where it was. */
export function decodeSentItemRange(json: string): RangeOf<Item> | null {
  const range = decode(object({ ...itemRange, items: list(sentItem) }), json);
  return range && {
    total: range.total,
    from: range.from,
    rows: range.items.map(({ item, to, location, flags }) => ({
      item, who: to, location, color: colour(itemColour(flags)),
    })),
  };
}

/** A range of what a slot received, newest first: each item, whom it came from, and where. */
export function decodeReceivedItemRange(json: string): RangeOf<Item> | null {
  const range = decode(object({ ...itemRange, items: list(receivedItem) }), json);
  return range && {
    total: range.total,
    from: range.from,
    rows: range.items.map(({ item, from, location, flags }) => ({
      item, who: from, location, color: colour(itemColour(flags)),
    })),
  };
}
