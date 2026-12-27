// While shared moves to TypeScript: the login's, the account's, the sessions' page's and the Administrators' answers
// against the Kotlin library's own, called with the same. Goes with the Kotlin modules.
import * as kotlin from '@randogeddon/shared';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import * as app from '../shared.ts';
import { LANGUAGES } from './language.ts';

type Fn = (...args: unknown[]) => unknown;
const theirs = kotlin as unknown as Record<string, Fn>;
const ours = app as unknown as Record<string, Fn>;

const TEXTS = LANGUAGES.map((lang) => app.texts(lang));
const NOW = 1_795_000_000_000;

/** What an object's methods are called with (by their names), for comparing what they say. */
const METHODS: Record<string, unknown[][]> = {
  line: TEXTS.map((t) => [t]),
  pills: TEXTS.map((t) => [t]),
  facts: TEXTS.flatMap((t) => [
    [t, 2, NOW],
    [t, null, 0],
  ]),
  tryBody: [['0.6.2']],
  name: TEXTS.map((t) => [t]),
  card: TEXTS.flatMap((t) => [
    [t, ['Celeste', 'Hollow Knight'], '0.6.2'],
    [t, [], null],
  ]),
  gameBody: [[''], ['Celeste'], ['Hollow Knight']],
  variantBody: [[''], ['items'], ['other']],
  useBody: [[true], [false]],
};

/** The members a Kotlin object shows: its values (`x_1` is the compiler's) and its methods. */
function members(value: object): string[] {
  const values = [...Object.keys(value), ...getters(Object.getPrototypeOf(value) as object)];
  return [
    ...values.filter((name) => !/_\d+$/.test(name)),
    ...Object.keys(METHODS).filter((name) => isMethod(value, name)),
  ];
}

function getters(type: object): string[] {
  return Object.entries(Object.getOwnPropertyDescriptors(type)).flatMap(([name, { get }]) => (get ? [name] : []));
}

function isMethod(value: object, name: string): boolean {
  return typeof (value as Record<string, unknown>)[name] === 'function';
}

/** `theirValue` as plain data, and `ourValue` as far as Kotlin's has it. */
function both(theirValue: unknown, ourValue: unknown): [unknown, unknown] {
  if (Array.isArray(theirValue) && Array.isArray(ourValue)) {
    if (theirValue.length !== ourValue.length) return [`${theirValue.length} of them`, `${ourValue.length} of them`];
    const pairs = theirValue.map((one, i) => both(one, ourValue[i]));
    return [pairs.map(([a]) => a), pairs.map(([, b]) => b)];
  }
  if (typeof theirValue !== 'object' || theirValue === null) return [theirValue ?? null, ourValue ?? null];
  if (typeof ourValue !== 'object' || ourValue === null) return ['something', ourValue ?? null];
  const result: [Record<string, unknown>, Record<string, unknown>] = [{}, {}];
  const names = members(theirValue);
  expect(names.length, 'members of an object').toBeGreaterThan(0);
  for (const name of names) {
    const [a, b] = [theirValue, ourValue].map((value) => (value as Record<string, unknown>)[name]);
    if (typeof a === 'function' && typeof b === 'function') {
      METHODS[name]!.forEach((args, i) => {
        [result[0][`${name} ${i}`], result[1][`${name} ${i}`]] = both(
          a.apply(theirValue, args),
          b.apply(ourValue, args),
        );
      });
    } else {
      [result[0][name], result[1][name]] = both(a, b);
    }
  }
  return result;
}

function same(name: string, ...args: unknown[]): void {
  const [a, b] = both(theirs[name]!(...args), ours[name]!(...args));
  const said = args.map((arg) => (typeof arg === 'object' ? '…' : JSON.stringify(arg)));
  expect(b, `${name}(${said.join(', ')})`).toEqual(a);
}

/** Every combination of each argument's values. */
function each(name: string, ...values: unknown[][]): void {
  const calls = values.reduce<unknown[][]>((all, one) => all.flatMap((args) => one.map((arg) => [...args, arg])), [[]]);
  for (const args of calls) same(name, ...args);
}

function fixture(name: string): string {
  return readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}.json`, import.meta.url)), 'utf8');
}

/** `value` with one field at a time missing, `null` or of another kind, at any depth. */
function* spoilt(value: unknown): Generator<unknown> {
  if (Array.isArray(value)) {
    for (let i = 0; i < Math.min(value.length, 6); i++) for (const one of spoilt(value[i])) yield value.with(i, one);
    return;
  }
  if (typeof value !== 'object' || value === null) return;
  for (const [name, field] of Object.entries(value)) {
    const { [name]: _, ...without } = value as Record<string, unknown>;
    yield without;
    for (const other of [null, typeof field === 'number' ? 1.5 : 7, 'no such code', true, [], {}]) {
      yield { ...value, [name]: other };
    }
    for (const one of spoilt(field)) yield { ...value, [name]: one };
  }
  yield { ...value, added: 'by a newer server' };
}

/** Each answer with the functions that read it, `t`: with the texts first. */
const ANSWERS: [string, string, string[]][] = [
  ['decodeMe', '', ['me']],
  ['decodeSessions', '', ['sessions']],
  ['decodeAccount', '', ['account']],
  ['decodeBridgeKeys', '', ['bridge-keys']],
  ['decodeTotpSetup', '', ['totp-setup']],
  ['decodeRecoveryCodes', '', ['recovery-codes']],
  ['decodeLoginStep', '', ['login-step-code', 'login-step-setup']],
  ['decodeLoginOptions', '', ['login-options']],
  ['decodeInvitation', '', ['invitation']],
  ['decodeForgotHint', '', ['forgot-hint']],
  ['decodeResetName', '', ['reset-view']],
  ['decodeAdminUsers', '', ['admin-users']],
  ['decodeAppSettings', '', ['admin-settings']],
  ['decodeGameIconList', 't', ['admin-gameicons']],
  ['decodeTrackerPackList', '', ['admin-trackerpacks']],
];

/** Answers the browser tests have none of, or too plain ones. */
const WRITTEN: [string, string, unknown[]][] = [
  [
    'decodeSessions',
    '',
    [
      [
        {
          id: 'a',
          seedName: 's',
          title: 'A',
          status: 'finishing',
          createdAt: NOW,
          percent: 12.35,
          mySlots: ['x'],
          slots: 3,
        },
        {
          id: 'b',
          seedName: 's',
          title: 'B',
          status: 'paused',
          finishedAt: NOW,
          myRole: 'support',
          online: 2,
          slots: 1,
        },
      ],
    ],
  ],
  ['decodeAccount', '', [{ id: '1', name: 'A', autoDelete: '3m', deletesAt: NOW, language: 'de', singleSignOn: 'P' }]],
  ['decodeConfirmedEmail', '', [{ email: 'alice@example.org' }]],
  [
    'decodeAdminUser',
    '',
    [
      {
        id: 'a',
        name: 'Alice',
        email: 'a@example.org',
        administrator: true,
        singleSignOn: true,
        password: true,
        provider: 'Testprovider',
        emailVerified: false,
        createdAt: NOW,
        language: 'xx',
        autoDelete: '1y',
      },
      {
        id: 'b',
        name: 'bob',
        email: 'b@example.org',
        emailVerified: true,
        provider: 'Testprovider',
        singleSignOn: true,
        password: true,
        twoFactor: true,
        language: 'de',
        sessionLimit: 3,
        sessionsRunning: 2,
        deletesAt: NOW,
        block: { since: 1, until: NOW, reason: 'Spam', by: 'Alice' },
      },
      { id: 'c', name: 'Carol', block: { since: 1 }, sessions: ['Testrun'] },
      { id: 'd', email: 'd@example.org', state: 'invited', invitationExpiresAt: NOW - 1, autoDelete: '2w' },
      { id: 'e', state: 'invited', invitationExpiresAt: NOW + 1 },
    ],
  ],
  [
    'decodeApworldResult',
    't',
    [
      { file: 'a.apworld', games: ['A', 'B'] },
      { file: 'a.apworld', error: 'No module' },
      { file: 'a.apworld', conflict: { sameFile: true, game: 'A', otherFile: 'b.apworld' } },
      { file: 'a.apworld', conflict: { otherFile: 'b.apworld' } },
    ],
  ],
  [
    'decodeApworldResults',
    't',
    [
      {
        results: [
          { file: 'a.apworld', games: ['A'] },
          { file: 'b', error: '' },
        ],
      },
    ],
  ],
  [
    'decodeTrackerPackResult',
    't',
    [
      { file: 'p.zip', pack: { id: 'p', name: 'P', version: '1.0' } },
      { file: 'p.zip', error: 'No manifest' },
      { file: 'p.zip', conflict: { id: 'p', name: 'P' } },
    ],
  ],
  [
    'decodeTrackerPackList',
    '',
    [
      {
        packs: [
          {
            id: 'p',
            name: 'P',
            gameName: 'Hollow Knight',
            version: '1.0',
            suggestion: 'Hollow Knight',
            maps: 2,
            images: 1,
            variants: [
              { key: '', name: 'Standard' },
              { key: 'items', name: 'Items' },
            ],
            matchedWith: 'Hollow Knight',
            locations: 100,
            placed: 80,
            unmatched: 3,
            notes: ['one', 'two'],
            size: 123_456,
            itemsCompact: 4,
          },
          { id: 'q', name: 'Q', gameName: 'Unknown', matchedWith: 'X' },
          { id: 'r', name: 'R', game: 'Celeste', variant: 'items', inUse: true, itemsAll: 5 },
        ],
        games: ['Celeste'],
        release: '0.6.2',
      },
    ],
  ],
];

describe('the answers', () => {
  const answers = [
    ...ANSWERS.map(([name, t, files]) => [name, t, files.map((file) => JSON.parse(fixture(file)) as unknown)] as const),
    ...WRITTEN,
  ];

  it.each(answers)('%s reads the same', (name, t, values) => {
    const firsts = t ? TEXTS.map((texts) => [texts]) : [[]];
    for (const first of firsts) {
      for (const json of ['', 'null', '[]', '{}', '"text"', '<html>', '[{}]']) same(name, ...first, json);
      for (const value of values) {
        const json = JSON.stringify(value);
        same(name, ...first, json);
        expect(ours[name]!(...first, json), `${name} reads its answer`).not.toBeNull();
        for (const one of spoilt(value)) {
          const args = [...first, JSON.stringify(one)];
          // A field the app has no use for: only Kotlin minds what is in it
          if (theirs[name]!(...args) === null && read(name, args) === read(name, [...first, json])) continue;
          same(name, ...args);
        }
      }
    }
  });

  /** What ours says, as text (the methods left out). */
  function read(name: string, args: unknown[]): string {
    return JSON.stringify(ours[name]!(...args));
  }
});

describe('the routes and requests', () => {
  const token = 'AbCdEfGh_ij-KLmn0123';
  const words = [
    '',
    'manage',
    'admin',
    'new',
    'settings',
    'invite',
    'email',
    'reset',
    'watch',
    'login',
    'login-problem',
    'spoiler',
    'Testrun',
    token,
    '..',
    'a%2Fb',
    'a b',
    'x'.repeat(65),
  ];
  const hashes = [
    '',
    '#',
    '/',
    'Testrun',
    '##/a',
    '#//a//b',
    ...words.flatMap((a) => [
      `#/${a}`,
      ...words.flatMap((b) => [`#/${a}/${b}`, `#/${a}/${b}/spoiler`, `#/${a}/${b}/more`]),
    ]),
  ];

  it('are the same', () => {
    for (const name of ['parseRoute', 'loginLink', 'loginProblemLink', 'watchToken']) each(name, hashes);
    each('dashboardHash', ['Testrun']);
    each('panelHash', [null, '+new', 'Testrun']);
    each('pathSegment', ['', 'Session_1-a~b', "a/b?#% .!*'()&=+", 'ä€😀', '..', '\ud800']);
    each('rangePath', ['/api/x', '/api/x?a=b'], [0, 50], [20], ['', '  ', ' Master Sword? ']);
    each('floatingFeedOn', hashes.map((hash) => app.parseRoute(hash)).slice(0, 3), [true], [false]);
  });
});

describe('the pages', () => {
  const me = (json: object) => [JSON.stringify({ name: 'Alice', ...json })];
  const roles = ['player', 'manager', 'support', 'watcher', null];
  const entry = (id: string, role: string | null, status: string, mySlots: string[]) => ({
    id,
    seedName: 's',
    title: id,
    status,
    myRole: role,
    mySlots,
    percent: 42.35,
    slots: 4,
  });
  const lists = [
    [],
    ...roles.map((role) => [entry('a', role, 'live', ['x'])]),
    ...roles.map((role) => [entry('a', role, 'live', ['x', 'y']), entry('b', null, 'ended', [])]),
    [
      entry('a', 'player', 'live', []),
      entry('b', 'support', 'finishing', ['x']),
      entry('c', 'manager', 'paused', ['y']),
    ],
  ].map((list) => JSON.stringify(list));

  it('show the same sessions', () => {
    for (const json of lists) {
      const [theirList, ourList] = [theirs.decodeSessions!(json), ours.decodeSessions!(json)];
      const check = (name: string, before: unknown[], ...after: unknown[]) => {
        const [a, b] = both(theirs[name]!(...before, theirList, ...after), ours[name]!(...before, ourList, ...after));
        expect(b, `${name} ${json}`).toEqual(a);
      };
      for (const arriving of [true, false]) check('homeTarget', [], arriving);
      for (const id of ['a', 'z']) check('knownSession', [], id);
      for (const t of TEXTS) {
        check('toSessions', [t]);
        check('sessionGroups', [], t);
      }
      for (const who of [...me({}), ...me({ administrator: true }), ...me({ manages: ['c'], createsSessions: true })]) {
        const [theirMe, ourMe] = [theirs.decodeMe!(who), ours.decodeMe!(who)];
        for (const shown of [null, 'a', 'b', 'c']) {
          expect(ours.panelTarget!(ourMe, ourList, shown)).toEqual(
            theirs.panelTarget!(theirMe, theirList, shown) ?? null,
          );
          for (const t of TEXTS) {
            for (const home of [true, false]) {
              for (const [theirOnes, ourOnes] of [
                [theirList, ourList],
                [null, null],
              ]) {
                const [a, b] = both(
                  theirs.hero!(t, theirMe, theirOnes, shown, home),
                  ours.hero!(t, ourMe, ourOnes, shown, home),
                );
                expect(b).toEqual(a);
              }
            }
          }
        }
      }
    }
    each('pickerColumns', [0, 300, 735, 735.9, 736, 1111, 1112, 4000]);
  });

  const names = [
    '',
    'Al',
    'Alice',
    ' Alice ',
    'Alice_2',
    'Älice',
    'a b c',
    'ADMIN',
    'null',
    'x'.repeat(32),
    'x'.repeat(33),
  ];
  const addresses = [
    '',
    'alice@example.org',
    ' Alice@Example.ORG ',
    'alice@example',
    '@example.org',
    'a@b@c.de',
    'a b@c.de',
    'a@b..c',
    'a@b.c.',
    'a@b.c\u0001',
    `${'x'.repeat(250)}@b.c`,
    `${'x'.repeat(251)}@b.c`,
    'ä@ö.de',
    'a;b@c.de',
  ];
  const themes = [...app.themes().map(({ id }) => id as string), 'none'];

  it('show the same account', () => {
    for (const autoDelete of ['never', '2w', '1y']) {
      for (const deletesAt of [null, NOW]) {
        const json = JSON.stringify({ id: '1', name: 'A', autoDelete, deletesAt });
        for (const t of TEXTS) {
          expect(ours.deletionLine!(t, ours.decodeAccount!(json))).toBe(
            theirs.deletionLine!(t, theirs.decodeAccount!(json)),
          );
        }
      }
    }
    each('autoDeleteChoices', TEXTS);
    each('signupDeleteChoices', TEXTS);
    each('languages');
    each('languageChoices', TEXTS, ['en', 'de-AT', 'fr', '']);
    each('fontChoices', TEXTS, themes);
    each('fontScopeOffered', themes, [null, 'original', 'none', ...themes]);
    each('themeGroups', TEXTS);
    each('themeSwatch', themes, [true, false]);
    each('nameProblem', TEXTS, names, ['Alice', '']);
    each('nameReady', names, ['Alice', '']);
    each('emailReady', addresses);
    each('timeZoneToTell', [null, '', ' ', 'UTC', 'Europe/Berlin', 'x'.repeat(64), 'x'.repeat(65)], [null, 'UTC']);
    each('forgottenSettings');
    for (const name of ['passwordMinLength', 'nameMinLength', 'nameMaxLength', 'accountMaxLength']) each(name);
  });

  it('send the same', () => {
    const texts = ['', 'Alice', ' "ä\\\n\u0001😀/<>&'];
    for (const name of [
      'pendingBody',
      'linkBody',
      'tokenBody',
      'forgotBody',
      'nameBody',
      'emailBody',
      'timeZoneBody',
    ]) {
      each(name, texts);
    }
    for (const name of ['loginBody', 'passwordChangeBody', 'forgotSendBody', 'resetBody']) each(name, texts, texts);
    each('codeBody', texts, [null, ...texts]);
    each('signupBody', ['t'], texts, texts, ['2w', 'never', 'none']);
    each('autoDeleteBody', ['2w', '1y', 'never', 'none', '']);
    each('languageBody', [null, 'de', 'fr', 'de-AT']);
    each('themeBody', [null, 'ocean', 'none'], [null, 'dark', 'auto', 'none']);
    each('fontBody', [null, 'original', 'nes', 'none'], ['auto', 'all', 'headings', 'none']);
  });

  it('word the same refusals', () => {
    const bodies = [
      '',
      '<html>',
      '{}',
      '{"message": "As the server says"}',
      '{"message": "x", "code": "NO_SUCH"}',
      '{"message": "x", "code": "WRONG_LOGIN", "detail": "Traceback"}',
      '{"message": "x", "code": "NOT_LOGGED_IN"}',
      '{"message": "x", "code": "PASSWORD_TOO_SHORT"}',
      '{"message": "x", "code": "NAME_TAKEN", "args": {"name": "A"}}',
      '{"message": "x", "code": "NAME_TAKEN", "args": {"name": 1}}',
      '{"message": "x", "args": null}',
    ];
    each('errorText', TEXTS, [401, 502], bodies);
    for (const name of ['serverMessage', 'passwordRefused', 'adminErrorDetail']) each(name, bodies);
    each('loginEnded', [401, 403], bodies);
  });

  it("have the same Administrators' forms", () => {
    each('adminLimits');
    each('adminUserPath', ['u-1', 'a/b'], ['block']);
    each('userInviteBody', addresses, ['', ' ', ' Bob ']);
    each('userEmailBody', addresses);
    each('inviteForm', TEXTS, addresses, names, [true, false]);
    each('addressReady', addresses, [null, 'alice@example.org'], [true, false]);
    each('sessionLimitBody', [null, 0, 3]);
    each('accountActionBody', [null, '1h', '30d', 'none'], ['', ' ', ' Spam ']);
    each('timeOutChoices', TEXTS);
    each('defaultTimeOut');
    each('reasonProblem', TEXTS, ['', 'x'.repeat(200), ` ${'x'.repeat(200)} `, 'x'.repeat(201)]);
    const numbers = [
      '',
      ' ',
      '0',
      '-0',
      '+1',
      '1',
      ' 3 ',
      '20',
      '21',
      '100',
      '101',
      '1440',
      '1441',
      '1000',
      '1001',
      '1.5',
      '1e1',
      '0x1',
      '-1',
      '+',
      '99999999999',
    ];
    each('ownLimitForm', TEXTS, numbers, [null, 1], [true, false]);
    const saved = '{"sessionsPerUser": 1, "gameServers": 0, "idleMinutes": 30, "watchStreams": 20}';
    for (const t of TEXTS) {
      for (const has of [true, false]) {
        const [a, b] = [theirs, ours].map((lib) => (has ? lib.decodeAppSettings!(saved) : null));
        const forms = numbers.flatMap((n) => [
          [n, '', '30', '20'],
          ['1', n, '30', '20'],
          ['1', '', n, '20'],
          ['1', '', '30', n],
        ]);
        for (const fields of forms) {
          for (const busy of [true, false]) {
            const [x, y] = both(theirs.settingsForm!(t, a, ...fields, busy), ours.settingsForm!(t, b, ...fields, busy));
            expect(y, fields.join('|')).toEqual(x);
          }
        }
      }
    }
    const people = fixture('admin-users');
    for (const t of TEXTS) {
      expect(ours.usersSubtitle!(t, ours.decodeAdminUsers!(people))).toBe(
        theirs.usersSubtitle!(t, theirs.decodeAdminUsers!(people)),
      );
      for (const json of ['', '{"tracker": "1"}', '{"tracker": "1", "gateway": "2", "releases": ["a", "b"]}']) {
        const [x, y] = both(
          theirs.versionLines!(t, theirs.decodeVersions!(json)),
          ours.versionLines!(t, ours.decodeVersions!(json)),
        );
        expect(y).toEqual(x);
      }
    }
  });

  it("have the same Administrators' files", () => {
    const file = (name: string, release: string, source: string, rest: object = {}) => ({
      file: name,
      release,
      source,
      ...rest,
    });
    const infos = [
      fixture('admin-apworlds'),
      '{}',
      '{"releases": [{"version": "0.6.2", "error": "Python failed"}]}',
      JSON.stringify({
        releases: [
          {
            version: '0.6.2',
            games: [
              { game: 'hollow Knight', source: 'bundled' },
              { game: 'Celeste', source: 'uploaded', apworld: 'celeste.apworld' },
              { game: 'Celeste 64', source: 'uploaded', apworld: 'celeste.apworld' },
              { game: 'By hand', source: 'manual', apworld: 'm' },
            ],
            failed: [{ name: 'broken.apworld', reason: 'No module' }],
          },
          { version: '0.6.1' },
        ],
        apworlds: [
          file('celeste.apworld', '0.6.2', 'uploaded', {
            size: 2048,
            version: '1.0',
            from: '0.6.1',
            minimumAp: '0.6.0',
          }),
          file('empty.apworld', '0.6.2', 'uploaded', { game: 'Empty' }),
          file('m', '0.6.2', 'manual'),
          file('other.apworld', '0.6.1', 'uploaded'),
          file('other.apworld', '0.6.0', 'uploaded'),
          file('n', '0.6.1', 'manual'),
        ],
      }),
    ];
    for (const json of infos) {
      const [a, b] = [theirs.decodeArchipelagoInfo!(json), ours.decodeArchipelagoInfo!(json)];
      expect(both(a, b)[1]).toEqual(both(a, b)[0]);
      for (const t of TEXTS) {
        for (const shown of [null, '0.6.1', 'none']) {
          for (const filter of ['', ' CELESTE ', '.apworld', 'zzz']) {
            for (const source of ['all', 'bundled', 'custom']) {
              const [x, y] = both(
                theirs.releaseView!(t, a, shown, filter, source),
                ours.releaseView!(t, b, shown, filter, source),
              );
              expect(y).toEqual(x);
            }
          }
        }
      }
    }
    const batch = Math.trunc((64 * 1024 * 1024) / 3) * 4;
    each('apworldParts', [[], [4, 4], [batch, 1], [batch / 2, batch / 2, 1], [1, batch, 1, 1], [batch + 1, 1]]);
    each('apworldUploadBody', ['0.6.2'], [['a', 'b']], [['QQ==', 'Qg==']], [true, false]);
    each('apworldRemovalBody', ['0.6.2'], [[], ['a', 'b']]);
    const states = ['WAITING', 'CHECKING', 'ASKING', 'ADDED', 'SKIPPED', 'FAILED'];
    each('adminUploadPillColor', states);
    each('adminUploadPillTip', TEXTS, states, [null, '', 'said']);
    each('adminPickProblem', TEXTS, ['x'], ['too-large', 'unreadable'], [1, 64 * 1024 * 1024]);
    each('adminWithDetail', ['Not now.'], [null, '', ' ', 'Traceback']);
    const icon = { game: 'A', file: 'a.png', type: 'image/png', width: 16, height: 16, size: 9, hash: 'a' };
    const answers = ['', '{}', '{"error": "Too small"}', JSON.stringify({ icons: [icon] }), '{"icons": [{}]}'];
    each('gameIconOutcome', TEXTS, ['A'], answers);
    each('gameIconRemoved', answers);
    each('gameIconUploadBody', ['A "game"'], ['QQ==']);
    each('gameIconRemovalBody', ['A']);
    const sides = [1, 10, 100, 127, 128, 129, 255, 333, 500, 1000, 2047, 2048];
    each('compactSize', sides, sides);
    each('trackerPackUploadBody', ['p.zip'], ['QQ=='], [true, false]);
    each('trackerPackPath', ['p-1.0']);
    each('hue', ['', 'Alice', 'Bob', 'ä€😀', 'a much longer name than any other, to overflow']);
  });
});
