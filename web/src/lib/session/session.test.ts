// A session's repository for the logged-in user with a made-up server: the first state beside the stream, the
// connection and the files, which summary is shown, the connection loaded again when the seed's slots or its end
// change, a dropped stream (the login asked again, a wait, the stream alone opened anew, the connection loaded again
// once it is back; none while nobody is logged in), the long lists, the slot's available-by choice, its pack map and
// the pack's logic. The answers are the e2e tests' fixtures, decoded by the library.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { beforeEach, describe, expect, it } from 'vitest';
import type { Answer } from '#lib/app/http.ts';
import { decodeEventRange } from '#lib/shared.ts';
import type { StreamSource } from '#lib/watch/watch.svelte.ts';
import { SessionRepository, type SessionDeps } from './session.svelte.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const SUMMARY = fixture('summary.json');
const UPDATED = fixture('summary-updated.json');
const CONNECTION = fixture('connection.json');
const FILES = fixture('files.json');
const PLAYER = fixture('player-1-pack.json');
const EVENTS = fixture('events.json');
/** The same tracker run, an older version: never shown over a newer one. */
const OLDER = JSON.stringify({ ...JSON.parse(SUMMARY), version: 3, title: 'Older' });
/** The seed got another slot: the connection and the sessions' list are loaded again. */
const GROWN = (() => {
  const s = JSON.parse(UPDATED);
  const first = s.players[0];
  return JSON.stringify({
    ...s,
    version: s.version + 1,
    players: [...s.players, { ...first, slot: 9, name: 'Testplayer-2' }],
  });
})();

const ID = 'Testrun';
const BASE = `/api/sessions/${ID}`;

class FakeSource implements StreamSource {
  onopen: ((event: Event) => void) | null = null;
  onerror: ((event: Event) => void) | null = null;
  closed = false;
  private listeners: ((event: MessageEvent<string>) => void)[] = [];

  constructor(readonly url: string) {}

  addEventListener(_type: 'state', listener: (event: MessageEvent<string>) => void) {
    this.listeners.push(listener);
  }

  close() {
    this.closed = true;
  }

  open() {
    this.onopen?.(new Event('open'));
  }

  send(json: string) {
    for (const listener of this.listeners) listener({ data: json } as MessageEvent<string>);
  }

  fail() {
    this.onerror?.(new Event('error'));
  }
}

/** A server answering by method and path (each a status and a body; the last one stays), timers run by hand. */
function server() {
  const answers = new Map<string, Answer[]>();
  const asked: string[] = [];
  const bodies: (string | null)[] = [];
  const sources: FakeSource[] = [];
  const timers: { run: () => void; ms: number; cleared: boolean }[] = [];
  const counts = { checkLogin: 0, refreshSessions: 0 };
  let loggedIn = true;
  const deps: SessionDeps = {
    request: async (method, path, body = null) => {
      const key = `${method} ${path}`;
      asked.push(key);
      bodies.push(body);
      const queue = answers.get(key) ?? [{ status: 500, body: '' }];
      return queue.length > 1 ? queue.shift()! : queue[0]!;
    },
    stream: (url) => {
      const source = new FakeSource(url);
      sources.push(source);
      return source;
    },
    setTimeout: (run, ms) => {
      const timer = { run, ms, cleared: false };
      timers.push(timer);
      return timer;
    },
    clearTimeout: (timer) => {
      (timer as { cleared: boolean }).cleared = true;
    },
    loggedIn: () => loggedIn,
    checkLogin: () => counts.checkLogin++,
    refreshSessions: () => counts.refreshSessions++,
  };
  return {
    deps,
    asked,
    bodies,
    sources,
    timers,
    counts,
    logOut() {
      loggedIn = false;
    },
    answer(key: string, ...list: { status: number; body?: string }[]) {
      const [method, path] = key.split(' ');
      answers.set(`${method} ${BASE}${path}`, list.map((a) => ({ status: a.status, body: a.body ?? '' })));
    },
    /** The last stream opened. */
    get source(): FakeSource {
      return sources[sources.length - 1]!;
    },
  };
}

/** Lets the answers and what follows them run. */
const settle = () => new Promise((done) => setTimeout(done, 0));

describe('a session for the logged-in user', () => {
  let s: ReturnType<typeof server>;

  beforeEach(() => {
    s = server();
    s.answer('GET /state', { status: 200, body: SUMMARY });
    s.answer('GET /connection', { status: 200, body: CONNECTION });
    s.answer('GET /files', { status: 200, body: FILES });
  });

  it('asks for the state and the connection beside the stream, then follows it', async () => {
    const repository = new SessionRepository(ID, s.deps);
    repository.start();
    expect(s.sources.map((source) => source.url)).toEqual([`${BASE}/stream`]);
    await settle();
    expect(s.asked).toEqual([`GET ${BASE}/state`, `GET ${BASE}/connection`, `GET ${BASE}/files`]);
    expect(repository.summary?.name).toBe('Testrun');
    expect(repository.connection?.server).toBe('testrun.example.org:443');
    expect(Array.from(repository.connection?.slots ?? [])).toEqual(['Alice', 'Alice-2']);
    expect(repository.files?.count).toBe(1);
    expect(repository.streamOpen).toBe(false);
    s.source.open();
    expect(repository.streamOpen).toBe(true);
    s.source.send(UPDATED);
    expect(repository.summary?.version).toBe(13);
    // An older one of the same run isn't shown over it
    s.source.send(OLDER);
    expect(repository.summary?.version).toBe(13);
    repository.stop();
    expect(s.source.closed).toBe(true);
    expect(repository.streamOpen).toBe(false);
  });

  it('loads the connection and the sessions again once the seed has other slots', async () => {
    const repository = new SessionRepository(ID, s.deps);
    repository.start();
    await settle();
    s.source.open();
    s.source.send(UPDATED);
    await settle();
    expect(s.asked.filter((a) => a.endsWith('/connection'))).toHaveLength(1);
    expect(s.counts.refreshSessions).toBe(0);
    s.source.send(GROWN);
    await settle();
    expect(s.asked.filter((a) => a.endsWith('/connection'))).toHaveLength(2);
    expect(s.counts.refreshSessions).toBe(1);
    repository.stop();
  });

  it('opens a dropped stream again after a wait, and loads the connection once it is back', async () => {
    const repository = new SessionRepository(ID, s.deps);
    repository.start();
    await settle();
    const first = s.source;
    first.open();
    first.fail();
    expect(first.closed).toBe(true);
    expect(repository.streamOpen).toBe(false);
    expect(s.counts.checkLogin).toBe(1);
    expect(s.timers).toHaveLength(1);
    expect(s.timers[0]!.ms).toBeGreaterThanOrEqual(2_000);
    // A late message of the dropped stream changes nothing
    first.send(UPDATED);
    expect(repository.summary?.version).toBe(12);
    s.timers[0]!.run();
    expect(s.sources).toHaveLength(2);
    // Only the stream: the state comes with it
    expect(s.asked.filter((a) => a.endsWith('/state'))).toHaveLength(1);
    s.source.open();
    await settle();
    expect(s.asked.filter((a) => a.endsWith('/connection'))).toHaveLength(2);
    // A second failure in a row waits longer
    s.source.fail();
    s.timers[1]!.run();
    s.source.fail();
    expect(s.timers[2]!.ms).toBeGreaterThanOrEqual(4_000);
    repository.stop();
    expect(s.timers[2]!.cleared).toBe(true);
  });

  it('doesn\'t open the stream again once nobody is logged in, nor after it was stopped', async () => {
    const repository = new SessionRepository(ID, s.deps);
    repository.start();
    await settle();
    s.source.fail();
    s.logOut();
    s.timers[0]!.run();
    expect(s.sources).toHaveLength(1);
    const other = new SessionRepository(ID, server().deps);
    other.start();
    other.stop();
    expect(other.streamOpen).toBe(false);
  });

  it('asks for a slot, a list\'s range and the available-by choice under the session\'s path', async () => {
    s.answer('GET /player/1', { status: 200, body: PLAYER });
    s.answer('GET /events?kind=all&from=0&count=50&q=Claw', { status: 200, body: EVENTS });
    s.answer('PUT /player/1/available-by', { status: 204 }, { status: 403, body: '{"error":"forbidden"}' });
    const repository = new SessionRepository(ID, s.deps);
    const detail = await repository.player(1);
    expect(detail?.availableBy).toBe('PACK');
    expect(detail?.availableByChangeable).toBe(true);
    expect(await repository.player(2)).toBeNull();
    const events = await repository.range('events?kind=all', 0, 50, ' Claw ', decodeEventRange);
    expect(events?.total).toBeGreaterThan(0);
    expect(await repository.availableBy(1, 'OURS')).toBe(true);
    expect(s.bodies[s.bodies.length - 1]).toBe('{"by":"OURS"}');
    expect(await repository.availableBy(1, 'PACK')).toBe(false);
  });

  it('asks for a pack map and its logic: none on a 404, failed on anything else, the items when asked', async () => {
    s.answer('GET /player/1/pack', { status: 200, body: fixture('pack-map.json') });
    s.answer('GET /player/3/pack', { status: 404, body: '{"code":"NO_TRACKER_PACK"}' });
    s.answer('GET /player/1/pack/logic?items=true', { status: 200, body: fixture('pack-logic.json') });
    s.answer('GET /player/1/pack/logic', { status: 503, body: '' });
    const repository = new SessionRepository(ID, s.deps);
    const found = await repository.pack(1);
    expect(found.kind).toBe('found');
    if (found.kind === 'found') {
      expect(found.map.hasMaps).toBe(true);
      expect(found.map.items).not.toBeNull();
    }
    expect((await repository.pack(3)).kind).toBe('none');
    expect((await repository.pack(2)).kind).toBe('failed');
    const logic = await repository.packLogic(1, true);
    expect(logic?.running).toBe(true);
    expect(logic?.map).toBe('Hallownest');
    expect(logic?.items?.count).toBe(2);
    expect(await repository.packLogic(1, false)).toBeNull();
  });

  it('keeps nothing that comes in after it was stopped', async () => {
    const repository = new SessionRepository(ID, s.deps);
    repository.start();
    repository.stop();
    await settle();
    expect(repository.summary).toBeNull();
    expect(repository.connection).toBeNull();
  });
});
