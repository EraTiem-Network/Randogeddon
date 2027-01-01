// The Administrator sections' state with a made-up server: the accounts and an invitation, what is done to one account
// (its link again or elsewhere, its limit, a time-out, a suspension, letting it in, its deletion), the settings for
// everyone, the versions; the APWorlds' upload (what would replace something asked, the pills going after 10 s), try
// and removal; the game icons' upload (compacted first) and removal; the tracker packs' upload (one there asked), their
// settings and deletion. Each request's method, path and body; one at a time; what each said. The answers are the e2e
// tests' fixtures.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { beforeAll, describe, expect, it } from 'vitest';
import { i18n } from '#lib/i18n.svelte.ts';
import { adminTexts, releaseView, texts } from '#lib/shared.ts';
import { fakeServer, ok, settled } from '../cheats/fakes.ts';
import {
  ApworldsState,
  GameIconsState,
  SettingsState,
  TrackerPacksState,
  UserActions,
  UsersState,
  VersionsState,
  type Wait,
} from './admin.svelte.ts';
import type { ImageTools } from './images.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const USERS = '/api/admin/users';
const NO_CONTENT = { status: 204, body: '' };
const REFUSED = { status: 409, body: '{"message": "Not now."}' };

const a = () => adminTexts(texts('en'));
const json = (body: string | null | undefined) => JSON.parse(body ?? 'null') as unknown;

beforeAll(() => {
  i18n.lang = 'en';
  i18n.t = texts('en');
});

/** A wait that ends only when told; how long each was. */
function fakeWait() {
  const waited: number[] = [];
  const ends: (() => void)[] = [];
  const wait: Wait = (ms) =>
    new Promise((resolve) => {
      waited.push(ms);
      ends.push(resolve);
    });
  return { wait, waited, end: () => ends.shift()?.() };
}

describe('the accounts', () => {
  it('loads them and invites one: the form empties, the list and the panel are asked again', async () => {
    const server = fakeServer({
      [`GET ${USERS}`]: ok(fixture('admin-users.json')),
      [`POST ${USERS}`]: ok(JSON.stringify({ id: 'u-new', email: 'new@example.org', state: 'invited' })),
    });
    let changed = 0;
    const users = new UsersState(server.requester, () => changed++);
    await users.load();
    expect(users.users?.map((user) => user.label)).toEqual(['Alice', 'Bob', 'Testplayer', 'newcomer@example.org']);

    expect(await users.invite(' new@example.org ', 'Newbie')).toBe(true);
    const sent = server.asked.find((asked) => asked.key === `POST ${USERS}`);
    expect(json(sent?.body)).toEqual({ email: 'new@example.org', suggestedName: 'Newbie' });
    expect(server.count(`GET ${USERS}`)).toBe(2);
    expect(changed).toBe(1);
    expect(users.invited).toBe(a().users.invited('new@example.org'));
  });

  it('says why an invitation was refused, and keeps the form', async () => {
    const server = fakeServer({ [`POST ${USERS}`]: REFUSED });
    const users = new UsersState(server.requester, () => {});
    expect(await users.invite('new@example.org', '')).toBe(false);
    expect(json(server.asked[0]?.body)).toEqual({ email: 'new@example.org' });
    expect(users.invited).toBe('Not now.');
  });

  it('a list that does not load says why', async () => {
    const server = fakeServer({});
    const users = new UsersState(server.requester, () => {});
    await users.load();
    expect(users.users).toBeNull();
    expect(users.problem).not.toBeNull();
  });
});

describe('one account', () => {
  async function bob(answers: Parameters<typeof fakeServer>[0] = {}) {
    const server = fakeServer({ [`GET ${USERS}`]: ok(fixture('admin-users.json')), ...answers });
    const users = new UsersState(server.requester, () => {});
    await users.load();
    const user = users.users!.find((one) => one.id === 'u-bob')!;
    let changed = 0;
    let deleted = 0;
    const actions = new UserActions(
      server.requester,
      () => user,
      () => changed++,
      () => deleted++,
    );
    return { server, actions, changed: () => changed, deleted: () => deleted };
  }

  it('sends its link again, or to another address', async () => {
    const { server, actions, changed } = await bob({
      [`POST ${USERS}/u-bob/invite`]: NO_CONTENT,
      [`PUT ${USERS}/u-bob/email`]: NO_CONTENT,
    });
    await actions.sendAgain();
    expect(server.asked.at(-1)).toEqual({ key: `POST ${USERS}/u-bob/invite`, body: null });
    expect(actions.said).toBe(a().users.newLinkWent('bob@example.org'));
    expect(await actions.sendThere(' other@example.org ')).toBe(true);
    expect(json(server.asked.at(-1)?.body)).toEqual({ email: 'other@example.org' });
    expect(actions.said).toBe(a().users.linkWentTo('other@example.org'));
    expect(changed()).toBe(2);
  });

  it('sets its own limit and the default again', async () => {
    const { server, actions } = await bob({ [`PUT ${USERS}/u-bob/session-limit`]: NO_CONTENT });
    await actions.saveLimit(3);
    expect(json(server.asked.at(-1)?.body)).toEqual({ limit: 3 });
    expect(actions.said).toBe(a().users.limitSaved('Bob'));
    await actions.saveLimit(null);
    expect(json(server.asked.at(-1)?.body)).toEqual({});
  });

  it('times it out, suspends it, lets it in again, one at a time', async () => {
    const { server, actions } = await bob({
      [`POST ${USERS}/u-bob/block`]: NO_CONTENT,
      [`DELETE ${USERS}/u-bob/block`]: NO_CONTENT,
    });
    const first = actions.block('7d', ' Spam ');
    // A second click while the first goes is dropped
    expect(await actions.block(null, '')).toBe(false);
    expect(await first).toBe(true);
    expect(json(server.asked.at(-1)?.body)).toEqual({ timeOut: '7d', reason: 'Spam' });
    expect(actions.said).toBe(a().users.timedOutDone('Bob'));
    expect(await actions.block(null, '')).toBe(true);
    expect(json(server.asked.at(-1)?.body)).toEqual({});
    expect(actions.said).toBe(a().users.suspendedDone('Bob'));
    expect(await actions.letIn()).toBe(true);
    expect(server.asked.at(-1)).toEqual({ key: `DELETE ${USERS}/u-bob/block`, body: null });
    expect(server.count(`POST ${USERS}/u-bob/block`)).toBe(2);
  });

  it('deletes it; a refusal stays on its part', async () => {
    let refuse = true;
    const { server, actions, deleted } = await bob({
      [`POST ${USERS}/u-bob/delete`]: () => (refuse ? REFUSED : NO_CONTENT),
    });
    expect(await actions.remove('')).toBe(false);
    expect(actions.action.problem).toBe('Not now.');
    expect(deleted()).toBe(0);
    refuse = false;
    expect(await actions.remove('Asked to')).toBe(true);
    expect(json(server.asked.at(-1)?.body)).toEqual({ reason: 'Asked to' });
    expect(deleted()).toBe(1);
  });
});

describe('the settings for everyone', () => {
  it('loads them, saves them once they changed and fit', async () => {
    const server = fakeServer({
      'GET /api/admin/settings': ok(fixture('admin-settings.json')),
      'PUT /api/admin/settings': NO_CONTENT,
    });
    const settings = new SettingsState(server.requester);
    expect(settings.defaultLimit).toBeNull();
    await settings.load();
    expect([settings.perUser, settings.servers, settings.idle, settings.watch]).toEqual(['1', '8', '30', '']);
    expect(settings.defaultLimit).toBe(1);
    expect(settings.form.ready).toBe(false);
    settings.servers = '0';
    expect(settings.form.ready).toBe(false);
    expect(Array.from(settings.form.problems)).toEqual([a().users.oneToHundred]);
    settings.servers = '';
    settings.perUser = '2';
    expect(settings.form.ready).toBe(true);
    await settings.save();
    expect(json(server.asked.at(-1)?.body)).toEqual({
      sessionsPerUser: 2,
      gameServers: 0,
      idleMinutes: 30,
      minecraftIdleMinutes: 5,
      watchStreams: 0,
    });
    expect(settings.said).toEqual({ ok: true, text: a().users.saved });
    expect(settings.defaultLimit).toBe(2);
    expect(settings.form.ready).toBe(false);
  });
});

describe('the versions', () => {
  it('are asked for once', async () => {
    const server = fakeServer({ 'GET /api/admin/versions': ok(fixture('admin-versions.json')) });
    const versions = new VersionsState(server.requester);
    await versions.load();
    expect(versions.versions).not.toBeNull();
  });
});

describe('the APWorlds', () => {
  const PATH = '/api/admin/apworlds';
  const file = (name: string) => ({ fileName: name, content: 'UEsDBA==' });

  it('uploads, asks before replacing, sends what may replace again, the pills stay where one was skipped', async () => {
    const server = fakeServer({
      [`GET ${PATH}`]: ok(fixture('admin-apworlds.json')),
      [`POST ${PATH}`]: (body) => {
        const sent = json(body) as { replace: boolean; files: { fileName: string }[] };
        const results = sent.files.map(({ fileName }) =>
          fileName === 'testgame.apworld' && !sent.replace ? { file: fileName, conflict: { sameFile: true } }
          : fileName === 'bad.apworld' ? { file: fileName, error: 'Not an APWorld' }
          : { file: fileName, games: ['Newgame'] },
        );
        return ok(JSON.stringify({ results }));
      },
    });
    const { wait, waited } = fakeWait();
    const apworlds = new ApworldsState(server.requester, wait);
    await apworlds.load();
    apworlds.picking();
    const upload = apworlds.upload('0.6.2', [file('new.apworld'), file('testgame.apworld'), file('bad.apworld')]);
    await settled();
    expect(json(server.asked.find((asked) => asked.key === `POST ${PATH}`)?.body)).toEqual({
      release: '0.6.2',
      files: ['new.apworld', 'testgame.apworld', 'bad.apworld'].map((name) => ({ fileName: name, base64: 'UEsDBA==' })),
      replace: false,
    });
    expect(apworlds.pills.map((pill) => pill.state)).toEqual(['ADDED', 'ASKING', 'FAILED']);
    expect(apworlds.asking?.about.file).toBe('testgame.apworld');
    expect(Array.from(apworlds.asking!.about.conflictLines)).toEqual([a().apworlds.replacesFile('testgame.apworld')]);
    apworlds.asking!.answer(true);
    await upload;
    expect(json(server.asked.filter((asked) => asked.key === `POST ${PATH}`)[1]?.body)).toEqual({
      release: '0.6.2',
      files: [{ fileName: 'testgame.apworld', base64: 'UEsDBA==' }],
      replace: true,
    });
    expect(apworlds.pills.map((pill) => pill.state)).toEqual(['ADDED', 'ADDED', 'FAILED']);
    expect(apworlds.pills[2]?.detail).toBe(a().apworlds.notAdded('bad.apworld', 'Not an APWorld'));
    // Not everything added: they stay until cleared
    expect(waited).toEqual([]);
    expect(apworlds.busy).toBeNull();
  });

  it('a skipped file is not sent again; pills of an upload without trouble go after 10 s', async () => {
    const server = fakeServer({
      [`POST ${PATH}`]: (body) => {
        const sent = json(body) as { files: { fileName: string }[] };
        const name = sent.files[0]!.fileName;
        return ok(
          JSON.stringify({
            results: [name === 'testgame.apworld' ? { file: name, conflict: { sameFile: true } } : { file: name }],
          }),
        );
      },
    });
    const { wait, waited, end } = fakeWait();
    const apworlds = new ApworldsState(server.requester, wait);
    apworlds.picking();
    const skipped = apworlds.upload('0.6.2', [file('testgame.apworld')]);
    await settled();
    apworlds.asking!.answer(false);
    await skipped;
    expect(server.count(`POST ${PATH}`)).toBe(1);
    expect(apworlds.pills).toEqual([
      { file: 'testgame.apworld', state: 'SKIPPED', detail: a().apworlds.skipped('testgame.apworld') },
    ]);

    apworlds.picking();
    const added = apworlds.upload('0.6.2', [file('new.apworld')]);
    await settled();
    expect(apworlds.pills.map((pill) => pill.state)).toEqual(['ADDED']);
    expect(waited).toEqual([10_000]);
    end();
    await added;
    expect(apworlds.pills).toEqual([]);
  });

  it('a refused upload marks its files failed', async () => {
    const server = fakeServer({ [`POST ${PATH}`]: REFUSED });
    const apworlds = new ApworldsState(server.requester, fakeWait().wait);
    apworlds.picking();
    await apworlds.upload('0.6.2', [file('new.apworld')]);
    expect(apworlds.pills).toEqual([{ file: 'new.apworld', state: 'FAILED', detail: 'Not now.' }]);
  });

  it('tries another release file and removes picked ones, saying what happened', async () => {
    const server = fakeServer({
      [`GET ${PATH}`]: ok(fixture('admin-apworlds.json')),
      [`POST ${PATH}/try`]: ok(JSON.stringify({ file: 'oldgame.apworld', games: ['Oldgame'] })),
      [`POST ${PATH}/remove`]: NO_CONTENT,
    });
    const apworlds = new ApworldsState(server.requester, fakeWait().wait);
    await apworlds.load();
    const other = Array.from(releaseView(texts('en'), apworlds.info!, null, '', 'all')!.others)[0]!;
    await apworlds.tryWith('0.6.2', other);
    expect(json(server.asked.find((asked) => asked.key === `POST ${PATH}/try`)?.body)).toEqual({
      release: '0.6.2',
      from: '0.6.1',
      file: 'oldgame.apworld',
    });
    expect(apworlds.outcome).toEqual([{ ok: true, text: a().apworlds.brings('oldgame.apworld', 'Oldgame') }]);
    await apworlds.remove('0.6.2', ['testgame.apworld']);
    expect(json(server.asked.at(-2)?.body)).toEqual({
      release: '0.6.2',
      files: ['testgame.apworld'],
      versions: [],
    });
    expect(apworlds.outcome).toEqual([{ ok: true, text: a().apworlds.removed('testgame.apworld', '0.6.2') }]);
  });
});

describe('the game icons', () => {
  const PATH = '/api/admin/gameicons';
  const picture = { fileName: 'icon.png', content: 'iVBORw0KGgo=' };

  function images(size: { width: number; height: number } | null) {
    const compacted: [number, number][] = [];
    const tools: ImageTools = {
      size: async () => size,
      compact: async (_, width, height) => {
        compacted.push([width, height]);
        return 'c21hbGw=';
      },
    };
    return { tools, compacted };
  }

  it('compacts a large picture before its upload; the chips are told', async () => {
    const server = fakeServer({
      [`GET ${PATH}`]: ok(fixture('admin-gameicons.json')),
      [`POST ${PATH}`]: ok('{"icons": []}'),
    });
    const { tools, compacted } = images({ width: 512, height: 256 });
    let refreshed = 0;
    const icons = new GameIconsState(server.requester, () => refreshed++, tools);
    icons.other = 'Newgame';
    await icons.upload('Newgame', picture);
    expect(compacted).toEqual([[128, 64]]);
    expect(json(server.asked.find((asked) => asked.key === `POST ${PATH}`)?.body)).toEqual({
      game: 'Newgame',
      base64: 'c21hbGw=',
    });
    expect(icons.outcome).toEqual({ ok: true, text: a().gameIcons.added('Newgame') });
    expect(icons.other).toBe('');
    expect(refreshed).toBe(1);
  });

  it('sends a small picture as it is; refuses what is not a picture without a request', async () => {
    const server = fakeServer({ [`POST ${PATH}`]: ok('{"error": "Too small"}') });
    const small = images({ width: 64, height: 64 });
    const icons = new GameIconsState(server.requester, () => {}, small.tools);
    await icons.upload('Hollow Knight', picture);
    expect(small.compacted).toEqual([]);
    expect(json(server.asked.find((asked) => asked.key === `POST ${PATH}`)?.body)).toEqual({
      game: 'Hollow Knight',
      base64: picture.content,
    });
    expect(icons.outcome).toEqual({ ok: false, text: a().gameIcons.notAdded('Hollow Knight', 'Too small') });

    const broken = new GameIconsState(server.requester, () => {}, images(null).tools);
    const before = server.asked.length;
    await broken.upload('Hollow Knight', picture);
    expect(server.asked.length).toBe(before);
    expect(broken.outcome).toEqual({
      ok: false,
      text: a().gameIcons.notAdded('Hollow Knight', a().gameIcons.notAnImage),
    });
  });

  it('removes one; a refusal shows what the gateway said below it', async () => {
    const server = fakeServer({
      [`POST ${PATH}/remove`]: { status: 502, body: '{"message": "Not now.", "detail": "Gateway down"}' },
    });
    const icons = new GameIconsState(server.requester, () => {}, images(null).tools);
    icons.removing = 'Hollow Knight';
    await icons.remove('Hollow Knight');
    expect(json(server.asked[0]?.body)).toEqual({ game: 'Hollow Knight' });
    expect(icons.removing).toBeNull();
    expect(icons.outcome?.ok).toBe(false);
    expect(icons.outcome?.text.endsWith('\nGateway down')).toBe(true);
  });
});

describe('the tracker packs', () => {
  const PATH = '/api/admin/trackerpacks';
  const zip = { fileName: 'testpack.zip', content: 'UEsDBA==' };
  const LIST = fixture('admin-trackerpacks.json');
  const testpack = JSON.parse(LIST).packs[0];

  it('asks before replacing one of the same ID; replaces once confirmed, the pill goes after 10 s', async () => {
    const server = fakeServer({
      [`GET ${PATH}`]: ok(LIST),
      [`POST ${PATH}`]: (body) =>
        ok(
          JSON.stringify(
            (json(body) as { replace: boolean }).replace ?
              { file: 'testpack.zip', pack: testpack }
            : { file: 'testpack.zip', conflict: testpack },
          ),
        ),
    });
    const { wait, waited, end } = fakeWait();
    const packs = new TrackerPacksState(server.requester, wait);
    const upload = packs.upload(zip);
    await settled();
    expect(json(server.asked[0]?.body)).toEqual({ fileName: 'testpack.zip', base64: 'UEsDBA==', replace: false });
    expect(packs.pill?.state).toBe('ASKING');
    expect(packs.asking?.about.id).toBe('testpack-1.0.0');
    packs.asking!.answer(true);
    await settled();
    expect(json(server.asked.filter((asked) => asked.key === `POST ${PATH}`)[1]?.body)).toEqual({
      fileName: 'testpack.zip',
      base64: 'UEsDBA==',
      replace: true,
    });
    expect(packs.pill).toEqual({
      file: 'testpack.zip',
      state: 'ADDED',
      detail: a().trackerPacks.added(a().trackerPacks.named('Testpack', '1.0.0')),
    });
    expect(waited).toEqual([10_000]);
    end();
    await upload;
    expect(packs.pill).toBeNull();
  });

  it('a skipped one is not sent again', async () => {
    const server = fakeServer({
      [`POST ${PATH}`]: ok(JSON.stringify({ file: 'testpack.zip', conflict: testpack })),
    });
    const packs = new TrackerPacksState(server.requester, fakeWait().wait);
    const upload = packs.upload(zip);
    await settled();
    packs.asking!.answer(false);
    await upload;
    expect(server.count(`POST ${PATH}`)).toBe(1);
    expect(packs.pill).toEqual({
      file: 'testpack.zip',
      state: 'SKIPPED',
      detail: a().trackerPacks.skipped('testpack.zip'),
    });
  });

  it('sets a pack and deletes one; the answer is the new list', async () => {
    const server = fakeServer({
      [`GET ${PATH}`]: ok(LIST),
      [`PUT ${PATH}/metroidpack-0.3`]: ok(LIST),
      [`DELETE ${PATH}/testpack-1.0.0`]: REFUSED,
    });
    const packs = new TrackerPacksState(server.requester, fakeWait().wait);
    await packs.load();
    const [first, second] = Array.from(packs.list!.packs);
    await packs.set(second!, second!.useBody(true));
    expect(json(server.asked.at(-1)?.body)).toEqual({ game: 'Super Metroid', variant: '', inUse: true });
    expect(packs.outcome).toBeNull();
    await packs.remove(first!);
    expect(server.asked.at(-1)).toEqual({ key: `DELETE ${PATH}/testpack-1.0.0`, body: null });
    expect(packs.outcome).toEqual({ ok: false, text: 'Not now.' });
    expect(packs.busy).toBeNull();
  });
});
