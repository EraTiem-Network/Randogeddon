// A made-up Randogeddon server for the logged-in app's tests (page.route on /api/ and /downloads/): who is logged in,
// their sessions and account from the fixtures, the login's steps, a session's dashboard (its state, its live stream,
// the connection, the files, a slot's detail and lists, the bridge's downloads), every request kept with its body. A
// test changes what it answers by [FakeServer.on], what the stream sends by [FakeServer.streamed] (once
// [FakeServer.release] let it; [FakeServer.drops] streams first end without a state), the games' icons (one, a
// made-up SVG), the session's watchers and its share link (kept as they are changed), a slot's pack map and the
// pack's logic ([FakeServer.packs], [FakeServer.packLogic]; the maps' pictures and the item sheet small made-up PNGs
// made from bytes here), a session's spoiler log (its outline, settings, lines by ranges, search, lists filtered by
// slot and search) and the Session-Management panel (the sessions, a session's view, its game server's stream
// ([FakeServer.serverState], [FakeServer.serverLog]), people, the spoiler log's run, the logic, the Minecraft servers
// and their logs; since 0.25.8 its actions: every change answered 204, a part given or taken kept, an address invited
// as a new account). More routes from another module: [FakeServer.use] (asked before the defaults, after [on]); an
// answer held back until a test lets it go: [FakeServer.hold]. Made-up people only (Alice, Bob, Carol, Dave, Erin,
// Eve, Testplayer).
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { deflateSync } from 'node:zlib';
import type { Page, Route } from '@playwright/test';
import { cheatsAndBlocked } from './server-blocked.ts';

export const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`./fixtures/${name}`, import.meta.url)), 'utf8');

export const TOKEN = 'Testtoken-0123456789';
export const PASSWORD = 'a long enough password';
export const NOT_LOGGED_IN = JSON.stringify({ message: 'Not logged in.', code: 'NOT_LOGGED_IN' });

/** Every console error and uncaught error of [page] from now on. */
export function problems(page: Page): string[] {
  const seen: string[] = [];
  page.on('console', (message) => {
    if (message.type() === 'error') seen.push(message.text());
  });
  page.on('pageerror', (error) => seen.push(error.message));
  return seen;
}

/** The errors but the browser's own note of an answer the test asked for (a 401, a 404, …). */
export function unexpected(errors: string[]): string[] {
  return errors.filter((error) => !/Failed to load resource: the server responded with a status of \d{3}/.test(error));
}

export interface Call {
  method: string;
  path: string;
  body: unknown;
  /** The query, `?` and all ("": none). */
  query: string;
}

export interface Answer {
  status: number;
  body?: string;
}

/** The dashboard's summary: the fixture with its logic running. */
export const DASHBOARD_SUMMARY = withLogic(fixture('summary.json'));
export const DASHBOARD_UPDATED = withLogic(fixture('summary-updated.json'));

function withLogic(json: string): string {
  return JSON.stringify({ ...JSON.parse(json), logic: { status: 'running' } });
}

/** The one game with an icon (Hollow Knight's, a made-up picture: a square with a circle). */
export const GAME_ICON_PATH = '/api/gameicons/1a2b3c4d';
export const GAME_ICON =
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><rect width="16" height="16" fill="#2a6"/>' +
  '<circle cx="8" cy="8" r="5" fill="#fff"/></svg>';

/** The avatars, by their hashes; any other hash answers 404. */
export const AVATARS = { alice: 'a1'.repeat(16), bob: 'b0'.repeat(16) };

const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(bytes: Buffer): number {
  let c = 0xffffffff;
  for (const b of bytes) c = CRC_TABLE[(c ^ b) & 0xff]! ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type: string, data: Buffer): Buffer {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([length, body, crc]);
}

/** A made-up picture [width] by [height] as a PNG (RGBA), each pixel's colour by [colour]. */
export function png(width: number, height: number, colour: (x: number, y: number) => number[]): Buffer {
  const raw = Buffer.alloc((width * 4 + 1) * height);
  for (let y = 0; y < height; y++) {
    const row = y * (width * 4 + 1);
    raw[row] = 0;
    for (let x = 0; x < width; x++) {
      const [r = 0, g = 0, b = 0, a = 255] = colour(x, y);
      raw.set([r, g, b, a], row + 1 + x * 4);
    }
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header.set([8, 6, 0, 0, 0], 8);
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk('IHDR', header),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

/** The pack's maps' pictures (a dark land with a lighter river; a brown pass) and its item sheet (two squares). */
export const PICTURES: Record<string, Buffer> = {
  'maps/0': png(320, 200, (x, y) => (Math.abs(y - 100 - Math.sin(x / 30) * 20) < 8 ? [70, 120, 160] : [32, 48, 56])),
  'maps/1': png(160, 100, (x, y) => ((x + y) % 40 < 20 ? [96, 72, 48] : [80, 60, 40])),
  'items/0': png(64, 32, (x, y) => {
    const inside = Math.hypot((x % 32) - 16, y - 16) < 12;
    if (!inside) return [0, 0, 0, 0];
    return x < 32 ? [220, 220, 240] : [240, 200, 60];
  }),
};

/** A made-up face: a skin tone's circle with two eyes and a mouth on a coloured ground. */
function face(ground: number[], skin: number[]): Buffer {
  return png(256, 256, (x, y) => {
    const [dx, dy] = [x - 128, y - 128];
    const eye = Math.hypot(Math.abs(dx) - 34, dy + 22) < 11;
    const mouth = Math.abs(Math.hypot(dx, dy - 8) - 52) < 6 && dy > 30;
    if (eye || mouth) return [40, 30, 40];
    return Math.hypot(dx, dy) < 92 ? skin : ground;
  });
}

const FACES: Record<string, Buffer> = {
  [AVATARS.alice]: face([70, 60, 160], [250, 205, 160]),
  [AVATARS.bob]: face([30, 140, 120], [255, 220, 90]),
};

/** The answer to an avatar's path (`/api/avatars/{hash}`, or a share link's); `null`: another path. */
export function avatarAnswer(path: string): { status: number; contentType: string; body: Buffer | string } | null {
  const hash = /^\/api\/(?:watch\/[^/]+\/)?avatars\/([^/]+)$/.exec(path)?.[1];
  if (hash === undefined) return null;
  const picture = FACES[hash];
  if (picture) return { status: 200, contentType: 'image/png', body: picture };
  return { status: 404, contentType: 'application/json', body: '{"message":"No such avatar","code":"NO_AVATAR"}' };
}

/** [json]'s people (a summary's, a list's) with their `avatars`, by their names. */
export function withAvatars(json: string, avatars: Record<string, string>): string {
  const value = JSON.parse(json) as { people: { name: string }[] };
  const people = value.people.map((one) => (avatars[one.name] ? { ...one, avatar: avatars[one.name] } : one));
  return JSON.stringify({ ...value, people });
}

interface Person {
  id: string;
  name: string;
  role: string;
  slots?: string[];
  deleted?: boolean;
}

const SLOTS = (JSON.parse(fixture('summary.json')) as { players: { slot: number; name: string; game: string }[] })
  .players;

type Handler = (body: unknown) => Answer;

/**
 * More of the made-up server, e.g. another module's routes: the answer to `method path` (with its body and query), or
 * `null` (not its route: the next one's, else the defaults).
 */
export type Extra = (method: string, path: string, body: unknown, query: URLSearchParams) => Answer | null;

export class FakeServer {
  /** Someone is logged in. */
  loggedIn = true;
  me = fixture('me.json');
  sessions = fixture('sessions.json');
  account = fixture('account.json');
  /** The session's state (`GET …/state`), and what its stream sends. */
  summary = DASHBOARD_SUMMARY;
  streamed: string | null = null;
  /** Each stream waits for it before it answers. */
  release: Promise<void> | null = null;
  /** How many streams end without a state before one sends it (a dropped stream). */
  drops = 0;
  /** A slot's detail (each slot under its own number, name and game). */
  player = fixture('player-1-pack.json');
  /** Each slot's pack map (`GET …/player/{n}/pack`); a slot without one answers 404 (its game has no pack in use). */
  packs: Record<number, string> = { 1: fixture('pack-map.json') };
  /** The pack's own logic as it answers now (`GET …/player/{n}/pack/logic`, for a slot with a pack). */
  packLogic = fixture('pack-logic.json');
  /** The games' icons (`GET /api/gameicons`). */
  gameIcons = fixture('gameicons.json');
  /** The session's watchers, the accounts that can be added, its share link (as `GET …/share` answers it). */
  watchers: Person[] = (JSON.parse(fixture('watchers.json')) as { people: Person[] }).people;
  watcherChoices = fixture('watcher-choices.json');
  share = fixture('share-on.json');
  /** The panel's sessions (`GET /api/manage`), a session's view and people as its Session-Managers see them. */
  manage = fixture('manage.json');
  manageSession = fixture('manage-session.json');
  managePeople = fixture('manage-people.json');
  /** What a session's game server stream sends: its state, then its log. */
  serverState = fixture('server-state.json');
  serverLog = fixture('server-log.json');
  /** The accounts that can be given a part in the panel (`GET …/people/choices`), kept as parts are given. */
  peopleChoices = fixture('people-choices.json');
  /** The spoiler log's outline (`GET …/spoiler`). */
  spoiler = fixture('spoiler.json');
  calls: Call[] = [];
  private handlers = new Map<string, Handler>();
  private extras: Extra[] = [cheatsAndBlocked()];
  private holds = new Map<string, Promise<void>>();

  /** What `METHOD /path` answers from now on. */
  on(key: string, handler: Handler | Answer) {
    this.handlers.set(key, typeof handler === 'function' ? handler : () => handler);
  }

  /** More routes ([extra]), asked in the order added, after [on]'s and before the defaults. */
  use(extra: Extra) {
    this.extras.push(extra);
  }

  /**
   * Holds the answers to `METHOD /path` back (a button's busy state) until the function it gives is called; the
   * requests are kept at once.
   */
  hold(key: string): () => void {
    let release = () => {};
    this.holds.set(
      key,
      new Promise<void>((resolve) => {
        release = () => {
          this.holds.delete(key);
          resolve();
        };
      }),
    );
    return release;
  }

  /** The requests to `METHOD /path` so far, their bodies. */
  bodies(key: string): unknown[] {
    return this.calls.filter((c) => `${c.method} ${c.path}` === key).map((c) => c.body);
  }

  async attach(page: Page) {
    await page.route('**/api/**', (route) => this.handle(route));
    await page.route('**/downloads/**', (route) => this.handle(route));
  }

  private async handle(route: Route) {
    const request = route.request();
    const url = new URL(request.url());
    const path = url.pathname;
    const method = request.method();
    const text = request.postData();
    let body: unknown = null;
    try {
      body = text ? JSON.parse(text) : null;
    } catch {
      body = text;
    }
    this.calls.push({ method, path, body, query: url.search });
    // The live stream: one state, then it ends (the page opens it again a little later)
    if (this.loggedIn && method === 'GET' && /^\/api\/sessions\/[^/]+\/stream$/.test(path)) {
      await this.release;
      const dropped = this.drops > 0;
      if (dropped) this.drops--;
      const state = JSON.stringify(JSON.parse(this.streamed ?? this.summary));
      const sent = dropped ? '' : `event: state\ndata: ${state}\n\n`;
      await route.fulfill({
        status: 200,
        headers: { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store' },
        body: sent,
      });
      return;
    }
    // The panel's stream of a session's game server: its state and its log, then it ends (asked again a minute later)
    if (this.loggedIn && method === 'GET' && /^\/api\/sessions\/[^/]+\/manage\/stream$/.test(path)) {
      const state = JSON.stringify(JSON.parse(this.serverState));
      const log = JSON.stringify(JSON.parse(this.serverLog));
      await route.fulfill({
        status: 200,
        headers: { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store' },
        body: `retry: 60000\n\nevent: state\ndata: ${state}\n\nevent: log\ndata: ${log}\n\n`,
      });
      return;
    }
    if (path.startsWith('/downloads/')) {
      const file = path === '/downloads/bridge';
      await route.fulfill({
        status: 200,
        contentType: file ? 'application/json' : 'application/octet-stream',
        body: file ? fixture('bridge-downloads.json') : 'Testfile',
      });
      return;
    }
    const picture = /^\/api\/sessions\/[^/]+\/player\/\d+\/pack\/((?:maps|items)\/\d+)$/.exec(path);
    if (this.loggedIn && method === 'GET' && picture && PICTURES[picture[1]!]) {
      await route.fulfill({ status: 200, contentType: 'image/png', body: PICTURES[picture[1]!] });
      return;
    }
    if (this.loggedIn && method === 'GET' && path === GAME_ICON_PATH) {
      await route.fulfill({ status: 200, contentType: 'image/svg+xml', body: GAME_ICON });
      return;
    }
    const avatar = this.loggedIn && method === 'GET' ? avatarAnswer(path) : null;
    if (avatar) {
      await route.fulfill(avatar);
      return;
    }
    this.query = url.searchParams;
    const held = this.holds.get(`${method} ${path}`);
    if (held) await held;
    const answer =
      this.handlers.get(`${method} ${path}`)?.(body) ??
      this.extras.reduce<Answer | null>((found, extra) => found ?? extra(method, path, body, url.searchParams), null) ??
      this.answer(method, path, body);
    await route.fulfill({
      status: answer.status,
      contentType: 'application/json',
      body: answer.status === 204 ? undefined : (answer.body ?? '{}'),
    });
  }

  private query = new URLSearchParams();

  private watching(method: string, part: string, rest: string | undefined, body: unknown): Answer {
    return watchingAnswer(this, method, part, rest, body);
  }

  private answer(method: string, path: string, body: unknown): Answer {
    const key = `${method} ${path}`;
    const json = (text: string): Answer => ({ status: 200, body: text });
    if (key === 'GET /api/login/options') return json(fixture('login-options.json'));
    if (key === 'POST /api/login') {
      const login = body as { username?: string; password?: string };
      if (login.password !== PASSWORD) {
        return { status: 401, body: JSON.stringify({ message: 'Wrong name or password.', code: 'WRONG_LOGIN' }) };
      }
      this.loggedIn = true;
      return { status: 204 };
    }
    if (!this.loggedIn) return { status: 401, body: NOT_LOGGED_IN };
    switch (key) {
      case 'GET /api/me':
        return json(this.me);
      case 'GET /api/sessions':
        return json(this.sessions);
      case 'GET /api/drafts':
        return json('[]');
      case 'POST /api/logout':
        this.loggedIn = false;
        return { status: 204 };
      case 'GET /api/account':
        return json(this.account);
      case 'POST /api/account/avatar':
        this.account = JSON.stringify({ ...JSON.parse(this.account), avatar: AVATARS.alice });
        this.me = JSON.stringify({ ...JSON.parse(this.me), avatar: AVATARS.alice });
        return json(JSON.stringify({ avatar: AVATARS.alice }));
      case 'DELETE /api/account/avatar': {
        const { avatar: _account, ...account } = JSON.parse(this.account) as Record<string, unknown>;
        const { avatar: _me, ...me } = JSON.parse(this.me) as Record<string, unknown>;
        this.account = JSON.stringify(account);
        this.me = JSON.stringify(me);
        return { status: 204 };
      }
      case 'GET /api/account/bridge-keys':
        return json(fixture('bridge-keys.json'));
      case 'POST /api/account/2fa/setup':
        return json(fixture('totp-setup.json'));
      case 'POST /api/account/2fa/enable':
      case 'POST /api/account/2fa/codes':
        return json(fixture('recovery-codes.json'));
      case 'POST /api/account/bridge-keys':
        return json(fixture('bridge-key.json'));
      case 'GET /api/gameicons':
        return json(this.gameIcons);
      case 'GET /api/games':
        return json(fixture('games.json'));
      case 'GET /api/games/guide':
        return this.query.get('game') === 'Hollow Knight'
          ? json(fixture('game-guide.json'))
          : { status: 404, body: JSON.stringify({ message: 'No such game.', code: 'NO_GAME' }) };
      case 'GET /api/manage':
        return json(this.manage);
    }
    const people = /^\/api\/sessions\/[^/]+\/(watchers|share)(?:\/(.+))?$/.exec(path);
    if (people) return this.watching(method, people[1]!, people[2], body);
    const parts = /^\/api\/sessions\/[^/]+\/people(?:\/(.+))?$/.exec(path);
    if (parts && method !== 'GET') return partAnswer(this, method, parts[1], body);
    const action = /^\/api\/sessions\/[^/]+\/manage\/(.+)$/.exec(path);
    if (action && method === 'POST') return actionAnswer(action[1]!, body);
    const session = /^\/api\/sessions\/[^/]+(\/.*)$/.exec(path);
    if (session && method === 'GET') {
      const rest = session[1]!;
      const list = this.query.get('list');
      if (rest === '/state') return json(this.summary);
      if (rest === '/connection') return json(fixture('connection.json'));
      if (rest === '/files') return json(fixture('files.json'));
      if (rest === '/events') return json(fixture('events.json'));
      const panel = manageAnswer(this, rest, this.query);
      if (panel) return panel;
      const slot = /^\/player\/(\d+)(\/.*)?$/.exec(rest);
      if (slot) {
        if (slot[2] === '/checks') return json(fixture(`checks-${list === 'missing' ? 'missing' : 'available'}.json`));
        if (slot[2] === '/items') return json(fixture(`items-${list === 'received' ? 'received' : 'sent'}.json`));
        const pack = this.packs[Number(slot[1])];
        const none = { status: 404, body: JSON.stringify({ message: 'No tracker pack.', code: 'NO_TRACKER_PACK' }) };
        if (slot[2] === '/pack') return pack ? json(pack) : none;
        if (slot[2] === '/pack/logic') return pack ? json(this.packLogic) : none;
        const own = SLOTS.find((s) => s.slot === Number(slot[1]));
        return json(JSON.stringify({ ...JSON.parse(this.player), slot: own?.slot, name: own?.name, game: own?.game }));
      }
    }
    if (method === 'PUT' || method === 'DELETE' || key === 'POST /api/account/email') return { status: 204 };
    return { status: 404, body: JSON.stringify({ message: 'Not found.' }) };
  }
}

/** Of [lines] (a polled log's answer) the ones after `since` (all of them when it is behind). */
function since(lines: string, query: URLSearchParams): string {
  const log = JSON.parse(lines) as { lines: { n: number }[]; last: number };
  const after = Number(query.get('since') ?? '0');
  if (after > log.last) return lines;
  return JSON.stringify({ ...log, lines: log.lines.filter((line) => line.n > after) });
}

/** The rows of a spoiler list ([key] `placements` or `paths`) narrowed to the query's slot and search, a range. */
function spoilerList(file: string, key: string, query: URLSearchParams): string {
  const all = (JSON.parse(fixture(file)) as Record<string, Record<string, unknown>[]>)[key]!;
  const slot = query.get('slot');
  const q = query.get('q')?.toLowerCase() ?? '';
  const rows = all.filter((row) => {
    const values = Object.values(row).flat().map((value) => String(value));
    const bySlot = slot === null || [row.slot, row.finder, row.receiver].includes(slot);
    return bySlot && (q === '' || values.some((value) => value.toLowerCase().includes(q)));
  });
  const from = Number(query.get('from') ?? '0');
  const count = Number(query.get('count') ?? '50');
  return JSON.stringify({ total: rows.length, from, [key]: rows.slice(from, from + count) });
}

/** A session's spoiler log's and its panel's `GET`s ([rest]: what follows the session's path); `null`: neither. */
function manageAnswer(server: FakeServer, rest: string, query: URLSearchParams): Answer | null {
  const json = (text: string): Answer => ({ status: 200, body: text });
  switch (rest) {
    case '/spoiler':
      return json(server.spoiler);
    case '/spoiler/settings':
      return json(fixture('spoiler-settings.json'));
    case '/spoiler/log': {
      const all = JSON.parse(fixture('spoiler-lines.json')) as { total: number; lines: string[] };
      const from = Number(query.get('from') ?? '0');
      const lines = all.lines.slice(from, from + Number(query.get('count') ?? '200'));
      return json(JSON.stringify({ total: all.total, from, lines }));
    }
    case '/spoiler/search':
      return json(
        /moon/i.test(query.get('q') ?? '')
          ? fixture('spoiler-findings.json')
          : JSON.stringify({ lines: [], more: false }),
      );
    case '/spoiler/placements':
      return json(spoilerList('spoiler-placements.json', 'placements', query));
    case '/spoiler/paths':
      return json(spoilerList('spoiler-paths.json', 'paths', query));
    case '/manage':
      return json(server.manageSession);
    case '/people':
      return json(server.managePeople);
    case '/people/choices':
      return json(server.peopleChoices);
    case '/manage/spoiler-run':
    case '/support/spoiler-run':
      return json(fixture('spoiler-run.json'));
    case '/manage/spoiler-run/log':
    case '/support/spoiler-run/log':
      return json(since(fixture('spoiler-run-log.json'), query));
    case '/manage/logic':
      return json(fixture('logic.json'));
    case '/manage/logic/log':
      return json(since(fixture('logic-log.json'), query));
    case '/manage/minecraft':
      return json(fixture('minecraft.json'));
    case '/manage/minecraft/log':
      return json(fixture('minecraft-log.json'));
  }
  return null;
}

/**
 * The panel's actions (`POST …/manage/[action]`): taken (204), an address invited (`invite`) a new account with only
 * its address.
 */
function actionAnswer(action: string, body: unknown): Answer {
  if (action === 'invite') {
    const email = (body as { email?: string }).email ?? '';
    return { status: 200, body: JSON.stringify({ id: `u-invited-${email}`, email }) };
  }
  return { status: 204 };
}

/** A part given (`POST …/people`), changed (`PUT …/people/{id}`) or taken (`DELETE`): kept in the people. */
function partAnswer(server: FakeServer, method: string, rest: string | undefined, body: unknown): Answer {
  const view = JSON.parse(server.managePeople) as { people: Person[] } & Record<string, unknown>;
  const choices = JSON.parse(server.peopleChoices) as { id: string; name?: string; email?: string }[];
  if (rest === undefined && method === 'POST') {
    const add = body as { role: string; userId?: string; email?: string };
    const known = choices.find((c) => c.id === add.userId);
    const person: Person = known
      ? { id: known.id, name: known.name ?? known.email ?? known.id, role: add.role }
      : { id: `u-invited-${add.email ?? ''}`, name: add.email ?? '?', role: add.role };
    server.managePeople = JSON.stringify({ ...view, people: [...view.people, person] });
    server.peopleChoices = JSON.stringify(choices.filter((c) => c.id !== person.id));
    return { status: 200, body: JSON.stringify(person) };
  }
  if (rest === undefined) return { status: 404, body: JSON.stringify({ message: 'Not found.' }) };
  const id = decodeURIComponent(rest);
  const people =
    method === 'DELETE'
      ? view.people.filter((p) => p.id !== id)
      : view.people.map((p) => (p.id === id ? { ...p, role: (body as { role: string }).role } : p));
  server.managePeople = JSON.stringify({ ...view, people });
  return { status: 204 };
}

/** The watchers' and the share link's requests ([part] `watchers` or `share`, [rest] what follows it). */
function watchingAnswer(
  server: FakeServer,
  method: string,
  part: string,
  rest: string | undefined,
  body: unknown,
): Answer {
  const json = (text: string): Answer => ({ status: 200, body: text });
  if (part === 'share') {
    if (method === 'GET') return json(server.share);
    if (method === 'POST') {
      const made = JSON.parse(fixture('share-new.json')) as Record<string, unknown>;
      server.share = JSON.stringify({ ...made, token: undefined });
      return json(JSON.stringify(made));
    }
    if (method === 'DELETE') {
      server.share = JSON.stringify({ on: false });
      return { status: 204 };
    }
  } else if (rest === 'choices' && method === 'GET') {
    return json(server.watcherChoices);
  } else if (rest === undefined && method === 'GET') {
    return json(JSON.stringify({ people: server.watchers }));
  } else if (rest === undefined && method === 'POST') {
    const add = body as { userId?: string; email?: string };
    const choices = JSON.parse(server.watcherChoices) as { id: string; name?: string; email?: string }[];
    const known = choices.find((c) => c.id === add.userId);
    const person: Person = known
      ? { id: known.id, name: known.name ?? known.email ?? known.id, role: 'watcher' }
      : { id: `invited-${server.watchers.length}`, name: add.email ?? '?', role: 'watcher' };
    server.watchers = [...server.watchers, person];
    server.watcherChoices = JSON.stringify(choices.filter((c) => c.id !== person.id));
    return json(JSON.stringify(person));
  } else if (rest !== undefined && method === 'DELETE') {
    server.watchers = server.watchers.filter((p) => p.id !== decodeURIComponent(rest));
    return { status: 204 };
  }
  return { status: 404, body: JSON.stringify({ message: 'Not found.' }) };
}

/** A server with [setup] done, attached to [page]. */
export async function serve(page: Page, setup: (server: FakeServer) => void = () => {}): Promise<FakeServer> {
  const server = new FakeServer();
  setup(server);
  await server.attach(page);
  return server;
}
