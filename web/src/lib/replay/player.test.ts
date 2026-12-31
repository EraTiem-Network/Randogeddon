// The replay's player with made-up time, and the meteor's way
import { describe, expect, it } from 'vitest';
import { decodeReplay, decodeSummary } from '#lib/shared.ts';
import { FALL_S, fallen, place } from './meteor.ts';
import { ReplayPlayer } from './player.svelte.ts';

const slot = {
  slot: 1, name: 'Alice', game: 'Celeste', checked: 4, total: 4, percent: 100, status: 'complete', online: false,
  itemsReceived: 0, progressionReceived: 0, person: 'Alice',
};
const summary = decodeSummary(
  JSON.stringify({
    title: 'x', connected: false, startedAt: 0, version: 1, finishedAt: 9, events: [], hints: [], players: [slot],
    totals: { checked: 4, total: 4, percent: 100, players: 1, goals: 1, online: 0 },
  }),
)!;
const zeros = [0, 0, 0, 0, 0];
const replay = decodeReplay(
  JSON.stringify({
    from: 0, to: 9, at: [0, 60, 60, 60, 60], kind: [0, 0, 0, 0, 4], by: [1, 1, 1, 1, 1], for: [1, 1, 1, 1, 1],
    item: zeros, items: [],
  }),
  summary,
)!;

describe('the replay’s player', () => {
  it('plays to the end in the time chosen, then says so', () => {
    let ended = 0;
    const player = new ReplayPlayer(replay, () => ended++);
    expect(player.tick(1000)).toEqual([1, 1]);
    expect(player.position).toBe(0);
    player.seconds = 60;
    player.toggle();
    expect(player.tick(15_000)).toEqual([1, 2]);
    expect([player.position, player.shown.checked]).toEqual([0.25, [2]]);
    // What is shown changes ten times a second
    player.tick(50);
    player.tick(15_000 - 50);
    expect(player.shown.checked).toEqual([3]);
    expect([ended, player.playing]).toEqual([0, true]);
    expect(player.tick(60_000)).toEqual([3, 5]);
    expect([player.position, ended, player.playing, player.shown.goal]).toEqual([1, 1, false, [true]]);
  });

  it('jumps, also back; from its end it plays from the start', () => {
    let ended = 0;
    const player = new ReplayPlayer(replay, () => ended++);
    player.seek(2);
    expect([player.position, player.shown.checked, ended]).toEqual([1, [4], 0]);
    player.seek(0.5);
    expect([player.shown.checked, player.jumps]).toEqual([[3], 2]);
    player.seek(1);
    player.toggle();
    expect([player.position, player.playing, player.shown.checked]).toEqual([0, true, [1]]);
    player.toggle();
    expect(player.playing).toBe(false);
  });
});

describe('the meteor', () => {
  it('comes from the upper left, faster and larger, and lands in the middle', () => {
    const start = place(0, 800);
    expect([start.x, start.y]).toEqual([-800, -800]);
    const [half, near] = [place(FALL_S / 2, 800), place(FALL_S * 0.99, 800)];
    expect(half.x).toBeLessThan(-400);
    expect(half.x).toBe(half.y);
    expect(near.x).toBeGreaterThan(half.x);
    expect(near.scale).toBeGreaterThan(half.scale);
    expect(fallen(FALL_S)).toBe(1);
    expect([place(FALL_S, 800).x, place(FALL_S, 800).y]).toEqual([0, 0]);
  });

  it('shakes the window when it lands, and comes to rest', () => {
    const shaken = Math.max(...[0.02, 0.05, 0.1].map((s) => Math.abs(place(FALL_S + s, 800).shake[0])));
    expect(shaken).toBeGreaterThan(5);
    const rest = place(FALL_S + 4, 800);
    expect(Math.abs(rest.shake[0])).toBeLessThan(0.01);
    expect(rest.scale).toBeCloseTo(1);
  });
});
