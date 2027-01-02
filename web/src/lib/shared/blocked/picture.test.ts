// The Blocked check's picture: nothing on anything else, its lines beside everything; what is kept and shown
import { createHash } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import { FrameView } from '../maps/frame.ts';
import type { Point, Rect } from '../maps/layout.ts';
import { texts } from '../texts/index.ts';
import type { BlockedAnswer } from './blocked.ts';
import { type Layout, layoutOf, MEASURES } from './layout.ts';
import type { BlockedPicture } from './picture.ts';
import {
  allOf,
  any,
  answer,
  CHAIN,
  check,
  itemAnswer,
  KEY,
  large,
  MERGE,
  need,
  reach,
  SHARED,
  VAULT,
  wide,
} from './samples.ts';
import { arrowPath, linePath, radiiOf } from './view.ts';

const t = texts('en');
const BIT = 0.01;

const LARGE = answer(large([1, 3, 8, 16, 30, ...Array.from({ length: 20 }, () => 45)], 24019));
const ANSWERS: [string, BlockedAnswer][] = [
  ...Object.entries({ CHAIN, VAULT, SHARED, MERGE, WIDE: wide(40) }).map(([name, of]): [string, BlockedAnswer] => [
    name,
    answer(of),
  ]),
  ['KEY', itemAnswer(KEY)],
  ['LARGE', LARGE],
  ...Array.from({ length: 40 }, (_, seed): [string, BlockedAnswer] => [
    `chance ${seed}`,
    answer(large([1, 2, 4, 3 + (seed % 9), 5, 3], seed + 1)),
  ]),
];
const LAYOUTS = ANSWERS.flatMap(([name, { asked }]) =>
  [false, true].map((all) => ({ name: `${name}, ${all ? 'every way' : 'short'}`, ...layoutOf(asked, all, 1000) })),
);

const right = ({ x, width }: Rect) => x + width;
const bottom = ({ y, height }: Rect) => y + height;
const over = (a: Rect, b: Rect) =>
  a.x < right(b) - BIT && b.x < right(a) - BIT && a.y < bottom(b) - BIT && b.y < bottom(a) - BIT;
const near = (a: number, b: number) => Math.abs(a - b) < BIT;
const pieces = (points: Point[]) => points.slice(1).map((to, i) => [points[i]!, to] as const);
const around = (a: Point, b: Point): Rect => {
  return { x: Math.min(a.x, b.x), y: Math.min(a.y, b.y), width: Math.abs(a.x - b.x), height: Math.abs(a.y - b.y) };
};
/** `all` by their left edges: what stands in one column. */
const columnsOf = (all: Rect[]) => [...Map.groupBy(all, ({ x }) => x).values()];
const checksOf = ({ boxes }: Layout) => boxes.map(({ step }) => step.location);

describe('the picture', () => {
  // Only a layout changed on purpose changes the digest
  it('is laid out as it was', () => {
    expect(createHash('sha256').update(JSON.stringify(LAYOUTS)).digest('hex').slice(0, 16)).toBe('92cee422b15ff53f');
  });

  it('stands in columns, what a check waits for after it', () => {
    const { boxes, items, boxAt, itemAt } = LAYOUTS[0]!;
    expect(boxes.map(({ column }) => column)).toEqual([0, 1, 2]);
    expect(items.map(({ column }) => column)).toEqual([1, 2]);
    // A chain is one straight row, left to right
    expect(new Set([...boxAt, ...itemAt].map(({ middle }) => middle)).size).toBe(1);
    const row = [boxAt[0]!, itemAt[0]!, boxAt[1]!, itemAt[1]!, boxAt[2]!];
    row.slice(1).forEach((one, i) => expect(one.x).toBeGreaterThan(right(row[i]!)));
    for (const { name, boxes, items } of LAYOUTS) {
      for (const { from, to, column } of items) {
        if (from >= 0) expect(column, name).toBe(boxes[from]!.column + 1);
        for (const box of to) expect(boxes[box]!.column, name).toBeGreaterThanOrEqual(column);
      }
      for (const { parent, parents, column } of boxes.slice(items[0]!.from < 0 ? 0 : 1)) {
        expect([items[parent]!.column, parents.includes(parent)], name).toEqual([column, true]);
      }
    }
  });

  it('has nothing on anything else, all of it inside', () => {
    for (const { name, boxAt, itemAt, panels, width, height } of LAYOUTS) {
      for (const [all, gap] of [
        [boxAt, 6],
        [panels, 14],
        [itemAt, 8],
      ] as const) {
        for (const column of columnsOf(all)) {
          const down = [...column].sort((a, b) => a.y - b.y);
          down.slice(1).forEach((one, i) => expect(one.y - bottom(down[i]!), name).toBeGreaterThanOrEqual(gap - BIT));
        }
      }
      const columns = [...columnsOf(panels), ...columnsOf(itemAt)].map(
        (all) => [all[0]!.x, Math.max(...all.map(right))] as const,
      );
      columns.sort((a, b) => a[0] - b[0]);
      columns.slice(1).forEach(([left], i) => expect(left, name).toBeGreaterThan(columns[i]![1]));
      for (const one of [...boxAt, ...itemAt, ...panels]) {
        expect(one.x >= 0 && one.y >= 0 && right(one) <= width && bottom(one) <= height, name).toBe(true);
      }
    }
  });

  it("has a slot's checks that stand below each other in one panel", () => {
    for (const { name, boxes, boxAt, panels } of LAYOUTS) {
      expect(
        panels.flatMap(({ boxes }) => boxes).sort((a, b) => a - b),
        name,
      ).toEqual(boxes.map((_, i) => i));
      for (const panel of panels) {
        const own = panel.boxes.map((b) => boxAt[b]!);
        expect(new Set(panel.boxes.map((b) => `${boxes[b]!.step.slot} ${boxes[b]!.column}`)).size, name).toBe(1);
        expect(own[0]!.y - panel.y, name).toBeCloseTo(MEASURES.panelHeader + 6);
        expect(bottom(panel) - bottom(own.at(-1)!), name).toBeCloseTo(6);
        own.slice(1).forEach((box, i) => expect(box.y - bottom(own[i]!), name).toBeCloseTo(6));
      }
    }
    // An item's copies at one slot together: Bob's mill and barn, then Fay's cave
    const every = LAYOUTS.find(({ name }) => name === 'VAULT, every way')!;
    const iron = every.items.find(({ need }) => need.item === 'Iron Key')!;
    expect(iron.to.map((b) => every.boxes[b]!.step.location)).toEqual(['Mill', 'Barn', 'Cave']);
  });

  it('has a check at the middle of what it waits for', () => {
    for (const { name, boxes, items, boxAt, itemAt } of LAYOUTS) {
      const centred = (middle: number, all: { middle: number }[]) => {
        if (all.length > 0) expect(near(middle, (all[0]!.middle + all.at(-1)!.middle) / 2), name).toBe(true);
      };
      boxes.forEach((box, b) =>
        centred(
          boxAt[b]!.middle,
          box.items.map((i) => itemAt[i]!),
        ),
      );
      items.forEach((item, i) =>
        centred(
          itemAt[i]!.middle,
          item.under.map((b) => boxAt[b]!),
        ),
      );
    }
  });

  it('runs its lines level and upright from edge to edge, never back', () => {
    for (const { name, boxes, items, boxAt, itemAt, lines } of LAYOUTS) {
      const wanted = boxes.flatMap(({ items: own }, b) => own.map((i) => `${b} ${i} true`));
      const found = items.flatMap(({ to }, i) => to.map((b) => `${b} ${i} false`));
      expect(lines.map(({ box, item, toItem }) => `${box} ${item} ${toItem}`).sort(), name).toEqual(
        [...wanted, ...found].sort(),
      );
      for (const { box, item, toItem, points } of lines) {
        const [from, to] = toItem ? [boxAt[box]!, itemAt[item]!] : [itemAt[item]!, boxAt[box]!];
        expect([points[0], points.at(-1)], name).toEqual([
          { x: right(from), y: from.middle },
          { x: to.x, y: to.middle },
        ]);
        const levels = pieces(points).map(([a, b]) => {
          expect(near(a.x, b.x) !== near(a.y, b.y) && b.x >= a.x, name).toBe(true);
          return near(a.y, b.y);
        });
        // Level and upright in turn, level at both ends
        expect(levels, name).toEqual(levels.map((_, i) => i % 2 === 0));
        expect(levels.length % 2, name).toBe(1);
      }
    }
  });

  it('runs no line through a box, a panel or an item', () => {
    for (const { name, itemAt, panels, lines } of LAYOUTS) {
      const columns = columnsOf([...itemAt, ...panels]).map((all) => ({
        all,
        x: all[0]!.x,
        end: Math.max(...all.map(right)),
      }));
      for (const { box, toItem, points } of lines) {
        const own = panels.find(({ boxes }) => boxes.includes(box));
        const all = pieces(points);
        all.forEach(([a, b], k) => {
          const piece = around(a, b);
          // Out of its own panel, or into it
          const ends = k === (toItem ? 0 : all.length - 1);
          for (const column of columns) {
            if (column.x >= right(piece) || column.end <= piece.x) continue;
            for (const one of column.all) if (one !== own || !ends) expect(over(piece, one), name).toBe(false);
          }
        });
      }
    }
  });

  it('has two lines on each other only where they start or end together', () => {
    for (const { name, lines } of LAYOUTS) {
      const own = lines.flatMap(({ box, item, toItem, points }) => {
        const [from, to] = toItem ? [`b${box}`, `i${item}`] : [`i${item}`, `b${box}`];
        return pieces(points).map(([a, b]) => {
          const level = near(a.y, b.y);
          const [start, end, at] = level ? [a.x, b.x, a.y] : [Math.min(a.y, b.y), Math.max(a.y, b.y), a.x];
          return { from, to, level, start, end, at };
        });
      });
      own.sort((a, b) => Number(a.level) - Number(b.level) || a.at - b.at);
      own.forEach((a, i) => {
        for (let k = i + 1; own[k]?.level === a.level && own[k]!.at - a.at < BIT; k++) {
          const b = own[k]!;
          if (Math.min(a.end, b.end) - Math.max(a.start, b.start) <= BIT) continue;
          expect(a.from === b.from || a.to === b.to, name).toBe(true);
        }
      });
      // One arrow into a box: its lines bend into it at one point
      const into = Map.groupBy(
        lines.filter(({ toItem, points }) => !toItem && points.length > 2),
        ({ box }) => box,
      );
      for (const all of into.values()) {
        expect(new Set(all.map(({ points }) => `${points.at(-2)!.x} ${points.at(-2)!.y}`)).size, name).toBe(1);
      }
    }
  });

  it('draws a check once, after the farthest of what waits for it', () => {
    const shared = LAYOUTS.find(({ name }) => name === 'SHARED, every way')!;
    expect(checksOf(shared)).toEqual(['Door', 'Tower', 'Crank', 'Well']);
    const { column, parent, parents } = shared.boxes[2]!;
    const names = (all: number[]) => all.map((i) => shared.items[i]!.need.item).sort();
    expect([column, names([parent]), names(parents)]).toEqual([2, ['Rope'], ['Lamp', 'Rope']]);
    const forty = LAYOUTS.find(({ name }) => name === 'WIDE, every way')!;
    expect([forty.boxes.length, forty.items.length, forty.lines.length]).toEqual([41, 80, 160]);
    // Three lines meet on their way to one chest
    const merge = LAYOUTS.find(({ name }) => name === 'MERGE, every way')!;
    const chest = checksOf(merge).indexOf('Chest');
    const lines = merge.lines.filter(({ box, toItem }) => box === chest && !toItem);
    expect([lines.length, new Set(lines.map(({ points }) => JSON.stringify(points.slice(-2)))).size]).toEqual([3, 1]);
  });

  it('leaves out whole branches where it is too large, never an item without its check', () => {
    const { asked } = answer(wide(40));
    const cut = layoutOf(asked, true, 10);
    expect([cut.cut, cut.boxes.length, cut.items.every(({ to }) => to.length > 0)]).toEqual([true, 10, true]);
    const gems = Array.from({ length: 200 }, (_, i) => need(`Gem ${i}`, [reach(`Bob: Place ${i}`)]));
    const every = answer(allOf('Alice: Door', gems));
    expect(every.picture(t, true, false).cut).toBe(true);
    expect(every.picture(t, true, false).items.map(({ name }) => name.text)).toEqual(
      gems.slice(0, 149).map(({ item }) => item),
    );
    expect(every.picture(t, true, true).cut).toBe(false);
  });

  it('is laid out soon however large, the same each time', () => {
    const before = performance.now();
    const again = layoutOf(LARGE.asked, true, 1000);
    expect(performance.now() - before).toBeLessThan(3000);
    expect(again.boxes.length).toBeGreaterThan(900);
    const same = LAYOUTS.find(({ name }) => name === 'LARGE, every way')!;
    expect([again.boxAt, again.lines]).toEqual([same.boxAt, same.lines]);
  });
});

describe('what the picture shows', () => {
  const { sessionAdmin: s } = t;
  const vault = answer(VAULT).picture(t, true, false);
  const boxOf = (picture: BlockedPicture, name: string) =>
    picture.boxes.findIndex(({ lines }) => lines[0]!.text === name);
  const itemOf = (picture: BlockedPicture, name: string) => picture.items.findIndex((item) => item.name.text === name);
  /** What a click on it keeps. */
  const keyOf = (picture: BlockedPicture, name: string) => {
    const { x, y } = picture.boxes[boxOf(picture, name)] ?? picture.items[itemOf(picture, name)]!;
    return picture.clickPins([], x + 2, y + 2, false)[0]!;
  };

  it('has why a check waits, and a count of what is left out', () => {
    const texts = (picture: BlockedPicture) =>
      picture.boxes.map(({ lines, chip }) => [...lines.slice(2), chip].map((one) => one?.text));
    const [door, mine] = texts(
      answer(
        allOf(
          'Alice: Door',
          [need('Torch', [any('Bob: Mine', [need('Shovel', [reach('Dave')]), need('Axe', [reach('Erin')])])])],
          {
            ...{ enough: false, more: 2 },
          },
        ),
      ).picture(t, false, false),
    );
    expect([door, mine]).toEqual([[s.blockedBoxMoreBesides, s.blockedMore(2)], [s.blockedOtherItems(1)]]);
    const why = (rest: object, state = 'BLOCKED') =>
      answer(check('Alice: Door', state, { ...rest })).picture(t, false, false).boxes[0]!.lines[2]?.text;
    expect([
      why({ by: 'NEVER' }),
      why({ by: 'UNCLEAR' }),
      why({ note: 'TIME' }, 'UNKNOWN'),
      why({}, 'UNKNOWN'),
    ]).toEqual([s.blockedBoxNever, s.blockedBoxUnclear, s.blockedBoxNote('TIME'), undefined]);
    expect(vault.boxes[boxOf(vault, 'Cave')]).toMatchObject({ dashed: true, reach: false });
    expect(vault.boxes[boxOf(vault, 'Shed')]).toMatchObject({ dashed: false, reach: true });
    expect(vault.items[itemOf(vault, 'Iron Key')]!.chip?.text).toBe(s.blockedMorePlaces(1));
    expect(vault.items.flatMap(({ name, owner }) => (owner ? [name.text + owner.text] : []))).toEqual([
      'Feather · Bob',
    ]);
    expect(vault.words.map(({ box, text }) => [vault.boxes[box]!.lines[0]!.text, text.text])).toEqual([
      ['Vault', s.blockedOneOf],
      ['Tower', s.blockedAllOf],
    ]);
  });

  it('starts with the item asked about, its copies still to come on it', () => {
    const every = itemAnswer(KEY).picture(t, true, false);
    expect(every.items[0]).toMatchObject({ start: true, copies: '3', chip: null });
    const short = itemAnswer(KEY).picture(t, false, false);
    expect([short.boxes[0]!.lines[0]!.text, short.items[0]!.chip?.text]).toEqual(['Crypt', s.blockedMorePlaces(2)]);
    const found = itemAnswer(need('Lamp', []), 2).picture(t, true, false);
    expect([found.boxes.length, found.items.length]).toEqual([0, 1]);
  });

  it('shows the way of what is hovered or kept: back to the start, and all it leads to', () => {
    const wayOf = (pins: string[], name: string | null) => {
      const box = name === null ? -1 : boxOf(vault, name);
      const index = box < 0 && name !== null ? itemOf(vault, name) : box;
      const way = vault.way(pins, name === null ? null : { item: box < 0, index });
      const boxes = way.boxes.map((b) => vault.boxes[b]!.lines[0]!.text);
      return [boxes.sort(), way.items.map((i) => vault.items[i]!.name.text).sort(), way.lines.size, way.any];
    };
    expect(wayOf([], 'Market')).toEqual([['Cellar', 'Market', 'Vault'], ['Bronze Key', 'Lantern'], 4, true]);
    const silver = [['Cliff', 'Nest', 'Tower', 'Vault'], ['Boots', 'Feather', 'Silver Key'], 6, true];
    expect(wayOf([], 'Silver Key')).toEqual(silver);
    expect(wayOf([keyOf(vault, 'Silver Key')], null)).toEqual(silver);
    expect(wayOf([], null)).toEqual([[], [], 0, false]);
    expect(wayOf([], 'Vault').slice(2)).toEqual([15, true]);
    const { quiet, shown, quietHeads, shownHeads } = vault.paths(vault.way([], { item: false, index: 0 }));
    expect([quiet, quietHeads, shown !== '', shownHeads !== '']).toEqual(['', '', true, true]);
    expect(vault.paths(null)).toMatchObject({ shown: '', shownHeads: '', quiet: shown });
  });

  it('has its lines to shared checks faint where they are many, but on the way shown', () => {
    const many = LARGE.picture(t, true, true);
    const { far, quiet } = many.paths(null);
    expect([far !== '', quiet !== '']).toEqual([true, true]);
    expect(many.paths(many.way([], { item: false, index: 0 })).far).toBe('');
    expect(vault.paths(null).far).toBe('');
  });

  it('keeps what is clicked, by the same keys in both forms', () => {
    const { x, y } = vault.boxes[1]!;
    const key = keyOf(vault, 'Shed');
    expect(vault.at(x + 2, y + 2)).toEqual({ item: false, index: 1 });
    expect(vault.at(0, 0)).toBeNull();
    expect(vault.clickPins(['a', key], x + 2, y + 2, true)).toEqual(['a']);
    expect([vault.clickPins(['a'], 0, 0, true), vault.clickPins(['a'], 0, 0, false)]).toEqual([['a'], []]);
    for (const [name, of] of ANSWERS.slice(0, 6)) {
      const [short, every] = [false, true].map((all) => of.picture(t, all, true));
      const names = (picture: BlockedPicture) => [
        ...picture.boxes.map(({ lines }) => lines[0]!.text),
        ...picture.items.map((i) => i.name.text),
      ];
      const keys = names(every!).map((one) => keyOf(every!, one));
      expect(new Set(keys).size, name).toBe(keys.length);
      for (const one of names(short!)) expect(keyOf(short!, one), `${name}: ${one}`).toBe(keyOf(every!, one));
    }
  });

  it('releases the kept checks with a name that are open, each once', () => {
    const kept = (picture: BlockedPicture, ...names: string[]) =>
      picture.toRelease(names.map((name) => keyOf(picture, name)));
    expect(kept(vault, 'Market', 'Vault', 'Shed', 'Silver Key')).toEqual([
      { slot: 1, slotName: 'Alice', check: 'Vault' },
      { slot: 2, slotName: 'Bob', check: 'Shed' },
      { slot: 4, slotName: 'Dave', check: 'Market' },
    ]);
    expect(vault.toRelease([])).toEqual([]);
    // Without numbers a check has a box on each way to it
    const crank = () => [reach('Carol: Crank')];
    const twice = answer(
      allOf('Alice: Gate', [
        need('Red', crank()),
        need('Blue', [check('Bob: Shed', 'CHECKED'), check('Dave', 'UNKNOWN')]),
        need('Green', crank()),
      ]),
    );
    const picture = twice.picture(t, true, false);
    const keys = picture.boxes.map(({ x, y }) => picture.clickPins([], x + 2, y + 2, false)[0]!);
    expect(keys).toHaveLength(5);
    expect(picture.toRelease(keys).map(({ check }) => check)).toEqual(['Gate', 'Crank']);
  });

  it('is shown first at 70 percent at least, whole where it fits', () => {
    const picture = answer(CHAIN).picture(t, false, false);
    const { width, height } = picture;
    expect(picture.start(2000, null)).toEqual({ view: { scale: 1, x: 0, y: 0 }, height: Math.max(120, height) });
    expect(picture.start(2000, 1000).view).toMatchObject({ x: (2000 - width) / 2, y: (1000 - height) / 2 });
    expect(picture.start(width / 4, null).view).toMatchObject({ scale: 0.7, x: 0 });
    const { view } = picture.start(2000, null);
    const zoomed = picture.zoomed(view, 2, 0, 0, 100, 100, false);
    expect(zoomed).toMatchObject({ scale: 2, x: 0 });
    expect(picture.keep(new FrameView(2, -10_000, 0), 100, 100, false).x).toBe(100 - 2 * width);
    expect([picture.fit(10_000, 10_000), picture.fit(width / 2, 10_000)]).toEqual([1, 0.5]);
  });

  it('rounds its lines at their corners, up to their arrows', () => {
    const points = [
      [0, 0],
      [20, 0],
      [20, 30],
      [50, 30],
    ].map(([x, y]) => ({ x: x!, y: y! }));
    const line = (points: Point[]) => ({ box: 0, item: 0, toItem: true, points });
    expect(radiiOf([line(points)])).toEqual([[0, 5, 5, 0]]);
    expect(linePath(points, [0, 5, 5, 0])).toBe('M0 0L15 0Q20 0 20 5L20 25Q20 30 25 30L47 30');
    expect(linePath(points.slice(0, 1), [0])).toBe('');
    expect(arrowPath({ x: 10, y: 5 })).toBe('M10 5L4 1.5L4 8.5Z');
    // Lines that turn together turn alike: here the one below has only room for 2
    const low = [points[0]!, points[1]!, { x: 20, y: 4 }, { x: 50, y: 4 }];
    const [wide, narrow] = [
      [0, 2, 5, 0],
      [0, 2, 2, 0],
    ];
    expect(radiiOf([line(points), line(low)])).toEqual([wide, narrow]);
    expect(radiiOf([line(low), line(points)])).toEqual([narrow, wide]);
  });
});
