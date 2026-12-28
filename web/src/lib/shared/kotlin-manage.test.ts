// While shared moves to TypeScript: the Session-Management panel, the cheats and a new session against the Kotlin
// library's own, called with the same. Goes with the Kotlin modules.
import { describe, expect, it } from 'vitest';
import {
  AVAILABLE_UNKNOWNS,
  CHEAT_ACTIONS,
  GAME_SERVER_STATUSES,
  GENERATION_STAGES,
  LOGIC_STATUSES,
  MINECRAFT_STATUSES,
  PLANDO_MODULES,
  SESSION_ROLES,
  SESSION_STATUSES,
} from './codes.ts';
import { both, each, fixture, NOW, ours, spoilt, TEXTS, theirs } from './kotlin-compare.ts';
import { cut, GAMES, type Json, PEOPLE, type Random, random, sessionOf } from './kotlin-random.ts';

/** What one side made and what the other did: given to a function, each side has its own. */
class Two {
  constructor(
    readonly theirs: unknown,
    readonly ours: unknown,
  ) {}
}
const NONE = new Two(null, null);

type Side = 'theirs' | 'ours';
type Methods = Record<string, (...args: unknown[]) => unknown>;
const of = (args: unknown[], side: Side) => args.map((arg) => (arg instanceof Two ? arg[side] : arg));

function compared(a: unknown, b: unknown, said: string): Two {
  const [x, y] = both(a, b);
  expect(y, said).toEqual(x);
  return new Two(a ?? null, b ?? null);
}

const worded = (args: unknown[]) =>
  args.map((arg) =>
    arg instanceof Two || (typeof arg === 'object' && !Array.isArray(arg)) ? '…' : `${arg}`.slice(0, 300),
  );

/** Both sides' `name`, saying the same. */
function say(name: string, ...args: unknown[]): Two {
  const said = `${name}(${worded(args).join(', ')})`;
  return compared(theirs[name]!(...of(args, 'theirs')), ours[name]!(...of(args, 'ours')), said);
}

/** The same method of both. */
function call(on: Two, name: string, ...args: unknown[]): Two {
  const a = (on.theirs as Methods)[name]!(...of(args, 'theirs'));
  const b = (on.ours as Methods)[name]!(...of(args, 'ours'));
  return compared(a, b, `.${name}(${worded(args).join(', ')})`);
}

/** `json` as both read it, which they do. */
function read(name: string, json: unknown, ...before: unknown[]): Two {
  const two = say(name, ...before, JSON.stringify(json));
  expect(two.theirs, name).not.toBeNull();
  return two;
}

/** Only compared with itself: Kotlin's has its own names of the states. */
function serverKey(state: Two): void {
  expect(ours.cheatServerKey!(state.ours)).toBe(
    `${theirs.cheatServerKey!(state.theirs)}`.replace(/^[A-Z_]+/, (s) => s.toLowerCase()),
  );
}

const json = (name: string) => JSON.parse(fixture(name)) as Json;
const RUNS = Array.from({ length: 80 }, (_, i) => i);
const TIMES = [0, NOW, NOW + 1_000_000_000];

function serverOf(r: Random): Json {
  return {
    status: r.one(...GAME_SERVER_STATUSES),
    seed: r.maybe('AP_1.zip'),
    since: r.maybe(r.ago()),
    lastExitCode: r.maybe(r.one(0, 1, 3)),
    restarts: r.one(0, 1, 5),
  };
}

const IDS = ['Testrun', 'Nightrun', 'a-b', 'c/d'];

function overviewOf(r: Random): Json {
  return {
    sessions: IDS.slice(0, r.below(5)).map((id) => ({
      id,
      seedName: '1234567890',
      spoilerReady: r.yes(),
      title: r.one('A title', ''),
      status: r.one(...SESSION_STATUSES),
      createdAt: r.maybe(r.ago()),
      finishedAt: r.maybe(r.ago()),
      finishedBy: r.maybe('Alice'),
      players: r.many(4, (i) => PEOPLE[i]),
      myRole: r.maybe(r.one(...SESSION_ROLES)),
      slots: r.below(5),
      percent: r.below(1001) / 10,
      goals: r.below(2),
      online: r.below(3),
      reopenUntil: r.maybe(r.one(NOW, NOW + 5000, NOW - 5000)),
      keep: r.yes(0.3),
      deletesAt: r.maybe(NOW + 99_000_000),
      server: r.maybe(serverOf(r)),
    })),
    apVersions: r.many(3, (i) => `0.6.${i}`),
    people: r.many(4, (i) => ({ id: `u-${i}`, name: r.maybe(PEOPLE[i]), email: r.maybe(`${i}@example.org`) })),
    capacity: r.below(4),
    suggestedId: 'friday-chaos',
    taken: ['hidden-run'],
    inUse: r.below(4),
    left: r.maybe(r.below(3)),
  };
}

describe('the answers', () => {
  const [t] = TEXTS;
  const ANSWERS: [string, unknown[], ...unknown[]][] = [
    ['decodeAdminOverview', [], cut(json('manage'), 1), cut(json('new-overview'), 1)],
    ['decodeAdminSession', [], json('manage-session'), { session: { id: 'a', seedName: 'b', options: {} } }],
    ['decodeGameServerState', [], json('server-state'), json('server-state-failed')],
    ['decodeManagePeople', [], json('manage-people')],
    ['decodeSpoilerRun', [], json('spoiler-run'), { progress: { level: 1, stopped: 'x' } }],
    ['decodeLogicState', [], json('logic'), { progress: { status: 'failed', problem: 'x' } }],
    ['decodeMinecraft', [], json('minecraft')],
    ['decodeUserRef', [], { id: 'a', name: 'b', email: 'c' }],
    ['decodeUserRefs', [], json('people-choices')],
    ['decodeCheatView', [], json('cheat-view')],
    ['decodeCheatNames', [], json('cheat-names')],
    ['decodeCreation', [t], json('new-creation'), json('new-failed'), json('new-created')],
  ];

  /** What an answer says in all, by the app. */
  const all = (name: string, before: unknown[], text: string) => {
    const it = ours[name]!(...before, text);
    return JSON.stringify([it, it && both(it, it)[1]]);
  };

  it.each(ANSWERS)('%s reads the same', (name, before, ...values) => {
    for (const text of ['', ' ', 'null', '[]', '{}', '"text"', '<html>', '[{}]']) say(name, ...before, text);
    for (const value of values) {
      read(name, value, ...before);
      const whole = all(name, before, JSON.stringify(value));
      for (const one of spoilt(value)) {
        const text = JSON.stringify(one);
        // A field the app has no use for: only Kotlin minds what is in it
        if (theirs[name]!(...before, text) == null && all(name, before, text) === whole) continue;
        say(name, ...before, text);
      }
    }
  });
});

describe('the panel', { timeout: 30_000 }, () => {
  it('has the same sessions', () => {
    for (const i of RUNS.slice(0, 30)) {
      const r = random(i);
      const all = read('decodeAdminOverview', overviewOf(r));
      const server = read('decodeGameServerState', serverOf(r));
      for (const picked of [null, '+new', 'gone', ...IDS]) {
        say('managePage', picked, all);
        say('managePage', picked, null);
      }
      for (const id of [null, 'gone', ...IDS]) {
        for (const one of [NONE, server]) {
          const next = call(all, 'withServer', id, one);
          for (const t of TEXTS) call(next, 'stateLines', t, id);
        }
        for (const t of TEXTS) {
          call(all, 'stateLines', t, id);
          for (const administrator of [true, false]) if (id !== null) call(all, 'entry', t, id, administrator);
        }
        if (id !== null) {
          serverKey(say('overviewServer', all, id));
          say('overviewServer', null, id);
        }
      }
      for (const t of TEXTS) say('newSessionHead', t, all);
    }
    for (const t of TEXTS) say('newSessionHead', t, null);
    say('newPage');
    say('panelLimits');
  });

  it('shows and changes the same session', () => {
    const invited = read('decodeUserRefs', [{ id: 'u-9', email: 'new@example.org' }, { id: 'u-1' }]);
    for (const i of RUNS) {
      const r = random(i);
      const total = r.one(0, 1000);
      const worlds = [...PEOPLE.slice(0, r.below(5)), '..'].map((name) => ({
        name,
        users: ['x'],
        userIds: r.many(3, () => `u-${r.below(5)}`),
        locked: r.yes(),
        random: r.yes(),
        syncLock: r.maybe(1),
        keys: r.maybe(r.one({ min: 1 }, { min: 1, max: 3 })),
        hosted: r.yes(0.3),
        direct: r.yes(0.3),
        open: r.yes(0.3),
      }));
      const session = {
        id: 'Testrun',
        seedName: '1',
        apVersion: r.maybe('0.6.4'),
        createdAt: r.maybe(r.ago()),
        options: r.maybe({
          pointHints: r.maybe(true) ?? false,
          autoHints: r.yes(),
          hintCost: r.below(30),
          releaseMode: r.one('auto', 'goal', 'disabled', 'odd'),
        }),
        worlds,
        finishesAt: r.maybe(NOW + 5000),
        finishedAt: r.one(null, NOW - 5000),
        reopenUntil: r.maybe(r.one(NOW, NOW + 5000)),
        keep: r.yes(0.3),
        keepRunning: r.yes(),
        deletesAt: r.maybe(NOW + 99_000_000),
        percent: 100,
        checked: r.one(0, 999, 1000),
        total,
      };
      const people = r.many(4, (k) => ({ id: `u-${k}`, name: r.maybe(PEOPLE[k]), email: r.maybe(`${k}@b.de`) }));
      const it = read('decodeAdminSession', { session: r.yes(0.95) ? session : null, people });
      const slots = (it.ours as { slots(t: unknown): unknown[] }).slots(TEXTS[0]);
      for (const t of TEXTS) {
        say('adminSessionDetails', t, it);
        for (const now of TIMES) {
          call(it, 'sentence', t, now);
          for (const administrator of [true, false]) call(it, 'controls', t, now, administrator);
        }
        for (const { name, userIds } of [...worlds, { name: 'gone', userIds: [] }]) {
          call(it, 'hostedQuestions', t, name);
          for (const ids of [userIds, [...userIds].reverse(), userIds.slice(1), [...userIds, 'u-9'], ['u-1'], []]) {
            for (const open of [true, false]) {
              call(it, 'editor', t, name, ids, open, invited);
              call(it, 'editor', t, name, ids, open, []);
            }
          }
        }
      }
      expect(slots.length).toBe((it.theirs as { slots(t: unknown): unknown[] }).slots(TEXTS[0]).length);
    }
    for (const t of TEXTS) say('adminSessionDetails', t, null);
    each('keepBody', [true, false]);
    each('keepRunningBody', [true, false]);
    each('keepRunningPath', ['T', 'a/b']);
    each('managePath', ['T', 'a/b .'], ['manage', 'manage/stream']);
    each('slotPath', ['T'], ['Alice-2?', '..', 'Älva x']);
    each('slotBody', [[], ['a', 'b']], [true, false], [true, false, null]);
    each('spoilerQuestion', TEXTS);
    each('slotLosesQuestion', TEXTS);
  });

  it('picks the same players', () => {
    const some = [
      { id: 'u2', name: 'Bob' },
      { id: 'u3', name: 'Älva' },
      { id: 'u9', email: 'erin@example.org' },
    ];
    const many = Array.from({ length: 300 }, (_, i) => ({ id: `u${i}`, name: `Player ${i}` }));
    for (const people of [[], some, many]) {
      const choices = read('decodeUserRefs', people);
      for (const query of [
        '',
        ' ',
        ' BO ',
        'älva',
        'erin@example.org',
        ' New@Example.ORG ',
        'a@b',
        'player 29',
        'x@',
      ]) {
        say('playerPicker', choices, query);
      }
    }
    each('inviteBody', [' a@B.de ', '']);
    each('newInviteBody', [' a@B.de ', '']);
  });

  it('says the same of the game server and its log', () => {
    for (const i of RUNS) {
      const r = random(i);
      const state = r.yes(0.9) ? read('decodeGameServerState', serverOf(r)) : NONE;
      let log = say('emptyLog');
      let polled = say(r.one('emptyLog', 'generationLog'));
      let n = 0;
      for (let step = 0; step < 12; step++) {
        if (r.yes(0.15)) n = r.below(3);
        const from = Math.max(0, n - r.one(0, 0, 0, 2));
        const lines = r.many(5, (k) => ({
          n: from + k + 1,
          ts: 0,
          text: r.one('Alice joined', '[gateway] gave up', '$ python Generate.py', 'ALICE alice', 'İx', ''),
        }));
        n = Math.max(n, from + lines.length);
        const part = JSON.stringify(r.yes(0.05) ? { lines } : { lines, last: r.yes(0.9) ? n : r.below(n + 1) });
        log = call(log, 'withStream', part);
        const next = say('withGenerationPart', polled, part);
        call(polled, 'withPolled', part);
        polled = new Two((next.theirs as { log: unknown }).log, (next.ours as { log: unknown }).log);
        for (const it of [log, polled]) {
          for (const query of ['', 'a', ' ALICE ', 'i̇x', 'none']) call(it, 'findings', query);
        }
      }
      for (const t of TEXTS) {
        for (const problem of [null, 'down']) for (const now of TIMES) say('serverView', t, state, problem, now, log);
      }
      say('serverControls', state);
      serverKey(state);
    }
    each('logMarks', ['join a JOIN jojoin', 'aaaaa', '', 'İİ join'], ['join', 'aa', 'a', '', ' JO ', 'i̇']);
    each('serverQuestion', TEXTS, [true, false]);
    each('commandBody', ['/send Alice "Moon"', '']);
  });

  it('keeps as many lines of a log', () => {
    const lines = (from: number, count: number) =>
      Array.from({ length: count }, (_, i) => ({ n: from + i, ts: 0, text: `line ${from + i}` }));
    for (const [first, second] of [
      [999, 1000],
      [9_999, 2],
      [19_999, 2],
    ] as const) {
      let [log, polled, made] = [say('emptyLog'), say('emptyLog'), say('generationLog')];
      for (const [from, count] of [
        [1, first],
        [first + 1, second],
      ] as const) {
        const part = JSON.stringify({ lines: lines(from, count), last: from + count - 1 });
        log = call(log, 'withStream', part);
        polled = call(polled, 'withPolled', part);
        const next = say('withGenerationPart', made, part);
        made = new Two((next.theirs as { log: unknown }).log, (next.ours as { log: unknown }).log);
      }
      expect((log.ours as { size: number }).size).toBe(Math.min(first + second, 10_000));
    }
  });

  it('keeps the same Minecraft logs', () => {
    for (const i of RUNS) {
      const r = random(i);
      let logs = say('emptyMinecraftLogs');
      for (let step = 0; step < 10; step++) {
        const from = r.below(6);
        const part = () => {
          const lines = r.many(5, (k) => ({ n: from + k, ts: 0, text: r.one('Done', '[gateway] x') }));
          return { lines, last: r.one(from + lines.length, r.below(5)) };
        };
        const answer = r.yes(0.1) ? r.one<unknown>({}, { logs: 7 }) : { logs: { Alice: part(), Bob: part() } };
        logs = call(logs, 'with', JSON.stringify(answer));
        for (const slots of [[], ['Alice'], ['Alice', 'Bob'], ['Bob', 'gone']]) call(logs, 'since', slots);
        for (const slot of ['Alice', 'Bob', 'gone']) call(logs, 'log', slot);
      }
    }
  });

  it('has the same people', () => {
    for (const i of RUNS) {
      const r = random(i);
      const people = r.many(5, (k) => ({
        id: `u-${k}`,
        name: r.one(...PEOPLE),
        role: r.one(...SESSION_ROLES, 'manager'),
        slots: r.many(3, () => r.one(...PEOPLE, 'Alice-HK', 'gone')),
        deleted: r.yes(0.2),
      }));
      const all = read('decodeManagePeople', { people, you: r.maybe('u-0'), mayLeave: r.yes(0.3) });
      const summary = r.yes(0.9) ? read('decodeSummary', sessionOf(i)) : NONE;
      for (const t of TEXTS) {
        say('managePeopleSubtitle', t, all);
        say('logicMismatchWarning', t, summary);
        for (const id of [...people.map(({ id }) => id), 'gone']) {
          call(all, 'panel', t, id, summary, NOW);
          call(all, 'choices', t, id);
        }
      }
    }
    for (const t of TEXTS) {
      say('managePeopleSubtitle', t, null);
      say('logicMismatchWarning', t, null);
    }
    each('givenRoles', TEXTS);
    each('personPath', ['T'], ['u-1', 'a/b']);
    each('roleBody', [...SESSION_ROLES, 'odd']);
    const emails = ['', '  ', ' dave@EXAMPLE.org ', 'dave@', 'A@B.c'];
    each('personAdd', TEXTS, [...SESSION_ROLES, 'odd'], [null, 'u-1'], emails, [true, false]);
    const choices = read('decodeWatcherChoices', json('people-choices'));
    for (const t of TEXTS) {
      for (const some of [NONE, choices]) {
        for (const user of [null, 'u-eve', 'u-erin', 'gone']) {
          for (const role of SESSION_ROLES) for (const email of emails) say('personAdded', t, some, role, user, email);
        }
      }
    }
  });

  it('has the same sections', () => {
    const files = read('decodeSlotFiles', json('files'));
    const odd = read('decodeSlotFiles', {
      files: [
        { name: '..', slot: 2, size: 0 },
        { name: 'a.b', slot: 1, size: 9 },
      ],
    });
    for (const t of TEXTS) {
      for (const some of [files, odd]) {
        say('patchFiles', t, 'Test run', some);
        say('patchFilesSubtitle', t, some);
      }
      say('patchFilesSubtitle', t, null);
    }
    for (const level of [0, 3]) {
      for (const running of [null, 0, 3]) {
        for (const cpu of [null, 0, 80]) {
          for (const stopped of [null, 'no room']) {
            for (const paused of [true, false]) {
              read('decodeSpoilerRun', { progress: { level, running, cpu, stopped, paused } });
            }
          }
        }
      }
    }
    for (const status of LOGIC_STATUSES) {
      for (const problem of [null, 'x']) read('decodeLogicState', { progress: { status, problem } });
    }
    for (const status of MINECRAFT_STATUSES) {
      for (const direct of [true, false]) {
        for (const hosting of [true, false]) {
          const servers = ['Alice', '..', 'a/b'].map((slot) => ({ slot, status, direct, players: ['Alice', 'Bob'] }));
          const all = read('decodeMinecraft', { servers, hosting });
          for (const t of TEXTS) {
            for (const slot of ['Alice', '..', 'a/b', 'gone']) {
              for (const administrator of [true, false]) call(all, 'buttons', t, 'T', slot, administrator);
            }
          }
        }
      }
    }
  });
});

/** The cheats' form as it shows: what a pick is made from only where there is one. */
function formView(...args: unknown[]): Two {
  const [a, b] = [theirs.cheatFormView!(...of(args, 'theirs')), ours.cheatFormView!(...of(args, 'ours'))];
  const [x, y] = both(a, b).map((view) => {
    const { choices, valuePlaceholder, ...rest } = view as Json;
    return rest.needsValue ? view : rest;
  });
  expect(y, `cheatFormView(${worded(args).join(', ')})`).toEqual(x);
  return new Two(a, b);
}

const ITEMS = ['Bow', 'Small Key', 'Moon ', 'constructor', 'Bow'];
const PLACES = ['Crossroads', 'Lake ', 'Tower', 'Älva Tower', 'Tower'];

function namesOf(r: Random): Json {
  const some = (list: string[]) => list.filter(() => r.yes(0.7));
  return {
    items: some(ITEMS),
    locations: some(PLACES),
    incoming: some(PLACES).map((location) => ({ location, world: r.one('Bob', 'Zed · x'), item: r.one(...ITEMS) })),
    placementsKnown: r.yes(0.7),
    hintLocations: some(PLACES),
    hintItems: some(ITEMS),
    slotHintItems: some(ITEMS),
    itemCopies: Object.fromEntries(some(ITEMS).map((item) => [item, r.one(1, 3)])),
    availableLocations: r.maybe(some(PLACES)),
    availableUnknown: r.maybe(r.one(...AVAILABLE_UNKNOWNS)),
  };
}

function cheatViewOf(r: Random): Json {
  const some = (list: string[]) => list.filter(() => r.yes(0.8));
  return {
    slots: some(['Alice', 'Bob', 'Zed']),
    done: r.yes(0.05),
    cheatHints: r.yes(0.8),
    available: r.yes(0.85),
    locked: some(['Bob', 'Testplayer']).map((slot) => ({
      slot,
      key: 'Key',
      keyLocation: r.maybe('Crossroads'),
      keyWorld: r.maybe('Alice'),
    })),
    log: r.many(20, (i) => ({
      ts: NOW - i * 1000,
      admin: 'Alice',
      action: r.one(...CHEAT_ACTIONS),
      slot: 'Bob',
      value: r.maybe('A, B'),
      count: r.one(1, 1, 2, 5),
      values: r.many(5, (k) => `V${k}`),
    })),
  };
}

describe('the cheats', { timeout: 30_000 }, () => {
  const PICKS = [null, 'NEXT', 'RANDOM', 'next', ''];
  const DETAILS = [null, 'SLOT', 'LOCATION', 'slot'];

  it('have the same form after any changes, which sends the same', () => {
    let [sent, asked] = [0, 0];
    for (let i = 0; i < 200; i++) {
      const r = random(i);
      let form = say('cheatForm', r.one(...PICKS), r.one(...DETAILS));
      let [view, names] = [read('decodeCheatView', cheatViewOf(r)), read('decodeCheatNames', namesOf(r))];
      let first = form;
      let shown = NONE;
      for (let step = 0; step < 30; step++) {
        const { toSlot, action } = form.ours as { toSlot: boolean; action: string };
        const key =
          toSlot && action === 'location'
            ? r.one('Bob\0Tower', 'Zed · x\0Lake ', 'Bob\0Crossroads', 'Bob\0gone')
            : r.one(...ITEMS, ...PLACES, 'gone');
        const changes: [string, ...unknown[]][] = [
          ['withAction', r.one(...CHEAT_ACTIONS)],
          ['withSlot', r.one(null, 'Alice', 'Bob', 'Testplayer')],
          ['withSlot', 'Alice'],
          ['withDirection', r.yes()],
          ['withValue', r.one(null, ...ITEMS, ...PLACES)],
          ['withQuery', r.one('', ' TOW ', 'o w', 'bob', 'älva\u00a0to', 'ALICE')],
          ['withHintPick', r.one('NEXT', 'RANDOM', 'odd')],
          ['withHintDetail', r.one('SLOT', 'LOCATION', 'odd'), r.one(names, NONE)],
          ['withOnlyAvailable', r.yes()],
          ['withTick', key, r.yes(0.8)],
          ['withTick', key, true],
          ['withCount', key, r.one(1, -1, 3, 500, -500)],
          ['withNone'],
          ['asking', r.yes(0.8)],
          ['asking', true],
          ['sent'],
          ['withView', view],
        ];
        if (shown !== NONE) changes.push(['withAllShown', shown], ['withAllShown', shown]);
        if (r.yes(0.1)) names = read('decodeCheatNames', namesOf(r));
        if (r.yes(0.1)) view = read('decodeCheatView', cheatViewOf(r));
        changes.push(['withNames', names, TEXTS[0]]);
        const before = form;
        form = call(form, ...r.one(...changes));
        for (const other of [NONE, before, first]) call(form, 'same', other);
        if (r.yes(0.1)) first = form;
        for (const one of [key, 'Bow', 'Tower']) call(form, 'count', one);
        const [someView, someNames] = [r.yes(0.95) ? view : NONE, r.yes(0.9) ? names : NONE];
        const [support, playthrough, busy] = [r.yes(0.3), r.yes(), r.yes(0.1)];
        for (const t of TEXTS) {
          shown = formView(t, form, someView, someNames, support, playthrough, busy);
          if ((shown.ours as { question: unknown }).question) asked++;
          if (say('cheatSend', t, form, someView, someNames, playthrough).ours) sent++;
        }
      }
    }
    expect(sent).toBeGreaterThan(1000);
    expect(asked).toBeGreaterThan(50);
  });

  it('take as many picks at once', () => {
    const items = Array.from({ length: 510 }, (_, i) => `Item ${i}`);
    const names = read('decodeCheatNames', { items });
    const view = read('decodeCheatView', { slots: ['Alice'], available: true });
    const [t] = TEXTS;
    let form = call(call(say('cheatForm', null, null), 'withSlot', 'Alice'), 'withTick', 'Item 509', true);
    form = call(form, 'withAllShown', formView(t, form, view, names, false, false, false));
    expect((form.ours as { pickCount: number }).pickCount).toBe(500);
    for (const text of TEXTS) {
      formView(text, call(form, 'asking', true), view, names, false, false, false);
      say('cheatSend', text, form, view, names, false);
    }
    call(form, 'withAllShown', formView(t, form, view, names, false, false, false));
  });

  it('list the same and ask at the same paths', () => {
    for (const i of RUNS) {
      const view = read('decodeCheatView', cheatViewOf(random(i)));
      for (const t of TEXTS) say('cheatLog', t, view);
    }
    say('cheatLimits');
    each('cheatPath', ['T', 'a/b'], [true, false]);
    each('cheatNamesPath', ['T'], [true, false], ['Alice HK', 'a.b/c']);
  });
});

describe('a new session', { timeout: 30_000 }, () => {
  const FILES = ['alice.yaml', 'bob.yaml', 'zed.yaml', 'notes.txt'];
  const SLOTS = ['Alice', 'Bob', 'Bob-2', 'Zed', 'Dig'];
  const YAML_GAMES = [...GAMES, 'Minecraft Dig', 'APQuest / x', 'x / Celeste'];

  const inspection = (r: Random): Json => ({
    worlds: SLOTS.filter(() => r.yes(0.8)).map((name, i) => ({
      fileName: FILES[i % 3],
      name,
      game: r.one(...YAML_GAMES),
    })),
    problems: r.one<unknown[]>(
      [],
      [],
      [],
      [{ message: 'No APWorld.', code: 'NO_APWORLD', args: { game: r.one(...GAMES) } }],
      [
        { message: 'Odd', detail: 'x' },
        { message: 'Not one.', code: 'YAML_NOT_PLAYER', args: { file: 'notes.txt' } },
      ],
    ),
    invalid: r.yes(0.1) ? r.one([], ['notes.txt'], FILES) : [],
  });

  it('has the same form after any changes, which sends the same', () => {
    let created = 0;
    for (let i = 0; i < 120; i++) {
      const r = random(i);
      const overview = r.yes(0.95) ? read('decodeAdminOverview', overviewOf(r)) : NONE;
      const users = read('decodeUserRef', { id: 'u-9', email: 'new@example.org' });
      const picked = JSON.stringify(FILES.slice(0, 3).map((fileName) => ({ fileName, content: 'name: x' })));
      let form = say('newSessionForm', overview);
      if (r.yes(0.9)) form = call(form, 'withPicked', picked);
      const inspected = (json: unknown) => {
        const next = call(form, 'withInspected', JSON.stringify(json));
        if (next.ours === null) return;
        form = new Two((next.theirs as { form: unknown }).form, (next.ours as { form: unknown }).form);
      };
      if (r.yes(0.9)) inspected(inspection(r));
      if (r.yes(0.6)) form = call(form, 'withLocks', true);
      if (r.yes(0.7)) for (const slot of SLOTS) form = call(form, 'withUsers', slot, ['u-0']);
      for (let step = 0; step < 25; step++) {
        const slot = r.one(...SLOTS);
        const changes: [string, ...unknown[]][] = [
          ['withUsers', slot, r.yes(0.2) ? [] : ['u-1', 'u-0']],
          ['withUsers', slot, ['u-0']],
          ['withUsers', slot, ['u-9']],
          ['withHosted', slot, r.yes()],
          ['withOpen', slot, r.yes()],
          ['withDirect', slot, r.yes()],
          ['withInvited', users],
          ['withLocks', r.yes(0.8)],
          ['withChoice', slot, r.one('open', 'random', 'locked')],
          ['withChoice', slot, r.one('open', 'random', 'locked')],
          ['withChoice', slot, r.one('open', 'locked')],
          ['withOpenCount', r.below(7)],
          ['withSync', slot, r.one(null, 1, 2, 3)],
          ['withSync', slot, r.one(null, 1, 2)],
          ['withKeys', slot, r.one(null, '3', '1-3')],
          ['withCheck', r.one('pointHints', 'autoHints', 'earlyKeys', 'openByChance', 'cheatHints'), r.yes()],
          ['withCheck', r.one('skipBalancing', 'race', 'odd', 'plando:odd'), r.yes()],
          ['withCheck', `plando:${r.one(...PLANDO_MODULES)}`, r.yes()],
          ['withNumber', r.one('keysMin', 'keysMax', 'locksProgressionBalancing'), r.one(-3, 0, 2, 5, 40, 120)],
          ['withNumber', r.one('hintCost', 'locationCheckPoints', 'odd'), r.one(-1, 0, 25, 1000)],
          ['withSelect', r.one('releaseMode', 'collectMode', 'remainingMode'), r.one('goal', 'disabled')],
          ['withSelect', r.one('locksAccessibility', 'odd'), 'minimal'],
          ['withVersion', r.one('0.6.0', '0.6.1')],
          ['withUsesLocks', r.yes()],
          ['withInspectFailed', 'Down'],
          ['withoutYaml', r.one(...FILES, null)],
          ['withPicked', JSON.stringify([{ fileName: r.one(...FILES), content: `new ${step}` }])],
          ['withPicked', r.one('no', '{}', '[]', '[{"fileName":"a"}]')],
          ['seedChecking'],
          ['withSeedRefused', 'Bad zip', r.one(null, 'not a seed')],
          ['withoutSeed'],
        ];
        if (r.yes(0.04)) changes.splice(0, 99, ['withSeed', fixture('new-seed'), 'AP_1.zip']);
        if (r.yes(0.1)) inspected(inspection(r));
        else {
          const next = call(form, ...r.one(...changes));
          if (next.ours !== null) form = next;
        }
        call(form, 'inspectBody');
        call(form, 'createBody', 'friday-chaos');
        const [administrator, ready] = [r.yes(), r.yes(0.8)];
        for (const t of TEXTS) {
          const view = say('newSessionView', t, form, overview, administrator, ready);
          if ((view.ours as { canGenerate: boolean }).canGenerate) created++;
        }
      }
    }
    expect(created).toBeGreaterThan(300);
  });

  it('reads the same answers', () => {
    const form = call(
      say('newSessionForm', null),
      'withPicked',
      JSON.stringify(FILES.map((fileName) => ({ fileName, content: 'x' }))),
    );
    const [r, text] = [random(1), JSON.stringify];
    for (const one of spoilt({
      ...inspection(r),
      problems: [{ message: 'a', code: 'NO_APWORLD', args: { game: 'x' } }],
    })) {
      call(form, 'withInspected', text(one));
    }
    for (const one of spoilt(json('new-seed'))) call(form, 'withSeed', text(one), 'AP_1.zip');
    for (const one of spoilt([{ fileName: 'a', content: 'b' }])) call(form, 'withPicked', text(one));
    const twice = [
      { fileName: 'a', content: '1' },
      { fileName: 'b', content: '2' },
      { fileName: 'a', content: '3' },
    ];
    call(call(form, 'withPicked', text(twice)), 'inspectBody');
  });

  it('sends no options of the locks while every slot is open', () => {
    const files = FILES.slice(0, 2).map((fileName) => ({ fileName, content: 'x' }));
    const worlds = files.map(({ fileName }, i) => ({ fileName, name: SLOTS[i], game: 'x' }));
    let form = call(say('newSessionForm', null), 'withPicked', JSON.stringify(files));
    const { theirs: a, ours: b } = call(form, 'withInspected', JSON.stringify({ worlds }));
    form = call(new Two((a as Json).form, (b as Json).form), 'withLocks', true);
    for (const key of ['earlyKeys', 'openByChance']) form = call(form, 'withCheck', key, true);
    for (const slot of [SLOTS[0], SLOTS[1]]) {
      form = call(form, 'withChoice', slot, 'open');
      call(form, 'createBody', 'friday-chaos');
      say('newSessionView', TEXTS[0], form, null, true, true);
    }
  });

  it('takes YAMLs up to the same size', () => {
    const form = say('newSessionForm', read('decodeAdminOverview', json('new-overview')));
    const empty = (call(form, 'withPicked', JSON.stringify([{ fileName: 'ä', content: '' }])).ours as Methods)
      .inspectBody!();
    const left = 8 * 1024 * 1024 - new TextEncoder().encode(empty as string).length;
    for (const more of [-1, 0, 1]) {
      // Three bytes each, and what is left over
      const content = '€'.repeat(Math.floor((left + more) / 3)) + 'x'.repeat((left + more) % 3);
      const next = call(form, 'withPicked', JSON.stringify([{ fileName: 'ä', content }]));
      expect(next.ours === null).toBe(more > 0);
    }
  });

  it('takes the same IDs', () => {
    const typed = [
      ' Friday Chaos',
      '1ab',
      '--a',
      'a--b',
      'Ä_b.c!',
      'x'.repeat(60),
      `${'x'.repeat(39)}-b`,
      'a-',
      'İa',
      '',
    ];
    each('sessionIdTyped', typed);
    each('sessionIdChosen', [...typed, 'a--', '-']);
    const ids = ['', 'ab', 'x'.repeat(41), '1abc', 'a_bc', 'ABC', 'abc-', 'a--b', 'admin', 'login-problem', 'watch'];
    const overview = read('decodeAdminOverview', json('new-overview'));
    for (const t of TEXTS) {
      for (const id of [...ids, 'hidden-run', 'Testrun', 'testrun', 'friday-chaos', 'abc']) {
        say('sessionIdProblem', t, id, overview);
        say('sessionIdProblem', t, id, null);
      }
    }
    each('idCheckPath', ['friday-chaos', 'a b']);
  });

  it('is generated the same', () => {
    const creation = (stage: string, percent: number, cpu: unknown) =>
      read('decodeCreation', { id: 'a', state: 'running', progress: { stage, percent, cpu }, startedAt: 5 }, TEXTS[0]);
    const progress = (of: Two) =>
      new Two((of.theirs as { progress: unknown }).progress, (of.ours as { progress: unknown }).progress);
    for (const stage of GENERATION_STAGES) {
      for (const cpu of [null, 0, 4, 5, 98]) {
        const at = progress(creation(stage, 40, cpu));
        for (const before of [null, NOW - 5]) say('quietSince', at, before, NOW);
        for (const quiet of [null, NOW - 59_999, NOW - 60_000, NOW - 125_000]) {
          for (const started of [null, NOW - 65_000, NOW - 3_723_000, NOW + 5000]) {
            for (const t of TEXTS) say('generationView', t, at, started, quiet, NOW);
          }
        }
      }
    }
    for (const t of TEXTS) {
      say('generationView', t, null, null, null, NOW);
      for (const state of ['done', 'failed', 'cancelled', 'running']) read('decodeCreation', { id: 'a', state }, t);
    }
    say('quietSince', null, 5, NOW);
    each('createdLines', TEXTS, [[], ['Bob', 'Zed']]);
    each('creationPath', ['a', 'a/b']);
    each('creationLogPath', ['a'], [0, 12]);
    each('creationLogFile', ['a']);
  });

  it('asks and refuses the same', () => {
    say('newSessionLimits');
    each('removeQuestion', TEXTS, [null, 'a.yaml'], [1, 3]);
    each('hostedQuestion', TEXTS);
    each('pickProblem', TEXTS, ['a.zip'], ['too-large', 'unreadable'], [8 * 1024 * 1024]);
    each('yamlsTooLarge', TEXTS, [['a.yaml'], ['a.yaml', 'b.yaml']]);
    each('seedBody', ['a.zip'], ['aGk='], [null, '0.6.4']);
    each('seedPath', ['seed-token', 'a/b']);
    const bodies = ['', '<html>', '{}', '{"message":"No"}', '{"message":"No","code":"NO_APWORLD","args":{"game":"x"}}'];
    each('refusal', TEXTS, [0, 400, 404, 502], [...bodies, '{"message":"No","detail":"why"}']);
  });
});
