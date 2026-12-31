// A finished session's replay: its play time without the long pauses, the slots at any moment of it, its lines, and
// what the finishing animation says
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { texts } from '../texts/index.ts';
import { decodeReplay, finishFacts, finishMark, REPLAY, replayLine } from './replay.ts';
import { decodeSummary, type Summary } from './summary.ts';

const t = texts('en');
type Json = Record<string, unknown>;

const START = new Date(2026, 10, 14, 20, 0).getTime();
const SLOTS: Json[] = [
  { slot: 1, name: 'Alice-HK', game: 'Hollow Knight', person: 'Alice', checked: 3, total: 4, status: 'goal' },
  { slot: 2, name: 'Bob', game: 'Celeste', person: 'Bob', checked: 2, total: 2, status: 'complete' },
  {
    slot: 5, name: 'Carol', game: 'Dig', person: null, checked: 0, total: 3, status: 'released',
    lock: { key: 'Gate', unlocked: true },
  },
];

function finished(rest: Json = {}, players = SLOTS): Summary {
  const slot = { percent: 0, online: false, itemsReceived: 0, progressionReceived: 0, playTimeMs: 5_400_000 };
  return decodeSummary(
    JSON.stringify({
      title: 'x', sessionId: 'autumn-run', connected: false, startedAt: 0, version: 1, createdAt: START - 1000,
      finishedAt: START + 3 * 86_400_000, events: [], hints: [],
      totals: { checked: 5, total: 9, percent: 100, players: 3, goals: 3, online: 0, deaths: 1 },
      players: players.map((one) => ({ ...slot, ...one })), ...rest,
    }),
  )!;
}

// Kind, by, for, item, each after so many seconds
const ROWS = [
  [0, REPLAY.any, 1, 2, 0],
  [60, REPLAY.progression, 2, 1, 1],
  [60, REPLAY.progression, 1, 0, 2],
  [0, REPLAY.open, 5, 5, 0],
  // The next evening
  [86_400, REPLAY.trap, 2, 2, 0],
  [60, REPLAY.goal, 2, 2, 0],
  [60, REPLAY.release, 5, 5, 0],
];
const columns = (rows: number[][]) => ({
  from: START, to: START + 3 * 86_400_000,
  at: rows.map((row) => row[0]), kind: rows.map((row) => row[1]), by: rows.map((row) => row[2]),
  for: rows.map((row) => row[3]), item: rows.map((row) => row[4]), items: ['Dash', 'Gate'],
});
const replay = (rows = ROWS, summary = finished()) => decodeReplay(JSON.stringify(columns(rows)), summary)!;

describe('a replay', () => {
  it('shortens a long pause to two minutes, and says the real time', () => {
    const run = replay();
    // 60 + 60 + 0 + 120 + 60 + 60 seconds
    expect([0, 1, 2, 3, 4, 5, 6].map((row) => run.position(row) * 360)).toEqual([0, 60, 120, 120, 240, 300, 360]);
    expect(run.time(0)).toBe(START);
    expect(run.time(60 / 360)).toBe(START + 60_000);
    // Within the pause it goes on as usual, and jumps to the next evening's first event
    expect(run.time(180 / 360)).toBe(START + 180_000);
    expect(run.time(240 / 360)).toBe(START + 86_520_000);
    expect(run.time(1)).toBe(START + 86_640_000);
    expect([run.day(0), run.day(1), run.days]).toEqual([1, 2, 2]);
  });

  it('knows how many events are heard at a position', () => {
    const run = replay();
    expect([0, 0.1, 60 / 360, 120 / 360, 0.99, 1].map(run.heard)).toEqual([1, 1, 2, 4, 6, 7]);
  });

  it('counts each slot’s checks, goals, releases and openings', () => {
    const run = replay();
    const early = run.state(3);
    expect(early).toEqual({
      rows: 3, checked: [2, 1, 0], goal: [false, false, false], released: [false, false, false],
      open: [true, true, false],
    });
    expect(run.share(early, 0)).toBe(2 / 5);
    expect(run.percent(early)).toBeCloseTo((3 / 12) * 100);
    // Gone on from there, and back again from the start
    const later = run.state(6, early);
    expect([later.checked, later.goal, later.open]).toEqual([[2, 2, 0], [false, true, false], [true, true, true]]);
    expect(run.state(1, later).checked).toEqual([1, 0, 0]);
  });

  it('ends as the session did, also where not everything was heard', () => {
    const run = replay();
    const end = run.state(run.length);
    expect([end.checked, end.goal, end.released]).toEqual([[3, 2, 0], [true, true, false], [false, false, true]]);
    expect(run.percent(end)).toBeCloseTo((8 / 12) * 100);
  });

  it('plays what happened in one second one after the other, and an empty one not at all', () => {
    const run = replay([ROWS[0]!, ROWS[0]!, ROWS[0]!]);
    expect([0, 1, 2].map(run.position)).toEqual([0, 0.5, 1]);
    const none = replay([]);
    expect([none.length, none.heard(1), none.time(1), none.days]).toEqual([0, 0, START, 1]);
    expect(none.activity(3)).toEqual([0, 0, 0]);
  });

  it('shows when much happened, the goals and the opened slots', () => {
    const run = replay();
    expect(run.activity(3)).toEqual([2 / 3, 2 / 3, 1].map((n) => (n === 1 ? 1 : n)));
    expect(run.marks.map(({ at, goal }) => [Math.round(at * 360), goal])).toEqual([[120, false], [300, true]]);
  });

  it('is none where its columns differ in length', () => {
    expect(decodeReplay(JSON.stringify({ ...columns(ROWS), by: [1] }), finished())).toBeNull();
    expect(decodeReplay('{}', finished())).toBeNull();
  });

  it('writes its latest goals, keys and progression items as lines', () => {
    const run = replay();
    expect(run.latest(7, 9)).toEqual([6, 5, 3, 2, 1]);
    expect(run.latest(6, 2)).toEqual([5, 3]);
    const line = (row: number) => replayLine(run, row, t).parts.map(({ text }) => text).join('');
    expect([6, 5, 3, 2, 1].map(line)).toEqual([
      'Carol released their remaining items', 'Bob completed their goal!', 'Carol is unlocked', 'Alice-HK: Gate',
      'Bob sent Dash to Alice-HK',
    ]);
    const nameless = replay([[0, REPLAY.progression, 1, 1, 0]!]);
    expect(replayLine(nameless, 0, t).parts.map(({ text }) => text).join('')).toBe(
      'Alice-HK found their a progression item',
    );
  });
});

describe('the finishing animation', () => {
  it('counts the days, checks, slots, hours and deaths, those there are', () => {
    expect(finishFacts(finished(), t)).toEqual([
      { value: 4, label: 'days' }, { value: 5, label: 'checks' }, { value: 3, label: 'slots done' },
      { value: 5, label: 'hours played' }, { value: 1, label: 'shared death' },
    ]);
    const totals = { checked: 5, total: 9, percent: 100, players: 3, goals: 1, online: 0 };
    const short = finished({ createdAt: null, totals }, [{ ...SLOTS[1]!, playTimeMs: 0 }]);
    expect(finishFacts(short, t).map(({ label }) => label)).toEqual(['checks', 'slot done']);
  });

  it('is marked by session and finish, only where every slot was done', () => {
    const mark = finishMark('autumn-run', finished());
    expect(mark).toMatch(/^[0-9a-z]+$/);
    expect(finishMark('autumn-run', finished())).toBe(mark);
    expect(finishMark('winter-run', finished())).not.toBe(mark);
    expect(finishMark('autumn-run', finished({ finishedAt: START }))).not.toBe(mark);
    expect(finishMark('autumn-run', finished({ finishedAt: null }))).toBeNull();
    // Whatever checks are left; not with a slot that isn't done, also at 100 % (before 0.27.3: the checks alone)
    const totals = { checked: 5, total: 9, percent: 58.3, players: 3, goals: 3, online: 0 };
    expect(finishMark('autumn-run', finished({ totals }))).toBe(mark);
    expect(finishMark('autumn-run', finished({}, [...SLOTS.slice(1), { ...SLOTS[0]!, status: 'idle' }]))).toBeNull();
    expect(finishMark('autumn-run', finished({}, []))).toBeNull();
  });
});

it('reads the server’s own sample', () => {
  const sample = fileURLToPath(new URL('../../../../../contract/tracker/replay.json', import.meta.url));
  expect(decodeReplay(readFileSync(sample, 'utf8'), finished())?.length).toBe(2);
});
