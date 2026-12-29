// The generated map as the page has it: its notes, its pins, what is under the pointer (ported from Kotlin's tests)
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { decodePlayerDetail } from '../dashboard/player.ts';
import { texts } from '../texts/index.ts';
import { clickPins, type WorldMap, worldMap } from './world.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../../e2e/fixtures/${name}.json`, import.meta.url)), 'utf8');
const t = texts('en');
const { dialogs: d } = t;
const region = (name: string, count: number) => {
  return { name, locations: Array.from({ length: count }, (_, i) => `${name} ${i + 1}`) };
};
/** The start leads to a hub and, behind a key, to a gate and a door; the hub to a cellar, which leads to the gate. */
const MAP = {
  regions: [region('Start', 1), region('Hub', 13), region('Gate', 2), region('Door', 1), region('Cellar', 1)],
  links: [
    [0, 1],
    [0, 2],
    [0, 3],
    [1, 4],
    [1, 2],
    [1, 3],
    [4, 2],
  ],
  blocked: [2, 3, 4],
  needs: [2, 3].map((region) => ({ region, item: 'Key' })),
};
const worldOf = (map: object | null = MAP): WorldMap | null => {
  const rest = {
    map,
    missing: ['Hub 2', 'Hub 3', 'Gate 1'],
    availableLocations: ['Hub 2'],
    sentItems: [{ item: 'Sword', to: 'bob', location: 'Hub 1', flags: 1 }],
  };
  return worldMap(decodePlayerDetail(JSON.stringify({ ...JSON.parse(fixture('player-1')), ...rest }))!, t);
};
const world = worldOf()!;

describe('the generated map', () => {
  it('has how its locations stand, each box before what is in it', () => {
    expect([worldOf(null), worldOf({ ...MAP, regions: [], links: [], blocked: [] })]).toEqual([null, null]);
    expect(world.nodes.map(({ count, mark, available }) => [count, mark, available])).toEqual([
      ['1/1', null, false],
      ['11/13', '⇄1', true],
      ['1/2', '⇄1', false],
      ['1/1', null, false],
      ['1/1', '⇄1', false],
      [null, '⇄1', false],
    ]);
    expect(world.nodes[1]!.states.slice(0, 4)).toEqual(['CHECKED', 'AVAILABLE', 'OPEN', 'CHECKED']);
    expect(world.order).toEqual([0, 5, 2, 3, 1, 4]);
    expect(world.legend.map(({ name, count, lock }) => [name, count, lock])).toEqual([
      [d.mapChecked, 15, false],
      [d.mapOpen, 2, false],
      [d.mapAvailable, 1, false],
      [d.mapBlocked, 3, true],
    ]);
    expect(world.connections).toEqual([1, 5, 2, 4]);
    expect([1, 5, 0].map(world.connectionsOf)).toEqual([[5], [1], []]);
  });

  it('knows the innermost panel and the dot under the pointer', () => {
    const at = (i: number) => world.at(world.nodes[i]!.headingX + 1, world.nodes[i]!.headingY + 1);
    expect(world.nodes.map((_, i) => at(i))).toEqual([0, 1, 2, 3, 4, 5]);
    expect(world.at(0, 0)).toBeNull();
    const { dotsX: x, dotsY: y } = world.nodes[1]!;
    expect([world.dotAt(1, x + 1, y + 1), world.dotAt(1, x + 23, y + 1), world.dotAt(1, x + 1, y + 12)]).toEqual([
      0, 2, 12,
    ]);
    expect([
      world.dotAt(1, x + 12, y + 12),
      world.dotAt(1, x - 1, y + 1),
      world.dotAt(1, x + 133, y),
      world.dotAt(9, x, y),
    ]).toEqual([null, null, null, null]);
  });

  it('notes what is there', () => {
    const none = { opens: [], opensWith: null, detail: null, available: false, blocked: null, connections: null };
    expect(world.note(5, null)).toEqual({
      ...none,
      ...{ opens: ['Key'], opensWith: d.mapOpensWith(false), title: '', connections: d.mapConnections(1) },
    });
    expect(world.note(2, null)).toEqual({
      ...none,
      ...{ title: 'Gate', detail: d.mapRegion(1, 2), blocked: d.mapBlocked, connections: d.mapConnections(1) },
    });
    expect(world.note(1, 0)).toEqual({ ...none, title: 'Hub 1', detail: d.mapFound('Sword', 'bob') });
    expect(world.note(1, 1)).toEqual({ ...none, title: 'Hub 2', detail: d.mapAvailable, available: true });
    expect(world.note(1, 2)).toEqual({ ...none, title: 'Hub 3', detail: d.mapOpen });
  });

  it("has a box's lines: the way into it, and its own", () => {
    // The start (with the cellar in it) leads to the hub, that to the gate (with the door in it)
    const { lines, treeLinesOf } = worldOf({
      ...MAP,
      links: [
        [0, 1],
        [1, 2],
        [2, 3],
        [0, 4],
      ],
      blocked: [],
      needs: [],
    })!;
    expect(lines).toHaveLength(4);
    expect([0, 1, 2, 3, 4].map(treeLinesOf)).toEqual([
      [0, 1],
      [0, 1, 2, 3],
      [2, 3],
      [2, 3],
      [0, 1],
    ]);
  });

  it('curves from one panel to another, between the sides that face each other', () => {
    const { nodes } = world;
    const [hub, lock, start] = [nodes[1]!, nodes[5]!, nodes[0]!];
    const [x1, y1, , , , , x2, y2] = world.curve(5, 1);
    expect([x1, x2]).toEqual([lock.x + lock.width, hub.x]);
    expect([y1! > lock.y && y1! < lock.y + lock.height, y2]).toEqual([true, hub.y + 11]);
    expect([world.curve(1, 5)[0], world.curve(1, 5)[6]]).toEqual([hub.x, lock.x + lock.width]);
    // One over the other: down out of the one, and up again
    const [down, up] = [world.curve(2, 3), world.curve(3, 2)];
    const [gate, door] = [nodes[2]!, nodes[3]!];
    expect([down[1], down[7]]).toEqual([gate.y + gate.height, door.y]);
    expect([up[1], up[7]]).toEqual([door.y, gate.y + gate.height]);
    expect(start.box && hub.box && !lock.box).toBe(true);
  });

  it('is pinned by a click, more with Ctrl, none beside it', () => {
    expect(clickPins([], 'a', false)).toEqual(['a']);
    expect(clickPins(['a', 'b'], 'a', false)).toEqual(['a']);
    expect(clickPins(['a'], 'b', true)).toEqual(['a', 'b']);
    expect(clickPins(['a', 'b'], 'a', true)).toEqual(['b']);
    expect([clickPins(['a', 'b'], null, false), clickPins(['a'], null, true)]).toEqual([[], ['a']]);
    expect(world.clickPins([], 2, false)).toEqual(['region:Gate']);
    expect(world.clickPins(['region:Gate'], null, false)).toEqual([]);
  });

  it('keeps its pins by names when it changes', () => {
    expect(world.keys).toEqual([
      'region:Start',
      'region:Hub',
      'region:Gate',
      'region:Door',
      'region:Cellar',
      'lock:Start:Key',
    ]);
    const pins = ['region:Gate', 'lock:Start:Key'];
    expect(world.pinned(pins)).toEqual([2, 5]);
    const opened = worldOf({ regions: MAP.regions.slice(1), links: [[0, 1]], blocked: [], needs: [] })!;
    expect([opened.keptPins(pins), opened.pinned(pins)]).toEqual([['region:Gate'], [1]]);
    const names = ['Cave', 'Lake'].flatMap((name) => Array.from({ length: 8 }, (_, i) => `${name}: Thing ${i}`));
    const grotto = worldOf({ regions: [{ name: 'Grotto', locations: names }], links: [], blocked: [], needs: [] })!;
    expect(grotto.keys).toEqual(['region:Grotto', 'group:Grotto:Cave', 'group:Grotto:Lake']);
  });
});
