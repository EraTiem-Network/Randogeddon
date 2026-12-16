// The Session-Management panel's state with a made-up server, a clock and timers that move only when told, a page
// that can be hidden and a made-up stream: the sessions every 15 seconds (not while hidden, no more once stopped), a
// session's game server over its stream (its state, its log, why the gateway can't be reached), the views loaded
// ahead and the gone ones let go, the people and files, the sections that ask by themselves (the spoiler log's run
// and its log as it grows, the logic with its log for Administrators only and its mismatches every 15 seconds, the
// Minecraft servers' logs), the logs' tabs in their order. The answers are the e2e tests' fixtures.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { beforeAll, describe, expect, it } from 'vitest';
import type { Requester } from '#lib/app/call.ts';
import { i18n } from '#lib/i18n.svelte.ts';
import { emptyLog, texts } from '#lib/shared.ts';
import {
  FilesState,
  limits,
  LogicState,
  ManageCache,
  ManageOverview,
  MinecraftState,
  PanelLogs,
  PeopleState,
  ServerRepository,
  SpoilerRunState,
  type ManageStream,
  type PanelDeps,
} from './manage.svelte.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const BASE = '/api/sessions/Testrun';
const en = texts('en');

beforeAll(() => {
  i18n.lang = 'en';
  i18n.t = texts('en');
});

/** Answers by method and path (`null`: none); what was asked. */
function server(answers: Record<string, { status: number; body: string } | null>) {
  const asked: string[] = [];
  const requester: Requester = {
    request: async (method, path) => {
      asked.push(`${method} ${path}`);
      const answer = answers[`${method} ${path}`];
      return answer === undefined ? { status: 404, body: '' } : answer;
    },
  };
  return { requester, asked, answers };
}

const ok = (body: string) => ({ status: 200, body });

/** A stream that sends what the test tells it. */
class FakeStream implements ManageStream {
  onerror: ((event: Event) => void) | null = null;
  closed = false;
  private listeners = new Map<string, ((event: MessageEvent<string>) => void)[]>();

  constructor(readonly url: string) {}

  addEventListener(type: string, listener: (event: MessageEvent<string>) => void) {
    this.listeners.set(type, [...(this.listeners.get(type) ?? []), listener]);
  }

  close() {
    this.closed = true;
  }

  send(type: string, data: string) {
    for (const listener of this.listeners.get(type) ?? []) listener({ data } as MessageEvent<string>);
  }
}

/** A clock that moves only when told, its timers, a page that can be hidden, the streams opened. */
class FakeDeps implements PanelDeps {
  time = 1_765_800_000_000;
  hiddenNow = false;
  streams: FakeStream[] = [];
  private timers = new Map<number, { at: number; run: () => void }>();
  private next = 1;
  private listeners = new Set<() => void>();

  now() {
    return this.time;
  }

  setTimeout(run: () => void, ms: number) {
    const id = this.next++;
    this.timers.set(id, { at: this.time + ms, run });
    return id;
  }

  clearTimeout(timer: unknown) {
    this.timers.delete(timer as number);
  }

  hidden() {
    return this.hiddenNow;
  }

  onVisibility(listener: () => void) {
    this.listeners.add(listener);
    return () => void this.listeners.delete(listener);
  }

  stream(url: string) {
    const stream = new FakeStream(url);
    this.streams.push(stream);
    return stream;
  }

  hide(hidden: boolean) {
    this.hiddenNow = hidden;
    for (const listener of Array.from(this.listeners)) listener();
  }

  advance(ms: number) {
    const until = this.time + ms;
    for (;;) {
      const due = Array.from(this.timers.entries())
        .filter(([, t]) => t.at <= until)
        .sort((a, b) => a[1].at - b[1].at)[0];
      if (!due) break;
      this.timers.delete(due[0]);
      this.time = due[1].at;
      due[1].run();
    }
    this.time = until;
  }
}

const settled = async () => {
  for (let i = 0; i < 5; i++) await new Promise((resolve) => setTimeout(resolve, 0));
};

const count = (asked: string[], key: string) => asked.filter((a) => a === key).length;

describe('the panel\'s sessions', () => {
  it('are asked for every 15 seconds, not while the page is hidden, no more once stopped', async () => {
    const s = server({ 'GET /api/manage': ok(fixture('manage.json')) });
    const deps = new FakeDeps();
    const loaded: string[][] = [];
    const overview = new ManageOverview(s.requester, deps, (o) => loaded.push(Array.from(o.running)));
    overview.start();
    await settled();
    expect(count(s.asked, 'GET /api/manage')).toBe(1);
    expect(loaded).toEqual([['Testrun', 'Morningrun', 'Helprun']]);
    expect(overview.overview?.noneRunning).toBe(false);
    deps.advance(limits.pollMs - 1);
    await settled();
    expect(count(s.asked, 'GET /api/manage')).toBe(1);
    deps.advance(1);
    await settled();
    expect(count(s.asked, 'GET /api/manage')).toBe(2);
    deps.hide(true);
    deps.advance(5 * limits.pollMs);
    await settled();
    expect(count(s.asked, 'GET /api/manage')).toBe(2);
    deps.hide(false);
    await settled();
    expect(count(s.asked, 'GET /api/manage')).toBe(3);
    overview.stop();
    deps.advance(5 * limits.pollMs);
    await settled();
    expect(count(s.asked, 'GET /api/manage')).toBe(3);
  });

  it('keep the last list over a failure and say why', async () => {
    const s = server({ 'GET /api/manage': ok(fixture('manage.json')) });
    const overview = new ManageOverview(s.requester, new FakeDeps());
    await overview.load();
    s.answers['GET /api/manage'] = null;
    await overview.load();
    expect(overview.problem).toBe(texts('en').common.serverUnreachable);
    expect(Array.from(overview.overview?.running ?? [])).toHaveLength(3);
  });
});

describe('a session\'s game server', () => {
  it('has its state and log from its stream, and why the gateway can\'t be reached', () => {
    const deps = new FakeDeps();
    const repository = new ServerRepository('Testrun', deps);
    repository.start();
    repository.start();
    expect(deps.streams.map((stream) => stream.url)).toEqual([`${BASE}/manage/stream`]);
    const stream = deps.streams[0]!;
    stream.send('unreachable', 'The gateway can\'t be reached.');
    expect(repository.problem).toBe('The gateway can\'t be reached.');
    stream.send('state', fixture('server-state.json'));
    expect(repository.state?.status).toBe('running');
    expect(repository.problem).toBeNull();
    stream.send('log', fixture('server-log.json'));
    expect(repository.log.size).toBe(5);
    // Sent again (the stream opened again): not twice
    stream.send('log', fixture('server-log.json'));
    expect(repository.log.size).toBe(5);
    expect(repository.log.newestFirst()[0]?.text).toContain('Moon Pearl');
    expect(repository.log.newestFirst()[4]?.gateway).toBe(true);
    stream.send('state', 'not json');
    expect(repository.state?.status).toBe('running');
    repository.stop();
    expect(stream.closed).toBe(true);
  });
});

describe('the panel\'s cache', () => {
  it('loads the views it doesn\'t have, keeps one repository a session, lets the gone ones go', async () => {
    const s = server({
      [`GET ${BASE}/manage`]: ok(fixture('manage-session.json')),
      'GET /api/sessions/Morningrun/manage': ok(fixture('manage-session.json')),
    });
    const deps = new FakeDeps();
    const cache = new ManageCache(s.requester, deps);
    cache.prefetch(['Testrun', 'Morningrun'], ['Testrun', 'Morningrun', 'Helprun']);
    await settled();
    expect(Array.from(cache.views.keys()).sort()).toEqual(['Morningrun', 'Testrun']);
    expect(cache.views.get('Testrun')?.known).toBe(true);
    cache.prefetch(['Testrun', 'Morningrun']);
    await settled();
    expect(s.asked).toHaveLength(2);
    const repository = cache.repository('Morningrun');
    expect(cache.repository('Morningrun')).toBe(repository);
    repository.start();
    cache.prefetch(['Testrun']);
    expect(Array.from(cache.views.keys())).toEqual(['Testrun']);
    expect(deps.streams[0]?.closed).toBe(true);
    expect(cache.repository('Morningrun')).not.toBe(repository);
    s.answers[`GET ${BASE}/manage`] = null;
    expect(await cache.loadView('Testrun')).toBe(texts('en').common.serverUnreachable);
    expect(cache.views.get('Testrun')).toBeDefined();
  });
});

describe('the session\'s people and files', () => {
  it('has everyone with a part, a person\'s panel with how far they are', async () => {
    const s = server({
      [`GET ${BASE}/people`]: ok(fixture('manage-people.json')),
      [`GET ${BASE}/state`]: ok(fixture('summary.json')),
    });
    const people = new PeopleState(s.requester, 'Testrun');
    await people.load();
    expect(people.people?.count).toBe(5);
    const t = en;
    expect(Array.from(people.people?.pills(t) ?? []).map((p) => p.name)).toContain('Bob');
    expect(people.people?.panel(t, 'u-bob', null, 0)?.percent).toBeNull();
    await people.loadSummary();
    expect(people.summary).not.toBeNull();
    expect(people.people?.panel(t, 'u-alice', null, 0)?.lastManager).not.toBeNull();
    expect(people.people?.panel(t, 'nobody', null, 0)).toBeNull();
    s.answers[`GET ${BASE}/people`] = { status: 403, body: '' };
    await people.load();
    expect(people.problem).not.toBeNull();
    expect(people.people?.count).toBe(5);
  });

  it('has the slots\' files', async () => {
    const s = server({ [`GET ${BASE}/files`]: ok(fixture('files.json')) });
    const files = new FilesState(s.requester, 'Testrun');
    await files.load();
    expect(files.files?.count).toBeGreaterThan(0);
    expect(files.problem).toBeNull();
  });
});

describe('the sections that ask by themselves', () => {
  it('the spoiler log\'s run: its state and growing log every 3 seconds, support\'s by its own path', async () => {
    const s = server({
      [`GET ${BASE}/support/spoiler-run`]: ok(fixture('spoiler-run.json')),
      [`GET ${BASE}/support/spoiler-run/log?since=0`]: ok(fixture('spoiler-run-log.json')),
      [`GET ${BASE}/support/spoiler-run/log?since=2`]: ok(JSON.stringify({ lines: [], last: 2 })),
    });
    const deps = new FakeDeps();
    const run = new SpoilerRunState(s.requester, 'Testrun', 'support', deps);
    run.start();
    await settled();
    expect(run.run?.known).toBe(true);
    expect(run.run?.line(en)?.working).toBe(true);
    expect(run.log.size).toBe(2);
    deps.advance(limits.askMs);
    await settled();
    expect(s.asked).toContain(`GET ${BASE}/support/spoiler-run/log?since=2`);
    expect(run.log.size).toBe(2);
    // Complete: asked for rarely
    s.answers[`GET ${BASE}/support/spoiler-run`] = ok('{}');
    deps.advance(limits.askMs);
    await settled();
    expect(run.run?.known).toBe(false);
    const asked = s.asked.length;
    deps.advance(limits.askMs);
    await settled();
    expect(s.asked).toHaveLength(asked);
    deps.advance(limits.askNoneMs);
    await settled();
    expect(s.asked.length).toBeGreaterThan(asked);
    run.stop();
  });

  it('the logic: its log only for Administrators, its mismatches every 15 seconds', async () => {
    const answers = {
      [`GET ${BASE}/manage/logic`]: ok(fixture('logic.json')),
      [`GET ${BASE}/manage/logic/log?since=0`]: ok(fixture('logic-log.json')),
      [`GET ${BASE}/manage/logic/log?since=1`]: ok(JSON.stringify({ lines: [], last: 1 })),
      [`GET ${BASE}/state`]: ok(fixture('summary.json')),
    };
    const manager = server(answers);
    const deps = new FakeDeps();
    const logic = new LogicState(manager.requester, 'Testrun', false, deps);
    logic.start();
    await settled();
    expect(logic.logic?.line(en)?.text).toBeTruthy();
    expect(manager.asked.some((a) => a.includes('/manage/logic/log'))).toBe(false);
    expect(count(manager.asked, `GET ${BASE}/state`)).toBe(1);
    deps.advance(limits.askMs);
    await settled();
    expect(count(manager.asked, `GET ${BASE}/state`)).toBe(1);
    deps.advance(limits.mismatchesMs);
    await settled();
    expect(count(manager.asked, `GET ${BASE}/state`)).toBe(2);
    logic.stop();

    const administrator = server(answers);
    const theirs = new LogicState(administrator.requester, 'Testrun', true, new FakeDeps());
    theirs.start();
    await settled();
    expect(theirs.log.size).toBe(1);
    theirs.stop();
  });

  it('the Minecraft servers: their logs for Administrators', async () => {
    const answers = {
      [`GET ${BASE}/manage/minecraft`]: ok(fixture('minecraft.json')),
      [`GET ${BASE}/manage/minecraft/log?since=0`]: ok(fixture('minecraft-log.json')),
    };
    const administrator = server(answers);
    const minecraft = new MinecraftState(administrator.requester, 'Testrun', true, new FakeDeps());
    minecraft.start();
    await settled();
    expect(Array.from(minecraft.servers?.rows(en) ?? []).map((row) => row.slot)).toEqual(['Testplayer']);
    expect(minecraft.logs.log('Testplayer')?.size).toBe(1);
    minecraft.stop();

    const manager = server(answers);
    const theirs = new MinecraftState(manager.requester, 'Testrun', false, new FakeDeps());
    theirs.start();
    await settled();
    expect(manager.asked.some((a) => a.includes('/minecraft/log'))).toBe(false);
    theirs.stop();
  });
});

describe('the panel\'s logs', () => {
  it('are in their order, then by title; gone with their section', () => {
    const logs = new PanelLogs();
    logs.put('minecraft:Testplayer', { title: 'Minecraft: Testplayer', order: limits.orderMinecraft, log: emptyLog() });
    logs.put('logic', { title: 'Logic', order: limits.orderLogic, log: emptyLog() });
    logs.put('spoiler', { title: 'Spoiler log', order: limits.orderSpoiler, log: emptyLog() });
    expect(logs.all.map(([key]) => key)).toEqual(['spoiler', 'logic', 'minecraft:Testplayer']);
    logs.remove('logic');
    expect(logs.all.map(([key]) => key)).toEqual(['spoiler', 'minecraft:Testplayer']);
  });
});
