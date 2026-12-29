// While shared moves to TypeScript: a slot's maps and its pack's items against the Kotlin library's own, called with
// the same. Goes with the Kotlin modules.
import { describe, expect, it } from 'vitest';
import { PACK_LOGIC_STATUSES, THEMES } from './codes.ts';
import {
  call,
  compared,
  each,
  fixture,
  NONE,
  NOW,
  ours,
  read,
  same,
  say,
  spoilt,
  TEXTS,
  theirs,
  Two,
} from './kotlin-compare.ts';
import { type Json, type Random, random } from './kotlin-random.ts';

const json = (name: string) => JSON.parse(fixture(name)) as Json;
const RUNS = Array.from({ length: 150 }, (_, i) => i);
const VIEWS = ['GENERATED', 'MIXED', 'PACK_LOGIC'];
const FILTERS = ['ALL', 'OPEN', 'AVAILABLE'];
const STATUSES = [...PACK_LOGIC_STATUSES, null];
const ONOFF = [true, false];

type Shown = Record<string, unknown>;
const list = (of: Two, name: string) => (of.theirs as Record<string, unknown[]>)[name]!;
/** A part of both sides, for calling its methods. */
const part = (of: Two, name: string, i?: number) => {
  const [a, b] = [of.theirs, of.ours].map((side) => {
    const value = (side as Shown)[name];
    return i === undefined ? value : (value as unknown[])[i];
  });
  return new Two(a, b);
};

/** Names of checks as games have them: with a place before a separator, numbered, alike in their first or last word. */
function checkNames(r: Random, most: number): string[] {
  const places = ['Forest', 'Deep Forest', 'Temple', 'Water_Temple', 'Shop'];
  const things = ['Chest', 'Grub', 'Boss', 'Item', 'Key'];
  const names = r.many(most, (i) =>
    r.one(
      `${r.one(...places)}: ${r.one(...things)} ${i}`,
      `${r.one(...places)} - ${r.one(...things)} ${i}`,
      `${r.one(...places)}-${i}`,
      `${r.one(...places)} ${i} ${r.one(...things)}`,
      `${r.one(...things)}${i}`,
      `Area${i % 20}: ${i}`,
    ),
  );
  return [...new Set(names)];
}

function detailOf(r: Random): { checks: string[]; json: Json } {
  const checks = checkNames(r, r.one(5, 40, 300));
  const some = (chance: number) => checks.filter(() => r.yes(chance));
  const missing = some(r.one(0, 0.5, 0.9, 1));
  const available = missing.filter(() => r.yes(0.3));
  let left = checks;
  const regions = r.many(r.one(0, 3, 12, 40), (i) => {
    const locations = left.slice(0, r.one(0, 0, 2, 13, 30, 80));
    left = left.slice(locations.length);
    return { name: r.one(`Region ${i}`, `A region with a long name ${i}`), locations };
  });
  const region = () => r.below(regions.length + (r.yes(0.05) ? 2 : 0));
  const tree = regions.slice(1).flatMap((_, i) => (r.yes(0.9) ? [[r.yes() ? i : r.below(i + 1), i + 1]] : []));
  const links = [...tree, ...r.many(regions.length, () => [region(), region()])];
  const blocked = regions.flatMap((_, i) => (r.yes(0.4) && i > 0 ? [i] : []));
  const needs = blocked.flatMap((i) =>
    r.many(3, () => ({ region: i, item: r.one('Lantern', 'Key', 'Crystal Heart', 'An item with quite a long name') })),
  );
  const sentItems = some(0.5).map((location) => ({
    item: r.one('Sword', 'Key'),
    to: r.one('Alice', 'bob'),
    location,
    flags: r.below(8),
  }));
  return {
    checks,
    json: {
      ...json('player-1'),
      missing,
      availableLocations: available,
      packAvailableLocations: r.one(
        null,
        undefined,
        [],
        missing.filter(() => r.yes(0.4)),
      ),
      sentItems,
      map: r.yes(0.9) ? { regions, links, blocked, needs } : r.one(null, undefined),
    },
  };
}

const ICONS = ['a.png', 'images/B.png', './c.png', '/images\\d.png', 'missing.png', ''];
const MODS = [
  '@disabled',
  '@disable',
  'grey',
  'greyscale',
  'grayscale|BT601',
  'grayscale|bt.601',
  'saturation|0.3',
  'saturation|x|bt601',
  'saturation',
  'brightness|1.5',
  'brightness',
  'dim',
  'overlay|a.png',
  'overlay|c.png|@disabled',
  'overlay|images/B.png|dim|grey',
  'overlay',
  'nothing',
  '',
];
const iconOf = (r: Random) => {
  const mods = r.many(3, () => r.one(...MODS));
  return r.one(...ICONS) + (mods.length > 0 ? `:${mods.join(r.one(',', ', '))}` : '');
};
const COLOURS = ['', '#fff', '#8abc', '#102030', '#80ff0010', 'red', '#12', '#ff112233'];

function nodeOf(r: Random, items: number, depth: number): Json {
  const kind = depth === 0 ? r.one('GRID', 'ITEM', 'TEXT') : r.one('ROW', 'COLUMN', 'GROUP', 'TABS', 'GRID', 'ITEM');
  const inner = kind === 'ROW' || kind === 'COLUMN' || kind === 'GROUP' || kind === 'TABS';
  return {
    kind,
    children: inner ? r.many(3, () => nodeOf(r, items, depth - 1)) : undefined,
    title: r.one(null, undefined, '', ' ', 'Equipment'),
    rows: kind === 'GRID' ? r.many(4, () => r.many(5, () => r.below(items + 1) - 1)) : undefined,
    item: r.maybe(r.below(items + 1) - 1),
    width: r.maybe(r.one(16, 32, 48)),
    height: r.maybe(r.one(16, 32, 40)),
    gapX: r.maybe(r.below(6)),
    gapY: r.maybe(r.below(6)),
    margin: r.one(undefined, [], [3], [3, 4], [1, 2, 3], [1, 2, 3, 4], [-2, 0, 5, 9]),
    align: r.maybe(r.below(3) - 1),
    imageH: r.maybe(r.below(3) - 1),
    imageV: r.maybe(r.below(3) - 1),
  };
}

const without = (value: unknown): unknown => JSON.parse(JSON.stringify(value, (_, one: unknown) => one ?? undefined));

function packOf(r: Random, checks: string[]): { codes: string[]; json: Json } {
  const items = r.many(6, (i) => ({
    code: `code${i}`,
    name: r.one('', 'An item', undefined),
    type: r.one('toggle', 'consumable', 'progressive', undefined),
    base: r.one(-1, -1, undefined, r.below(6)),
    stages: r.one(undefined, [], ['One', '', 'Three']),
    allowDisabled: r.one(true, false, undefined),
    max: r.one(-1, 3, undefined),
    overlayAlign: r.one(-1, 0, 1, undefined),
    overlaySize: r.one(8, 11, undefined),
    overlayBackground: r.one(...COLOURS, undefined),
    imageWidth: r.one(0, 24, undefined),
    imageHeight: r.one(0, 40, undefined),
  }));
  const side = () => r.one(0, 16, 32, 48);
  const sprites = Object.fromEntries(
    ['a.png', 'images/b.png', 'c.png', 'images/d.png'].map((key, i) => {
      const [width, height] = [side() || 8, side() || 8];
      return [key, { sheet: 0, x: i * 48, y: 0, width, height, fullWidth: side(), fullHeight: side() }];
    }),
  );
  const place = () => ({
    name: r.one('', 'Chest', 'Stag'),
    area: r.one('', undefined, 'Greenpath', 'Greenpath/Stag Station', '/x', 'A/'),
    x: r.below(320),
    y: r.below(200),
    size: r.one(0, 8, 16, 30),
    checks: r.many(r.one(1, 3, 20), () => r.one(...checks, 'Elsewhere')),
  });
  const node = () => (r.yes(0.8) ? nodeOf(r, items.length, r.below(4)) : null);
  return {
    codes: items.map(({ code }) => code),
    json: without({
      pack: 'Testpack',
      version: r.maybe('1.0'),
      maps: r.many(4, (i) => ({
        name: `Map ${i}`,
        image: r.maybe(r.one('api/maps/0', '/api/maps/1', 'https://example.org/x.png')),
        width: r.maybe(320),
        height: r.maybe(200),
        size: r.one(8, 16),
        border: r.one(0, 2, -1, undefined),
        places: r.many(12, place),
      })),
      unplaced: checks.filter(() => r.yes(0.1)),
      items: r.one(null, {
        compact: node(),
        all: node(),
        items,
        sheets: [{ file: 'api/items/0', type: 'image/png', hash: '1a', width: 64, height: 64 }],
        sprites,
        disabled: r.one(undefined, [], ['grey'], ['grayscale|bt601', '@disabled'], ['dim,saturation|0.2']),
      }),
    }) as Json,
  };
}

function logicOf(r: Random, checks: string[], codes: string[]): Json {
  const levels = ['NOT_REACHABLE', 'INSPECT', 'SEQUENCE_BREAK', 'REACHABLE'];
  return without({
    status: r.one('RUNNING', 'RUNNING', ...PACK_LOGIC_STATUSES),
    levels: Object.fromEntries(checks.filter(() => r.yes(0.7)).map((check) => [check, r.one(...levels)])),
    hidden: checks.filter(() => r.yes(0.1)),
    map: r.maybe('Map 1'),
    reportedAt: r.maybe(NOW),
    items: r.maybe(
      Object.fromEntries(
        codes
          .filter(() => r.yes(0.8))
          .map((code) => [
            code,
            {
              icon: iconOf(r),
              type: r.maybe('toggle'),
              active: r.yes(),
              stage: r.one(0, 1, 2, 5),
              count: r.one(0, 0, 3, 12),
              badge: r.one('', '+5', undefined),
              badgeColor: r.one(...COLOURS, undefined),
            },
          ]),
      ),
    ),
    itemsAt: r.maybe(NOW - 90_000),
  }) as Json;
}

describe("a slot's maps", () => {
  it('has the same views, choices and measures', () => {
    for (const t of TEXTS) for (const name of ['mapViews', 'mapFilters', 'generatedLine']) same(name, t);
    each('mapSizeLarger', ['PANEL', 'WINDOW', 'FULL_SCREEN']);
    each('mapSizeSmaller', ['PANEL', 'WINDOW', 'FULL_SCREEN']);
    each('itemGridWith', VIEWS, ONOFF);
    each('gridShown', ONOFF, VIEWS, ONOFF, ['PANEL', 'WINDOW', 'FULL_SCREEN'], ONOFF, ONOFF);
    each('logicAsked', ONOFF, VIEWS, ONOFF, ONOFF);
    each('mapChoiceSettings', VIEWS, ONOFF, ONOFF, ONOFF, ONOFF, ONOFF);
    each('mapInspectColour', [...THEMES, 'x'], ['light', 'dark', 'x']);
    const r = random(1);
    for (let i = 0; i < 300; i++) {
      const kept: Record<string, string | null | undefined> = {
        'ap-map-view': r.one(null, 'generated', 'mixed', 'pack', 'x'),
        'ap-map-source': r.one(null, 'generated', 'pack'),
        'ap-map-logic': r.one(null, 'ours', 'pack'),
        'ap-map-follow': r.one(null, 'off', 'on'),
        'ap-map-autofit': r.one(null, 'off', 'on'),
        'ap-map-items': r.one(null, 'off', 'on'),
        'ap-items-layout': r.one(null, 'all', 'compact'),
        'ap-map-links': r.one(null, 'on', 'off'),
      };
      say('mapChoices', (key: string) => kept[key]);
    }
    const colours = ['squareDark', 'squareLight'] as const;
    for (const name of colours) say(name);
    for (const [name, gone] of [
      ['worldMeasures', []],
      ['itemGridMeasures', ['groupHeader', 'tabStrip', 'textFont']],
    ] as const) {
      const all = theirs[name]!() as Shown;
      const shown = Object.getOwnPropertyDescriptors(Object.getPrototypeOf(all));
      for (const key of Object.keys(shown)) {
        if (!shown[key]!.get || (gone as readonly string[]).includes(key)) continue;
        expect((ours[name]!() as Shown)[key], key).toBeCloseTo(all[key] as number, 5);
      }
    }
  });

  it("asks for the pack's logic and keeps it as Kotlin's", () => {
    const states = STATUSES.map((status) =>
      status === null ? NONE : read('decodePackLogic', { ...json('pack-logic'), status }),
    );
    for (const a of states) {
      say('logicPollMs', a);
      for (const b of states) {
        for (const at of [0, 5_000, 9_999, 10_000]) {
          say('keptLogic', a, b, NOW - at, NOW);
          say('keptUntil', a, b, NOW - at);
        }
      }
    }
    each('followMap', [null, 'a', 'b'], [null, 'a', 'b'], ONOFF, [null, 'a', 'b', 'c']);
    each('itemsLine', TEXTS, ONOFF, ONOFF, [null, NOW - 90_000], ONOFF, STATUSES, [NOW]);
  });

  it('reads what the server sends, and refuses the same', () => {
    for (const name of ['pack-map', 'player-1-pack']) {
      for (const one of [json(name), ...spoilt(json(name))]) {
        const text = JSON.stringify(one);
        expect(ours.decodePackMap!(text) === null, text).toBe((theirs.decodePackMap!(text) ?? null) === null);
      }
    }
    for (const name of ['pack-logic', 'pack-logic-2']) {
      for (const one of [json(name), ...spoilt(json(name))]) say('decodePackLogic', JSON.stringify(one));
    }
  });

  it('lies and moves in its frame the same', () => {
    const r = random(2);
    const size = () => r.one(0, 1, 90, 333.5, 700, 2400);
    const at = () => r.below(1200) - 300.5;
    for (let i = 0; i < 1500; i++) {
      const [w, h, iw, ih] = [size(), size(), r.one(0, 40, 320, 4000), r.one(0, 40, 200, 3000)];
      const [scale, x, y] = [r.one(0.05, 0.4, 1, 2.5, 4), at(), at()];
      const view = new Two(
        new (theirs.FrameViewJs as never as Made)(scale, x, y),
        new (ours.FrameViewJs as never as Made)(scale, x, y),
      );
      say('fitView', w, h, iw, ih);
      say('keepInFrame', view, w, h, iw, ih);
      const next = say('zoomAt', view, r.one(0.1, 1, 3), at(), at(), w, h, iw, ih);
      call(next, 'same', view);
      call(view, 'same', view);
      call(view, 'same', null);
      say('panBy', view, at(), at(), w, h, iw, ih);
      say('panelFrameHeight', w, iw, ih);
      say('wheelZoom', scale, r.one(-3, -1, -0.2, 0, 0.5, 1, 7), r.one(0.05, 0.5, 1), r.one(1, 4, 6));
      say('zoomIn', scale, r.one(1, 4, 6));
      say('zoomOut', scale, r.one(0.05, 0.5, 1));
      say('leastZoom', r.one(0.01, 0.5, 2));
      say('mostZoom', r.one(0.01, 0.5, 6));
      say('notePlace', at(), at(), size(), size(), size(), size(), r.one(0, 8));
      say('stripFit', size(), size(), r.below(200), r.below(200));
      say('viewTabsNarrow', size(), r.below(200), size());
      say('mapClick', 0, 0, r.below(9) - 4, r.below(9) - 4);
      say('itemFitScale', size(), size(), r.one(1, 1.5));
    }
  });

  it("shows the pack's maps the same", () => {
    for (const seed of RUNS) {
      const r = random(seed);
      const { checks, json: own } = detailOf(r);
      const detail = read('decodePlayerDetail', own);
      const pack = read('decodePackMap', packOf(r, checks.length > 0 ? checks : ['One']).json);
      const logic = r.yes(0.7) ? read('decodePackLogic', logicOf(r, checks, [])) : NONE;
      const t = r.one(...TEXTS);
      const view = say(
        'packView',
        detail,
        pack,
        r.one(...VIEWS),
        logic,
        r.one(...STATUSES),
        r.yes(),
        t,
        r.one('useful', 'progression'),
      );
      if (view.theirs === null) continue;
      const maps = list(view, 'names').length;
      for (let i = -1; i <= maps; i++) {
        const map = call(view, 'map', i);
        call(map, 'border', 0.7);
        for (const filter of FILTERS) {
          call(map, 'listed', filter);
          for (let k = 0; k < 40; k++)
            call(map, 'placeAt', r.below(320) + 0.013, r.below(200) + 0.013, r.one(0.3, 1, 2), filter);
        }
        list(map, 'places').forEach((_, k) => {
          for (const filter of FILTERS) call(part(map, 'places', k), 'shownBy', filter);
          for (const scale of [0.2, 1, 3]) call(map, 'edge', k, scale);
          for (const width of [0, 3, 7, 10, 33.3]) call(map, 'parts', k, width);
          for (const short of ONOFF) call(map, 'note', k, short);
        });
      }
    }
  });

  it('closes tall maps up the same', () => {
    let tall = 0;
    for (const seed of RUNS) {
      const r = random(4000 + seed);
      const size = r.one(20, 45, 70);
      const regions = Array.from({ length: size }, (_, i) => {
        const locations = Array.from({ length: r.one(0, 4, 15, 40, 70) }, (_, k) => `Chest${i}x${k}`);
        return { name: `Region ${i}`, locations };
      });
      const back = r.one(2, 8, 30);
      const tree = regions.slice(1).map((_, i) => [Math.max(0, i - r.below(back)), i + 1]);
      const links = [...tree, ...r.many(12, () => [r.below(size), r.below(size)])];
      const blocked = regions.flatMap((_, i) => (r.yes(0.4) && i > 5 ? [i] : []));
      const needs = blocked.flatMap((region) => r.many(2, () => ({ region, item: r.one('Lantern', 'Key', 'Heart') })));
      const own = { ...json('player-1'), map: { regions, links, blocked, needs } };
      const map = say('worldMap', read('decodePlayerDetail', own), TEXTS[0]);
      if ((map.theirs as { height: number }).height > 900) tall++;
    }
    expect(tall).toBeGreaterThan(50);
  });

  it('lays the generated map out the same', () => {
    for (const seed of RUNS) {
      const r = random(1000 + seed);
      const { json: own } = detailOf(r);
      const map = say('worldMap', read('decodePlayerDetail', own), r.one(...TEXTS));
      if (map.theirs === null) continue;
      const nodes = list(map, 'nodes') as Record<string, number>[];
      const keys = list(map, 'keys');
      const node = () => r.below(nodes.length);
      for (let k = 0; k < 60; k++) {
        const i = node();
        const { x, y, width, height } = nodes[i]!;
        const point = [x! + r.below(width! + 9) - 4, y! + r.below(height! + 9) - 4];
        call(map, 'at', ...point);
        const dot = call(map, 'dotAt', i, ...point);
        call(map, 'note', i, dot.theirs);
        call(map, 'note', i, null);
        call(map, 'curve', i, node());
        call(map, 'treeLinesOf', i);
        call(map, 'connectionsOf', i);
        const pins = r.many(3, () => r.one(...keys, 'gone'));
        for (const name of ['pinned', 'keptPins']) call(map, name, pins);
        call(map, 'clickPins', pins, r.one(null, i), r.yes());
      }
      call(map, 'at', -5, -5);
    }
  });
});

type Made = new (...args: number[]) => object;

describe("a pack's items", () => {
  it('lie and look the same', () => {
    let seen = 0;
    for (const seed of Array.from({ length: 400 }, (_, i) => i)) {
      const r = random(5000 + seed);
      const { codes, json: own } = packOf(r, ['One']);
      const pack = say('decodePackMap', JSON.stringify(own));
      const items = part(pack, 'items');
      if (!items.theirs) continue;
      seen++;
      const states = part(read('decodePackLogic', logicOf(r, [], codes)), 'items');
      const t = r.one(...TEXTS);
      for (const compact of ONOFF) {
        const walk = (node: Two) => {
          for (const tab of [0, 1, 9]) {
            const children = call(node, 'children', tab);
            (children.theirs as unknown[]).forEach((_, i) => {
              const [a, b] = [children.theirs, children.ours].map((side) => (side as { node: unknown }[])[i]!.node);
              if (tab < 2) walk(compared(a, b, 'a child'));
            });
          }
        };
        walk(call(items, 'root', compact));
        for (const width of [100, 700, 1600]) {
          call(items, 'columnWidth', compact, width);
          for (const height of [90, 900]) call(items, 'besideMap', compact, width, height);
        }
      }
      for (const key of ['a.png', 'c.png', 'none']) call(items, 'sprite', key);
      for (let i = -1; i <= codes.length; i++) {
        for (const of of [states.theirs ? states : NONE, NONE]) {
          call(items, 'note', i, of, t);
          const cell = call(items, 'cell', i, of);
          if (!cell.theirs) continue;
          const layers = list(cell, 'layers') as { key: string }[];
          for (const h of [-1, 0, 1]) {
            const rect = call(items, 'imageRect', cell, 32, r.one(16, 32, 50), h, r.one(-1, 0, 1));
            for (const { key } of layers) call(items, 'overlayRect', rect, layers[0]!.key, key);
          }
        }
      }
    }
    expect(seen).toBeGreaterThan(150);
  });
});
