// While shared moves to TypeScript: a session's dashboard, the feed, the long lists, the watchers and the spoiler log
// against the Kotlin library's own, called with the same. Goes with the Kotlin modules.
import * as kotlin from '@randogeddon/shared';
import { describe, expect, it } from 'vitest';
import * as app from '../shared.ts';
import { SESSION_ROLES } from './codes.ts';
import { both, each, fixture, NOW, ours, sameOf, spoilt, TEXTS, theirs } from './kotlin-compare.ts';
import { counts, cut, GAMES, type Json, lacking, PEOPLE, random, read, sessionOf } from './kotlin-random.ts';

const FIXTURES = ['summary', 'summary-updated'].map((name) => JSON.parse(fixture(name)) as Json);
const SESSIONS = [...FIXTURES, ...Array.from({ length: 120 }, (_, i) => sessionOf(i))];

/** Everything the dashboard shows of a summary, in one language. */
function shows(a: unknown, b: unknown, t: app.Texts, said: string): void {
  const same = (name: string, ...rest: unknown[]) => sameOf(name, [a, ...rest], [b, ...rest], said);
  same('statTiles', t, NOW);
  same('dashboardNotices', t);
  for (const yes of [true, false]) {
    same('heroSummary', t, yes);
    same('finishBanner', t, NOW, yes);
    for (const sort of ['PLAYER', 'PROGRESS', 'ACTIVITY', 'other']) same('peopleCards', t, NOW, sort, yes);
    for (const name of [...PEOPLE, 'Testplayer']) same('personPanel', name, t, NOW, yes);
  }
}

describe('a session', () => {
  it('shows the same in any state', () => {
    SESSIONS.forEach((json, i) => {
      const [a, b] = read('decodeSummary', json);
      const [theirValues, ourValues] = both(a, b);
      expect(ourValues, `session ${i}`).toEqual(theirValues);
      for (const t of TEXTS) shows(a, b, t, `session ${i}`);
    });
  });

  it('shows the same of an answer without one of its fields', () => {
    const [t] = TEXTS;
    let shown = 0;
    for (const session of [FIXTURES[0]!, sessionOf(3), sessionOf(8)]) {
      for (const json of lacking(cut(session, 6))) {
        const text = JSON.stringify(json);
        const [a, b] = [theirs.decodeSummary!(text), ours.decodeSummary!(text)];
        if (a == null) continue;
        expect(b).not.toBeNull();
        shows(a, b, t!, text.slice(0, 200));
        shown++;
      }
    }
    expect(shown).toBeGreaterThan(200);
  });

  it('lists the same hints', () => {
    for (const json of SESSIONS) {
      const [a, b] = read('decodeSummary', json);
      for (const person of [null, 'Alice', 'bob', 'nobody']) sameOf('hintWorlds', [a, person], [b, person]);
      for (const t of TEXTS) {
        for (const [person, world] of [
          [null, null],
          ['Alice', null],
          [null, 'bob'],
          ['bob', 'Alice-HK'],
        ]) {
          for (const { value } of [...app.hintStates(t), { value: 'other' }]) {
            const rest = [t, person, world, value];
            sameOf('hintRows', [a, ...rest], [b, ...rest]);
          }
        }
      }
    }
    each('hintStates', TEXTS);
  });

  it('takes the same live events, each written the same', () => {
    let lines = 0;
    for (const json of SESSIONS) {
      const [a, b] = read('decodeSummary', json);
      for (const after of [-1, 4]) {
        for (const slots of [null, [], [1], [2, 4]]) {
          for (const { value } of [...app.feedKinds(TEXTS[0]!), { value: 'other one' }]) {
            for (const q of ['', ' ', ' HELLO ', 'älva', 'sword', 'none']) {
              const rest = [after, slots, value, q];
              sameOf('liveEvents', [a, ...rest], [b, ...rest], JSON.stringify(rest));
            }
          }
        }
      }
      const all = [-1, null, 'all', ''];
      const theirEvents = theirs.liveEvents!(a, ...all) as unknown[];
      const ourEvents = ours.liveEvents!(b, ...all) as unknown[];
      theirEvents.forEach((event, i) => {
        for (const t of TEXTS) sameOf('feedLine', [event, t], [ourEvents[i], t]);
        lines++;
      });
    }
    expect(lines).toBeGreaterThan(500);
    each('feedKinds', TEXTS);
  });

  it('takes the same place, is loaded anew and has the same slots by the same rules', () => {
    const variants = [0, 1, 2, 3, 4].flatMap((i) => {
      const json = sessionOf(i);
      return [
        json,
        { ...json, startedAt: 2000 },
        { ...json, version: 99 },
        { ...json, version: 0 },
        { ...json, finishedAt: 7 },
        { ...json, players: (json.players as Json[]).slice(1) },
        { ...json, players: (json.players as Json[]).map((slot) => ({ ...slot, checked: 1 })) },
      ];
    });
    const all = variants.map((json) => read('decodeSummary', json) as [kotlin.SummaryJs, app.SummaryJs]);
    for (const [a, b] of all) {
      expect(b.replaces(null)).toBe(a.replaces(null));
      expect(b.reloadsConnection(null)).toBe(a.reloadsConnection(null));
      expect(b.sameSlot(null, 1)).toBe(a.sameSlot(null, 1));
      for (const [otherA, otherB] of all) {
        expect(b.replaces(otherB)).toBe(a.replaces(otherA));
        expect(b.reloadsConnection(otherB)).toBe(a.reloadsConnection(otherA));
        for (const slot of [0, 1, 4, 99]) expect(b.sameSlot(otherB, slot)).toBe(a.sameSlot(otherA, slot));
      }
    }
  });
});

function detailOf(seed: number): Json {
  const r = random(seed);
  const missing = r.many(5, (i) => `Chest ${i}`);
  const some = () => missing.filter(() => r.yes());
  return {
    slot: r.below(4),
    name: 'Alice',
    game: r.one(...GAMES),
    items: r.many(3, () => ({ item: 'a', from: 'b', location: '', flags: 1 })),
    missing,
    checked: r.below(2000),
    total: r.one(0, 1999, 2000, 16),
    ...counts(r),
    availableLocations: some(),
    packAvailableLocations: r.one(null, undefined, some()),
    availableBy: r.maybe(r.one('PACK', 'OURS')),
    availableByChangeable: r.yes(),
    sentItems: r.many(3, () => ({ item: 'a', to: 'b', location: 'c', flags: 1 })),
    sessions: r.many(3, () => ({ start: r.ago(), end: r.one(null, NOW), implicit: r.yes() })),
  };
}

describe('a slot', () => {
  const details = [
    ...['player-1', 'player-1-pack'].map((name) => JSON.parse(fixture(name)) as Json),
    ...Array.from({ length: 150 }, (_, i) => detailOf(i)),
  ];

  it('has the same panel', () => {
    details.forEach((json, i) => {
      const [a, b] = read('decodePlayerDetail', json);
      const [theirValues, ourValues] = both(a, b);
      expect(ourValues, `detail ${i}`).toEqual(theirValues);
      const [summaryA, summaryB] = read('decodeSummary', SESSIONS[i % SESSIONS.length]);
      for (const t of TEXTS) {
        for (const logic of [true, false]) {
          sameOf('playerPanel', [a, summaryA, t, NOW, logic], [b, summaryB, t, NOW, logic], `detail ${i}`);
          sameOf('playerPanel', [a, null, t, NOW, logic], [b, null, t, NOW, logic], `detail ${i}`);
        }
      }
    });
    each('availableByBody', ['OURS', 'PACK', 'other']);
  });

  it('has every percentage the same', () => {
    const [t] = TEXTS;
    for (const total of [1, 3, 7, 16, 200, 1000, 2000]) {
      for (let checked = 0; checked <= total; checked++) {
        const [a, b] = read('decodePlayerDetail', {
          slot: 1,
          name: 'a',
          game: 'b',
          items: [],
          missing: [],
          checked,
          total,
        });
        sameOf('playerPanel', [a, null, t, NOW, true], [b, null, t, NOW, true], `${checked} of ${total}`);
      }
    }
  });

  it('has the same maps by its pack', () => {
    const [packA, packB] = [theirs.decodePackMap!(fixture('pack-map')), ours.decodePackMap!(fixture('pack-map'))];
    const [logicA, logicB] = [
      theirs.decodePackLogic!(fixture('pack-logic')),
      ours.decodePackLogic!(fixture('pack-logic')),
    ];
    for (const json of details.slice(0, 12)) {
      const [a, b] = read('decodePlayerDetail', json);
      for (const view of ['MIXED', 'PACK_LOGIC']) {
        const rest = ['RUNNING', true, TEXTS[0], '#fff'];
        const [theirView, ourView] = [
          theirs.packView!(a, packA, view, logicA, ...rest),
          ours.packView!(b, packB, view, logicB, ...rest),
        ] as { unplacedLine: string; unplaced: unknown }[];
        expect(theirView!.unplacedLine).toBeTruthy();
        expect(ourView!.unplacedLine).toBe(theirView!.unplacedLine);
        expect(JSON.stringify(ourView!.unplaced)).toBe(JSON.stringify(theirView!.unplaced));
      }
    }
  });

  it('is drawn the same by what the library still draws', () => {
    for (const json of details) {
      const [a, b] = read('decodePlayerDetail', json) as [kotlin.PlayerDetailJs, app.PlayerDetailJs];
      const [t] = TEXTS;
      expect(JSON.stringify(app.worldMap(b, t!))).toBe(JSON.stringify(kotlin.worldMap(a, t!)));
    }
    for (const json of SESSIONS) {
      const [a, b] = read('decodeSummary', json) as [kotlin.SummaryJs, app.SummaryJs];
      sameOf('blockedSlots', [a], [b]);
      sameOf('blockedLogicRunning', [a], [b]);
    }
  });
});

/** Each answer that is read the same whatever it says; `t`: with the texts first. */
const ANSWERS: [string, ...unknown[]][] = [
  ['decodeSummary', cut(FIXTURES[0]!, 3)],
  ['decodePlayerDetail', cut(JSON.parse(fixture('player-1')) as Json, 2), { ...detailOf(1), sessions: [{ start: 1 }] }],
  ['decodeEventRange', JSON.parse(fixture('events'))],
  ['decodeCheckRange', JSON.parse(fixture('checks-available')), JSON.parse(fixture('checks-missing'))],
  ['decodeReceivedItemRange', JSON.parse(fixture('items-received'))],
  ['decodeSentItemRange', JSON.parse(fixture('items-sent'))],
  ['decodeConnection', JSON.parse(fixture('connection'))],
  ['decodeSlotFiles', JSON.parse(fixture('files'))],
  ['decodeBridgeKey', JSON.parse(fixture('bridge-key'))],
  [
    'decodeGameIcons',
    JSON.parse(fixture('gameicons')),
    [
      { game: 'Celeste', image: '/a' },
      { game: 'Hollow Knight', image: 'https://a/b' },
      { game: 'A Hat in Time', image: 'c' },
    ],
  ],
  [
    'decodeWatchers',
    JSON.parse(fixture('watchers')),
    { people: SESSION_ROLES.map((role, i) => ({ id: `${i}`, name: 'bob', role, slots: ['a', 'b'], deleted: i > 1 })) },
  ],
  ['decodeWatcherChoices', JSON.parse(fixture('watcher-choices')), [{ id: 'a' }, { id: 'b', email: 'b@example.org' }]],
  ['decodeShareLink', JSON.parse(fixture('share-on')), JSON.parse(fixture('share-new')), { on: true }],
  [
    'decodeSpoiler',
    JSON.parse(fixture('spoiler')),
    {
      seedName: 's',
      pathsFrom: 3,
      spheres: [
        { number: 0, entries: ['Sword (Alice)', 'Plain', 'Odd (', ' Shield (Bob) '] },
        {
          number: 1,
          entries: ['Cave (Up): Chest (Alice): Moon (Full) (Bob)', 'A (bob): SWORD (Zed)'],
          checked: [true],
        },
        { number: 2, entries: ['A (Alice): B (Alice)'], checked: [true] },
        { number: 3, entries: [] },
      ],
    },
  ],
  ['decodeSpoilerSettings', JSON.parse(fixture('spoiler-settings')), { slots: [{ number: 1, name: 'a' }] }],
  ['decodeSpoilerLines', JSON.parse(fixture('spoiler-lines'))],
  ['decodeSpoilerFindings', JSON.parse(fixture('spoiler-findings'))],
  ['decodeSpoilerPlacements', JSON.parse(fixture('spoiler-placements'))],
  ['decodeSpoilerPaths', JSON.parse(fixture('spoiler-paths'))],
];

describe('the answers', () => {
  it.each(ANSWERS)('%s reads the same', (name, ...values) => {
    const text = (json: string) => JSON.stringify(ours[name]!(json));
    for (const json of ['', 'null', '[]', '{}', '"text"', '<html>', '[{}]']) sameOf(name, [json], [json], json);
    for (const value of values) {
      const whole = JSON.stringify(value);
      const [a, b] = both(...read(name, value));
      expect(b).toEqual(a);
      for (const one of spoilt(value)) {
        const json = JSON.stringify(one);
        // A field the app has no use for: only Kotlin minds what is in it
        if (theirs[name]!(json) == null && text(json) === text(whole)) continue;
        sameOf(name, [json], [json], json.slice(0, 300));
      }
    }
  });
});

describe('the parts of the page', () => {
  it('stand in the same places', () => {
    const widths = [0, 300, 390, 699, 700, 1099, 1100, 1150, 1400, 2000, 4000];
    each(
      'dashboardLayout',
      widths,
      widths,
      [true, false],
      [true, false],
      [true, false],
      ['RIGHT', 'LEFT', 'BELOW', ''],
    );
    each('feedPositions', TEXTS);
    each('feedPosition', [null, '', 'LEFT', 'RIGHT', 'BELOW', 'left']);
    each('feedDocked', [true, false], [true, false]);
    const at = [null, '', '120,48', ' 12.5 , 3 ', '-50,5000', 'left', '1,2,3', '1,', ',1,2', 'a,1,2'];
    each('floatingPlace', [200, 300, 1280], [300, 800], [true, false], [44], at);
    each('feedAtSetting', [120.7, -3.2, 0], [48.2]);
    each('gridColumns', [0, 1, 2, 6, 7], [100, 700.5, 1000, 1500], [160], [12], [true, false]);
    each('masonryColumns', [0, 200, 700, 1500], [330], [16]);
    each('masonry', [[], [100], [100, 50, 70, 10, 70.5, 3]], [0, 1, 2, 3], [16]);
    for (const hash of ['#/', '#/a', '#/a/spoiler', '#/manage', '#/settings', `#/watch/${'x'.repeat(20)}`]) {
      const [a, b] = [theirs.parseRoute!(hash), ours.parseRoute!(hash)];
      for (const visible of [true, false]) {
        for (const pinned of [true, false]) sameOf('floatingFeedOn', [a, visible, pinned], [b, visible, pinned], hash);
      }
    }
    each('heroConnecting', TEXTS);
    each('finishPath', ['Testrun', 'a/b'], ['end', 'cancel']);
  });

  it('say the same of the connection', () => {
    const slot = (name: string, rest: Json = {}) => ({ name, game: 'Hollow Knight', password: 'pw', ...rest });
    const slots = [
      [],
      [slot('Alice')],
      [slot('Alice'), slot('Alice-HK'), slot('bob')],
      [slot('Alice', { locked: true, password: '' })],
      [slot('Hosted', { hosted: true, password: '' }), slot('Alice-HK')],
      [slot('Hosted', { hosted: true })],
      [slot('Hosted', { hosted: true, password: '' })],
      [slot('Alice-HK', { hosted: true, locked: true })],
    ];
    const servers = ['a.example.org:443', 'a.example.org', 'ws://localhost:38281/a', 'ws://localhost/a', 'wss://a/b/c'];
    const files = ['a b.apsm', '..', '.', 'x/y'].map((name, i) => ({
      name,
      slot: 1,
      size: i * 999_999,
      slotName: 'Alice',
    }));
    const connections = slots.map((own, i) => read('decodeConnection', { server: servers[i % 5], slots: own }));
    const both1 = [[null, null], ...connections, ...servers.map((server) => read('decodeConnection', { server }))];
    for (const [connectionA, connectionB] of both1) {
      for (const [filesA, filesB] of [[null, null], read('decodeSlotFiles', { files })]) {
        for (const json of SESSIONS.slice(0, 12)) {
          const [a, b] = read('decodeSummary', json);
          for (const mine of [true, false]) {
            for (const role of [null, ...SESSION_ROLES]) {
              for (const picked of [null, 'Alice', 'gone']) {
                const [before, after] = [
                  [TEXTS[1], 'Alice', 'Testrun'],
                  [mine, role, picked],
                ];
                sameOf(
                  'connectionCard',
                  [...before, connectionA, filesA, a, ...after],
                  [...before, connectionB, filesB, b, ...after],
                );
              }
            }
          }
        }
      }
    }
    // The slot played last
    const [connectionA, connectionB] = connections[2]!;
    for (const json of SESSIONS) {
      const [a, b] = read('decodeSummary', json);
      const [before, after] = [
        [TEXTS[0], 'Alice', 'Testrun'],
        [true, 'player', null],
      ];
      sameOf(
        'connectionCard',
        [...before, connectionA, null, a, ...after],
        [...before, connectionB, null, b, ...after],
      );
    }
    const downloads = ['linux', 'macos', 'windows', 'plan9'].flatMap((os) =>
      ['arm64', 'amd64'].map((arch) => ({ os, arch, file: `${os}-${arch}`, bytes: 1 })),
    );
    const offered = [{}, { version: '1', downloads, signed: true }, { downloads: downloads.slice(0, 3) }];
    for (const json of [...offered, ...offered.flatMap((one) => [...spoilt(one)]), null, '']) {
      const text = JSON.stringify(json);
      const [a, b] = [theirs.decodeBridgeDownloads!(text), ours.decodeBridgeDownloads!(text)];
      expect(b === null, text).toBe(a == null);
      if (b !== null) for (const t of TEXTS) sameOf('bridgeView', [a, t], [b, t], text);
    }
    each('bridgeTip', TEXTS);
  });

  it('say the same of the watchers', () => {
    const [nobody, some] = [read('decodeWatchers', {}), read('decodeWatchers', JSON.parse(fixture('watchers')))];
    const choices = read('decodeWatcherChoices', [{ id: 'u1', name: 'Bob' }, { id: 'u2' }]);
    const emails = ['', '  ', ' dave@EXAMPLE.org ', 'dave@', 'A@B.c', `${'x'.repeat(250)}@a.de`];
    for (const t of TEXTS) {
      for (const [a, b] of [[null, null], nobody, some]) sameOf('watchersSubtitle', [t, a], [t, b]);
      for (const user of [null, 'u1', 'u2', 'gone']) {
        for (const email of emails) {
          for (const [a, b] of [[null, null], choices]) {
            sameOf('watcherAdded', [t, a, user, email], [t, b, user, email]);
          }
        }
      }
    }
    each('watcherAdd', TEXTS, [null, 'u1'], emails, [true, false]);
    each('watcherRoleTip', TEXTS);
    each('watchersPath', ['a', 'a/b'], ['watchers', 'share']);
    each('watcherPath', ['a'], ['u/1']);
    each('shareLinkUrl', ['https://example.org/'], ['abc']);
    each('shareLinkUnknown', TEXTS);
  });

  it('say the same of the spoiler log', () => {
    const [none, some] = [
      read('decodeSpoiler', { seedName: 's' }),
      read('decodeSpoiler', JSON.parse(fixture('spoiler'))),
    ];
    const found = [
      [null, null],
      read('decodeSpoilerFindings', { lines: [] }),
      read('decodeSpoilerFindings', { lines: [1, 5], more: true }),
    ];
    for (const t of TEXTS) {
      for (const [a, b] of [[null, null], none, some]) sameOf('spoilerSubtitleLine', [t, 'a', a], [t, 'a', b]);
      for (const [a, b] of found) {
        for (const q of ['', ' m ', 'moon']) {
          for (const searching of [true, false]) {
            for (const problem of [null, 'Too many']) {
              const rest = [1, searching, problem];
              sameOf('spoilerSearchCount', [t, q, a, ...rest], [t, q, b, ...rest]);
            }
          }
        }
      }
    }
    const texts = ['', 'Moon Pearl moon', 'aaaa', 'Straße STRASSE ıIİi ẞ', 'ΣΑΣ σας'];
    each('spoilerFindings', texts, [
      '',
      'm',
      'moon',
      'MOON',
      'aa',
      'ß',
      'ss',
      'STRASSE',
      'ase',
      'aß',
      'II',
      'İi',
      'ΑΣ',
      'ẞ ',
    ]);
    each('spoilerSlotFilters', TEXTS, [[], ['a', 'b']]);
    each('spoilerLimits');
    for (const name of ['spoilerPath', 'spoilerSettingsPath', 'spoilerHash', 'panelSpoilerHash'])
      each(name, ['a', 'A-b']);
    each('spoilerLinesPath', ['a'], [0, 300], [300]);
    each('spoilerSearchPath', ['a'], ['', ' Moon Pearl ', 'x'.repeat(120)]);
    each('spoilerListPath', ['a'], ['placements', 'paths'], [50], [50], [null, 'Alice 2', ''], [' sw&ord ', ' ']);
    each('spoilerBack', ['a'], [true, false]);
    each('spoilerOpen', [true, false, null], [true, false]);
    each('firstFindingFrom', [[], [3, 40, 90]], [0, 3, 10, 100]);
    each('stepFinding', [0, 1, 2], [-1, 1, -7], [0, 1, 3]);
  });
});

describe('a windowed list', () => {
  it('asks for, keeps and drops the same rows', () => {
    for (let seed = 0; seed < 150; seed++) {
      const r = random(seed);
      const batch = r.one(1, 5, 10);
      const [a, b] = [new kotlin.WindowedListJs(batch), new app.WindowedListJs(batch)];
      const asked: [kotlin.RangeRequestJs, app.RangeRequestJs][] = [];
      let total = r.one(0, 3, 40, 200);
      const steps: string[] = [];
      for (let step = 0; step < 60; step++) {
        const first = r.below(total + 5) - 1;
        const last = first + r.below(15);
        const what = r.one(
          'next',
          'next',
          'next',
          'answer',
          'answer',
          'failed',
          'measured',
          'drop',
          'inserted',
          'again',
        );
        steps.push(`${what} ${first} ${last}`);
        const said = `${seed}: ${steps.join(', ')}`;
        if (what === 'next') {
          const forward = r.yes();
          const [theirAsk, ourAsk] = [a.next(first, last, forward), b.next(first, last, forward)];
          expect(ourAsk && [ourAsk.from, ourAsk.count], said).toEqual(
            theirAsk ? [theirAsk.from, theirAsk.count] : null,
          );
          if (theirAsk && ourAsk) asked.push([theirAsk, ourAsk]);
        } else if (what === 'answer' || what === 'failed') {
          // Each one once, the last one asked for or an earlier one
          const [request] = asked.splice(r.yes(0.8) ? asked.length - 1 : r.below(asked.length), 1);
          if (!request) continue;
          if (what === 'failed') {
            a.failed(request[0]);
            b.failed(request[1]);
            continue;
          }
          const { from, count } = request[0];
          const rows = r.yes(0.1)
            ? []
            : Array.from({ length: Math.max(0, Math.min(count, total - from)) }, (_, i) => `r${from + i}`);
          expect(b.received(request[1], total, from, rows), said).toBe(a.received(request[0], total, from, rows));
        } else if (what === 'measured') {
          const height = r.below(200) / 4;
          a.measured(first, height);
          b.measured(first, height);
        } else if (what === 'drop') {
          expect(b.drop(first, last), said).toBe(a.drop(first, last));
        } else if (what === 'inserted') {
          const rows = r.many(3, (i) => `new${i}`);
          total += rows.length;
          a.inserted(rows);
          b.inserted(rows);
        } else if (r.yes(0.3)) {
          a.reset();
          b.reset();
        } else {
          a.refresh();
          b.refresh();
        }
        expect([b.total, b.version, b.batch], said).toEqual([a.total ?? null, a.version, a.batch]);
        expect(b.estimate, said).toBeCloseTo(a.estimate, 3);
        for (let i = -1; i < total + 5; i++) {
          if (b.row(i) !== (a.row(i) ?? null) || b.has(i) !== a.has(i)) expect.fail(`row ${i} after ${said}`);
          if (Math.abs(b.height(i) - a.height(i)) > 0.001) expect.fail(`height ${i} after ${said}`);
        }
      }
    }
  });
});
