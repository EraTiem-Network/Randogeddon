// A finished session played again (`…/replay`): its events by play time (long pauses shortened), and how far every
// slot was at any moment of it
import { colour, hue } from '../colours.ts';
import { initials } from '../game-chips.ts';
import { decode, integer, list, object, string } from '../json.ts';
import type { Texts } from '../texts/index.ts';
import { fillTemplate, type Part, part, sum, templateParts } from './parts.ts';
import { everySlotDone, isDone } from './people.ts';
import type { Summary } from './summary.ts';

/** Its rows in columns of the same length: see the tracker's `Replay`. */
const columns = object({
  from: integer,
  to: integer,
  at: list(integer),
  kind: list(integer),
  by: list(integer),
  for: list(integer),
  item: list(integer),
  items: list(string),
});

/** A row's kind; the items' first (0 to 3). */
export const REPLAY = { any: 0, progression: 1, useful: 2, trap: 3, goal: 4, release: 5, open: 6 } as const;

/** Without an event for longer than this, the replay goes on to the next one. */
const PAUSE_S = 120;

export interface ReplaySlot {
  name: string;
  game: string;
  person: string;
  initials: string;
  hue: string;
  total: number;
  /** It started locked. */
  lockable: boolean;
}

/** An event: `by` and `to` are places in the replay's `slots`, -1 for none of them. */
export interface ReplayRow {
  kind: number;
  by: number;
  to: number;
  /** A progression item's name; empty: not known. */
  item: string;
}

/** The slots after some of the events, by their place. */
export interface ReplayState {
  /** The events heard. */
  rows: number;
  checked: number[];
  /** Reached their goal, or were released. */
  goal: boolean[];
  released: boolean[];
  open: boolean[];
}

export interface Replay {
  slots: ReplaySlot[];
  /** How many events it has. */
  length: number;
  row(at: number): ReplayRow;
  /** Where an event is, from 0 to 1. */
  position(row: number): number;
  /** How many events are heard at `position`. */
  heard(position: number): number;
  /** The time at `position` (epoch ms). */
  time(position: number): number;
  /** The session's day at `position`, from 1; `days`: how many it had. */
  day(position: number): number;
  days: number;
  /** The slots after the first `rows` events; `from`: a state of before, gone on from (and changed). */
  state(rows: number, from?: ReplayState): ReplayState;
  /** A slot's share, 0 to 1: its checks, and its goal as one more. */
  share(state: ReplayState, slot: number): number;
  /** All slots' together. */
  percent(state: ReplayState): number;
  /** The last goals, keys and progression items before event `rows`, newest first. */
  latest(rows: number, count: number): number[];
  /** How much happened in each of `parts` equal parts, 0 to 1. */
  activity(parts: number): number[];
  /** Where a slot reached its goal or opened. */
  marks: { at: number; goal: boolean }[];
}

/** The replay of the finished session `summary`; `null`: the answer is none. */
export function decodeReplay(json: string, { data }: Summary): Replay | null {
  const read = decode(columns, json);
  if (!read) return null;
  const { at, kind, by, for: to, item, items, from } = read;
  const length = at.length;
  if ([kind, by, to, item].some((column) => column.length !== length)) return null;

  const players = data.players;
  const place = new Map(players.map(({ slot }, i) => [slot, i]));
  const placeOf = (slot: number) => place.get(slot) ?? -1;

  // Each event's real time, and its play time: a pause counts as two minutes at most
  const real = new Float64Array(length);
  const played = new Float64Array(length);
  for (let i = 1; i < length; i++) {
    real[i] = real[i - 1]! + at[i]!;
    played[i] = played[i - 1]! + Math.min(at[i]!, PAUSE_S);
  }
  const whole = played[length - 1] ?? 0;
  // All in one second: one after the other
  const position = (row: number) => (whole > 0 ? played[row]! / whole : length > 1 ? row / (length - 1) : 1);

  function heard(at: number): number {
    let [low, high] = [0, length];
    while (low < high) {
      const middle = (low + high) >> 1;
      if (position(middle) <= at) low = middle + 1;
      else high = middle;
    }
    return low;
  }

  function time(at: number): number {
    if (length === 0) return from;
    const next = heard(at);
    if (next === 0) return from;
    if (next === length) return from + real[length - 1]! * 1000;
    // Within a shortened pause the time runs as if there was none, so that it doesn't rush through a night
    return from + (real[next - 1]! + Math.max(0, at * whole - played[next - 1]!)) * 1000;
  }

  const midnight = (epochMillis: number) => new Date(epochMillis).setHours(0, 0, 0, 0);
  const day = (at: number) => Math.round((midnight(time(at)) - midnight(from)) / 86_400_000) + 1;

  const fresh = (): ReplayState => ({
    rows: 0,
    checked: players.map(() => 0),
    goal: players.map(() => false),
    released: players.map(() => false),
    open: players.map(({ lock }) => lock === null),
  });

  function state(rows: number, before?: ReplayState): ReplayState {
    const now = before && before.rows <= rows ? before : fresh();
    for (let i = now.rows; i < rows; i++) {
      const slot = placeOf(by[i]!);
      if (slot < 0) continue;
      if (kind[i]! < REPLAY.goal) now.checked[slot] = Math.min(now.checked[slot]! + 1, players[slot]!.total);
      else if (kind[i] === REPLAY.goal) now.goal[slot] = true;
      else if (kind[i] === REPLAY.release) now.released[slot] = true;
      else if (kind[i] === REPLAY.open) now.open[slot] = true;
    }
    now.rows = rows;
    // It ends as the session did, also where the tracker didn't hear of everything
    if (rows === length) {
      players.forEach((slot, i) => {
        now.checked[i] = slot.checked;
        now.goal[i] ||= isDone(slot) && !now.released[i];
        now.open[i] = slot.status !== 'locked';
      });
    }
    return now;
  }

  const done = (now: ReplayState, slot: number) => (now.goal[slot] || now.released[slot] ? 1 : 0);
  const all = sum(players, ({ total }) => total) + players.length;

  const marks: Replay['marks'] = [];
  kind.forEach((one, row) => {
    if ((one === REPLAY.goal || one === REPLAY.open) && placeOf(by[row]!) >= 0)
      marks.push({ at: position(row), goal: one === REPLAY.goal });
  });

  return {
    slots: players.map(({ name, game, person, total, lock }) => ({
      name, game, person: person ?? name, initials: initials(game), hue: hue(game), total, lockable: lock !== null,
    })),
    length,
    row: (i) => ({ kind: kind[i]!, by: placeOf(by[i]!), to: placeOf(to[i]!), item: items[item[i]! - 1] ?? '' }),
    position,
    heard,
    time,
    day,
    days: day(1),
    state,
    share: (now, slot) => (now.checked[slot]! + done(now, slot)) / (players[slot]!.total + 1),
    percent: (now) => (all > 0 ? (sum(now.checked.map((n, i) => n + done(now, i)), (n) => n) / all) * 100 : 0),
    latest(rows, count) {
      const found: number[] = [];
      for (let i = rows - 1; i >= 0 && found.length < count; i--) {
        if (kind[i]! >= REPLAY.goal || kind[i] === REPLAY.progression) found.push(i);
      }
      return found;
    },
    activity(parts) {
      const counts = new Array<number>(parts).fill(0);
      for (let i = 0; i < length; i++) counts[Math.min(parts - 1, Math.floor(position(i) * parts))]!++;
      const most = Math.max(1, ...counts);
      return counts.map((count) => count / most);
    },
    marks,
  };
}

/** An event as a line: its colour, its mark's icon (`null`: a dot), its parts. */
export function replayLine({ slots, row }: Replay, at: number, t: Texts): {
  color: string;
  icon: 'FLAG' | 'KEY' | 'RELEASE' | null;
  parts: Part[];
} {
  const { kind, by, to, item } = row(at);
  const name = (slot: number) => slots[slot]?.name ?? t.feed.aSlot;
  const named = (slot: number) => part(name(slot), { weight: 600 });
  switch (kind) {
    case REPLAY.goal:
      return {
        color: colour('ok'), icon: 'FLAG',
        parts: [part(fillTemplate(t.feed.goal, { player: name(by) }), { weight: 700, color: 'ok' })],
      };
    case REPLAY.release:
      return {
        color: colour('progression'), icon: 'RELEASE', parts: templateParts(t.feed.released, { player: named(by) }),
      };
    case REPLAY.open:
      return {
        color: colour('key'), icon: 'KEY',
        parts: templateParts(t.replay.opened, { slot: part(name(by), { weight: 700, color: 'key' }) }),
      };
    default: {
      const color = kind === REPLAY.progression ? 'progression' : 'muted';
      const what = part(item || t.replay.anItem, { weight: 600, color });
      // A cheat's or the lock slot's has no sender; a key goes to nobody on the dashboard
      if (by < 0 || to < 0) {
        const whose = by < 0 ? to : by;
        return { color: colour(color), icon: null, parts: [named(whose), part(': '), what] };
      }
      const line = by === to ? t.feed.foundOwn : t.feed.sent;
      return {
        color: colour(color), icon: null,
        parts: templateParts(line, { sender: named(by), item: what, receiver: named(to) }),
      };
    }
  }
}

/** A number of the finishing animation, counted up to. */
export interface FinishFact {
  value: number;
  label: string;
}

/** What the finishing animation says of a session: its days, checks, slots done, hours played and deaths. */
export function finishFacts({ data }: Summary, t: Texts): FinishFact[] {
  const { createdAt, finishedAt, totals, players } = data;
  const f = t.finish;
  const facts: FinishFact[] = [];
  if (createdAt !== null && finishedAt !== null) {
    const days = Math.max(1, Math.ceil((finishedAt - createdAt) / 86_400_000));
    facts.push({ value: days, label: f.factDays(days) });
  }
  facts.push({ value: totals.checked, label: f.factChecks });
  facts.push({ value: totals.goals, label: f.factSlots(totals.goals) });
  const hours = Math.round(sum(players, ({ playTimeMs }) => playTimeMs) / 3_600_000);
  if (hours > 0) facts.push({ value: hours, label: f.factHours(hours) });
  if (totals.deaths > 0) facts.push({ value: totals.deaths, label: f.factDeaths(totals.deaths) });
  return facts;
}

/**
 * What a browser keeps of a session whose finishing animation it showed: nothing that says which one. `where`:
 * the session's ID, or its share link's path. `null`: it has none (not finished, or before every slot was done).
 */
export function finishMark(where: string, { data }: Summary): string | null {
  if (data.finishedAt === null || !everySlotDone(data)) return null;
  let hash = 7;
  for (const char of `${where} ${data.finishedAt}`) hash = (Math.imul(hash, 31) + char.codePointAt(0)!) | 0;
  return (hash >>> 0).toString(36);
}
