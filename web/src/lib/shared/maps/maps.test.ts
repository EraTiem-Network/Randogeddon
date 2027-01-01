// A slot's maps: how its checks stand and are shown, the frame, the views
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { PACK_LOGIC_STATUSES } from '../codes.ts';
import { decodePlayerDetail } from '../dashboard/player.ts';
import { texts } from '../texts/index.ts';
import * as f from './frame.ts';
import { decodePackMap, packView } from './pack.ts';
import {
  type Colouring,
  countStates,
  legendStates,
  mapInspectColour,
  shownBy,
  squareDark,
  squarePaint,
  squareParts,
  statePaint,
  worldPaint,
} from './states.ts';
import * as v from './views.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../../e2e/fixtures/${name}.json`, import.meta.url)), 'utf8');
const t = texts('en');
const NONE = { CHECKED: 0, OPEN: 0, AVAILABLE: 0, SEQUENCE_BREAK: 0, INSPECT: 0 };
const NOW = 1_795_000_000_000;

const MISSING = ['Village 1', 'Village 2', 'Village 3', 'Cave 1', 'Cave 2', 'Tree'];
const AVAILABLE = ['Village 1', 'Village 2', 'Cave 2'];
const OURS: Colouring = { logic: 'OURS', missing: new Set(MISSING), available: new Set(AVAILABLE), pack: null };
const LEVELS = {
  'Village 1': 'REACHABLE',
  'Village 2': 'NOT_REACHABLE',
  'Village 3': 'SEQUENCE_BREAK',
  'Village 4': 'NOT_REACHABLE',
  'Cave 1': 'INSPECT',
  Tree: 'REACHABLE',
};
const HIDDEN = ['Tree', 'Village 4'];

const place = (name: string, x: number, size: number, ...checks: string[]) => {
  return { name, area: 'Overworld', x, y: 300, size, checks };
};
const OVERWORLD = {
  name: 'Overworld',
  image: 'api/maps/0',
  width: 1000,
  height: 600,
  size: 20,
  border: 2,
  places: [
    { ...place('Village', 100, 0, 'Village 1', 'Village 2', 'Village 3', 'Village 4', 'Village 5'), y: 100 },
    place('Cave', 400, 30, 'Cave 1', 'Cave 2'),
    place('Tree', 410, 20, 'Tree'),
    { ...place('', 700, 20, 'Cave 1'), area: 'Overworld/Hills/Tower' },
  ],
};
const CELLAR = { ...OVERWORLD, name: 'Cellar', places: [place('Barrel', 5, 0, 'Village 2')] };
const detail = (rest: object) =>
  decodePlayerDetail(JSON.stringify({ ...JSON.parse(fixture('player-1')), missing: MISSING, ...rest }))!;
const running = (rest: object = {}) =>
  v.decodePackLogic(JSON.stringify({ status: 'RUNNING', levels: LEVELS, hidden: HIDDEN, ...rest }))!;

interface ViewOptions {
  maps?: object[];
  logic?: v.PackLogic | null;
  /** What the pack's logic last had as available. */
  pack?: string[] | null;
  sentItems?: object[];
}

function viewOf(view: string, options: ViewOptions = {}) {
  const { maps = [OVERWORLD], logic = null, pack = null, sentItems = [] } = options;
  const read = decodePackMap(JSON.stringify({ pack: 'A Pack', maps, unplaced: ['Tree', 'Village 1', 'Village 4'] }))!;
  const own = detail({ availableLocations: AVAILABLE, packAvailableLocations: pack, sentItems });
  return packView(own, read, view, logic, logic?.status ?? null, logic !== null, t, 'useful')!;
}

describe('the checks of a map', () => {
  it('stand by the session, or by the pack where it says something of them', () => {
    const village = OVERWORLD.places[0]!.checks;
    expect(countStates([...village, 'Village 1'], OURS)).toEqual({ ...NONE, AVAILABLE: 2, OPEN: 1, CHECKED: 2 });
    const pack = running().data;
    const packs: Colouring = { ...OURS, logic: 'PACK', pack: { levels: pack.levels, hidden: new Set(HIDDEN) } };
    expect(countStates(village, packs)).toEqual({ ...NONE, AVAILABLE: 1, OPEN: 1, SEQUENCE_BREAK: 1, CHECKED: 2 });
    // The second has no level: as the list has it. The hidden tree isn't counted
    expect(countStates(['Cave 1', 'Cave 2', 'Tree'], packs)).toEqual({ ...NONE, INSPECT: 1, AVAILABLE: 1 });
  });

  it('show under a filter', () => {
    const under = (counts: object) =>
      ['ALL', 'OPEN', 'AVAILABLE'].filter((one) => shownBy({ ...NONE, ...counts }, one));
    expect(under({})).toEqual([]);
    expect(under({ CHECKED: 3 })).toEqual(['ALL']);
    expect(under({ OPEN: 1, CHECKED: 3 })).toEqual(['ALL', 'OPEN']);
    expect(under({ SEQUENCE_BREAK: 1 })).toEqual(['ALL', 'OPEN']);
    expect(under({ INSPECT: 1 })).toEqual(['ALL', 'OPEN']);
    expect(under({ AVAILABLE: 1 })).toEqual(['ALL', 'OPEN', 'AVAILABLE']);
  });

  it('share their square, each wide enough to see', () => {
    const parts = (counts: object, width: number) =>
      squareParts({ ...NONE, ...counts }, width).map(({ state, from, to }) => [
        state,
        +from.toFixed(2),
        +to.toFixed(2),
      ]);
    expect(parts({ AVAILABLE: 2, OPEN: 1, CHECKED: 2 }, 50)).toEqual([
      ['AVAILABLE', 0, 20],
      ['OPEN', 20, 30],
      ['CHECKED', 30, 50],
    ]);
    expect(parts({ CHECKED: 7 }, 24)).toEqual([['CHECKED', 0, 24]]);
    expect(parts({}, 24)).toEqual([]);
    expect(parts({ OPEN: 1 }, 0)).toEqual([]);
    expect(parts({ AVAILABLE: 1, OPEN: 1, CHECKED: 200 }, 20)).toEqual([
      ['AVAILABLE', 0, 2],
      ['OPEN', 2, 4],
      ['CHECKED', 4, 20],
    ]);
    // No room for two px each: evenly
    expect(parts({ AVAILABLE: 1, OPEN: 1, CHECKED: 98 }, 5).map(([, , to]) => to)).toEqual([1.67, 3.33, 5]);
    expect(
      parts({ AVAILABLE: 1, OPEN: 1, CHECKED: 1, SEQUENCE_BREAK: 1, INSPECT: 1 }, 50).map(([state]) => state),
    ).toEqual(['AVAILABLE', 'SEQUENCE_BREAK', 'INSPECT', 'OPEN', 'CHECKED']);
  });

  it('are listed in the legend: what only the pack knows where the map has it', () => {
    const counts = { ...NONE, OPEN: 1, SEQUENCE_BREAK: 2, INSPECT: 3 };
    expect(legendStates(counts, 'OURS')).toEqual(['CHECKED', 'OPEN', 'AVAILABLE']);
    expect(legendStates(counts, 'PACK_LAST_KNOWN')).toEqual(['CHECKED', 'OPEN', 'AVAILABLE']);
    expect(legendStates(counts, 'NONE')).toEqual(['CHECKED', 'OPEN']);
    expect(legendStates(counts, 'PACK')).toEqual(['CHECKED', 'OPEN', 'INSPECT', 'SEQUENCE_BREAK', 'AVAILABLE']);
    expect(legendStates(NONE, 'PACK')).toEqual(['CHECKED', 'AVAILABLE']);
  });

  it('have their colours, the last known fainter, neutral where nothing is known', () => {
    expect(statePaint('AVAILABLE', 'PACK', 'useful').css).toBe('var(--c-ok)');
    expect(statePaint('OPEN', 'OURS', 'useful').css).toBe('var(--c-trap)');
    expect(statePaint('SEQUENCE_BREAK', 'PACK', 'useful').css).toBe('var(--c-key)');
    expect(statePaint('INSPECT', 'PACK', 'progression').css).toBe('var(--c-progression)');
    expect(statePaint('OPEN', 'NONE', 'useful').css).toBe('#7d8796');
    expect(statePaint('OPEN', 'PACK_LAST_KNOWN', 'useful').css).toBe(
      'color-mix(in srgb, var(--c-trap) 45%, transparent)',
    );
    expect(statePaint('CHECKED', 'PACK_LAST_KNOWN', 'useful').css).toBe('var(--c-muted)');
    expect(squarePaint('CHECKED', 'OURS', 'useful').alpha).toBe(0.55);
    expect(squarePaint('AVAILABLE', 'OURS', 'useful').alpha).toBe(1);
    expect([worldPaint('OPEN').alpha, worldPaint('CHECKED').colour, worldPaint('AVAILABLE').colour]).toEqual([
      0.45,
      'var(--c-muted)',
      'var(--c-ok)',
    ]);
    expect(squareDark().css).toBe('color-mix(in srgb, #000000 90.2%, transparent)');
    // Blue: the useful items', or the progression's where those are green
    expect(new Set(['light', 'dark'].map((mode) => mapInspectColour('x', mode)))).toEqual(new Set(['useful']));
    expect(mapInspectColour('forest', 'light')).toMatch(/^(useful|progression)$/);
  });
});

describe('the frame', () => {
  const view = (scale: number, x: number, y: number) => new f.FrameView(scale, x, y);

  it('shows the whole picture in its middle at first', () => {
    expect(f.fitView(1000, 600, 2000, 1000)).toEqual(view(0.5, 0, 50));
    expect(f.fitView(1000, 500, 1000, 2000)).toEqual(view(0.25, 375, 0));
    expect(f.fitView(400, 400, 200, 100)).toEqual(view(2, 0, 100));
    expect(f.fitView(4000, 4000, 10, 10).scale).toBe(4);
    expect(f.fitView(0, 500, 1000, 1000)).toEqual(view(1, 0, 0));
  });

  it('is covered by a larger picture and holds a smaller one in its middle, or at its start', () => {
    expect(f.keepInFrame(view(0.5, 300, -80), 1000, 600, 2000, 1000)).toEqual(view(0.5, 0, 50));
    expect(f.keepInFrame(view(0.5, 300, -80), 1000, 600, 2000, 1000, false)).toEqual(view(0.5, 0, 0));
    expect(f.keepInFrame(view(1, 50, -900), 1000, 600, 2000, 1000)).toEqual(view(1, 0, -400));
    expect(f.panBy(view(1, -900, -100), -300, -100, 1000, 600, 2000, 1000)).toEqual(view(1, -1000, -200));
  });

  it('zooms at the pointer, a step at a time, within bounds', () => {
    const zoomed = f.zoomAt(view(1, -500, -200), 2, 300, 100, 1000, 600, 2000, 1000);
    expect([(300 - zoomed.x) / 2, (100 - zoomed.y) / 2]).toEqual([800, 300]);
    expect(f.zoomAt(zoomed, 0.5, 300, 100, 1000, 600, 2000, 1000)).toEqual(view(0.5, 0, 50));
    expect([f.zoomIn(1, 4), f.zoomIn(3.9, 4), f.zoomIn(6, 6), f.zoomIn(5, 4)]).toEqual([1.25, 4, 6, 5]);
    expect([f.zoomOut(1, 0.1), f.zoomOut(0.55, 0.5), f.zoomOut(0.3, 0.5)]).toEqual([0.8, 0.5, 0.3]);
    expect([0.25, 3, 0.001].map(f.leastZoom)).toEqual([0.25, 1, 0.05]);
    expect([1, 8].map(f.mostZoom)).toEqual([4, 8]);
    const wheel = (scale: number, delta: number) => f.wheelZoom(scale, delta, 0.5, 4);
    expect([wheel(1, -1), wheel(1, 100), wheel(1, 0), wheel(0.55, 3), wheel(3.9, -3)]).toEqual([1.25, 0.8, 1, 0.5, 4]);
    expect(wheel(1, 0.5)).toBeCloseTo(1.25 ** -0.5);
  });

  it('is as tall as the picture at its width, within bounds', () => {
    expect(f.panelFrameHeight(800, 2000, 1000)).toBe(400);
    expect(f.panelFrameHeight(800, 1000, 2000)).toBe(600);
    expect(f.panelFrameHeight(800, 4000, 500)).toBe(240);
    expect(f.panelFrameHeight(800, 0, 0)).toBe(600);
  });

  it('has notes beside the pointer, kept inside', () => {
    expect(f.notePlace(100, 100, 200, 50, 1000, 600, 8)).toEqual({ x: 114, y: 114 });
    expect(f.notePlace(950, 580, 200, 50, 1000, 600, 8)).toEqual({ x: 800, y: 516 });
    expect(f.notePlace(5, 40, 1200, 580, 1000, 600, 8)).toEqual({ x: 8, y: 20 });
  });

  it('has the maps as chips where they fit, else in one dropdown', () => {
    expect(f.stripFit(800, 300, 100, 200)).toMatchObject({ chips: true, oneLine: true });
    expect(f.stripFit(500, 300, 100, 200)).toMatchObject({ chips: true, oneLine: false });
    expect(f.stripFit(500, 900, 100, 200)).toEqual({
      chips: false,
      oneLine: true,
      dropdownWidth: 192,
      dropdownLabel: 152,
    });
    expect(f.stripFit(400, 900, 100, 200)).toEqual({
      chips: false,
      oneLine: false,
      dropdownWidth: 300,
      dropdownLabel: 260,
    });
    expect(f.stripFit(90, 900, 100, 200)).toMatchObject({ dropdownWidth: 0, dropdownLabel: 60 });
    expect([f.viewTabsNarrow(300, 92, 400), f.viewTabsNarrow(300, 93, 400), f.viewTabsNarrow(0, 500, 400)]).toEqual([
      false,
      true,
      false,
    ]);
  });

  it('tells a click from a drag', () => {
    expect(f.mapClick(10, 10, 13, 12)).toBe(true);
    expect(f.mapClick(10, 10, 14, 13)).toBe(false);
  });
});

describe("the pack's maps", () => {
  it('have their squares, the one on top under the pointer', () => {
    const map = viewOf('MIXED').map(0);
    expect(map.image).toBe('/api/maps/0');
    expect([map.edge(0, 1), map.edge(1, 2), map.edge(0, 0.1), map.border(0.5)]).toEqual([20, 60, 10, 1]);
    const at = (x: number, y: number, filter = 'ALL', scale = 1) => map.placeAt(x, y, scale, filter);
    expect([at(405, 300), at(388, 300), at(112, 100), at(113, 100)]).toEqual([2, 1, 0, null]);
    // Not shown, it isn't hit: the one below it is
    expect(at(405, 300, 'AVAILABLE')).toBe(1);
    expect(at(14, 10, 'ALL', 0.1)).toBe(0);
    expect(map.listed('AVAILABLE')).toEqual([0, 1]);
  });

  it('say what a place has', () => {
    const map = viewOf('PACK_LOGIC', {
      logic: running(),
      sentItems: [{ item: 'Sword', to: 'bob', location: 'Village 4', flags: 1 }],
    }).map(0);
    const { checks, more, ...title } = map.note(0, true);
    expect([title, more]).toEqual([{ area: 'Overworld', name: 'Village' }, null]);
    expect(checks.map(({ check, state }) => `${check} ${state}`)).toEqual([
      'Village 1 AVAILABLE',
      'Village 2 OPEN',
      'Village 3 SEQUENCE_BREAK',
      'Village 4 CHECKED',
      'Village 5 CHECKED',
    ]);
    expect(checks.map(({ word }) => word)).toEqual([null, null, t.dialogs.mapSequenceBreakNote, null, null]);
    expect(checks.map(({ found }) => found)).toEqual([null, null, null, t.dialogs.mapFound('Sword', 'bob'), null]);
    expect(map.note(0, false).checks[2]!.word).toBeNull();
    // Without a name: by the last part of its area
    expect(map.note(3, true)).toMatchObject({ area: 'Overworld/Hills', name: 'Tower' });
    expect(map.note(2, true).checks).toEqual([]);
    const names = Array.from({ length: 15 }, (_, i) => `Chest ${i}`);
    const crowded = viewOf('MIXED', { maps: [{ ...OVERWORLD, places: [place('All', 1, 1, ...names)] }] }).map(0);
    expect(crowded.note(0, true).checks).toHaveLength(12);
    expect(crowded.note(0, true).more).toBe(t.dialogs.mapMore(3));
    expect(crowded.note(0, false)).toMatchObject({ more: null, checks: { length: 15 } });
  });

  it('start with the first that has a check available now', () => {
    const maps = [CELLAR, OVERWORLD];
    expect(viewOf('MIXED', { maps })).toMatchObject({ first: 0, labels: ['Cellar (1)', 'Overworld (3)'] });
    expect(viewOf('PACK_LOGIC', { maps, logic: running() })).toMatchObject({
      first: 1,
      labels: ['Cellar', 'Overworld (1)'],
    });
    expect(viewOf('PACK_LOGIC', { maps })).toMatchObject({ first: 0, logic: 'NONE' });
    // A map not there: the nearest that is
    expect([-1, 0, 5].map((i) => viewOf('MIXED', { maps }).map(i).name)).toEqual(['Cellar', 'Cellar', 'Overworld']);
  });

  it('are coloured by whom the view says, with a line that does too', () => {
    const last = { pack: ['Village 3'] };
    const says = (view: string, options: ViewOptions = {}) => {
      const { logic, line } = viewOf(view, options);
      return [logic, line];
    };
    const { dialogs: d } = t;
    expect(says('MIXED', { logic: running() })).toEqual(['OURS', d.mapLineMixed]);
    expect(says('PACK_LOGIC', { logic: running(), ...last })).toEqual(['PACK', d.mapLinePackLive]);
    expect(says('PACK_LOGIC', last)).toEqual(['PACK_LAST_KNOWN', d.mapLastKnown(d.mapPackWhy(null, false))]);
    expect(says('PACK_LOGIC')).toEqual(['NONE', d.mapNotKnown(d.mapPackWhy(null, false))]);
    const logic = v.decodePackLogic('{"status": "SLOT_LOCKED"}')!;
    expect(says('PACK_LOGIC', { logic, ...last })).toEqual(['PACK_LAST_KNOWN', d.mapSlotLocked]);
    expect(
      viewOf('PACK_LOGIC', last)
        .map(0)
        .legend.map(({ count }) => count),
    ).toEqual([2, 5, 1]);
  });

  it('list the checks on none of them, without those the pack hides', () => {
    const ours = viewOf('MIXED');
    expect(ours.unplaced.map(({ check }) => check)).toEqual(['Tree', 'Village 1', 'Village 4']);
    expect(ours.unplacedLine).toBe(t.dialogs.mapUnplaced(3, 1));
    expect(viewOf('PACK_LOGIC', { logic: running() }).unplaced.map(({ check }) => check)).toEqual([
      'Village 1',
      'Village 4',
    ]);
  });

  it('read without what they may leave out', () => {
    const map = { name: 'Overworld', size: 16, places: [{ name: 'Chest', x: 5, y: 6, size: 16, checks: ['Chest'] }] };
    const read = decodePackMap(JSON.stringify({ pack: 'A Pack', maps: [map] }))!;
    expect(read.data.maps[0]).toMatchObject({ image: null, border: 0, places: [{ area: '' }] });
    expect([read.items, read.hasMaps]).toEqual([null, true]);
    expect(decodePackMap('{"pack": "A Pack"}')).toMatchObject({ hasMaps: false, items: null });
    expect(decodePackMap('[]')).toBeNull();
  });
});

describe('the views', () => {
  it('are kept, and what was kept before them stands for them', () => {
    const view = (kept: Record<string, string>) => v.mapChoices((key) => kept[key] ?? null).view;
    expect(view({})).toBe('PACK_LOGIC');
    expect(view({ 'ap-map-view': 'mixed', 'ap-map-source': 'generated' })).toBe('MIXED');
    expect(view({ 'ap-map-view': 'other', 'ap-map-source': 'generated' })).toBe('PACK_LOGIC');
    expect(view({ 'ap-map-source': 'generated', 'ap-map-logic': 'ours' })).toBe('GENERATED');
    expect(view({ 'ap-map-logic': 'ours' })).toBe('MIXED');
    const choices = {
      view: 'GENERATED',
      follow: false,
      autoFit: false,
      items: false,
      compactItems: false,
      links: true,
    };
    for (const one of [choices, v.mapChoices(() => null)]) {
      const { view, follow, autoFit, items, compactItems, links } = one;
      const kept = v.mapChoiceSettings(view, follow, autoFit, items, compactItems, links);
      expect(v.mapChoices((key) => kept.find((setting) => setting.key === key)?.value)).toEqual(one);
      if (one !== choices) expect(kept.every(({ value }) => value === null)).toBe(true);
    }
    expect(v.mapViews(t).map(({ value }) => value)).toEqual(['GENERATED', 'MIXED', 'PACK_LOGIC']);
    expect(v.mapFilters(t).map(({ value }) => value)).toEqual(['ALL', 'OPEN', 'AVAILABLE']);
  });

  it('grow and shrink a size at a time', () => {
    expect(['PANEL', 'WINDOW', 'FULL_SCREEN'].map(v.mapSizeLarger)).toEqual(['WINDOW', 'FULL_SCREEN', 'FULL_SCREEN']);
    expect(['PANEL', 'WINDOW', 'FULL_SCREEN'].map(v.mapSizeSmaller)).toEqual(['PANEL', 'PANEL', 'WINDOW']);
  });

  it("have the pack's items, and ask for its logic where something of it shows", () => {
    expect([
      v.itemGridWith('GENERATED', true),
      v.itemGridWith('GENERATED', false),
      v.itemGridWith('MIXED', true),
    ]).toEqual([false, true, true]);
    expect(v.gridShown(true, 'MIXED', true, 'PANEL', true, false)).toBe(true);
    expect(v.gridShown(true, 'MIXED', true, 'PANEL', false, true)).toBe(false);
    expect(v.gridShown(true, 'MIXED', true, 'WINDOW', false, true)).toBe(true);
    expect(v.gridShown(true, 'MIXED', true, 'WINDOW', true, false)).toBe(false);
    expect(v.gridShown(false, 'MIXED', true, 'PANEL', true, true)).toBe(false);
    expect(v.logicAsked(true, 'PACK_LOGIC', true, false)).toBe(true);
    expect(v.logicAsked(false, 'PACK_LOGIC', true, true)).toBe(false);
    expect(v.logicAsked(true, 'GENERATED', true, false)).toBe(false);
    expect(v.logicAsked(true, 'GENERATED', true, true)).toBe(true);
    expect(v.logicAsked(true, 'MIXED', false, false)).toBe(false);
  });

  it('follow the map the pack shows, and keep one picked by hand until it turns to another', () => {
    const shown = (show: string | null, followed: string | null) => ({ show, followed });
    expect(v.followMap(null, 'Cave', true, 'Overworld')).toEqual(shown('Cave', 'Cave'));
    expect(v.followMap('Cave', 'Cave', true, 'Overworld')).toEqual(shown('Overworld', 'Cave'));
    expect(v.followMap('Cave', null, true, 'Overworld')).toEqual(shown('Overworld', 'Cave'));
    expect(v.followMap('Cave', 'Tower', true, 'Overworld')).toEqual(shown('Tower', 'Tower'));
    expect(v.followMap('Cave', 'Tower', false, 'Overworld')).toEqual(shown('Overworld', null));
  });
});

describe("the pack's own logic", () => {
  const of = (status: string) => v.decodePackLogic(JSON.stringify({ status }))!;

  it('is asked for every 3 seconds, seldom where none can come soon', () => {
    expect(v.logicPollMs(null)).toBe(15_000);
    expect(
      ['NO_POPTRACKER', 'NO_PACK', 'NO_AUTOTRACKING', 'SERVER_NOT_RUNNING', 'RUNNING'].map((status) =>
        v.logicPollMs(of(status)),
      ),
    ).toEqual([15_000, 15_000, 15_000, 3_000, 3_000]);
  });

  it("gives way to the session's for a pack that doesn't follow Archipelago", () => {
    const view = viewOf('PACK_LOGIC', { logic: of('NO_AUTOTRACKING') });
    expect(view).toMatchObject({ logic: 'OURS', line: t.dialogs.mapNoAutotracking });
    expect(view.labels).toEqual(viewOf('MIXED').labels);
  });

  it('is kept a while over answers without it', () => {
    const [run, busy] = [of('RUNNING'), of('BUSY')];
    expect(v.keptLogic(busy, run, 0, 9_999)).toBe(run);
    expect(v.keptLogic(null, run, 0, 9_999)).toBe(run);
    expect(v.keptLogic(busy, run, 0, 10_000)).toBe(busy);
    expect(v.keptLogic(run, of('RUNNING'), 0, 1)).toBe(run);
    expect(v.keptLogic(busy, null, 0, 1)).toBe(busy);
    expect([v.keptUntil(busy, run, 5), v.keptUntil(run, run, 5), v.keptUntil(busy, null, 5)]).toEqual([
      10_005,
      null,
      null,
    ]);
  });

  it('is seen once it runs or starts, and has items where it says some', () => {
    expect(['RUNNING', 'STARTING', 'BUSY'].map((status) => [of(status).running, of(status).seen])).toEqual([
      [true, true],
      [false, true],
      [false, false],
    ]);
    expect(running({ items: {} }).items).toBeNull();
    expect(running({ items: { lamp: {} } }).items?.count).toBe(1);
  });

  it('says over the items from when they are, or why none are known', () => {
    const line = (status: string | null, { live = false, known = false, answered = true } = {}) =>
      v.itemsLine(t, live, known, NOW - 90_000, answered, status, NOW);
    const { dialogs: d } = t;
    expect(line('RUNNING', { live: true, known: true })).toBeNull();
    expect(line('BUSY', { known: true })).toBe(d.itemsLastKnown(t.ago(NOW - 90_000, NOW)));
    expect(line(null, { answered: false })).toBeNull();
    expect(line('STARTING')).toBe(d.itemsStarting);
    expect(line('SLOT_LOCKED')).toBe(d.mapPackLogic('SLOT_LOCKED'));
    expect(line('SERVER_NOT_RUNNING')).toBe(d.itemsNotKnown);
    for (const lang of ['en', 'de']) {
      const lines = PACK_LOGIC_STATUSES.map((status) => texts(lang).dialogs.mapPackLogic(status));
      expect(new Set(lines).size).toBe(lines.length);
    }
  });
});
