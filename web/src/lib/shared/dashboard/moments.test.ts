// Which moments of the slots a browser shows, and what their banner says
import { describe, expect, it } from 'vitest';
import { texts } from '../texts/index.ts';
import { type Moment, momentBanner, momentMarks, momentsKey, newMoments } from './moments.ts';
import { decodeSummary } from './summary.ts';

type Json = Record<string, unknown>;

const slot = (number: number, status: string, lock: Json | null = null) => ({
  slot: number, name: `Slot-${number}`, game: 'Celeste', checked: 0, total: 9, percent: 0, status, online: false,
  itemsReceived: 0, progressionReceived: 0, lock,
});
const key = (unlocked: boolean) => ({ key: 'World Key 1', unlocked, foundBy: unlocked ? 'Bob' : null });
const session = (...players: Json[]) =>
  decodeSummary(
    JSON.stringify({
      title: 'Testrun', connected: true, startedAt: 1, version: 1, createdAt: 5, players, events: [], hints: [],
      totals: { checked: 0, total: 9, percent: 0, players: players.length, goals: 0, online: 0 },
    }),
  )!;
const t = texts('en');

describe('the moments', () => {
  it('are new until they were seen, one a slot', () => {
    const before = session(slot(1, 'locked', key(false)), slot(2, 'online'), slot(3, 'idle'));
    expect(momentMarks(before)).toEqual([]);
    const seen = new Set(momentMarks(before));
    const after = session(slot(1, 'not_started', key(true)), slot(2, 'goal'), slot(3, 'released'));
    expect(newMoments(after, seen)).toEqual([
      { slot: 1, kind: 'unlocked' }, { slot: 2, kind: 'goal' }, { slot: 3, kind: 'released' },
    ]);
    expect(newMoments(after, new Set(momentMarks(after)))).toEqual([]);
    // Unlocked and done meanwhile: only that it is done
    expect(newMoments(session(slot(1, 'complete', key(true))), seen)).toEqual([{ slot: 1, kind: 'complete' }]);
  });

  it('count the goal and complete as one, a goal after a release anew', () => {
    const goal = new Set(momentMarks(session(slot(1, 'goal'))));
    expect(newMoments(session(slot(1, 'complete')), goal)).toEqual([]);
    const released = new Set(momentMarks(session(slot(1, 'released'))));
    expect(newMoments(session(slot(1, 'complete')), released)).toEqual([{ slot: 1, kind: 'complete' }]);
  });

  it('are kept under what does not say which session it is', () => {
    const one = session(slot(1, 'online'));
    expect(momentsKey('Testrun', one)).toMatch(/^[0-9a-z]+$/);
    expect(momentsKey('Testrun', one)).not.toBe(momentsKey('Other', one));
  });
});

describe('the banner', () => {
  const now = session(slot(1, 'online', key(true)), slot(2, 'goal'), slot(3, 'released'), slot(4, 'complete'));
  const banner = (moments: Moment[], late = false) => momentBanner(moments, now, t, late);

  it('says what happened to which slot', () => {
    expect(banner([{ slot: 1, kind: 'unlocked' }])).toMatchObject({
      title: 'Slot-1 is unlocked!', line: 'Celeste · key found by Bob', icon: 'KEY',
    });
    expect(banner([{ slot: 2, kind: 'goal' }])).toMatchObject({ title: 'Slot-2 reached the goal!', line: 'Celeste' });
    expect(banner([{ slot: 9, kind: 'goal' }])).toBeNull();
    expect(banner([])).toBeNull();
  });

  it('counts several together', () => {
    const all = newMoments(now, new Set());
    expect(banner(all, true)).toMatchObject({
      title: 'Since your last visit', line: '1 unlocked · 2 done · 1 released',
    });
    expect(banner(all.slice(1, 3))).toMatchObject({ title: 'Just now', line: '1 done · 1 released' });
  });
});
