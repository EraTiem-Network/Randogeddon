// The routes, the requests, the login, the sessions' page and *Your account*, on their own
import { describe, expect, it } from 'vitest';
import {
  type Account,
  deletionLine,
  fontChoices,
  fontScopeOffered,
  forgottenSettings,
  nameProblem,
  nameReady,
  timeZoneToTell,
} from './account.ts';
import type { SessionRole, SessionStatus } from './codes.ts';
import { compactSize, decodeGameIcons, initials } from './game-chips.ts';
import {
  hero,
  homeTarget,
  type Me,
  panelTarget,
  pickerColumns,
  type SessionEntry,
  sessionGroups,
  toSessions,
} from './home.ts';
import { body, decode, integer, list, nullable, object, oneOf, or, record, string } from './json.ts';
import { decodeTotpSetup } from './login.ts';
import { emailReady } from './names.ts';
import { pathSegment, retryDelay } from './requests.ts';
import {
  GENERAL_SECTIONS,
  gamesHash,
  generalHash,
  loginLink,
  loginProblemLink,
  panelHash,
  parseRoute,
  SESSION_PARTS,
  togetherHash,
  watchToken,
} from './routes.ts';
import { texts } from './texts/index.ts';

const t = texts('en');
const token = 'AbCdEfGh_ij-KLmn0123';

describe('an answer', () => {
  const thing = object({
    name: string,
    size: or(integer, 3),
    kind: nullable(oneOf(['a', 'b'])),
    tags: or(list(string), []),
  });

  it('is read with its defaults, whatever else is in it', () => {
    expect(decode(thing, '{"name": "x", "new": 1}')).toEqual({ name: 'x', size: 3, kind: null, tags: [] });
    expect(decode(thing, '{"name": "x", "kind": "a", "size": 1, "tags": ["y"]}')).toMatchObject({
      kind: 'a',
      tags: ['y'],
    });
    // Never a field every object has
    expect(decode(object({ toString: nullable(string) }), '{}')).toEqual({ toString: null });
    expect(decode(record(integer), '{"a": 1}')).toEqual({ a: 1 });
  });

  it('is none when a field is missing or of the wrong kind', () => {
    for (const json of [
      '',
      '<html>',
      '[]',
      'null',
      '{}',
      '{"name": 1}',
      '{"name": "x", "size": 1.5}',
      '{"name": "x", "size": null}',
      '{"name": "x", "kind": "c"}',
      '{"name": "x", "tags": [1]}',
    ]) {
      expect(decode(thing, json), json).toBeNull();
    }
  });

  it('and a request leaves out what there is none of', () => {
    expect(body({ a: null, b: 0, c: '', d: false })).toBe('{"b":0,"c":"","d":false}');
  });
});

describe('the route', () => {
  it('of each hash', () => {
    const routes: [string, string, string | null][] = [
      ['', 'home', null],
      ['#/', 'home', null],
      ['#/friday-chaos', 'dashboard', 'friday-chaos'],
      ['#/friday-chaos/', 'dashboard', 'friday-chaos'],
      ['#/friday-chaos/spoiler', 'spoiler', 'friday-chaos'],
      ['#/manage', 'manage', null],
      ['#/admin', 'manage', null],
      ['#/manage/new', 'manage', '+new'],
      ['#/manage/friday-chaos', 'manage', 'friday-chaos'],
      ['#/manage/general', 'manage', 'general'],
      ['#/manage/+general', 'manage', null],
      ['#/manage/friday-chaos/spoiler', 'spoiler', 'friday-chaos'],
      ['#/settings', 'settings', null],
      ['#/games', 'games', null],
    ];
    for (const [hash, kind, id] of routes) expect(parseRoute(hash), hash).toMatchObject({ kind, id });
    expect(parseRoute('#/manage/a/spoiler').fromAdmin).toBe(true);
    // A game's page: any name, a broken one the games'
    for (const game of ['Hollow Knight', 'A/B: 100%', 'Pokémon', '..']) {
      expect(parseRoute(gamesHash(game, 'yaml'))).toMatchObject({ kind: 'games', game, gamePart: 'yaml' });
      expect(parseRoute(gamesHash(game)), game).toMatchObject({ game, gamePart: 'about', hash: gamesHash(game) });
    }
    expect(parseRoute('#/games/%E0%A4%A').game).toBeNull();
    expect(parseRoute(togetherHash('a-b'))).toMatchObject({ kind: 'together', id: 'a-b' });
    expect(parseRoute('#/games/Celeste/nothing').gamePart).toBe('about');
    // The panel's General tab: its first section without a name, or with one there is none of
    const sections = ['', '/users', '/server', '/icons', '/nothing'];
    expect(sections.map((section) => parseRoute(`#/manage/+general${section}`).general)).toEqual([
      'users', 'users', 'server', 'icons', 'users',
    ]);
    expect(parseRoute('#/manage/general').general).toBeNull();
    expect(GENERAL_SECTIONS.map((section) => parseRoute(generalHash(section)).general)).toEqual([...GENERAL_SECTIONS]);
    // A session's tabs, the same way
    const parts = ['', '/people', '/cheats', '/nothing'].map((part) => parseRoute(`#/manage/s1${part}`));
    expect(parts.map(({ id, part }) => `${id} ${part}`)).toEqual(['s1 people', 's1 people', 's1 cheats', 's1 people']);
    expect(SESSION_PARTS.map((part) => parseRoute(panelHash('s1', part)).part)).toEqual([...SESSION_PARTS]);
    expect([panelHash(null, 'cheats'), panelHash('+new', 'cheats')]).toEqual(['#/manage', '#/manage/new']);
    for (const kind of ['invite', 'email', 'reset', 'watch']) {
      expect(parseRoute(`#/${kind}/${token}`)).toMatchObject({ kind, token });
    }
    expect(watchToken(`#/watch/${token}`)).toBe(token);
    expect(watchToken(`#/reset/${token}`)).toBeNull();
  });

  it("is the sessions' page with anything but an ID or a token in its place", () => {
    const hashes = ['#/..', '#/a%2Fb', '#/a b', `#/${'a'.repeat(65)}`, `#/login/${token}`, '#/login-problem'];
    for (const kind of ['invite', 'email', 'reset', 'watch']) {
      hashes.push(`#/${kind}`, `#/${kind}/short`, `#/${kind}/${token}%2E`);
    }
    for (const hash of hashes) expect(parseRoute(hash).kind, hash).toBe('home');
    for (const hash of ['#/manage/..', '#/manage/a%3Fb/spoiler']) {
      expect(parseRoute(hash), hash).toMatchObject({ kind: 'manage', id: null });
    }
  });

  it('read back from its hash is the same', () => {
    for (const hash of [
      '#/',
      '#/s1',
      '#/s1/spoiler',
      '#/manage/s1/spoiler',
      '#/manage',
      '#/manage/new',
      '#/manage/s1',
      '#/manage/s1/blocked',
      '#/manage/+general',
      '#/manage/+general/archipelago',
      '#/settings',
      `#/invite/${token}`,
      `#/email/${token}`,
      `#/reset/${token}`,
      `#/watch/${token}`,
    ]) {
      expect(parseRoute(hash).hash).toBe(hash);
    }
  });

  it("tells the login form's links apart", () => {
    expect([`#/login/${token}`, '#/login-problem'].every(loginLink)).toBe(true);
    expect(['#/loginx', '#/friday-chaos', `#/reset/${token}`].some(loginLink)).toBe(false);
    expect(loginProblemLink('#/login-problem')).toBe(true);
    expect(loginProblemLink(`#/login/${token}`)).toBe(false);
  });
});

describe('a request', () => {
  it('encodes every byte of a segment but letters, digits, dash, underscore and tilde', () => {
    expect(['Session_1-a~b', 'a/b', '?#% ', '..', 'ä', ''].map(pathSegment)).toEqual([
      'Session_1-a~b',
      'a%2Fb',
      '%3F%23%25%20',
      '%2E%2E',
      '%C3%A4',
      '',
    ]);
  });

  it('waits from 2 s up to 30 s before a new attempt, and up to 1 s more by chance', () => {
    for (const [failures, base] of [
      [1, 2],
      [2, 4],
      [3, 8],
      [4, 16],
      [5, 30],
      [12, 30],
      [0, 2],
      [-3, 2],
    ] as const) {
      for (let i = 0; i < 50; i++) {
        const wait = retryDelay(failures);
        expect(wait).toBeGreaterThanOrEqual(base * 1000);
        expect(wait).toBeLessThan(base * 1000 + 1000);
      }
    }
  });
});

const entry = (id: string, rest: Partial<SessionEntry> = {}): SessionEntry => {
  const status: SessionStatus = rest.status ?? 'live';
  return {
    id,
    title: id,
    status,
    running: status === 'live' || status === 'finishing',
    createdAt: 1000,
    finishedAt: null,
    mySlots: [],
    myRole: 'player' as SessionRole,
    slots: 4,
    percent: 42.3,
    online: 0,
    ...rest,
  };
};
const me = (rest: Partial<Me> = {}): Me => ({
  id: 'u-alice',
  name: 'Alice',
  administrator: false,
  manages: [],
  language: null,
  theme: null,
  themeMode: null,
  font: null,
  fontScope: 'auto',
  createsSessions: false,
  timeZone: null,
  avatar: null,
  ...rest,
});

describe('the sessions', () => {
  it('open by themselves where there is nothing to pick', () => {
    expect(homeTarget([entry('a', { status: 'ended' })], false)).toBe('a');
    expect(homeTarget([entry('a')], true, 1)).toBeNull();
    // An Administrator's other sessions, without a role there: their own at first, else the list
    expect(homeTarget([entry('a'), entry('b', { myRole: null })], true)).toBe('a');
    expect(homeTarget([entry('a'), entry('b', { myRole: null })], false)).toBeNull();
    expect(homeTarget([entry('b', { myRole: null })], false)).toBeNull();
    expect(homeTarget([], true)).toBeNull();
    const several = [
      entry('watched', { myRole: 'watcher' }),
      entry('played', { mySlots: ['Link'] }),
      entry('over', { mySlots: ['Samus'], status: 'paused' }),
    ];
    expect(homeTarget(several, true)).toBe('played');
    expect(homeTarget(several, false)).toBeNull();
    expect(homeTarget([...several, entry('also', { mySlots: ['Mario'], status: 'finishing' })], true)).toBeNull();
  });

  it("are the top card's switch, with the one shown", () => {
    const sessions = [
      entry('c', { myRole: null }),
      entry('a', { mySlots: ['Alice', 'Bob'] }),
      entry('b', { myRole: 'watcher' }),
    ];
    // Their own first, then an Administrator's others; these alone make it a switch too
    expect(hero(t, me(), sessions, 'c', false).options.map(({ value }) => value)).toEqual(['', 'a', 'b', 'c']);
    expect(hero(t, me(), sessions.slice(0, 2), 'a', false).switches).toBe(true);
    expect(hero(t, me(), sessions, null, true)).toMatchObject({
      switches: true,
      heading: t.frame.pickASession,
      line: t.frame.pickOneOfYourSessions,
      newSessionHint: false,
    });
    expect(hero(t, me(), sessions, null, true).options[1]!.detail).toBe('live · 42.3% · Alice, Bob');
    expect(hero(t, me(), [entry('a')], 'a', false)).toMatchObject({ switches: false, heading: 'a', line: null });
    // Without any: the bubble for who may create one, once the list is there
    const creator = me({ createsSessions: true });
    expect(hero(t, creator, [], null, true)).toMatchObject({
      heading: t.frame.noSession,
      line: null,
      newSessionHint: true,
    });
    expect(hero(t, creator, null, null, true).newSessionHint).toBe(false);
    expect(toSessions(t, sessions)).toBe(t.common.allYourSessions);
    expect(toSessions(t, [entry('a')])).toBe(t.common.yourSession);
  });

  it('open in the panel for who manages or supports them', () => {
    const sessions = [entry('a'), entry('s', { myRole: 'support' }), entry('m', { myRole: 'manager' })];
    const player = me({ manages: ['m'] });
    expect(['a', 's', 'm', null].map((id) => panelTarget(player, sessions, id))).toEqual([null, 's', 'm', null]);
    expect(panelTarget(me({ administrator: true }), sessions, 'a')).toBe('a');
  });

  it('are cards by group, one to three in a row', () => {
    const groups = sessionGroups(
      [entry('a', { mySlots: ['Alice'], online: 2 }), entry('b', { status: 'ended', finishedAt: 2000, online: 2 })],
      t,
    );
    expect(groups.map(({ title }) => title)).toEqual([t.sessions.running, t.sessions.finished]);
    expect(groups[0]!.cards[0]).toMatchObject({ statusColor: 'var(--c-ok)', people: 'Your slots: Alice · 2 online' });
    // Who is online only while it runs
    expect(groups[1]!.cards[0]).toMatchObject({ statusColor: 'var(--c-muted)', people: '4 slots' });
    expect(groups[1]!.cards[0]).toMatchObject({ id: 'b', when: t.sessions.finishedOn(t.date(2000)) });
    // An Administrator's others too, after their own
    const others = sessionGroups([entry('c', { myRole: null }), entry('a')], t);
    expect(others[0]!.cards.map(({ id }) => id)).toEqual(['a', 'c']);
    expect([300, 735, 736, 1112, 4000].map(pickerColumns)).toEqual([1, 1, 2, 3, 3]);
  });
});

describe('the account', () => {
  it('takes a new name and address that will do', () => {
    expect(nameProblem(t, 'Alice', 'Alice')).toBeNull();
    expect(nameProblem(t, 'Al', 'Alice')).toBe(t.problems.text('NAME_TOO_SHORT', {}));
    expect(['Alice', 'Alice_2', 'Al', 'admin', 'Älice'].map((name) => nameReady(name, 'Alice'))).toEqual([
      false,
      true,
      false,
      false,
      false,
    ]);
    expect(emailReady(' alice@example.org ')).toBe(true);
    expect(emailReady('alice@example')).toBe(false);
  });

  it('says when it deletes itself', () => {
    const line = (autoDelete: string, deletesAt: number | null) =>
      deletionLine(t, { autoDelete, deletesAt } as Account);
    expect(line('never', 5)).toBe(t.account.staysUntilChanged);
    expect(line('3m', null)).toBe(t.account.notWhileRunning);
    expect(line('3m', 5)).toBe(t.account.deletesOn(t.date(5)));
  });

  it('offers the fonts, and where one shows only where one does', () => {
    const choices = fontChoices(texts('de'), 'ocean');
    expect(choices.slice(0, 3).map(({ value }) => value)).toEqual(['', 'original', 'ocean']);
    expect(choices[0]!.label).toContain('Mulish');
    expect(fontScopeOffered('ocean', null)).toBe(true);
    expect(fontScopeOffered('randogeddon', null)).toBe(false);
    expect(fontScopeOffered('ocean', 'original')).toBe(false);
    expect(fontScopeOffered('randogeddon', 'nes')).toBe(true);
  });

  it('is told a new time zone only', () => {
    expect(timeZoneToTell('Europe/Berlin', 'UTC')).toBe('Europe/Berlin');
    expect(
      [
        ['UTC', 'UTC'],
        [null, 'UTC'],
        [' ', null],
        ['x'.repeat(65), null],
      ].map(([a, b]) => timeZoneToTell(a, b!)),
    ).toEqual([null, null, null, null]);
  });

  it('leaves nothing of the person in the browser', () => {
    const forgotten = forgottenSettings();
    expect(forgotten).toContain('ap-feed-visible');
    expect(new Set(forgotten).size).toBe(forgotten.length);
    // The theme, the font and the language are set back to the defaults, not just forgotten
    for (const kept of ['ap-theme', 'ap-font', 'ap-language']) expect(forgotten).not.toContain(kept);
  });

  it('shows a two-factor key in groups of four', () => {
    expect(decodeTotpSetup('{"secret": "ABCDEFGHIJ"}')?.secret).toBe('ABCD EFGH IJ');
    expect(decodeTotpSetup('{"secret": "ABCDEFGH"}')?.secret).toBe('ABCD EFGH');
  });
});

describe("a game's chip", () => {
  it('has the first letters of two words, else the first two', () => {
    const games = ['Hollow Knight', 'A Link to the Past', 'Ocarina-Kid', 'Terraria', 'x'];
    expect(games.map(initials)).toEqual(['HK', 'AL', 'OK', 'TE', 'X']);
  });

  it("has a game's uploaded icon by its exact name", () => {
    const icons = decodeGameIcons('[{"game":"Hollow Knight","image":"api/gameicons/abc"}]')!;
    expect(icons.path('Hollow Knight')).toBe('/api/gameicons/abc');
    expect(icons.path('hollow knight')).toBeNull();
    expect(icons.count).toBe(1);
  });

  it('has an icon of the standard edge at most, in its proportion', () => {
    expect(
      [
        [2048, 2048],
        [1000, 500],
        [256, 1024],
        [10, 2048],
        [100, 40],
      ].map(([w, h]) => compactSize(w!, h!)),
    ).toEqual([
      [128, 128],
      [128, 64],
      [32, 128],
      [1, 128],
      [100, 40],
    ]);
  });
});
