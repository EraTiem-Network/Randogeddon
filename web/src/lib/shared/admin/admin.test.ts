// The Administrators' sections on their own: what they show, check and send
import { describe, expect, it } from 'vitest';
import { texts } from '../texts/index.ts';
import {
  adminUploadPillTip,
  apworldParts,
  type ArchipelagoInfo,
  decodeApworldResult,
  decodeArchipelagoInfo,
  releaseView,
} from './apworlds.ts';
import { adminWithDetail } from './common.ts';
import { decodeTrackerPackList, type TrackerPack } from './packs.ts';
import {
  accountActionBody,
  addressReady,
  adminUserPath,
  decodeAdminUser,
  decodeAppSettings,
  backupNotice,
  decodeBackup,
  decodeVersions,
  inviteForm,
  ownLimitForm,
  reasonProblem,
  settingsForm,
  userInviteBody,
  versionLines,
} from './users.ts';

const t = texts('en');
const u = t.users;
const user = (json: object) => decodeAdminUser(JSON.stringify(json))!;
const values = (json: object, perUser: number | null) =>
  Object.fromEntries(
    user(json)
      .facts(t, perUser, 100)
      .map(({ label, value }) => [label, value]),
  );

describe('the users', () => {
  it('are invited with an address and a name that would do', () => {
    expect(inviteForm(t, ' alice@example.org ', '', false).ready).toBe(true);
    expect(inviteForm(t, 'alice@', '', false).ready).toBe(false);
    expect(inviteForm(t, 'alice@example.org', '', true).ready).toBe(false);
    expect(inviteForm(t, 'alice@example.org', 'Al', false)).toEqual({
      ready: false,
      nameProblem: t.problems.text('NAME_TOO_SHORT', {}),
    });
    expect(JSON.parse(userInviteBody(' alice@example.org ', ' Alice '))).toEqual({
      email: 'alice@example.org',
      suggestedName: 'Alice',
    });
    expect(JSON.parse(userInviteBody('bob@example.org', ' '))).toEqual({ email: 'bob@example.org' });
    expect(addressReady('new@example.org', 'old@example.org', false)).toBe(true);
    expect(addressReady('old@example.org', 'old@example.org', false)).toBe(false);
  });

  it('are listed with everything about them, n/a for what they lack', () => {
    const invited = { id: 'u-2', email: 'erin@example.org', state: 'invited', invitationExpiresAt: 50 };
    expect(values(invited, 2)).toMatchObject({
      [u.nameLabel]: u.notAvailable,
      [u.invitationLabel]: u.linkExpired,
      [u.ownSessionsLabel]: u.notAvailable,
    });
    expect(user(invited).pills(t)).toEqual([{ text: u.invitedPill, color: 'var(--c-accent)' }]);

    const bob = {
      id: 'u-1',
      name: 'Bob',
      email: 'bob@example.org',
      password: true,
      twoFactor: true,
      language: 'de',
      createdAt: 7,
      sessionsRunning: 1,
      autoDelete: '2w',
      block: { since: 1, until: 9, reason: 'Spam', by: 'Alice' },
    };
    expect(values(bob, 3)).toMatchObject({
      [u.ownSessionsLabel]: `${u.sessionsOf(1, 3)} ${u.theDefault}`,
      [u.languageLabel]: 'Deutsch',
      [u.loginLabel]: u.passwordLogin,
      [u.accessLabel]: `${u.timedOutUntil(t.date(9))} ${u.keptOutBy('Alice')}`,
      '': u.keptOutFor('Spam'),
    });
    expect(user(bob).pills(t)).toEqual([{ text: u.timedOutPill, color: 'var(--c-warn)' }]);
    // An Administrator with single sign-on has no other way in
    const admin = { id: 'a', name: 'Alice', administrator: true, password: true, singleSignOn: true, provider: 'P' };
    expect(values(admin, 1)).toMatchObject({ [u.loginLabel]: u.ssoLogin('P'), [u.ownSessionsLabel]: u.noLimit });
  });

  it('get a limit, a time-out or a reason that will do', () => {
    expect(ownLimitForm(t, '3', null, false)).toEqual({ value: 3, ready: true, problem: null });
    expect(ownLimitForm(t, '3', 3, false).ready).toBe(false);
    expect(ownLimitForm(t, '21', null, false).problem).toBe(u.zeroToTwenty);
    expect(ownLimitForm(t, '', null, false).problem).toBeNull();
    expect(accountActionBody('3h', ' Spam ')).toBe('{"timeOut":"3h","reason":"Spam"}');
    expect(accountActionBody(null, ' ')).toBe('{}');
    expect(reasonProblem(t, 'x'.repeat(200))).toBeNull();
    expect(reasonProblem(t, 'x'.repeat(201))).toContain('200');
    expect(adminUserPath('u-1', 'session-limit')).toBe('/api/admin/users/u-1/session-limit');
  });
});

describe('the settings', () => {
  it('are saved when they changed and fit', () => {
    const saved = decodeAppSettings('{"sessionsPerUser": 1, "gameServers": 0, "idleMinutes": 30, "watchStreams": 20}')!;
    const fields = { perUser: '1', servers: '', idle: '30', minecraftIdle: '5', watch: '20' };
    expect(saved).toMatchObject(fields);
    expect(settingsForm(t, saved, fields, false).ready).toBe(false);
    expect(settingsForm(t, saved, { ...fields, minecraftIdle: '10' }, false).ready).toBe(true);
    expect(settingsForm(t, saved, { ...fields, minecraftIdle: '1441' }, false).problems).toEqual([u.zeroToDay]);
    const changed = settingsForm(t, saved, { ...fields, perUser: '2' }, false);
    expect(changed.ready).toBe(true);
    expect(JSON.parse(changed.body!)).toEqual({
      sessionsPerUser: 2,
      gameServers: 0,
      idleMinutes: 30,
      minecraftIdleMinutes: 5,
      watchStreams: 20,
    });
    expect(settingsForm(t, saved, { ...fields, perUser: '', servers: '101', idle: '', watch: '0' }, false)).toEqual({
      settings: null,
      body: null,
      ready: false,
      problems: [u.oneToHundred, u.oneToThousand],
    });
  });

  it('say that the nightly backup failed or stopped, nothing while it runs', () => {
    const now = 1_798_000_000_000;
    const notice = (state: string, at: number | null) =>
      backupNotice(t, decodeBackup(JSON.stringify({ state, at }))!, now);
    expect([notice('ok', now), notice('unknown', null)]).toEqual([null, null]);
    expect(notice('failed', now - 7_200_000)).toContain('2h ago');
    expect(notice('failed', null)).toContain('no good one yet');
    expect(notice('late', now - 3 * 86_400_000)).toContain(t.ago(now - 3 * 86_400_000, now));
  });

  it('show the versions that are known', () => {
    const lines = (json: string) => versionLines(t, decodeVersions(json)).map(({ value }) => value);
    expect(lines('')).toEqual(['…', '…', __APP_VERSION__, '…']);
    expect(lines('{"tracker": "1"}')).toEqual(['1', u.notReachable, __APP_VERSION__, u.notReachable]);
  });
});

describe('the APWorlds', () => {
  const info: ArchipelagoInfo = decodeArchipelagoInfo(
    JSON.stringify({
      releases: [
        {
          version: '0.6.2',
          games: [
            { game: 'Hollow Knight', source: 'bundled', needsFile: 'hollow.sfc' },
            { game: 'Celeste', source: 'uploaded', apworld: 'celeste.apworld' },
          ],
          failed: [{ name: 'broken.apworld', reason: 'No module' }],
        },
        { version: '0.6.1' },
      ],
      apworlds: [
        { file: 'celeste.apworld', release: '0.6.2', source: 'uploaded', size: 2048, version: '1.0' },
        { file: 'empty.apworld', release: '0.6.2', source: 'uploaded' },
        { file: 'other.apworld', release: '0.6.1', source: 'uploaded' },
      ],
    }),
  )!;
  const titles = (filter: string, source: string) =>
    releaseView(t, info, null, filter, source)!.chips.map(({ title }) => title);

  it("are a release's games by name, with the others' files to try", () => {
    const view = releaseView(t, info, null, '', 'all')!;
    expect(view.pills).toEqual([
      { version: '0.6.2', on: true },
      { version: '0.6.1', on: false },
    ]);
    expect(view.chips.map(({ title, color }) => [title, color])).toEqual([
      ['Celeste', 'var(--c-key)'],
      ['empty.apworld', 'var(--c-trap)'],
      ['Hollow Knight', 'var(--c-muted)'],
    ]);
    expect(view.chips[0]!.tip).toBe(`celeste.apworld – ${t.fileSize(2048)}`);
    expect(view.uploaded).toEqual(['celeste.apworld', 'empty.apworld']);
    expect(view.others.map(({ file }) => file)).toEqual(['other.apworld']);
    expect(view.failed).toHaveLength(1);
    expect(view.needsFile).toBe(t.apworlds.needsFile('Hollow Knight (hollow.sfc)'));
    expect(releaseView(t, info, '0.6.1', '', 'all')!.needsFile).toBeNull();
    expect(titles('', 'bundled')).toEqual(['Hollow Knight']);
    expect(titles('celeste.ap', 'custom')).toEqual(['Celeste']);
    expect(releaseView(t, info, '0.6.1', '', 'custom')!.others).toHaveLength(2);
    expect(releaseView(t, { ...info, apworlds: [] }, null, '', 'custom')!.noneYet).toBe(true);
    expect(releaseView(t, { releases: [], apworlds: [], versions: [], empty: true }, null, '', 'all')).toBeNull();
  });

  it('have older versions, which go once no session uses them', () => {
    const older = { file: 'celeste.apworld', release: '0.6.2', size: 2048 };
    const versions = [
      { ...older, hash: 'a'.repeat(64), game: 'Celeste', version: '1.0', sessions: ['friday-chaos'] },
      { ...older, hash: 'b'.repeat(64), game: null, version: null, sessions: [] },
      { ...older, hash: 'c'.repeat(64), game: null, version: null, sessions: [], release: '0.6.1' },
    ];
    const view = releaseView(t, { ...info, versions }, null, '', 'all')!;
    expect(view.older.map(({ title, line, removable }) => [title, line, removable])).toEqual([
      ['Celeste 1.0', `${t.fileSize(2048)} · used by friday-chaos`, false],
      ['celeste.apworld (bbbbbbb)', `${t.fileSize(2048)} · unused`, true],
    ]);
  });

  it('go up in as few requests as the size allows, and what they bring is said', () => {
    const batch = Math.trunc((64 * 1024 * 1024) / 3) * 4;
    expect(apworldParts([batch / 2, batch / 2, 1])).toEqual([[0, 1], [2]]);
    expect(apworldParts([batch, 1])).toEqual([[0], [1]]);
    const result = (json: object) => decodeApworldResult(t, JSON.stringify({ file: 'a.apworld', ...json }))!;
    expect(result({ games: ['A', 'B'] })).toMatchObject({ ok: true, line: t.apworlds.brings('a.apworld', 'A, B') });
    expect(result({ error: 'No' })).toMatchObject({ ok: false, line: t.apworlds.notAdded('a.apworld', 'No') });
    expect(result({ conflict: { sameFile: true, game: 'A', otherFile: 'b.apworld' } }).conflictLines).toEqual([
      t.apworlds.replacesFile('a.apworld'),
      t.apworlds.replacesGame('a.apworld', 'A', 'b.apworld'),
    ]);
    expect(adminUploadPillTip(t, 'WAITING', null)).toBe(t.apworlds.pillWaiting);
    expect(adminWithDetail('Not now.', 'Traceback')).toBe('Not now.\nTraceback');
    expect(adminWithDetail('Not now.', ' ')).toBe('Not now.');
  });
});

describe("a tracker pack's card", () => {
  const base = {
    id: 'hk-1.0',
    name: 'HK Pack',
    gameName: 'Hollow Knight',
    version: '1.0',
    suggestion: 'Hollow Knight',
    variants: [
      { key: '', name: 'Standard', flags: ['ap'] },
      { key: 'items', name: 'Items only' },
    ],
    matchedWith: 'Hollow Knight',
    maps: 2,
    images: 2,
    locations: 100,
    placed: 80,
    unmatched: 3,
    notes: ['one', 'two'],
  };
  const pack = (rest: object = {}): TrackerPack =>
    decodeTrackerPackList(JSON.stringify({ packs: [{ ...base, ...rest }] }))!.packs[0]!;

  it('offers its game, its variants and its use', () => {
    const p = t.trackerPacks;
    const card = pack().card(t, ['Celeste', 'Hollow Knight'], '0.6.2');
    expect(card).toMatchObject({
      game: 'Hollow Knight',
      suggestedTip: p.suggestedTip('Hollow Knight'),
      inUseEnabled: true,
      warning: null,
    });
    expect(card.games.map(({ value }) => value)).toEqual(['', 'Celeste', 'Hollow Knight']);
    expect(card.variants).toHaveLength(2);
    expect(card.lines.map(({ text }) => text)).toEqual([p.maps(2, 2), p.places(80, 100), p.notes(2)]);
    expect(card.lines.at(-1)!.tip).toBe('one\ntwo');
    // A variant PopTracker doesn't connect to Archipelago
    expect(pack({ variant: 'items' }).card(t, [], null).lines.map(({ text }) => text)).toContain(p.noAutotracking);
    const none = pack({ suggestion: null, gameName: null, matchedWith: null }).card(t, [], null);
    expect(none).toMatchObject({ inUseEnabled: false, warning: p.namesNoGame });
  });

  it('sends what each choice sets', () => {
    expect(pack().gameBody('Hollow Knight')).toBeNull();
    expect(JSON.parse(pack().gameBody('Celeste')!)).toEqual({ game: 'Celeste', variant: '', inUse: false });
    expect(JSON.parse(pack().useBody(true))).toEqual({ game: 'Hollow Knight', variant: '', inUse: true });
    expect(JSON.parse(pack().variantBody('items')!)).toEqual({ variant: 'items', inUse: false });
    // Without a game it is out of use
    expect(JSON.parse(pack({ game: 'Celeste', inUse: true }).gameBody('')!)).toEqual({ variant: '', inUse: false });
  });
});
