// A tracker pack's items: their images, texts and places (ported from Kotlin's tests)
import { describe, expect, it } from 'vitest';
import { decodePackMap } from './pack.ts';
import { itemFitScale, type ItemStates, type PackItems } from './items.ts';
import { decodePackLogic } from './views.ts';

const grid = (rows: number[][], rest = {}) => ({ kind: 'GRID', rows, ...rest });
const ITEMS = [
  { code: 'lamp', name: 'Lamp', type: 'toggle', imageWidth: 32, imageHeight: 32 },
  { code: 'arrows', name: 'Arrows', type: 'consumable', max: 30, overlayAlign: 0, overlaySize: 9 },
  { code: 'sword', name: 'Sword', stages: ['Wooden Sword', '', 'Golden Sword'] },
  { code: 'shield', name: 'Shield', stages: ['Small Shield', 'Big Shield'], allowDisabled: false },
  { code: 'boots', name: 'Boots', overlayBackground: '#000', imageWidth: 24, imageHeight: 32 },
  { code: 'fast', name: 'Fast Boots', type: 'toggle_badged', base: 4, imageWidth: 16, imageHeight: 16 },
  { code: 'coin', type: 'consumable' },
];
const sprite = (width: number, height: number, fullWidth: number, fullHeight: number) => {
  return { sheet: 0, x: 0, y: 0, width, height, fullWidth, fullHeight };
};

function itemsOf(all: object, rest: object = {}): PackItems {
  return decodePackMap(JSON.stringify({ pack: 'P', items: { all, items: ITEMS, ...rest } }))!.items!;
}
const ITEMS_ONLY = itemsOf(grid([[0]]));
const states = (of: object): ItemStates => decodePackLogic(JSON.stringify({ status: 'RUNNING', items: of }))!.items!;

/** A lamp's images with `mods`, the pack's `disabled` list being this. */
const layersOf = (icon: string, disabled?: string[]) =>
  itemsOf(grid([[0]]), { disabled }).cell(0, states({ lamp: { icon } }))!.layers;

/** r = 100, g = 200, b = 40, half transparent through a layer's colours. */
function through(matrix: number[] | null): string {
  const own = [100, 200, 40, 128, 1];
  const row = (i: number) => own.reduce((sum, value, k) => sum + value * matrix![i * 5 + k]!, 0);
  return matrix ? [0, 1, 2, 3].map((i) => Math.min(255, Math.floor(row(i) + 1e-4))).join(' ') : 'as it is';
}
const seen = (mods: string, disabled?: string[]) => through(layersOf(`a.png:${mods}`, disabled)[0]!.matrix);

describe("an item's image", () => {
  it('is found however the pack writes its path', () => {
    const key = (path: string) => layersOf(path)[0]?.key;
    expect(['/Images/Sword.PNG', '  .\\images\\Bow.png ', './images/a.png', '//x.png', ''].map(key)).toEqual([
      'images/sword.png',
      'images/bow.png',
      'images/a.png',
      'x.png',
      undefined,
    ]);
  });

  it("goes through PopTracker's filters, left to right, its transparency as it is", () => {
    for (const mod of ['grey', 'gray', 'disable', '@disabled', ',@disable'])
      expect(seen(mod), mod).toBe('111 111 111 128');
    for (const mod of ['greyscale', 'grayscale', 'saturation|0']) expect(seen(mod), mod).toBe('113 113 113 128');
    for (const mod of ['greyscale|bt601', 'greyscale|BT.601']) expect(seen(mod), mod).toBe('167 167 167 128');
    for (const mod of ['saturation', 'saturation|0.5']) expect(seen(mod), mod).toBe('106 156 76 128');
    expect(seen('saturation|0.5|bt601')).toBe('133 183 103 128');
    for (const mod of ['brightness', 'dim', 'brightness|nothing']) expect(seen(mod), mod).toBe('50 100 20 128');
    expect(seen('brightness|2')).toBe('200 255 80 128');
    expect(seen('grey, none, sparkle|3, brightness|0.5')).toBe('55 55 55 128');
    expect(seen('none,sparkle|3')).toBe('as it is');
  });

  it("is off as the pack's list says, which can't name itself", () => {
    expect(seen('@disabled', ['greyscale|bt601', 'brightness|0.5'])).toBe('83 83 83 128');
    expect(seen('@disabled', ['dim', '@disabled', 'dim'])).toBe('25 50 10 128');
    expect(seen('@disabled', [])).toBe('as it is');
  });

  it('has others over it, each with its own filters, and a later one for all', () => {
    const both = layersOf('/Images/Lamp.png:overlay|images/X.png|grey,dim');
    expect(both.map(({ key, overlay }) => [key, overlay])).toEqual([
      ['images/lamp.png', false],
      ['images/x.png', true],
    ]);
    expect(both.map(({ matrix }) => through(matrix))).toEqual(['50 100 20 128', '55 55 55 128']);
    expect(layersOf('a.png:dim,overlay|b.png').map(({ matrix }) => through(matrix))).toEqual([
      '50 100 20 128',
      'as it is',
    ]);
    // Its filters are names alone; `@disabled` is the pack's list
    expect(through(layersOf('a.png:overlay|b.png|brightness|0.9')[1]!.matrix)).toBe('50 100 20 128');
    expect(through(layersOf('a.png:overlay|b.png|@disabled', ['dim'])[1]!.matrix)).toBe('50 100 20 128');
    expect(layersOf('a.png:overlay')).toHaveLength(1);
  });

  it('keeps its shape in its cell, and an overlay its size in it', () => {
    const pack = itemsOf(grid([[0]]), {
      sprites: { 'a.png': sprite(25, 50, 50, 100), 'b.png': sprite(32, 32, 64, 64), 'c.png': sprite(64, 16, 128, 32) },
    });
    const own = pack.cell(6, states({ coin: { icon: 'a.png' } }))!;
    const rect = (w: number, h: number, alignH: number, alignV: number, width = 32) => {
      const {
        x,
        y,
        width: wide,
        height,
      } = pack.imageRect({ ...own, imageWidth: w, imageHeight: h }, width, 32, alignH, alignV);
      return [x, y, wide, height];
    };
    expect([-1, 0, 1].map((align) => rect(16, 32, align, -1)[0])).toEqual([0, 8, 16]);
    expect([-1, 0, 1].map((align) => rect(64, 32, -1, align))).toEqual([
      [0, 0, 32, 16],
      [0, 8, 32, 16],
      [0, 16, 32, 16],
    ]);
    // Without one of the item's, its image's own; nothing known: the whole cell
    expect(rect(0, 0, 0, -1)).toEqual([8, 0, 16, 32]);
    const none = { ...own, layers: [] };
    expect(pack.imageRect(none, 40, 32, 0, 0)).toMatchObject({ x: 0, width: 40, height: 32 });
    const base = { x: 8, y: 0, width: 32, height: 32, shownWidth: 1, shownHeight: 1 };
    expect(pack.overlayRect(base, 'b.png', 'b.png')).toEqual(base);
    // Wider than its base: cut to it
    expect(pack.overlayRect(base, 'b.png', 'c.png')).toEqual({ ...base, height: 16, shownWidth: 0.5 });
    expect(pack.overlayRect(base, 'b.png', 'none.png')).toBeNull();
    expect([pack.sprite('a.png')?.fullWidth, pack.sprite('none.png')]).toEqual([50, null]);
  });
});

describe('an item', () => {
  const cell = (index: number, of: object) => ITEMS_ONLY.cell(index, states(of));

  it('shows nothing until its state is known', () => {
    expect(ITEMS_ONLY.cell(0, null)).toBeNull();
    for (const index of [1, 99, -1]) expect(cell(index, { lamp: { icon: 'a.png' } })).toBeNull();
    expect(cell(0, { lamp: { icon: 'a.png' } })).toMatchObject({
      name: 'Lamp',
      text: '',
      imageWidth: 32,
      imageHeight: 32,
    });
  });

  it('has its count, green at its most, else its badge', () => {
    const text = (index: number, state: object) => {
      const { text, textColour } = cell(index, { [ITEMS[index]!.code]: { icon: 'a.png', ...state } })!;
      return `${text} ${textColour}`;
    };
    expect(text(1, { count: 30 })).toBe('30 #1fff1f');
    expect(text(1, { count: 12 })).toBe('12 #dcdcdc');
    expect(text(1, { count: 30, badgeColor: '#f00' })).toBe('30 #ff0000');
    expect(text(1, { count: 30, badgeColor: 'yellow' })).toBe('30 #1fff1f');
    expect(text(6, { count: -2, badge: 'Max' })).toBe('-2 #dcdcdc');
    expect(text(6, { badge: 'Max', badgeColor: ' #ffff00 ' })).toBe('Max #ffff00');
    expect(text(6, { badge: 'Max', badgeColor: '#8f00' })).toBe('Max rgba(255, 0, 0, 0.533)');
    expect(text(6, { badge: 'Max', badgeColor: '#80123456' })).toBe('Max rgba(18, 52, 86, 0.502)');
    for (const badgeColor of ['#12345', '#ggg', '']) expect(text(6, { badge: 'Max', badgeColor })).toBe('Max #dcdcdc');
    expect(cell(1, { arrows: {} })).toMatchObject({ textAlign: 0, textSize: 9, textBackground: null });
  });

  it('is named by its stage, from off or from its first on', () => {
    const name = (index: number, stage: number) => cell(index, { [ITEMS[index]!.code]: { stage } })!.name;
    expect([0, 1, 2, 3, 9].map((stage) => name(2, stage))).toEqual([
      'Wooden Sword',
      'Wooden Sword',
      'Sword',
      'Golden Sword',
      'Sword',
    ]);
    expect([0, 1, 2].map((stage) => name(3, stage))).toEqual(['Small Shield', 'Big Shield', 'Shield']);
    expect(name(6, 0)).toBe('coin');
  });

  it('that badges another is drawn over it while it is active', () => {
    const boots = { icon: 'boots.png', count: 3 };
    const on = cell(5, { boots, fast: { icon: 'Fast.png:@disabled,dim', active: true, count: 7 } })!;
    expect(on.layers.map(({ key, overlay }) => [key, overlay])).toEqual([
      ['boots.png', false],
      ['fast.png', true],
    ]);
    expect(through(on.layers[1]!.matrix)).toBe('50 100 20 128');
    expect(on).toMatchObject({
      text: '3',
      textBackground: '#000000',
      name: 'Fast Boots',
      imageWidth: 24,
      imageHeight: 32,
    });
    expect(cell(5, { boots, fast: { icon: 'fast.png' } })!.layers).toHaveLength(1);
    expect(cell(5, { fast: { icon: 'fast.png', active: true } })!.layers).toEqual([]);
    expect(cell(5, { boots })).toBeNull();
  });

  it('has a note: its name, and how many where it counts', () => {
    const t = { dialogs: { itemCount: (count: number, max: number) => `${count} of ${max}` } } as never;
    const note = (index: number, of: object) => ITEMS_ONLY.note(index, states(of), t);
    expect(note(1, { arrows: {} })).toEqual({ name: 'Arrows', count: '0 of 30' });
    expect(note(0, { lamp: {} })).toEqual({ name: 'Lamp', count: null });
    expect(note(5, { boots: { count: 2 }, fast: {} })).toEqual({ name: 'Fast Boots', count: '2 of -1' });
    expect(ITEMS_ONLY.note(0, null, t)).toEqual({ name: 'Lamp', count: null });
    expect([ITEMS_ONLY.note(6, null, t), ITEMS_ONLY.note(99, null, t)]).toEqual([null, null]);
  });
});

describe('the layout', () => {
  const node = (all: object) => itemsOf(all).root(false);
  const size = (all: object) => [node(all).width, node(all).height];
  const places = (all: object, tab = 0) =>
    node(all)
      .children(tab)
      .map(({ x, y }) => [x, y]);

  it('has grids of cells, a short row in their middle', () => {
    const of = (align: number) => grid([[0, -1, 2], [3]], { gapX: -2, gapY: 1, margin: [5, 5, 5, 5], align });
    expect(size(of(0))).toEqual([94, 78]);
    expect(node(of(0)).cells.map(({ item, x, y }) => [item, x, y])).toEqual([
      [0, 3, 6],
      [2, 59, 6],
      [3, 31, 40],
    ]);
    expect([node(of(-1)).cells[2]!.x, node(of(1)).cells[2]!.x]).toEqual([3, 59]);
    expect([size(grid([[0]])), size(grid([]))]).toEqual([
      [42, 42],
      [0, 0],
    ]);
    // One number for every side, two across and down
    expect([size(grid([[0]], { margin: [3] })), size(grid([[0]], { margin: [1, 3] }))]).toEqual([
      [48, 48],
      [44, 48],
    ]);
  });

  it('has rows, columns, groups and tabs', () => {
    const item = { kind: 'ITEM', item: 1, width: 16, height: 24 };
    const hello = { kind: 'TEXT', title: 'Hello' };
    const row = { kind: 'ROW', children: [item, hello] };
    expect([size(item), size(hello), size(row)]).toEqual([
      [16, 24],
      [35, 16],
      [51, 24],
    ]);
    expect(places(row)).toEqual([
      [0, 0],
      [16, 0],
    ]);
    expect([node(item).cells.length, node({ ...item, item: -1 }).cells.length]).toEqual([1, 0]);
    const column = { kind: 'COLUMN', children: [grid([[0]]), { kind: 'TEXT', title: 'Hi' }], margin: [5, 5, 5, 5] };
    expect([size(column), ...places(column)]).toEqual([
      [52, 68],
      [5, 5],
      [5, 47],
    ]);
    expect(node(column)).toMatchObject({ boxX: 5, boxY: 5, boxWidth: 42, boxHeight: 58 });
    const group = { kind: 'GROUP', title: 'Items', children: [grid([[0]]), grid([[1]])] };
    expect([size(group), ...places(group)]).toEqual([
      [50, 120],
      [4, 28],
      [4, 74],
    ]);
    expect(size({ ...group, title: 'Very long title' })[0]).toBe(113);
    const tab = (title: string | null, ...rows: number[][]) => ({ kind: 'COLUMN', title, children: [grid(rows)] });
    const tabs = { kind: 'TABS', children: [tab('A', [0]), tab(' ', [1, 2, 3], [4, 5, 6])] };
    expect([size(tabs), places(tabs), node(tabs).tabs]).toEqual([[126, 112], [[0, 28]], ['A', '2']]);
    expect([-1, 0, 1, 5].map((at) => node(tabs).children(at)[0]!.node.width)).toEqual([42, 42, 126, 126]);
    expect([size({ kind: 'TABS' }), places({ kind: 'TABS' })]).toEqual([[0, 28], []]);
  });

  it('goes beside a wide map where it is large enough there, else below', () => {
    const small = grid([[0, 1, 2, 3]]);
    const both = itemsOf(grid([Array.from({ length: 30 }, () => 0)]), { compact: small });
    expect([both.hasCompact, both.hasAll, both.root(true).width, both.root(false).width]).toEqual([
      true,
      true,
      168,
      1260,
    ]);
    expect(itemsOf(small).root(true).width).toBe(168);
    expect(both.columnWidth(true, 1600)).toBe(260);
    expect(both.columnWidth(false, 1600)).toBe(640);
    expect([both.besideMap(true, 1600, 900), both.besideMap(false, 1600, 900), both.besideMap(true, 800, 900)]).toEqual(
      [true, false, false],
    );
    expect([
      itemFitScale(200, 100, 2),
      itemFitScale(50, 400, 2),
      itemFitScale(0, 100, 2),
      itemFitScale(100, 0, 0.5),
    ]).toEqual([0.5, 2, 1, 0.5]);
    expect(decodePackMap('{"pack": "P", "items": {"items": []}}')!.items).toBeNull();
  });
});
