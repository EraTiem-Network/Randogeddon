// While shared moves to TypeScript: the Blocked check with its picture against the Kotlin library's own, called with
// the same. Goes with the Kotlin modules.
import { describe, expect, it } from 'vitest';
import { BLOCKED_NOTES, BLOCKED_STATES, BLOCKED_WAYS } from './codes.ts';
import { call, compared, each, fixture, near, ours, read, say, spoilt, TEXTS, theirs, Two } from './kotlin-compare.ts';
import { GAMES, type Json, PEOPLE, type Random, random, sessionOf } from './kotlin-random.ts';

const json = (name: string) => JSON.parse(fixture(name)) as Json;
const ONOFF = [true, false];
const SLOTS = [...PEOPLE, 'Bob'].map((slotName, slot) => ({ slot, slotName, game: GAMES[slot]! }));
type Of = Record<string, Record<string, number>[]>;

/** Checks of a seed that wait for each other's items, told as the logic does: each once, then as one that comes again. */
function chainOf(r: Random, size: number): { step: () => Json; need: () => Json } {
  const numbered = r.yes(0.8);
  const width = size > 1000 ? 3 : r.one(1, 2, 4);
  const names = r.yes(0.8);
  const deep = size > 1000 ? 0.97 : r.one(0.6, 0.8, 0.97);
  const all = Array.from({ length: size }, (_, i) => {
    const blocked = r.yes(deep);
    return {
      ...r.one(...SLOTS),
      location: names ? r.one(`Check ${i}`, `A check with a rather long name ${i}`) : null,
      state: blocked ? 'BLOCKED' : r.one(...BLOCKED_STATES),
      by: blocked ? r.one('ANY', 'ALL', 'ANY', 'ALL', ...(size > 1000 ? [] : [null, ...BLOCKED_WAYS])) : null,
      more: r.one(0, 0, 0, 2),
      enough: r.yes(0.8),
      note: r.one(null, null, ...BLOCKED_NOTES),
    };
  });
  const most = size > 1000 ? 300 : r.one(4, 14, 40);
  const told = new Set<number>();
  let left = 3 * size;
  const needOf = (i: number, depth: number): Json => {
    const later = () => i + 1 + r.below(Math.min(size > 1000 ? 400 : 12, size - i - 1));
    // An item lies at a check once
    const places =
      i + 1 < size && depth < most
        ? [...new Set([later(), ...r.many(r.one(0, 1, width), later)].slice(r.yes(0.1) ? 1 : 0))]
        : [];
    const at = places.map((place) => stepOf(place, depth + 1));
    return {
      item: r.one('Mantis Claw', 'Key', 'Progressive Something Of A Long Name'),
      flags: r.below(8),
      playerName: r.yes(0.8) ? all[i]!.slotName : r.one(...PEOPLE),
      at,
      copies: at.length + r.one(0, 0, 0, 1, 3) - r.one(0, 0, 0, 1),
    };
  };
  const stepOf = (i: number, depth: number): Json => {
    const { more, enough, note, by, ...step } = all[i]!;
    const lone = !numbered || r.yes(0.03);
    if (left-- <= 0) return { ...step, by, more, enough, note, needs: [], ref: null };
    if (!lone && (told.has(i) || r.yes(0.02))) return { ...step, ref: i, again: true };
    if (!lone) told.add(i);
    const open = step.state === 'BLOCKED' && by !== 'NEVER' && by !== 'UNCLEAR';
    const needs = open
      ? [needOf(i, depth), ...r.many(width - 1, () => needOf(i, depth))].slice(r.yes(0.05) ? 1 : 0)
      : [];
    return { ...step, by, more: open ? more : 0, enough, note, needs, ref: lone ? null : i };
  };
  return { step: () => stepOf(0, 0), need: () => needOf(0, 0) };
}

/** A circle: a check that waits for itself (not in a sound answer). */
const CIRCLE = {
  ...{ ...SLOTS[0], location: 'One', state: 'BLOCKED', by: 'ANY', ref: 1 },
  needs: [
    {
      ...{ item: 'Key', flags: 1, playerName: 'bob', copies: 2 },
      at: [
        {
          ...SLOTS[1],
          location: 'Two',
          state: 'BLOCKED',
          by: 'ALL',
          ref: 2,
          needs: [1, 2].map((n) => ({
            ...{ item: `Item ${n}`, flags: 1, playerName: 'bob', copies: 1 },
            at: [{ ...SLOTS[0], location: 'One', state: 'BLOCKED', ref: 1, again: true }],
          })),
        },
        { ...SLOTS[2], location: 'Three', state: 'REACHABLE', ref: 3 },
      ],
    },
  ],
};

const sorted = (all: unknown[]) => [...all].sort((a, b) => Number(a) - Number(b));

function comparePicture(r: Random, picture: Two): void {
  const { boxes, items } = picture.theirs as Of;
  const { width, height } = picture.theirs as Record<string, number>;
  // Kept: any of the picture's keys, clicked one after the other
  let pins: unknown[] = [];
  for (let k = 0; k < 14; k++) {
    const { x, y } = r.yes(0.8)
      ? r.one(...(boxes!.length > 0 ? boxes! : items!), ...(items!.length > 0 ? items! : boxes!))
      : { x: r.below(width!), y: r.below(height!) };
    const at = [x! + 2.013, y! + 2.013];
    const spot = call(picture, 'at', ...at);
    pins = call(picture, 'clickPins', pins, ...at, r.yes(0.7)).theirs as unknown[];
    const [a, b] = [picture.theirs, picture.ours].map((side, i) =>
      (side as { way(pins: unknown, spot: unknown): Json }).way(pins, i === 0 ? spot.theirs : spot.ours),
    );
    for (const name of ['boxes', 'items', 'hotBoxes', 'hotItems']) {
      expect(sorted(b![name] as unknown[]), name).toEqual(sorted(a![name] as unknown[]));
    }
    expect(b!.any).toBe(a!.any);
    const way = new Two(a, b);
    call(picture, 'paths', way);
    call(picture, 'toRelease', pins);
  }
  call(picture, 'paths', null);
  for (const frame of [300, 900, 2600]) {
    call(picture, 'fit', frame, 500);
    for (const given of [null, 200, 1500]) {
      const start = call(picture, 'start', frame, given);
      const [view, own] = [start.theirs, start.ours].map((side) => (side as { view: unknown }).view);
      const from = new Two(view, own);
      for (const centred of ONOFF) {
        call(picture, 'zoomed', from, r.one(0.2, 1, 3), r.below(300), r.below(200), frame, 400, centred);
        const make = (side: typeof theirs) =>
          new (side.PictureViewJs as never as new (...n: number[]) => object)(1.5, -80, 30);
        call(picture, 'keep', new Two(make(theirs), make(ours)), frame, 400, centred);
      }
    }
  }
}

function compareAnswer(r: Random, text: string, item: boolean): number {
  const reply = say('decodeBlockedReply', text, item);
  const [a, b] = [reply.theirs, reply.ours].map((side) => (side as { answer: unknown }).answer);
  const answer = compared(a, b, 'the answer');
  let boxes = 0;
  for (const all of ONOFF) {
    const fully = text.length > 100_000 || r.yes(0.4);
    const t = r.one(...TEXTS);
    call(answer, 'lines', t, all, fully);
    const picture = call(answer, 'picture', t, all, fully);
    boxes += (picture.theirs as Of).boxes!.length;
    comparePicture(r, picture);
  }
  for (const t of TEXTS) call(answer, 'summary', t);
  call(answer, 'same', reply.theirs === null ? null : answer);
  return boxes;
}

describe('the Blocked check', () => {
  it('asks and releases the same', () => {
    for (const id of ['Testrun', 'a b']) {
      each('blockedPath', [id], [1, 12], ['Fungal Map', "A/B?&'"], ONOFF, ONOFF);
      each('blockedItemPath', [id], [1], ['Fungal Map', "A/B?&'"], ONOFF, ONOFF);
      each('blockedItemsPath', [id], [1]);
      each('blockedDetailPath', [id], [1]);
    }
    each('blockedMinutes', [-4, 0, 9, 60, 80, 3599]);
    each('blockedReleaseOutcome', TEXTS, [0, 1, 7], [7, 9], [null, 'No']);
    say('blockedLimits');
    const measures = theirs.pictureMeasures!() as Json;
    for (const [name, value] of Object.entries(ours.pictureMeasures!() as Json))
      expect(value, name).toBeCloseTo(measures[name] as number, 5);
    for (let seed = 0; seed < 40; seed++) {
      const summary = read('decodeSummary', sessionOf(seed));
      say('blockedSlots', summary);
      say('blockedLogicRunning', summary);
    }
  });

  it('reads the same', () => {
    for (const name of ['blocked-step', 'blocked-item', 'blocked-working']) {
      for (const one of [json(name), ...spoilt(json(name))]) {
        for (const item of ONOFF) say('decodeBlockedReply', JSON.stringify(one), item);
      }
    }
    for (const one of [json('blocked-items'), ...spoilt(json('blocked-items'))])
      say('decodeBlockedItems', JSON.stringify(one));
    for (const one of [json('player-1'), ...spoilt(json('player-1'))]) say('decodeOpenChecks', JSON.stringify(one));
  });

  /** A chain by `seed`, of a check or an item; how many boxes it has. */
  const chance = (seed: number, size: (r: Random) => number) => {
    const own = random(seed);
    const chain = chainOf(own, size(own));
    const item = own.yes(0.4);
    const { slot, slotName, game } = SLOTS[0]!;
    const asked = item ? { slot, slotName, game, placed: own.one(0, 2), need: chain.need() } : chain.step();
    return compareAnswer(own, JSON.stringify(asked), item);
  };

  it('tells and draws a chain the same', { timeout: 30_000 }, () => {
    const r = random(1);
    compareAnswer(r, JSON.stringify(json('blocked-step')), false);
    compareAnswer(r, JSON.stringify(json('blocked-item')), true);
    compareAnswer(r, JSON.stringify(CIRCLE), false);
    for (let seed = 0; seed < 220; seed++) chance(seed, (own) => own.one(1, 4, 12, 40, 200));
  });

  it('tells and draws a chain longer than its picture the same', { timeout: 60_000 }, () => {
    for (const seed of [15, 37]) expect(chance(seed, () => 1500)).toBeGreaterThan(1000);
  });

  it('asks before a release of many as it would, in as many parts', () => {
    const checks = (n: number) => {
      const at = Array.from({ length: n }, (_, i) => ({ ...SLOTS[i % 3], location: `Check ${i}`, state: 'BLOCKED' }));
      const need = { item: 'Key', flags: 1, playerName: 'Alice', copies: n, at };
      const reply = say('decodeBlockedReply', JSON.stringify({ ...SLOTS[0], need, placed: n }), true);
      const [a, b] = [reply.theirs, reply.ours].map((side) => (side as { answer: unknown }).answer);
      const picture = call(new Two(a, b), 'picture', TEXTS[0], true, true);
      const keys = Array.from({ length: n }, (_, i) => `i@${i}`);
      return call(picture, 'toRelease', keys);
    };
    for (const n of [1, 8, 9, 501]) {
      const kept = checks(n);
      expect((kept.theirs as unknown[]).length).toBe(n);
      const [a, b] = [theirs.releaseParts!(kept.theirs), ours.releaseParts!(kept.ours)].map((parts) =>
        (parts as { body: string; size: number }[]).map(({ body, size }) => ({
          size,
          body: JSON.parse(body) as unknown,
        })),
      );
      expect(b).toEqual(a);
      for (const t of TEXTS) for (const support of ONOFF) say('blockedReleaseQuestion', t, kept, support);
    }
    expect(near('M1 2L3 4', 'M1 2L3 5')).toBe(false);
  });
});
