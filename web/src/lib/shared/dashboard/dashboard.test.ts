// The dashboard's parts on their own
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { isKey } from '../key-names.ts';
import { parseRoute } from '../routes.ts';
import { texts } from '../texts/index.ts';
import { bridgeTip, bridgeView, connectionCard, decodeConnection, decodeSlotFiles } from './connection.ts';
import { decodeEventRange, feedDay, feedLine, liveEvents } from './feed.ts';
import { dashboardNotices, finishBanner, heroConnecting, heroSummary } from './header.ts';
import { hintRows, hintWorlds } from './hints.ts';
import { dashboardLayout, feedAtSetting, feedDocked, floatingFeedOn, floatingPlace } from './layout.ts';
import { gridColumns, masonry, masonryColumns, statTiles } from './overview.ts';
import { fillTemplate, part, templateParts } from './parts.ts';
import { peopleCards, peopleSort, peopleSorts, type PeopleSort, personPanel, shortSlotName } from './people.ts';
import { decodePlayerDetail, playerPanel } from './player.ts';
import { decodeSummary, type Summary } from './summary.ts';
import {
  decodeShareLink,
  decodeWatcherChoices,
  decodeWatchers,
  shareLinkUrl,
  watcherAdd,
  watcherAdded,
  watchersSubtitle,
} from './watchers.ts';

const t = texts('en');
type Json = Record<string, unknown>;

const world = (slot: number, name: string, person: string, percent: number, status: string, rest: Json = {}) => ({
  slot,
  name,
  game: `Game ${slot}`,
  checked: percent * 10,
  total: 1000,
  percent,
  status,
  online: status === 'online',
  itemsReceived: 3,
  progressionReceived: 1,
  person,
  playTimeMs: 60_000 * slot,
  ...rest,
});
const player = (name: string, slots: number[], percent: number, rest: Json = {}) => ({
  name,
  slots,
  checked: percent * 10,
  total: 1000,
  percent,
  goals: 0,
  online: false,
  ...rest,
});
const hint = (receiverName: string, finderName: string, rest: Json = {}) => ({
  receivingPlayer: 0,
  findingPlayer: 0,
  location: 1,
  item: 2,
  found: false,
  itemFlags: 1,
  finderName,
  receiverName,
  itemName: 'Crystal Heart',
  locationName: 'Room',
  ...rest,
});

const base = {
  title: 'Testrun',
  connected: true,
  startedAt: 1000,
  version: 1,
  seedName: '12345',
  serverVersion: '0.6.4',
  totals: { checked: 60, total: 200, percent: 30, players: 3, goals: 1, online: 1 },
  people: [player('Bob', [3], 30, { lastActivity: 50 }), player('Alice', [1, 2], 15, { lastActivity: 20, goals: 1 })],
  players: [
    world(1, 'Alice', 'Alice', 10, 'online', { lastActivity: 10 }),
    world(2, 'Alice-2', 'Alice', 20, 'goal', { lastActivity: 20 }),
    world(3, 'Bob', 'Bob', 30, 'idle', { lastActivity: 50 }),
  ],
  events: [
    { id: 1, ts: 100, type: 'join', slot: 1, playerName: 'Alice' },
    {
      id: 2,
      ts: 200,
      type: 'item',
      sender: 1,
      receiver: 3,
      flags: 1,
      senderName: 'Alice',
      receiverName: 'Bob',
      itemName: 'Mothwing Cloak',
      locationName: 'Greenpath Stag',
    },
    { id: 3, ts: 300, type: 'goal', slot: 2, playerName: 'Alice-2' },
  ],
  hints: [hint('Alice', 'Bob', { status: 30 }), hint('Bob', 'Alice-2', { found: true })],
};
const summary = (rest: Json = {}): Summary => decodeSummary(JSON.stringify({ ...base, ...rest }))!;

describe('the overview', () => {
  it('takes as many columns as fit, balanced into even rows', () => {
    // Five of 160 fit into 1000 (12 apart): six tiles as 3 + 3, not 5 + 1
    expect(gridColumns(6, 1000, 160, 12, false)).toBe(5);
    expect(gridColumns(6, 1000, 160, 12, true)).toBe(3);
    expect(gridColumns(6, 100, 160, 12, true)).toBe(1);
    expect(gridColumns(2, 1000, 160, 12, true)).toBe(2);
  });

  it('puts each cell of a masonry into the shortest column so far', () => {
    expect(masonryColumns(700, 330, 16)).toBe(2);
    expect(masonryColumns(200, 330, 16)).toBe(1);
    expect(masonry([100, 50, 70, 10], 2, 16)).toEqual({ columns: [0, 1, 1, 0], tops: [0, 0, 66, 116], height: 136 });
    expect(masonry([], 3, 16).height).toBe(0);
  });

  it('starts with the slots done and ends with the session', () => {
    const tiles = statTiles(summary(), t, 10_000);
    expect(tiles[0]).toMatchObject({ label: t.dashboard.finished, value: '1 / 3' });
    expect(tiles.at(-1)!.label).toBe(t.dashboard.session);
    expect(tiles.map(({ label }) => label)).toContain(t.dashboard.hints);
  });
});

describe('a summary', () => {
  it('replaces an older one, or one of another run', () => {
    expect(summary().replaces(null)).toBe(true);
    expect(summary({ version: 2 }).replaces(summary())).toBe(true);
    expect(summary().replaces(summary({ version: 2 }))).toBe(false);
    expect(summary({ startedAt: 9 }).replaces(summary({ version: 2 }))).toBe(true);
    expect(summary({ finishedAt: 9 }).replaces(summary({ version: 2 }))).toBe(true);
  });

  it('has the connection loaded again with its slots or its end, and a slot only with its own numbers', () => {
    expect(summary().reloadsConnection(null)).toBe(false);
    expect(summary().reloadsConnection(summary({ version: 2 }))).toBe(false);
    expect(summary().reloadsConnection(summary({ players: [] }))).toBe(true);
    expect(summary({ finishedAt: 9 }).reloadsConnection(summary())).toBe(true);
    const other = summary({
      version: 2,
      players: [world(1, 'Alice', 'Alice', 11, 'online'), ...base.players.slice(1)],
    });
    expect(other.sameSlot(summary(), 1)).toBe(false);
    expect(other.sameSlot(summary(), 2)).toBe(true);
  });
});

describe('the people', () => {
  const names = (sort: PeopleSort) => peopleCards(summary(), t, 0, sort, true).map(({ name }) => name);

  it('come sorted by name, progress or activity, their slots alike', () => {
    expect(names('PLAYER')).toEqual(['Alice', 'Bob']);
    expect(names('PROGRESS')).toEqual(['Bob', 'Alice']);
    expect(names('ACTIVITY')).toEqual(['Bob', 'Alice']);
    expect(peopleCards(summary(), t, 0, 'ACTIVITY', true)[1]!.worlds.map(({ slot }) => slot)).toEqual([2, 1]);
  });

  it("come sorted by their slots' names or progress, the next slot where the first are alike", () => {
    const players = [
      world(1, 'Alice-Zelda', 'Alice', 100, 'complete'),
      world(2, 'Alice-Metroid', 'Alice', 20, 'online'),
      world(3, 'Bob-Kirby', 'Bob', 100, 'complete'),
      world(4, 'Bob-Tetris', 'Bob', 40, 'online'),
      world(5, 'Cleo-Hades', 'Cleo', 90, 'online'),
    ];
    const people = [player('Alice', [1, 2], 60), player('Bob', [3, 4], 70), player('Cleo', [5], 90)];
    const cards = (sort: PeopleSort) => peopleCards(summary({ people, players }), t, 0, sort, true);
    expect(cards('SLOT').map(({ name }) => name)).toEqual(['Cleo', 'Bob', 'Alice']);
    expect(cards('SLOT')[2]!.worlds.map(({ slot }) => slot)).toEqual([2, 1]);
    expect(cards('SLOT_PROGRESS').map(({ name }) => name)).toEqual(['Bob', 'Alice', 'Cleo']);
    expect(cards('PROGRESS').map(({ name }) => name)).toEqual(['Cleo', 'Bob', 'Alice']);
    expect(peopleSorts(t).map(({ value }) => peopleSort(value))).toEqual(peopleSorts(t).map(({ value }) => value));
    expect(peopleSort('later')).toBe('PLAYER');
  });

  it('have oneself first where asked for, the others in their order', () => {
    const people = [player('Alice', [1, 2], 15), player('Bob', [3], 30, { userId: 'u-bob' })];
    const names = (first: string | null) =>
      peopleCards(summary({ people }), t, 0, 'PLAYER', true, first).map(({ name }) => name);
    expect(names(null)).toEqual(['Alice', 'Bob']);
    expect(names('u-bob')).toEqual(['Bob', 'Alice']);
    expect(names('u-eve')).toEqual(['Alice', 'Bob']);
  });

  it("drop their name in front of their slots'", () => {
    expect(shortSlotName('Alice-HK', 'Alice')).toBe('HK');
    expect(shortSlotName('AliceHK', 'Alice')).toBe('AliceHK');
    expect(shortSlotName('Alice', 'Alice')).toBe('Alice');
    expect(shortSlotName('Bob', null)).toBe('Bob');
  });

  it('have the goal flag on the dashboard, not in their panel', () => {
    const [alice] = peopleCards(summary(), t, 0, 'PLAYER', true);
    expect(alice!.worlds[1]!.status).toMatchObject({ icon: 'FLAG', color: 'var(--c-ok)' });
    expect(personPanel(summary(), 'Alice', t, 0, true)!.worlds[1]!.status.icon).toBeNull();
    expect(personPanel(summary(), 'Carol', t, 0, true)).toBeNull();
  });

  it('have no bar of progression checks until they are known', () => {
    const [alice] = peopleCards(summary(), t, 0, 'PLAYER', true);
    expect(alice!.worlds[0]!.bars).toEqual({
      checks: 0.1,
      checksValue: '100 / 1,000',
      progression: null,
      progressionValue: '…',
    });
  });

  /** Alice's card of these slots: the count its pill of `icon` shows. */
  const card = (slots: Json[], logicRunning = true) => {
    const players = slots.map((slot, i) => world(i + 1, `Alice-${i}`, 'Alice', 10, 'online', slot));
    const shown = summary({
      people: [
        player(
          'Alice',
          players.map(({ slot }) => slot),
          10,
        ),
      ],
      players,
    });
    return peopleCards(shown, t, 0, 'PLAYER', logicRunning)[0]!;
  };
  const pill = (slots: Json[], icon: string, logicRunning = true) =>
    card(slots, logicRunning).pills.find((one) => one.icon === icon);

  it('show a goal in reach unless the slot is done or locked, or its logic may be wrong', () => {
    const inReach = (rest: Json) => pill([{ finishable: true, ...rest }], 'FLAG_OPEN') !== undefined;
    for (const status of ['online', 'idle', 'not_started']) expect(inReach({ status })).toBe(true);
    for (const status of ['goal', 'complete', 'released', 'locked']) expect(inReach({ status })).toBe(false);
    for (const rest of [
      { finishable: false },
      { finishable: null },
      { logicMismatch: 'no fit' },
      { logicMismatch: '' },
    ]) {
      expect(inReach(rest)).toBe(false);
    }
    const slots = [
      { finishable: true },
      { finishable: true, status: 'goal' },
      {},
      { finishable: true, status: 'idle' },
    ];
    expect(pill(slots, 'FLAG_OPEN')!.text).toBe('2');
  });

  it("show whose the available count is, and whether it's the last known", () => {
    const counted = (...packs: (boolean | null)[]) => packs.map((availablePack) => ({ available: 3, availablePack }));
    const [live, lastKnown] = [{ color: 'var(--c-ok)' }, { color: 'var(--c-muted)' }];
    // The pack's as soon as one is, live as soon as one of those is, whatever the session's logic does
    for (const logicRunning of [true, false]) {
      const shown = (...packs: (boolean | null)[]) => pill(counted(...packs), 'SIGNPOST', logicRunning);
      expect(shown(null, false, true)).toMatchObject({ mark: 'MAP', ...live });
      expect(shown(null, false)).toMatchObject({ mark: 'MAP', text: '6', ...lastKnown });
    }
    expect(pill(counted(null, null), 'SIGNPOST')).toMatchObject({ mark: null, ...live });
    expect(pill(counted(null), 'SIGNPOST', false)).toMatchObject({ mark: null, ...lastKnown });
    expect(pill([{}], 'SIGNPOST')).toBeUndefined();
  });

  it("warn of every slot whose logic doesn't fit, with its reason where there is one", () => {
    const tip = (...reasons: (string | null)[]) =>
      pill(
        reasons.map((logicMismatch) => ({ available: 1, logicMismatch })),
        'SIGNPOST',
      )!;
    expect(tip(null, null).warning).toBe(false);
    expect(tip(null, 'no fit')).toMatchObject({ warning: true, tip: t.dashboard.availableMismatch('Alice-1: no fit') });
    expect(tip('', 'no fit').tip).toBe(t.dashboard.availableMismatch('Alice-0\nAlice-1: no fit'));
    expect(tip('', '', null).tip).toBe(t.dashboard.availableMismatch(''));
  });
});

describe("a slot's detail", () => {
  const detail = (rest: Json) =>
    decodePlayerDetail(
      JSON.stringify({
        slot: 1,
        name: 'Link',
        game: 'Game',
        items: [],
        missing: ['A', 'B', 'C'],
        checked: 0,
        total: 3,
        available: 1,
        availableLocations: ['B'],
        ...rest,
      }),
    )!;

  it("lists the pack's checks where they count, else the session's logic's", () => {
    const pack = { packAvailableLocations: ['A', 'C'], availablePack: true };
    expect(detail(pack)).toMatchObject({ byPack: true, packLive: true, availableTotal: 2, restTotal: 1 });
    expect(detail({})).toMatchObject({ byPack: false, packLive: false, availableTotal: 1, restTotal: 2 });
    // The pack reaches none: an empty list, not the session's logic's
    expect(detail({ packAvailableLocations: [] })).toMatchObject({ byPack: true, availableTotal: 0, restTotal: 3 });
    expect(detail({ ...pack, availableBy: 'OURS' })).toMatchObject({ byPack: false, availableTotal: 1 });
    expect(detail({ ...pack, availableBy: 'PACK' })).toMatchObject({ byPack: true, availableTotal: 2 });
    expect(detail({ available: null }).availableUnknown).toBe(true);
  });

  it("has the summary's percentage, which counts the goal too, and none without it", () => {
    const slot = detail({ checked: 10, total: 10 });
    const shown = summary({ players: [world(1, 'Link', 'Link', 90.9, 'online')] });
    expect(playerPanel(slot, shown, t, 0, true).heading).toBe('Game · 10 / 10 checks · 90.9%');
    expect(playerPanel(slot, null, t, 0, true).heading).toBe('Game · 10 / 10 checks');
  });
});

describe('the last activity', () => {
  const NOW = 10 * 3_600_000;
  const seen = (status: string, rest: Json) => {
    const players = [world(3, 'Bob', 'Bob', 30, status, rest)];
    const card = peopleCards(summary({ players }), t, NOW, 'PLAYER', true).find(({ name }) => name === 'Bob')!;
    return [card.worlds[0]!.stateTime, card.worlds[0]!.lastSeen, card.lastOnline];
  };
  const times = { lastCheckAt: NOW - 7_200_000, lastOnlineAt: NOW - 3_600_000 };

  it("is a slot's last check and connection, a player's last connection", () => {
    expect(seen('idle', times)).toEqual([null, 'last check 2h ago · last online 1h ago', 'last online 1h ago']);
    expect(seen('goal', { ...times, goalAt: NOW - 60_000 })[0]).toBe('1m ago');
    // A release may have made the last check
    expect(seen('released', times)[1]).toBe('last online 1h ago');
    // Connected now, or never
    expect(seen('online', { ...times, lastOnlineAt: null })).toEqual([null, 'last check 2h ago', null]);
    expect(seen('not_started', {})).toEqual([null, null, null]);
  });
});

describe('the hints', () => {
  it('are filtered by person, slot and state', () => {
    const rows = (...filters: [string | null, string | null, string]) =>
      hintRows(summary(), t, ...filters).map(({ receiver }) => receiver);
    expect(rows(null, null, 'OPEN')).toEqual(['Alice']);
    expect(rows(null, null, 'ALL')).toEqual(['Alice', 'Bob']);
    expect(rows('Alice', null, 'PRIORITY')).toEqual(['Alice']);
    expect(rows(null, 'Alice-2', 'FOUND')).toEqual(['Bob']);
    expect(hintWorlds(summary(), 'Alice')).toEqual(['Alice', 'Alice-2']);
  });

  it('tell the keys from other items', () => {
    for (const name of [
      'Key to Alice',
      'Boat to Alice',
      'Key 2 to Alice',
      'Keys to Alice and Bob',
      'Boats 3 to A and B',
      'Key and Boat for Alice and Zed',
      'Key 2 and Boat 2 for Alice and Zed',
    ]) {
      expect(isKey(name), name).toBe(true);
    }
    for (const name of ['Sword', 'Keystone', 'Key', 'Key to', 'Boat Shoes', 'Small Key', 'Skeleton Key to the City']) {
      expect(isKey(name), name).toBe(false);
    }
  });
});

describe('the feed', () => {
  const live = (after: number, slots: number[] | null, kind: string, q = '') =>
    liveEvents(summary(), after, slots, kind, q).map(({ id }) => id);

  it('takes the events newer than its list, under its filters, newest first', () => {
    expect(live(1, null, 'all')).toEqual([3, 2]);
    expect(live(1, [3], 'all')).toEqual([2]);
    expect(live(0, null, 'items')).toEqual([2]);
    expect(live(0, null, 'all', ' mothwing')).toEqual([2]);
    expect(live(0, null, 'nonsense')).toEqual([3, 2, 1]);
    expect(live(3, null, 'all')).toEqual([]);
    expect(summary().newestEvent).toBe(3);
  });

  it('has a date where another day begins', () => {
    const [newer, older] = liveEvents(summary(), 1, null, 'all', '');
    const day = 86_400_000;
    expect(feedDay(older!, newer!, 9 * day, t)).toBeNull();
    // The first line: against now
    expect(feedDay(newer!, null, 300, t)).toBeNull();
    expect(feedDay(newer!, null, 2 * day, t)).toBe(t.day(300));
  });

  it("names whom an item went to, the item in its kind's colour, and where it was", () => {
    const [goal, item] = liveEvents(summary(), 1, null, 'all', '');
    const line = feedLine(item!, t);
    expect(line).toMatchObject({ color: 'var(--c-progression)', icon: null, location: 'Greenpath Stag' });
    expect(line.parts.map(({ text }) => text).join('')).toBe('Alice sent Mothwing Cloak to Bob');
    expect(line.parts).toContainEqual(part('Mothwing Cloak', { weight: 600, color: 'progression' }));
    expect(feedLine(goal!, t)).toMatchObject({ icon: 'FLAG', highlight: true });
    // A release that came with the goal says so, one by hand doesn't
    const release = (afterGoal: boolean) =>
      feedLine({ ...goal!, data: { ...goal!.data, type: 'release', afterGoal } }, t);
    expect(release(true)).toMatchObject({ icon: 'FLAG', highlight: true });
    expect(release(true).parts.map(({ text }) => text).join('')).toContain('completed their goal and released');
    expect(release(false)).toMatchObject({ icon: null, highlight: false });
  });

  it("is about its own slot's game, else the finder's", () => {
    const slot = (event: Json) => {
      const events = [{ id: 1, ts: 0, type: 'item', sender: 2, receiver: 3, ...event }];
      return decodeEventRange(JSON.stringify({ total: 1, from: 0, events }))!.rows[0]!.slot;
    };
    expect(slot({})).toBe(2);
    expect(slot({ slot: 4 })).toBe(4);
    expect(slot({ sender: null, finder: 5 })).toBe(5);
    expect(slot({ slot: 0 })).toBeNull();
    expect(slot({ sender: null })).toBeNull();
  });

  it("fills a template's marks, the rest its words", () => {
    const parts = templateParts('{a} and {b}!', { a: part('A', { weight: 700 }), b: part('B') });
    expect(parts.map(({ text }) => text)).toEqual(['A', ' and ', 'B', '!']);
    expect(parts[0]!.weight).toBe(700);
    expect(fillTemplate('{a} and {b}', { a: 'x', b: 'y' })).toBe('x and y');
  });
});

describe('the layout', () => {
  it('puts the tiles beside the connection and the feed beside the players only where wide', () => {
    // Wide: a player's connection with the bridge open takes 720, the tiles keep at least three columns beside it
    expect(dashboardLayout(1400, 1344, true, true, true, 'RIGHT')).toMatchObject({
      statsBeside: true,
      connectionWidth: 720,
      connectionTwoColumns: true,
      feedSide: true,
      feedFirst: false,
      feedWidth: 440,
      feedAfterPeople: false,
      feedAtEnd: false,
      feedPlaceable: true,
    });
    // Not playing: the narrow connection, one column; the feed on the left
    expect(dashboardLayout(1400, 1344, false, true, true, 'LEFT')).toMatchObject({
      connectionWidth: 420,
      connectionTwoColumns: false,
      feedFirst: true,
    });
    // Too little room beside the wide connection: above the tiles, as wide as the page
    expect(dashboardLayout(1150, 1100, true, true, true, 'BELOW')).toMatchObject({
      statsBeside: false,
      connectionWidth: null,
      connectionTwoColumns: true,
      feedAtEnd: true,
      feedMaxHeight: 520,
    });
    // A phone: right after the players, its place isn't offered; the hints in two lines
    expect(dashboardLayout(390, 358, true, false, true, 'RIGHT')).toMatchObject({
      feedSide: false,
      feedAfterPeople: true,
      feedPlaceable: false,
      hintsCompact: true,
      feedMaxHeight: 640,
    });
    expect(dashboardLayout(1400, 1344, true, true, false, 'RIGHT')).toMatchObject({
      feedSide: false,
      feedAfterPeople: false,
      feedAtEnd: false,
    });
    // A quarter of the column, from 440 to 640
    expect(dashboardLayout(2100, 2000, true, true, true, 'RIGHT').feedWidth).toBe(500);
    expect(dashboardLayout(4100, 4000, true, true, true, 'RIGHT').feedWidth).toBe(640);
  });

  it('keeps the floating feed at the bottom right until moved, and inside the window', () => {
    const bottomRight = { x: 1280 - 440 - 8, y: 800 - 560 - 8, width: 440, height: 560 };
    expect(floatingPlace(1280, 800, false, 44, null)).toEqual(bottomRight);
    for (const other of ['left', '1,2,3']) expect(floatingPlace(1280, 800, false, 44, other)).toEqual(bottomRight);
    // Folded: only its head, still at the bottom
    expect(floatingPlace(1280, 800, true, 44, null).y).toBe(800 - 44 - 8);
    expect(floatingPlace(1280, 800, false, 44, ' 12.5 , 30 ')).toMatchObject({ x: 12.5, y: 30 });
    expect(floatingPlace(1280, 800, false, 44, '-50,5000')).toMatchObject({ x: 8, y: 800 - 560 - 8 });
    expect(floatingPlace(300, 400, false, 44, '100,100')).toEqual({ x: 8, y: 8, width: 284, height: 384 });
    expect(feedAtSetting(120.7, 48.2)).toBe('120,48');
  });

  it('floats the pinned feed over the panel, the spoiler log, the account and a dashboard showing it', () => {
    expect([feedDocked(true, false), feedDocked(true, true), feedDocked(false, false)]).toEqual([true, false, false]);
    const on = (hash: string, visible: boolean, pinned = true) => floatingFeedOn(parseRoute(hash), visible, pinned);
    expect([on('#/Testrun', true), on('#/Testrun', false), on('#/Testrun', true, false)]).toEqual([true, false, false]);
    for (const hash of ['#/manage', '#/Testrun/spoiler', '#/games', '#/settings']) expect(on(hash, false), hash).toBe(true);
    for (const hash of ['#/', `#/watch/${'x'.repeat(20)}`]) expect(on(hash, true), hash).toBe(false);
  });
});

describe('the top card', () => {
  const d = t.dashboard;

  it('says the seed, the server and the hint mode, else that it connects', () => {
    expect(heroSummary(summary(), t, true)).toMatchObject({
      meta: [t.frame.seed('12345'), t.frame.archipelago('0.6.4'), t.frame.hintMode(true, 0, true)],
      percent: '30.0%',
      checks: t.frame.ofChecksDone('60', '200'),
      fraction: 0.3,
    });
    const picks = summary({ hintSettings: { pointHints: false, autoHints: false, picks: 2 } });
    expect(heroSummary(picks, t, true).meta).toContain('own hints (2)');
    expect([picks.hintPicks, picks.showHints]).toEqual([2, true]);
    expect(heroConnecting(t)).toEqual([t.frame.connecting]);
  });

  it("says the game server's state and the logic's", () => {
    const pills = (rest: Json, open = true) => heroSummary(summary(rest), t, open).pills;
    const [server, logic] = pills({ logic: { status: 'running' } });
    expect(server).toMatchObject({ text: d.statusPill(d.gameServer, d.pillLive), dot: 'var(--c-live-dot)' });
    expect(logic).toMatchObject({ text: d.statusPill(d.logic, d.logicShort('running')), tip: d.logicTip('running') });
    // The stream away: reconnecting, whatever the summary says
    expect(pills({}, false)).toMatchObject([
      { text: d.statusPill(d.gameServer, d.pillReconnecting), dot: 'var(--c-offline-dot)' },
    ]);
    expect(pills({ connected: false, serverAsleep: true })[0]!.text).toBe(d.statusPill(d.gameServer, d.pillAsleep));
    const building = pills({ logic: { status: 'starting' }, spoilerCompleting: true });
    expect(building.map(({ working }) => working)).toEqual([true, false, true]);
    expect(pills({ finishedAt: 5 })).toEqual([]);
  });

  it('has its notices and the finish banner', () => {
    const notices = (rest: Json) => dashboardNotices(summary(rest), t);
    const lost = { connected: false, error: 'nope', errorRefused: true };
    expect(notices({})).toEqual([]);
    expect(notices({ serverAsleep: true })).toEqual([d.serverAsleep]);
    expect(notices({ ...lost, managerUnavailable: true })).toEqual([
      t.problems.trackerError(true, 'nope'),
      d.managerUnavailable,
    ]);
    expect(notices({ ...lost, finishedAt: 5 })).toEqual([]);

    const banner = (rest: Json, now: number, admin = true) => finishBanner(summary(rest), t, now, admin);
    expect(banner({}, 0)).toBeNull();
    expect(banner({ finishesAt: 200_000 }, 75_000)).toMatchObject({
      finished: false,
      line: t.finish.endsIn('2:05'),
      color: 'var(--c-key)',
      endable: true,
    });
    expect(banner({ finishesAt: 1 }, 300_000, false)).toMatchObject({ line: t.finish.endsIn('0:00'), endable: false });
    // Paused: not everything done; ended: every check and goal
    expect(banner({ finishedAt: 9 }, 0)).toMatchObject({ title: t.finish.paused, endable: false });
    expect(banner({ finishedAt: 9, totals: { ...base.totals, checked: 200, percent: 100 } }, 0)!.title).toBe(t.finish.ended);
    // Its animation: once every slot was done, whatever the percentage
    const players = (status: string) => ['complete', 'goal', 'released', status].map((s, i) => world(i, 'X', 'X', 50, s));
    expect(banner({ finishedAt: 9, players: players('goal') }, 0)).toMatchObject({ finale: true, title: t.finish.paused });
    expect(banner({ finishedAt: 9, players: players('idle') }, 0)!.finale).toBe(false);
    expect(banner({ finishesAt: 9, players: players('goal') }, 0)!.finale).toBe(false);
  });
});

describe('*Your connection*', () => {
  const c = t.connection;
  const slot = (name: string, rest: Json = {}) => ({ name, game: 'Game', password: 'pw', ...rest });
  const files = decodeSlotFiles(
    JSON.stringify({
      files: ['AP_1_P1_Alice.apsm', '..'].map((name) => ({ name, slot: 1, slotName: 'Alice', size: 900 })),
    }),
  );
  const card = (
    slots: Json[],
    { server = 'a:1', mine = true, role = 'player' as string | null, picked = null as string | null } = {},
    of = summary(),
  ) =>
    connectionCard(
      t,
      'Alice',
      'Testrun',
      decodeConnection(JSON.stringify({ server, slots })),
      files,
      of,
      mine,
      role,
      picked,
    );

  it("offers the server's address in its parts", () => {
    const copies = (server: string) => card([], { server }).copies.map(({ target }) => target);
    const host = 'testrun.example.org';
    expect(copies(`${host}:443`)).toEqual([`${host}:443`, host, '443', `wss://${host}:443`]);
    expect(copies(host)).toEqual([host, host, '443', `wss://${host}`]);
    const local = 'ws://localhost:38281/testrun';
    expect(copies(local)).toEqual([local, 'localhost', '38281', local]);
    expect(copies('ws://localhost/testrun')[2]).toBe('80');
    expect(card([]).copies.map(({ label }) => label)).toEqual([c.copyAsShown, c.copyHost, c.copyPort, c.copyWss]);
  });

  it('shows the slot picked, else the one played last', () => {
    const slots = [slot('Alice'), slot('Alice-2')];
    const idle = summary({ players: base.players.map((one) => ({ ...one, online: false })) });
    expect(card(slots, {}, idle).slot!.name).toBe('Alice-2');
    expect(card(slots, { picked: 'Alice' }, idle).slot!.name).toBe('Alice');
    // Online now counts first
    expect(card(slots).slot!.name).toBe('Alice');
    // A hosted slot only if there is nothing else
    const hosted = slot('Hosted', { hosted: true, password: '' });
    expect(card([hosted, slots[0]!]).slot!.name).toBe('Alice');
    expect(card([hosted]).slot!.name).toBe('Hosted');
    expect(card([]).slot).toBeNull();
  });

  it('says what there is in place of a slot, and the role', () => {
    const note = (mine: boolean, role: string | null) => card([], { mine, role }).note;
    expect(note(false, 'watcher')).toBe(c.watcherNote);
    expect(note(false, 'support')).toBe(c.supportNote);
    expect(note(false, null)).toBe(c.notPlaying);
    expect(note(true, 'player')).toBe(c.slotsAppear);
    expect(card([slot('Alice')], { role: 'manager' })).toMatchObject({
      note: null,
      role: { color: 'var(--c-accent)' },
    });
    expect(card([slot('Alice')]).role).toBeNull();
  });

  it("has a slot's fields and files unless they wait for its key", () => {
    const shown = (rest: Json, mine = true) => card([slot('Alice', rest)], { mine }).slot;
    const file = { name: 'AP_1_P1_Alice.apsm', path: '/api/sessions/Testrun/files/AP_1_P1_Alice%2Eapsm' };
    // A name the browser would resolve can't be asked for
    expect(shown({})).toMatchObject({
      note: null,
      warn: false,
      fields: true,
      files: [file, { name: '..', path: null }],
    });
    expect(shown({ locked: true, password: '' })).toMatchObject({
      note: c.lockedNote,
      warn: true,
      fields: false,
      files: null,
    });
    const hosted = shown({ hosted: true, password: '' }, false)!;
    expect(hosted).toMatchObject({ note: c.hostedNote, fields: false });
    expect(hosted.files).toHaveLength(2);
    expect(shown({ hosted: true }, false)!.note).toBe(c.hostedManagerNote);
  });

  it("lists the bridge's downloads by system, x86 first, and what to check them by", () => {
    const downloads = [
      ['linux', 'arm64'],
      ['macos', 'arm64'],
      ['linux', 'amd64'],
      ['macos', 'amd64'],
    ].map(([os, arch]) => ({ os: os!, arch: arch!, file: `bridge-${os}-${arch}`, bytes: 1 }));
    const view = bridgeView({ version: '1', downloads, signed: true }, t);
    expect(view.rows).toEqual([
      {
        system: 'macOS',
        builds: [
          { label: 'Intel', target: '/downloads/bridge/bridge-macos-amd64' },
          { label: 'Apple Silicon', target: '/downloads/bridge/bridge-macos-arm64' },
        ],
      },
      expect.objectContaining({ system: 'Linux' }),
    ]);
    expect(view.checks).toHaveLength(3);
    expect(bridgeView({ version: null, downloads, signed: false }, t).checks).toHaveLength(1);
    expect(bridgeTip(t)).toHaveLength(6);
  });

  it("shows the fingerprint of the bridge's own signing key", () => {
    // `<principal> <options> ssh-ed25519 <key>`; as ssh-keygen -l: the SHA-256 of the key, in base64 without padding
    const line = readFileSync(fileURLToPath(new URL('../../../../../bridge/signing-key.pub', import.meta.url)), 'utf8');
    const key = /ssh-ed25519\s+(\S+)/.exec(line)![1]!;
    const hash = createHash('sha256').update(Buffer.from(key, 'base64')).digest('base64');
    const { fingerprint } = bridgeView({ version: null, downloads: [], signed: true }, t);
    expect(fingerprint).toBe(`SHA256:${hash.replace(/=+$/, '')}`);
  });
});

describe("the watchers' card", () => {
  const people = [
    { id: 'u1', name: 'Bob', role: 'watcher' },
    { id: 'u2', name: 'Carol', role: 'watcher', slots: ['Carol', 'Carol-2'], deleted: true },
  ];
  const watchers = (some: Json[]) => decodeWatchers(JSON.stringify({ people: some }))!;

  it('waits, says nobody, or counts, and has a row for each', () => {
    expect(watchersSubtitle(t, null)).toBe('…');
    expect(watchersSubtitle(t, watchers([]))).toBe(t.people.nobodyWatches);
    expect(watchersSubtitle(t, watchers(people))).toBe('2 watching');
    expect(watchers(people).rows(t)).toMatchObject([
      { name: 'Bob', account: 'Account u1', role: 'Watcher', slots: null, takeAway: 'Remove the role Watcher?' },
      { name: 'Carol (deleted)', deleted: true, slots: 'Carol, Carol-2' },
    ]);
  });

  it('adds the account picked, or an address typed, which wins and must be valid', () => {
    expect(watcherAdd(t, 'u1', '', false)).toEqual({
      byAddress: false,
      ready: true,
      body: '{"userId":"u1"}',
      label: 'Add',
    });
    expect(watcherAdd(t, null, '', false).ready).toBe(false);
    expect(watcherAdd(t, 'u1', '', true)).toMatchObject({ ready: false, label: 'Adding…' });
    expect(watcherAdd(t, 'u1', '  dave@EXAMPLE.org ', false)).toEqual({
      byAddress: true,
      ready: true,
      body: '{"email":"dave@example.org"}',
      label: 'Invite',
    });
    expect(watcherAdd(t, null, 'dave@', false).ready).toBe(false);
  });

  it('says what was added', () => {
    const choices = decodeWatcherChoices('[{"id":"u1","name":"Bob"},{"id":"u2","email":"erin@example.org"}]');
    expect(watcherAdded(t, choices, 'u1', '')).toBe('Bob is watcher now.');
    expect(watcherAdded(t, choices, 'u2', '')).toBe('erin@example.org is watcher now.');
    expect(watcherAdded(t, choices, null, 'dave@Example.org')).toBe(
      'Invited dave@example.org as watcher: the link works for 7 days.',
    );
  });

  it('says whether the share link is on, since when and by whom', () => {
    const line = (link: Json) => decodeShareLink(JSON.stringify(link))!.line(t);
    expect(line({})).toBe('off');
    expect(line({ on: true, createdBy: 'Bob', createdAt: 5 })).toBe(`on since ${t.date(5)}, created by Bob`);
    expect(line({ on: true })).toBe('on since …');
    expect(shareLinkUrl('https://example.org/', 'abc')).toBe('https://example.org/#/watch/abc');
  });
});
