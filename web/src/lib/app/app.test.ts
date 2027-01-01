// Who is logged in, with a made-up server: logged in (their sessions, asked again every 30 seconds while the page
// shows), the login (401 forgets this browser's settings, 403 says why), the server away (asked again after 5
// seconds), an ended login noticed by any request, and the logout (once taken, or the login still valid). The
// answers are the e2e tests' fixtures, decoded by lib/shared.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { texts } from '#lib/shared.ts';
import { AppState, RETRY_MS, SESSIONS_EVERY_MS, type AppDeps } from './app.svelte.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const ME = fixture('me.json');
const SESSIONS = fixture('sessions.json');
const ENDED = JSON.stringify({ message: 'Not logged in.', code: 'NOT_LOGGED_IN' });

/** Lets the awaited answers come in. */
const settle = () => new Promise((resolve) => setTimeout(resolve, 0));

/** A server answering by method and path (each answer in turn, the last one stays), timers run by hand. */
function server() {
  const answers = new Map<string, ({ status: number; body: string } | null)[]>();
  const asked: string[] = [];
  const timers: { run: () => void; ms: number; cleared: boolean }[] = [];
  const shown: (string | null)[] = [];
  let resets = 0;
  let hidden = false;
  const visibility = new Set<() => void>();
  const deps: AppDeps = {
    fetch: async (url, init) => {
      const key = `${init.method ?? 'GET'} ${url}`;
      asked.push(key);
      const queue = answers.get(key) ?? [{ status: 500, body: '' }];
      const answer = queue.length > 1 ? queue.shift()! : queue[0]!;
      if (answer === null) throw new TypeError('Failed to fetch');
      return new Response(answer.body || null, { status: answer.status });
    },
    setTimeout: (run, ms) => {
      const timer = { run, ms, cleared: false };
      timers.push(timer);
      return timer;
    },
    clearTimeout: (timer) => {
      if (timer) (timer as { cleared: boolean }).cleared = true;
    },
    hidden: () => hidden,
    onVisibility: (listener) => {
      visibility.add(listener);
      return () => visibility.delete(listener);
    },
    resetLocalSettings: () => resets++,
    texts: () => texts('en'),
    showLogin: (message) => shown.push(message),
  };
  return {
    deps,
    asked,
    shown,
    resets: () => resets,
    answer(key: string, ...list: ({ status: number; body: string } | null)[]) {
      answers.set(key, list);
    },
    /** Runs the timers of [ms] that are due. */
    async tick(ms: number) {
      for (const timer of timers.filter((t) => t.ms === ms && !t.cleared)) {
        timer.cleared = true;
        timer.run();
      }
      await settle();
      await settle();
    },
    setHidden(value: boolean) {
      hidden = value;
      for (const listener of [...visibility]) listener();
    },
  };
}

const loggedIn = () => {
  const s = server();
  s.answer('GET /api/me', { status: 200, body: ME });
  s.answer('GET /api/sessions', { status: 200, body: SESSIONS });
  return s;
};

describe('who is logged in', () => {
  it('is asked first, then their sessions', async () => {
    const s = loggedIn();
    const app = new AppState(s.deps);
    app.start();
    await settle();
    await settle();
    expect(app.me?.name).toBe('Alice');
    expect(app.sessions?.map((e) => e.id)).toEqual(['Testrun', 'Nightrun', 'Watchrun', 'Fridayrun']);
    expect(app.login).toBeNull();
    expect(app.unreachable).toBe(false);
    expect(s.asked).toEqual(['GET /api/me', 'GET /api/sessions', 'GET /api/drafts']);
  });

  it('asks for the sessions every 30 seconds; while the page is hidden, once it shows again', async () => {
    const s = loggedIn();
    const app = new AppState(s.deps);
    app.start();
    await settle();
    await settle();
    await s.tick(SESSIONS_EVERY_MS);
    expect(s.asked.filter((k) => k === 'GET /api/sessions')).toHaveLength(2);
    s.setHidden(true);
    await s.tick(SESSIONS_EVERY_MS);
    expect(s.asked.filter((k) => k === 'GET /api/sessions')).toHaveLength(2);
    s.setHidden(false);
    await settle();
    await settle();
    expect(s.asked.filter((k) => k === 'GET /api/sessions')).toHaveLength(3);
  });

  it('shows the login without one, and forgets this browser’s settings', async () => {
    const s = server();
    s.answer('GET /api/me', { status: 401, body: ENDED });
    const app = new AppState(s.deps);
    app.start();
    await settle();
    expect(app.login).toEqual({ message: null });
    expect(s.shown).toEqual([null]);
    expect(s.resets()).toBe(1);
    expect(app.me).toBeNull();
  });

  it('says why a 403 refuses, in the app’s words, and keeps the settings', async () => {
    const s = server();
    s.answer('GET /api/me', { status: 403, body: JSON.stringify({ message: 'Not in any session.' }) });
    const app = new AppState(s.deps);
    app.start();
    await settle();
    expect(app.login?.message).toBe('Not in any session.');
    expect(s.resets()).toBe(0);
  });

  it('says the server is away (no answer, a 5xx, another shape) and asks again after 5 seconds', async () => {
    const s = server();
    s.answer('GET /api/me', null, { status: 502, body: '' }, { status: 200, body: '{"other":1}' }, {
      status: 200,
      body: ME,
    });
    s.answer('GET /api/sessions', { status: 200, body: SESSIONS });
    const app = new AppState(s.deps);
    app.start();
    await settle();
    expect(app.unreachable).toBe(true);
    await s.tick(RETRY_MS);
    expect(app.unreachable).toBe(true);
    await s.tick(RETRY_MS);
    expect(app.unreachable).toBe(true);
    expect(app.me).toBeNull();
    await s.tick(RETRY_MS);
    expect(app.unreachable).toBe(false);
    expect(app.me?.name).toBe('Alice');
  });

  it('notices an ended login in any request, and shows the login once', async () => {
    const s = loggedIn();
    const app = new AppState(s.deps);
    app.start();
    await settle();
    await settle();
    s.answer('GET /api/me', { status: 401, body: ENDED });
    s.answer('GET /api/account', { status: 401, body: ENDED });
    await Promise.all([app.request('GET', '/api/account'), app.request('GET', '/api/account')]);
    await settle();
    await settle();
    expect(app.login).toEqual({ message: null });
    expect(s.shown).toHaveLength(1);
    expect(app.me).toBeNull();
    expect(app.sessions).toBeNull();
  });

  it('logs out once the server takes it (a 401 too); not when it doesn’t answer', async () => {
    const s = loggedIn();
    const app = new AppState(s.deps);
    app.start();
    await settle();
    await settle();
    s.answer('POST /api/logout', null);
    expect(await app.logout()).toBe(false);
    expect(app.me?.name).toBe('Alice');
    s.answer('POST /api/logout', { status: 401, body: ENDED });
    expect(await app.logout()).toBe(true);
    expect(app.me).toBeNull();
    expect(app.login).toEqual({ message: null });
    expect(s.resets()).toBe(1);
  });

  it('asks again after a login', async () => {
    const s = server();
    s.answer('GET /api/me', { status: 401, body: ENDED }, { status: 200, body: ME });
    s.answer('GET /api/sessions', { status: 200, body: SESSIONS });
    const app = new AppState(s.deps);
    app.start();
    await settle();
    expect(app.login).not.toBeNull();
    app.loggedIn();
    await settle();
    await settle();
    expect(app.login).toBeNull();
    expect(app.me?.name).toBe('Alice');
  });
});
