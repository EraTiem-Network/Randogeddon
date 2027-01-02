// The generated map laid out: everything once, nothing on anything else, its lines beside it (with
// made-up maps by chance)
import { createHash } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import {
  layoutMap,
  type MapLayout,
  type MapNode,
  nameGroups,
  type Point,
  type Rect,
  type RegionMap,
  worldMeasures,
} from './layout.ts';

type Pair = [number, number];
const { header, dotsPerRow, dotStep } = worldMeasures();
const COMFORT = 900;
const MARGIN = 8;
const ROW_GAP = 5;
/** Heights are added up in tenths of nothing: what two sums may differ by. */
const BIT = 0.01;

/** The same numbers each time, from 0 to below `end`. */
function chance(seed: number): (end: number) => number {
  let at = seed;
  return (end) => {
    at = Math.imul(at ^ (at >>> 15), at | 1) + 0x6d2b79f5;
    return ((at ^ (at >>> 14)) >>> 0) % end;
  };
}
const times = <T>(count: number, make: (i: number) => T) => Array.from({ length: count }, (_, i) => make(i));
const region = (name: string, count: number) => ({ name, locations: times(count, (i) => `${name} ${i + 1}`) });
const map = (
  regions: RegionMap['regions'],
  links: Pair[],
  blocked: number[] = [],
  needs: RegionMap['needs'] = [],
): RegionMap => {
  return { regions, links, blocked, needs };
};
/** `1-2`: a way from the second region to the third. */
const ways = (all: string) => all.split(' ').map((way) => way.split('-').map(Number) as Pair);
const key = (region: number, item = 'Key') => ({ region, item });

const BRANCHING = map(
  [
    ['Menu', 0],
    ['Village', 9],
    ['Forest', 14],
    ['Old Mine', 7],
    ['Harbour', 5],
    ['Deep Forest', 11],
    ['Hut', 3],
    ['Mine Shaft', 12],
    ['Crystal Cave', 6],
    ['Lighthouse', 4],
    ['Open Sea', 8],
    ['Sunken Temple', 13],
    ['Temple Vault', 2],
    ['Swamp', 10],
    ['Ruins', 9],
    ['Throne Room', 1],
    ['Smithy', 2],
    ['Market', 6],
    ['Underground Lake', 5],
    ['Lava Tunnels', 8],
    ['Island', 7],
    ['Shrine', 3],
    ['Gem Hall', 4],
  ].map(([name, count]) => region(name as string, count as number)),
  ways(
    '0-1 1-2 1-3 1-4 1-16 1-17 2-5 2-6 5-13 13-14 14-15 3-7 7-8 7-18 18-19 4-9 4-10 10-11 11-12 10-20 20-21 8-22 8-13 18-11 19-15 6-3 9-20 12-15 21-15 5-7 17-4',
  ),
  [11, 12],
  [key(11, 'Diving Helmet'), key(11, 'Gills'), key(12, 'Vault Key')],
);

/** Four tall towers, below them a gate one key opens, behind it nine tall halls, each with a closet. */
const WALLED = map(
  [
    ...[region('Start', 1), ...times(4, (i) => region(`Tower ${i}`, 40)), ...times(4, (i) => region(`Cellar ${i}`, 2))],
    ...[region('Gate', 3), ...times(9, (i) => region(`Hall ${i}`, 30)), ...times(9, (i) => region(`Closet ${i}`, 2))],
  ],
  [
    ...[...times(4, (i): Pair => [0, i + 1]), ...times(4, (i): Pair => [i + 1, i + 5]), [0, 9] as Pair],
    ...[...times(9, (i): Pair => [9, i + 10]), ...times(9, (i): Pair => [i + 10, i + 19]), [10, 12] as Pair],
  ],
  times(19, (i) => i + 9),
  [key(9)],
);

/** With a stair to a tall loft: the stair's line would run on at one height into the gate's into the third hall. */
const LANDING = map(
  [...WALLED.regions, region('Stair', 1), region('Loft', 72), region('Garret', 1)],
  [...(WALLED.links as Pair[]), [4, 28], [28, 29], [29, 30]],
  WALLED.blocked,
  WALLED.needs,
);

const CROWDED = map(
  [
    ...[region('Start', 0), region('Hall', 0), ...times(4, (i) => region(`Tower ${i}`, 40))],
    ...[...times(3, (i) => region(`Vault ${i}`, 2)), region('Cellar', 3)],
  ],
  ways('0-1 1-2 1-3 1-4 1-5 2-6 2-7 2-8 0-9 9-6 9-7 9-8'),
  [9],
);

/** `{kind} {area}: {thing}`: five kinds in two dozen areas, two to six things each. */
const STATION = (() => {
  const below = chance(5);
  const things = (kind: string) =>
    times(24, (area) => times(2 + below(5), (i) => `${kind} Zone${area}: Thing ${i}`)).flat();
  return [...['Chest', 'Vending', 'Totem', 'Lamp', 'Crate'].flatMap(things), ...times(6, (i) => `Lever ${i}`)];
})();

/** A tree by chance with ways besides it, some of it not reached, some of that behind keys. */
function anyMap(seed: number): RegionMap {
  const below = chance(seed);
  const count = 20 + below(50);
  const straight = below(2) === 0;
  const regions = times(count, (i) => region(`Place ${i}`, below([4, 15, 30][below(3)]!)));
  if (below(3) === 0) regions[1 + below(count - 1)]!.locations = STATION;
  const tree = times(count - 1, (i): Pair => [straight && below(2) === 0 ? i : Math.max(0, i - below(12)), i + 1]);
  const more = times(12, (): Pair => [below(count), below(count)]);
  const blocked = times(count - 9, (i) => i + 9).filter(() => below(3) === 0);
  const needs = blocked.flatMap((at) => (below(2) === 0 ? [key(at, `Key ${below(4)}`)] : []));
  return map(regions, [...tree, ...more], blocked, needs);
}

const MAPS: [string, RegionMap][] = [
  ...Object.entries({ BRANCHING, WALLED, LANDING, CROWDED }),
  ...times(60, (seed): [string, RegionMap] => [`map ${seed}`, anyMap(seed + 1)]),
];
const LAYOUTS = MAPS.map(([name, map]) => ({ name, map, ...layoutMap(map) }));

const right = ({ x, width }: Rect) => x + width;
const bottom = ({ y, height }: Rect) => y + height;
const apart = (a: Rect, b: Rect, by = 0) =>
  right(a) + by <= b.x + BIT ||
  right(b) + by <= a.x + BIT ||
  bottom(a) + by <= b.y + BIT ||
  bottom(b) + by <= a.y + BIT;
const isBox = ({ inside }: MapNode) => inside < 0;
const onwardOf = ({ nodes }: MapLayout, i: number) => nodes[i]!.children.filter((child) => isBox(nodes[child]!));
/** A box stands right below the one that leads to it alone, in its column: a run of a wide map's. */
const isBelow = ({ nodes }: Pick<MapLayout, 'nodes'>, from: number, to: number) =>
  nodes[from]!.column === nodes[to]!.column;
const pieces = (points: Point[]) => points.slice(1).map((to, i) => [points[i]!, to] as const);

describe('the generated map', () => {
  // Only a layout changed on purpose changes the digest
  it('is laid out as it was', () => {
    expect(createHash('sha256').update(JSON.stringify(LAYOUTS)).digest('hex').slice(0, 16)).toBe('46bfd70f262e16fa');
  });

  it('has every region and its locations once, in a box or a panel in one', () => {
    for (const { name, map, nodes } of LAYOUTS) {
      map.regions.forEach((region, r) => {
        const groups = nodes.filter(({ kind, inside }) => kind === 'group' && inside === r);
        const drawn = [nodes[r]!, ...groups].flatMap(({ locations }) => locations);
        expect([nodes[r]!.name, drawn.sort()], name).toEqual([region.name, [...region.locations].sort()]);
      });
      const inner = nodes.flatMap((node, i) => node.inner.map((one) => [one, i] as const));
      expect(new Set(inner.map(([one]) => one)).size, name).toBe(inner.length);
      expect(inner.length, name).toBe(nodes.filter((node) => !isBox(node)).length);
      for (const [one, around] of inner) expect(nodes[one]!.inside, name).toBe(around);
    }
  });

  it('puts what leads nowhere into the box before it', () => {
    for (const { name, nodes } of LAYOUTS) {
      const before = new Map(nodes.flatMap(({ children }, i) => children.map((child) => [child, i] as const)));
      const leaf = (i: number) => nodes[i]!.children.length === 0 && nodes[i]!.inner.length === 0;
      nodes.forEach((node, i) => {
        const from = before.get(i);
        const folded = node.kind === 'lock' ? node.children.every(leaf) : leaf(i);
        if (node.kind === 'group') return;
        if (from === undefined || !folded) expect(isBox(node), `${name}: ${node.name}`).toBe(true);
        // Behind a lock panel that is a box of its own: a box too
        else if (!(nodes[from]!.kind === 'lock' && isBox(nodes[from]!))) expect(node.inside, name).toBe(from);
      });
    }
  });

  it('shows every connection: a line of the tree, or a mark, never both', () => {
    for (const { name, map, nodes, lines, connections } of LAYOUTS) {
      /** A lock panel stands for the regions behind it. */
      const ends = (i: number) => (nodes[i]!.kind === 'lock' ? nodes[i]!.children : [i]);
      const pairs = (a: number, b: number) =>
        ends(a).flatMap((from) => ends(b).map((to) => `${Math.min(from, to)}-${Math.max(from, to)}`));
      const tree = new Set(
        nodes.flatMap(({ kind, children }, i) => (kind === 'lock' ? [] : children.flatMap((c) => pairs(i, c)))),
      );
      const listed = connections.map(([a, b]) => pairs(a, b));
      const linked = new Set(map.links.filter(([a, b]) => a !== b).flatMap(([a, b]) => pairs(a!, b!)));
      for (const link of linked)
        expect(tree.has(link) || listed.some((one) => one.includes(link)), `${name}: ${link}`).toBe(true);
      for (const one of listed)
        expect(
          one.some((link) => linked.has(link) && !tree.has(link)),
          name,
        ).toBe(true);
      expect(new Set(connections.map(String)).size, name).toBe(connections.length);
      nodes.forEach((node, i) =>
        expect(node.connections, name).toBe(connections.filter((one) => one.includes(i)).length),
      );
      for (const { branch, from, to, blocked, lock } of lines) {
        const [a, b] = [nodes[from]!, nodes[to]!];
        expect([blocked, lock], name).toEqual([a.blocked || b.blocked, branch && b.kind === 'lock']);
        expect(branch ? a.children.includes(to) : from === to, name).toBe(true);
      }
    }
  });

  it('lays nothing on anything else, all of it on the map', () => {
    for (const { name, nodes, width, height } of LAYOUTS) {
      const boxes = nodes.filter(isBox);
      boxes.forEach((a, i) => {
        for (const b of boxes.slice(i + 1)) expect(apart(a, b, ROW_GAP), `${name}: ${a.name}, ${b.name}`).toBe(true);
      });
      expect(width, name).toBe(Math.max(...boxes.map(right)) + MARGIN);
      expect(height, name).toBeCloseTo(Math.max(...boxes.map(bottom)) + MARGIN);
      for (const node of nodes) {
        const rows = Math.ceil(node.locations.length / dotsPerRow);
        const what = `${name}: ${node.name}`;
        expect(right(node.heading) <= right(node) && bottom(node.heading) <= bottom(node) + BIT, what).toBe(true);
        expect(node.dots.y + rows * dotStep <= bottom(node) + BIT, what).toBe(true);
        node.inner.forEach((one, i) => {
          const panel = nodes[one]!;
          expect(panel.x > node.x && right(panel) < right(node) && bottom(panel) < bottom(node), what).toBe(true);
          expect(panel.y >= Math.max(bottom(node.heading), node.dots.y + rows * dotStep) - BIT, what).toBe(true);
          for (const other of node.inner.slice(i + 1)) expect(apart(panel, nodes[other]!), what).toBe(true);
        });
      }
    }
  });

  it('keeps the order of the tree in its columns', () => {
    for (const layout of LAYOUTS) {
      const { name, nodes } = layout;
      nodes.forEach((a, i) => {
        if (!isBox(a)) return;
        const onward = onwardOf(layout, i);
        for (const child of onward) {
          if (!isBelow(layout, i, child)) expect(nodes[child]!.column, name).toBe(a.column + 1);
          else expect(onward, name).toHaveLength(1);
        }
        nodes.forEach((b, j) => {
          if (!isBox(b) || i === j || a.column !== b.column) return;
          expect(a.x, name).toBe(b.x);
          if (a.y > b.y) return;
          const [own, others] = [onwardOf(layout, i), onwardOf(layout, j)].map((all) =>
            all.flatMap((one) => (nodes[one]!.column === a.column ? [] : [nodes[one]!.y])),
          );
          if (own!.length > 0 && others!.length > 0) expect(Math.max(...own!), name).toBeLessThan(Math.min(...others!));
        });
      });
    }
  });

  it('runs its lines level or upright from box to box, through none', () => {
    for (const { name, nodes, lines } of LAYOUTS) {
      const boxes = nodes.filter(isBox);
      for (const { points, branch, from, to } of lines) {
        const what = `${name}: ${nodes[from]!.name} to ${nodes[to]!.name}`;
        for (const [a, b] of pieces(points)) {
          expect(a.x === b.x || a.y === b.y, what).toBe(true);
          const piece = {
            x: Math.min(a.x, b.x),
            y: Math.min(a.y, b.y),
            width: Math.abs(a.x - b.x),
            height: Math.abs(a.y - b.y),
          };
          for (const box of boxes) expect(apart(piece, box), `${what} through ${box.name}`).toBe(true);
        }
        const [first, last] = [points[0]!, points.at(-1)!];
        if (branch && isBelow({ nodes }, from, to)) {
          expect([first.x, first.y, last.y], what).toEqual([last.x, bottom(nodes[from]!), nodes[to]!.y]);
        } else if (branch) {
          expect(last, what).toEqual({ x: nodes[to]!.x, y: nodes[to]!.y + header / 2 });
          const trunk = lines.filter((one) => !one.branch && one.from === from).flatMap((one) => one.points);
          const down = trunk.filter(({ x }) => x === first.x).map(({ y }) => y);
          expect(Math.min(...down) <= first.y && Math.max(...down) >= first.y, what).toBe(true);
        }
      }
    }
  });

  it('never has two trunks on each other, nor two level lines that look like one', () => {
    let beside = 0;
    for (const { name, nodes, lines } of LAYOUTS) {
      const own = lines.flatMap(({ from, points }) => pieces(points).map(([a, b]) => ({ from, a, b })));
      own.forEach((one, i) => {
        for (const other of own.slice(i + 1)) {
          if (one.from === other.from || nodes[one.from]!.column !== nodes[other.from]!.column) continue;
          const level = (p: typeof one) => p.a.y === p.b.y;
          if (level(one) && level(other)) expect(Math.abs(one.a.y - other.a.y), name).toBeGreaterThanOrEqual(5 - BIT);
          if (level(one) || level(other)) continue;
          const span = (p: typeof one) => [Math.min(p.a.y, p.b.y), Math.max(p.a.y, p.b.y)] as const;
          const [[a, b], [c, d]] = [span(one), span(other)];
          if (a >= d || c >= b) continue;
          beside++;
          expect(one.a.x, name).not.toBe(other.a.x);
        }
      });
    }
    expect(beside).toBeGreaterThan(10);
    // The stair's line leaves above its middle: there the gate's into the third hall runs
    const { nodes, lines } = layoutMap(LANDING);
    const [stair, hall] = [nodes[28]!, nodes[12]!];
    expect(stair.y).toBe(hall.y);
    expect(lines.find(({ branch, from }) => !branch && from === 28)!.points[0]!.y).toBe(stair.y + header / 2 - 5);
  });

  it('puts one lock panel before all that the same items open', () => {
    const { nodes } = layoutMap(
      map(
        ['Start', 'Cave', 'Pit', 'Sky', 'Field', 'Den'].map((name) => region(name, 1)),
        ways('0-1 0-2 0-3 0-4 0-5'),
        [1, 2, 3, 5],
        [
          key(1, 'Hook'),
          key(1, 'Claw'),
          key(1, 'Hook'),
          key(2, 'Wing'),
          key(3, 'Claw'),
          key(3, 'Hook'),
          key(5, 'Wing'),
          key(9),
        ],
      ),
    );
    expect(nodes.slice(6).map(({ opens, children }) => [opens, children])).toEqual([
      [
        ['Hook', 'Claw'],
        [1, 3],
      ],
      [['Wing'], [2, 5]],
    ]);
    expect(nodes[0]).toMatchObject({ children: [4, 6, 7], inner: [4, 6, 7] });
  });

  it('has no second lock panel for the same items, and none without a key or a region that is blocked', () => {
    const regions = ['Start', 'Hall', 'Room', 'Attic'].map((name) => region(name, 1));
    const { nodes } = layoutMap(map(regions, ways('0-1 1-2 1-3'), [1, 2, 3], [key(1), key(2), key(3, 'Torch')]));
    expect(nodes.slice(4).map(({ opens }) => opens)).toEqual([['Key'], ['Torch']]);
    expect([nodes[1]!.children, nodes[1]!.inner, nodes[3]!.inside]).toEqual([[2, 5], [2, 5], 5]);
    // The hall leads on: a column for its lock panel, one for itself
    expect([nodes[0]!, nodes[4]!, nodes[1]!].map(({ column, inside }) => [column, inside])).toEqual([
      [0, -1],
      [1, -1],
      [2, -1],
    ]);
    for (const [blocked, needs] of [
      [[1], []],
      [[], [key(1)]],
    ] as const) {
      expect(layoutMap(map(regions.slice(0, 2), [[0, 1]], [...blocked], [...needs])).nodes).toHaveLength(2);
    }
  });

  it('connects what is reached with the lock panel, not with each region behind it', () => {
    const { nodes, connections } = layoutMap(
      map(
        ['Start', 'Hub', 'Cellar', 'Gate', 'Door'].map((name) => region(name, 1)),
        ways('0-1 0-3 0-4 1-2 1-3 1-4 2-3'),
        [2, 3, 4],
        [key(3), key(4)],
      ),
    );
    expect(connections).toEqual([
      [1, 5],
      [2, 3],
    ]);
    expect(nodes.map(({ connections }) => connections)).toEqual([0, 1, 1, 1, 0, 1]);
    expect(nodes.map(({ inside }) => inside)).toEqual([-1, -1, 1, 5, 5, 0]);
  });

  it('keeps a chain in one row, a box level with the first it leads to, as long as there is room', () => {
    const chain = layoutMap(
      map(
        [1, 1, 1, 1, 1].map((n, i) => region(`R${i}`, n)),
        ways('0-1 1-2 2-3 3-4'),
      ),
    );
    expect(new Set(chain.nodes.filter(isBox).map(({ y }) => y))).toEqual(new Set([MARGIN]));
    let kept = 0;
    for (const layout of LAYOUTS) {
      if (layout.height > COMFORT) continue;
      kept++;
      layout.nodes.forEach((node, i) => {
        const [first] = isBox(node) ? onwardOf(layout, i) : [];
        if (first === undefined || isBelow(layout, i, first)) return;
        expect(layout.nodes[first]!.y, layout.name).toBeCloseTo(node.y);
      });
    }
    expect(kept).toBeGreaterThan(10);
  });

  it('has a long chain stand in few columns, each box below the one that leads to it', () => {
    const long = (count: number) =>
      layoutMap(
        map(
          times(count, (i) => region(`R${i}`, 1)),
          times(count - 1, (i): Pair => [i, i + 1]),
        ),
      );
    const { nodes, lines, width, height } = long(61);
    expect(width).toBeLessThan(1600);
    expect(height).toBeLessThanOrEqual(COMFORT + 2 * MARGIN);
    // Each box but the first has one line into it, from below the box before it or from its right
    const into = lines.filter(({ branch }) => branch);
    expect(into.map(({ to }) => to).sort((a, b) => a - b)).toEqual(times(59, (i) => i + 1));
    const down = into.filter(({ points: [a, b] }) => a!.x === b!.x);
    expect(down.length).toBeGreaterThan(40);
    for (const { from, to, points } of down) {
      expect([from, points[0]!.y, points[1]!.y]).toEqual([to - 1, bottom(nodes[from]!), nodes[to]!.y]);
      expect(nodes[to]!.column).toBe(nodes[from]!.column);
    }
    // One that fits a window keeps its row
    expect(new Set(long(9).nodes.filter(isBox).map(({ y }) => y))).toEqual(new Set([MARGIN]));
  });

  it('has a short branch go up beside a long one', () => {
    // A hall with a stair to eight rooms, and a yard with a shed; each room and the shed with something in it
    const names = [
      ...['Start', 'Hall', 'Yard', 'Stair', ...times(8, (i) => `Room ${i}`)],
      ...['Shed', ...times(8, (i) => `Closet ${i}`), 'Barn'],
    ];
    const rooms = times(8, (i) => `3-${i + 4} ${i + 4}-${i + 13}`).join(' ');
    const { nodes, height } = layoutMap(
      map(
        names.map((name) => region(name, 1)),
        ways(`0-1 0-2 1-3 2-12 12-21 ${rooms}`),
      ),
    );
    const [hall, yard, shed, last] = [1, 2, 12, 11].map((i) => nodes[i]!);
    expect([yard!.y, shed!.y]).toEqual([bottom(hall!) + ROW_GAP, yard!.y]);
    expect(height).toBe(bottom(last!) + MARGIN);
  });

  it('has a branch go up as far as its own far columns allow', () => {
    // As above; the second branch forks, and only its lower fork leads on to where the rooms stand
    const rooms = times(8, (i) => `2-${i + 3} ${i + 3}-${i + 11}`).join(' ');
    const { nodes } = layoutMap(
      map(
        times(27, (i) => region(`R${i}`, 1)),
        ways(`0-1 1-25 25-2 ${rooms} 0-26 26-19 19-20 20-21 19-22 22-23 23-24`),
      ),
    );
    const [last, branch, fork, far] = [10, 19, 22, 23].map((i) => nodes[i]!);
    expect([far!.column, far!.y, fork!.y]).toEqual([last!.column, bottom(last!) + ROW_GAP, far!.y]);
    expect(branch!.y).toBeLessThan(far!.y);
  });

  it('closes up a map taller than a screen', () => {
    const { nodes, height } = layoutMap(WALLED);
    const [halls, gate, lock] = [nodes.slice(10, 19), nodes[9]!, nodes[28]!];
    expect([lock.kind, lock.column, gate.column, halls[0]!.column]).toEqual(['lock', 1, 2, 3]);
    // The lock panel stands below the towers, the gate beside it; the halls fill their column from its top
    expect([lock.y, gate.y]).toEqual([bottom(nodes[4]!) + ROW_GAP, lock.y]);
    expect(halls.map(({ y }) => y)).toEqual(times(9, (i) => MARGIN + i * (halls[0]!.height + ROW_GAP)));
    expect(height).toBe(bottom(halls[8]!) + MARGIN);
    // The gate's trunk goes up and down from its corner
    const own = layoutMap(WALLED).lines.filter(({ branch, from }) => !branch && from === 9);
    expect(own).toHaveLength(2);
    expect(own[1]!.points[0]).toEqual(own[0]!.points[1]);
  });

  it('puts inner panels into more columns where they are tall together', () => {
    const hub = (rooms: number, count: number) =>
      layoutMap(
        map(
          [region('Hub', 0), ...times(rooms, (i) => region(`Room ${i}`, count))],
          times(rooms, (i): Pair => [0, i + 1]),
        ),
      );
    const columns = ({ nodes }: MapLayout) => new Set(nodes.slice(1).map(({ x }) => x)).size;
    expect([columns(hub(3, 2)), columns(hub(12, 15)), columns(hub(40, 15))]).toEqual([1, 2, 3]);
    expect(hub(12, 15).nodes[0]!.width).toBeGreaterThan(1.9 * hub(3, 2).nodes[0]!.width);
  });
});

describe("a big region's groups", () => {
  it('come from the names of its locations', () => {
    const of = (name: string, count: number) => times(count, (i) => `${name}: Thing ${i}`);
    expect(nameGroups([...of('Cave', 6), ...of('Lake', 6), ...of('Peak', 4), 'Lever', 'Torch'])).toEqual({
      rest: ['Lever', 'Torch'],
      groups: [
        ['Cave', of('Cave', 6)],
        ['Lake', of('Lake', 6)],
        ['Peak', of('Peak', 4)],
      ],
    });
    const shared = [...times(8, (i) => `Forest Chest ${i}`), ...times(8, (i) => `Room${i} Lamp`)];
    expect(nameGroups(shared)?.groups.map(([name]) => name)).toEqual(['Forest', 'Lamp']);
    // Too few locations, or one group only
    expect([nameGroups(of('Cave', 15)), nameGroups(of('Cave', 16))]).toEqual([null, null]);
  });

  it('are a dozen at the most: merged by their kind, then the smallest let go', () => {
    const { rest, groups } = nameGroups(STATION)!;
    expect(groups.map(([name]) => name)).toEqual(['Chest', 'Vending', 'Totem', 'Lamp', 'Crate', 'Lever']);
    expect([rest, groups.flatMap(([, names]) => names)]).toEqual([[], STATION]);
    const rooms = times(20, (i) => times(i < 4 ? 3 : 2, (k) => `Room${i}: Thing ${k}`)).flat();
    expect(nameGroups(rooms)!.groups.map(([name]) => name)).toEqual(times(12, (i) => `Room${i}`));
    expect(nameGroups(rooms)!.rest).toEqual(rooms.slice(4 * 3 + 8 * 2));
  });
});
