// The Overview's tiles, and how the dashboard's grids place their cells
import type { PlayerStatus } from '../codes.ts';
import { colour, type ColourName } from '../colours.ts';
import type { Texts } from '../texts/index.ts';
import { showHints } from './hints.ts';
import type { SummaryData } from './models.ts';
import { capital, type Pill, pill, sum } from './parts.ts';
import { isDone, playTime } from './people.ts';
import type { Summary } from './summary.ts';

/** A tile: its value (`tip`: what it means), below it `pills`, or `sub` where there are none. */
export interface Tile {
  label: string;
  value: string;
  sub: string;
  color: string;
  icon: string;
  tip: string | null;
  pills: Pill[];
}

/**
 * The tiles at `now`: the slots done, online, unlocked (World Locks only), the hints (where shown), the items and the
 * links (from the first one), the play time and the session's age.
 */
export function statTiles({ data }: Summary, t: Texts, now: number): Tile[] {
  const { players, totals, hints } = data;
  const tiles = [doneTile(data, t), onlineTile(data, t)];
  const add = (
    label: string, value: string, sub: string, color: ColourName, icon: string, pills: Pill[] = [],
    tip: string | null = null,
  ) => tiles.push({ label, value, sub, color: colour(color), icon, tip, pills });
  const d = t.dashboard;
  const { locked, lockable, deaths, trapLinks, trapsSent } = totals;

  if (lockable > 0) add(d.unlocked, `${lockable - locked} / ${lockable}`, d.slotsOpened, 'key', 'KEY');
  if (showHints(data)) {
    const open = hints.filter(({ found }) => !found).length;
    add(d.hints, `${hints.length}`, d.notFoundYet(open), 'progression', 'BULB', [
      pill(`${open}`, 'warn', 'SEARCH', d.tipOpen),
    ]);
  }

  // An archive from before items were counted as sent has its slots' received ones only
  const counted = totals.itemsSent > 0;
  const sent = counted ? totals.itemsSent : sum(players, (slot) => slot.itemsReceived);
  const progression = counted ? totals.progressionSent : sum(players, (slot) => slot.progressionReceived);
  if (sent > 0) {
    add(d.items, t.number(sent), d.itemsOf(t.number(progression), t.number(trapsSent)), 'progression', 'GIFT', [
      pill(t.number(sent), 'useful', 'SENT', d.tipSent),
      pill(t.number(progression), 'progression', 'SENT', d.tipProgressionSent, { mark: 'STAR' }),
      pill(t.number(trapsSent), 'trap', 'TRAP', d.tipTraps),
    ]);
  }
  const links = deaths + trapLinks;
  if (links > 0) {
    add(d.links, t.number(links), d.linksOf(t.number(deaths), t.number(trapLinks)), 'trap', 'LINK', [
      pill(t.number(deaths), 'trap', 'SKULL', d.tipDeaths),
      pill(t.number(trapLinks), 'warn', 'TRAP', d.tipTraps),
    ]);
  }

  const played = sum(players, (slot) => playTime(slot, now));
  add(d.playTime, t.duration(played), d.allSlotsTogether, 'useful', 'CLOCK');

  // Its age; below the game server's running time for this seed, without the times it was stopped
  const { sessionRunningSince: since, createdAt } = data;
  const on = since !== null;
  const ran = t.duration(data.sessionTimeMs + (on ? Math.max(0, now - since) : 0));
  add(
    d.session, createdAt === null ? ran : t.age(now - createdAt), d.serverTime(ran, on), 'brandStart', 'HOURGLASS',
    [
      on ? pill('', 'ok', 'POWER', d.serverOn) : pill('', 'muted', 'POWER', d.serverOff),
      pill(ran, 'useful', 'SERVER', d.tipUptime),
    ],
    createdAt === null ? null : d.madeOn(t.date(createdAt)),
  );
  return tiles;
}

/** How many slots are in a state (counted from the slots: also right for an archive from before these counts). */
const inState = ({ players }: SummaryData, status: PlayerStatus) =>
  players.filter((slot) => slot.status === status).length;

function statePill(t: Texts, count: number, status: PlayerStatus, icon: string, color: ColourName): Pill {
  return pill(`${count}`, color, icon, capital(t.dashboard.status(status)));
}

/** Done: complete, at the goal, released; with release mode auto a goal becomes complete (said only if there is one) */
function doneTile(data: SummaryData, t: Texts): Tile {
  const { players, releaseMode } = data;
  const [goal, released] = [inState(data, 'goal'), inState(data, 'released')];
  const pills = [statePill(t, inState(data, 'complete'), 'complete', 'CHECK', 'ok')];
  if (releaseMode !== 'auto' || goal > 0) pills.push(statePill(t, goal, 'goal', 'FLAG', 'ok'));
  if (released > 0) pills.push(statePill(t, released, 'released', 'RELEASE', 'progression'));
  const { finished: label, slotsFinished: sub } = t.dashboard;
  const value = `${players.filter(isDone).length} / ${players.length}`;
  return { label, value, sub, color: colour('ok'), icon: 'FLAG', tip: null, pills };
}

function onlineTile(data: SummaryData, t: Texts): Tile {
  const { players } = data;
  const idle = inState(data, 'idle');
  // A locked slot hasn't started either: it can't connect before its key turns up
  const notStarted = inState(data, 'not_started') + inState(data, 'locked');
  const pills: Pill[] = [];
  if (idle > 0) pills.push(statePill(t, idle, 'idle', 'PAUSE', 'muted'));
  if (notStarted > 0) pills.push(statePill(t, notStarted, 'not_started', 'CIRCLE', 'muted'));
  const { slots: label, everyoneOnline: sub } = t.dashboard;
  const value = `${players.filter(({ online }) => online).length} / ${players.length}`;
  return { label, value, sub, color: colour('useful'), icon: 'USER', tip: null, pills };
}

/**
 * How many columns a grid of `count` cells has in `width`: as many of at least `minWidth` as fit (`gap` apart).
 * `balanced`: rows as even as possible (3 + 3 instead of 5 + 1).
 */
export function gridColumns(count: number, width: number, minWidth: number, gap: number, balanced: boolean): number {
  const fitting = Math.min(Math.max(Math.trunc((width + gap) / (minWidth + gap)), 1), Math.max(count, 1));
  const rows = Math.ceil(count / fitting);
  return balanced && rows > 0 ? Math.ceil(count / rows) : fitting;
}

/** How many columns a masonry of cells at least `minWidth` wide has in `width` (`gap` apart). */
export function masonryColumns(width: number, minWidth: number, gap: number): number {
  return Math.max(Math.trunc((width + gap) / (minWidth + gap)), 1);
}

/** Where the cells of a masonry go: each one's column and top, and the height of the whole. */
export interface Masonry {
  columns: number[];
  tops: number[];
  height: number;
}

/** The cells of `heights` in a masonry of `columns`: each into the shortest column so far (the leftmost of equal). */
export function masonry(heights: number[], columns: number, gap: number): Masonry {
  const ends = new Array<number>(Math.max(columns, 1)).fill(0);
  const placed: Masonry = { columns: [], tops: [], height: 0 };
  for (const height of heights) {
    const top = Math.min(...ends);
    const column = ends.indexOf(top);
    placed.columns.push(column);
    placed.tops.push(top);
    ends[column] = top + height + gap;
  }
  placed.height = Math.max(0, Math.max(...ends) - gap);
  return placed;
}
