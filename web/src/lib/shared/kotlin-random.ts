// While shared moves to TypeScript: random answers of the server, for comparing the app with the Kotlin library.
// Goes with the Kotlin modules.
import { expect } from 'vitest';
import { CHEAT_ACTIONS, LOGIC_STATUSES, PLAYER_STATUSES } from './codes.ts';
import { NOW, ours, theirs } from './kotlin-compare.ts';

export type Json = Record<string, unknown>;

/** The same numbers in every run (mulberry32). */
export function random(seed: number) {
  let a = seed;
  const next = () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 2 ** 32;
  };
  const below = (n: number) => Math.floor(next() * n);
  const one = <T>(...of: readonly T[]): T => of[below(of.length)]!;
  return {
    below,
    one,
    yes: (chance = 0.5) => next() < chance,
    /** Now and then none, or the field isn't there. */
    maybe: <T>(value: T) => one(value, value, value, null, undefined),
    ago: () => NOW - below(one(90, 5_000, 200_000, 9_000_000)) * 1000,
    many: <T>(most: number, make: (i: number) => T) => Array.from({ length: below(most + 1) }, (_, i) => make(i)),
  };
}
export type Random = ReturnType<typeof random>;

export const PEOPLE = ['Alice', 'bob', 'Älva', 'Zed Zed'];
export const GAMES = ['Hollow Knight', 'APQuest', 'x', 'A Hat in Time', 'Ocarina-Kid'];
const ITEMS = ['Mothwing Cloak', 'Key to Alice', 'Key 2 and Boat 2 for A and B', 'Keystone', 'Crystal Heart'];
const EVENTS = [
  'item',
  'hint',
  'goal',
  'release',
  'collect',
  'join',
  'part',
  'chat',
  'countdown',
  'unlock',
  'handout',
  'cheat',
  'link',
];

function eventOf(r: Random, id: number): Json {
  const slot = () => r.maybe(r.below(5));
  const name = () => r.maybe(r.one(...PEOPLE));
  return {
    id,
    ts: r.ago(),
    type: r.one(...EVENTS),
    slot: slot(),
    sender: slot(),
    receiver: slot(),
    finder: slot(),
    item: r.maybe(1),
    location: r.maybe(2),
    flags: r.below(8),
    found: r.yes(),
    cheat: r.yes(0.2),
    message: r.maybe(r.one('Hello there', 'Bee Trap', '')),
    cheatAction: r.maybe(r.one(...CHEAT_ACTIONS)),
    cheatBy: name(),
    cheatRole: r.maybe(r.one('Administrator', 'Session-Manager', 'Support')),
    cheatSlot: name(),
    cheatValue: r.maybe('Sword'),
    cheatCount: r.one(null, null, 3),
    link: r.maybe(r.one('DeathLink', 'TrapLink', 'x')),
    linkSource: name(),
    playerName: name(),
    senderName: name(),
    receiverName: name(),
    finderName: name(),
    itemName: r.maybe(r.one(...ITEMS)),
    locationName: r.maybe(r.one('Greenpath Stag', '')),
  };
}

function hintOf(r: Random): Json {
  return {
    receivingPlayer: 1,
    findingPlayer: 2,
    location: 1,
    item: 2,
    found: r.yes(0.3),
    entrance: r.one('', 'East'),
    itemFlags: r.below(8),
    status: r.one(0, 10, 20, 30, 40, 5),
    finderName: r.one(...PEOPLE, 'Alice-HK'),
    receiverName: r.one(...PEOPLE, 'Alice-HK'),
    itemName: r.one(...ITEMS),
    locationName: 'Room',
    slotOnly: r.yes(0.2),
  };
}

export function counts(r: Random): Json {
  return {
    progressionChecks: r.maybe(r.below(40)),
    progressionChecked: r.below(20),
    available: r.maybe(r.below(1500)),
    availablePack: r.one(null, null, true, false, undefined),
    finishable: r.one(true, true, false, null, undefined),
    deaths: r.one(0, 0, 3),
    trapLinks: r.one(0, 0, 1200),
    hintPoints: r.maybe(r.below(60)),
    logicMismatch: r.one(null, null, null, undefined, '', 'Chest B: not reachable'),
  };
}

function slotOf(r: Random, slot: number, person: string): Json {
  const status = r.one(...PLAYER_STATUSES, 'playing');
  return {
    slot,
    name: r.one(person, `${person}-HK`, `${person}${slot}`, `${person} - `, 'Other'),
    game: r.one(...GAMES),
    checked: r.below(2000),
    total: r.one(0, 2000),
    percent: r.below(1001) / 10,
    status,
    online: status === 'online',
    connections: r.below(4),
    lastActivity: r.maybe(r.ago()),
    itemsReceived: r.below(3000),
    itemsSent: r.below(3000),
    progressionReceived: r.below(50),
    sent: null,
    ...counts(r),
    hintCost: r.maybe(r.one(0, 7)),
    person: r.maybe(person),
    playTimeMs: r.one(0, 0, r.below(9_000_000)),
    onlineSince: r.one(null, r.ago(), NOW + 5000),
    goalAt: r.maybe(r.ago()),
    releasedAt: r.maybe(r.ago()),
    lastCheckAt: r.maybe(r.ago()),
    completedAt: r.maybe(r.ago()),
    lock: r.one(null, null, {
      key: 'Key to Alice',
      unlocked: r.yes(),
      foundBy: r.maybe('bob'),
      foundAt: r.maybe(r.ago()),
      hintedAt: r.maybe('Room (bob)'),
      hintLocation: r.maybe('Room'),
      hintSlot: r.maybe('bob'),
      byServer: r.yes(),
    }),
  };
}

/** A session in any state, also ones that can't be. */
export function sessionOf(seed: number): Json {
  const r = random(seed);
  const names = PEOPLE.slice(0, r.below(5));
  const slots = names.flatMap((name, i) => r.many(3, (k) => slotOf(r, i * 4 + k, name)));
  const people = names.map((name, i) => ({
    name,
    slots: [...slots.filter(({ slot }) => Math.trunc((slot as number) / 4) === i).map(({ slot }) => slot), 99],
    checked: r.below(500),
    total: 500,
    percent: r.below(1001) / 10,
    goals: r.below(3),
    online: r.yes(),
    lastActivity: r.maybe(r.ago()),
    userId: r.maybe(`u-${i}`),
    deleted: r.yes(0.2),
  }));
  const total = r.one(0, 200);
  return {
    title: 'A title',
    sessionId: r.maybe('Testrun'),
    connected: r.yes(),
    error: r.maybe('refused'),
    errorRefused: r.yes(),
    serverAsleep: r.yes(0.3),
    spoilerCompleting: r.yes(0.3),
    logic: r.maybe({ status: r.one(...LOGIC_STATUSES), since: r.maybe(NOW), problem: r.maybe('No') }),
    seedName: r.maybe('12345'),
    serverVersion: r.maybe('0.6.4'),
    hintSettings: { pointHints: r.yes(), autoHints: r.yes(), costPercent: r.one(0, 10) },
    startedAt: 1000,
    sessionTimeMs: r.below(90_000_000),
    sessionRunningSince: r.one(null, r.ago(), NOW + 9000),
    finishesAt: r.maybe(NOW + r.below(900) * 777),
    finishedAt: r.one(null, null, r.ago()),
    managerUnavailable: r.yes(0.2),
    createdAt: r.maybe(r.ago()),
    releaseMode: r.maybe(r.one('auto', 'goal')),
    version: r.below(9),
    totals: {
      checked: r.one(0, 150, 200),
      total,
      percent: r.below(1001) / 10,
      players: 3,
      goals: 1,
      online: 1,
      locked: r.below(3),
      lockable: r.one(0, 4),
      itemsSent: r.one(0, 1234),
      progressionSent: 500,
      trapsSent: r.below(9),
      deaths: r.one(0, 2),
      trapLinks: r.one(0, 1),
    },
    people,
    players: slots,
    events: r.many(12, (i) => eventOf(r, i * 2)),
    hints: r.many(8, () => hintOf(r)),
  };
}

/** `json` read by both sides, as one says it and as the other. */
export function read(name: string, json: unknown): [unknown, unknown] {
  const text = JSON.stringify(json);
  const [a, b] = [theirs[name]!(text), ours[name]!(text)];
  expect(b, `${name} reads it`).not.toBeNull();
  expect(a, `Kotlin's ${name} reads it`).not.toBeNull();
  return [a, b];
}

/** `value` with one field at a time left out, at any depth (of a list, its first two). */
export function* lacking(value: unknown): Generator<unknown> {
  if (Array.isArray(value)) {
    for (let i = 0; i < Math.min(value.length, 2); i++) for (const one of lacking(value[i])) yield value.with(i, one);
    return;
  }
  if (typeof value !== 'object' || value === null) return;
  for (const [name, field] of Object.entries(value)) {
    const { [name]: _, ...without } = value as Json;
    yield without;
    for (const one of lacking(field)) yield { ...value, [name]: one };
  }
}

/** `json` with its long lists cut to `most`. */
export function cut(json: Json, most: number): Json {
  return Object.fromEntries(
    Object.entries(json).map(([name, value]) => [name, Array.isArray(value) ? value.slice(0, most) : value]),
  );
}
