// The share link's repository with a made-up server: the first state, a link that is gone, which summary is shown,
// and how a dropped stream is followed again (a wait, the state asked for, the stream opened anew), or not where the
// link went in the meantime. The summaries are the e2e tests' fixtures, decoded by lib/shared.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { beforeEach, describe, expect, it } from 'vitest';
import { WatchRepository, type StreamSource, type WatchDeps } from './watch.svelte.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const SUMMARY = fixture('summary.json');
const UPDATED = fixture('summary-updated.json');
/** The same tracker run, an older version: never shown over a newer one. */
const OLDER = JSON.stringify({ ...JSON.parse(SUMMARY), version: 3, title: 'Older' });
/** Another tracker run (restarted): its version counts from 0 again, and it is shown all the same. */
const RESTARTED = JSON.stringify({ ...JSON.parse(SUMMARY), version: 1, startedAt: 1765900000000 });

const TOKEN = 'Testtoken-0123456789';
const BASE = `/api/watch/${TOKEN}`;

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

/** A server answering [answers] by path (each a status and a body; the last one stays), timers run by hand. */
function server() {
  const answers = new Map<string, { status: number; body: string }[]>();
  const asked: string[] = [];
  const sources: FakeSource[] = [];
  const timers: { run: () => void; ms: number; cleared: boolean }[] = [];
  const deps: WatchDeps = {
    fetch: async (url) => {
      asked.push(url);
      const queue = answers.get(url) ?? [{ status: 500, body: '' }];
      const answer = queue.length > 1 ? queue.shift()! : queue[0]!;
      return new Response(answer.body, { status: answer.status });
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
  };
  return {
    deps,
    asked,
    sources,
    timers,
    answer(path: string, ...list: { status: number; body?: string }[]) {
      answers.set(`${BASE}${path}`, list.map((a) => ({ status: a.status, body: a.body ?? '' })));
    },
    /** The last stream opened. */
    get source(): FakeSource {
      return sources[sources.length - 1]!;
    },
  };
}

/** Lets the answers and what follows them run. */
const settle = () => new Promise((done) => setTimeout(done, 0));

describe('the share link repository', () => {
  let s: ReturnType<typeof server>;

  beforeEach(() => {
    s = server();
  });

  it('shows the first state, then follows the stream', async () => {
    s.answer('/state', { status: 200, body: SUMMARY });
    const repository = new WatchRepository(TOKEN, s.deps);
    await repository.start();
    expect(s.asked).toEqual([`${BASE}/state`]);
    expect(repository.summary?.name).toBe('Testrun');
    expect(repository.summary?.version).toBe(12);
    expect(repository.gone).toBe(false);
    expect(s.sources.map((source) => source.url)).toEqual([`${BASE}/stream`]);
    expect(repository.streamOpen).toBe(false);
    s.source.open();
    expect(repository.streamOpen).toBe(true);
    s.source.send(UPDATED);
    expect(repository.summary?.version).toBe(13);
    repository.stop();
    expect(s.source.closed).toBe(true);
    expect(repository.streamOpen).toBe(false);
  });

  it('says a link the server doesn\'t know is gone, without a stream', async () => {
    s.answer('/state', { status: 404 });
    const repository = new WatchRepository(TOKEN, s.deps);
    await repository.start();
    expect(repository.gone).toBe(true);
    expect(repository.summary).toBeNull();
    expect(s.sources).toEqual([]);
  });

  it('opens the stream where the first state failed', async () => {
    s.answer('/state', { status: 503 });
    const repository = new WatchRepository(TOKEN, s.deps);
    await repository.start();
    expect(repository.gone).toBe(false);
    expect(repository.summary).toBeNull();
    expect(s.sources).toHaveLength(1);
    s.source.send(SUMMARY);
    expect(repository.summary?.version).toBe(12);
  });

  it('shows a summary only where it replaces the one shown', async () => {
    s.answer('/state', { status: 200, body: UPDATED });
    const repository = new WatchRepository(TOKEN, s.deps);
    await repository.start();
    s.source.open();
    // An older one of the same run (a pushed state before the first answer): kept out
    s.source.send(OLDER);
    expect(repository.summary?.version).toBe(13);
    // The same version again: shown (it may say more)
    s.source.send(UPDATED);
    expect(repository.summary?.version).toBe(13);
    // A restarted tracker counts from 0 again: shown
    s.source.send(RESTARTED);
    expect(repository.summary?.version).toBe(1);
    // Not a summary: nothing changes
    s.source.send('{"nonsense": true}');
    expect(repository.summary?.version).toBe(1);
  });

  it('follows a dropped stream again: a wait, the state, the stream anew', async () => {
    s.answer('/state', { status: 200, body: SUMMARY });
    const repository = new WatchRepository(TOKEN, s.deps);
    await repository.start();
    const first = s.source;
    first.open();
    first.fail();
    expect(first.closed).toBe(true);
    expect(repository.streamOpen).toBe(false);
    expect(s.timers).toHaveLength(1);
    expect(s.timers[0]!.ms).toBeGreaterThanOrEqual(2_000);
    expect(s.timers[0]!.ms).toBeLessThan(3_000);
    expect(s.sources).toHaveLength(1);

    s.timers[0]!.run();
    await settle();
    expect(s.asked).toEqual([`${BASE}/state`, `${BASE}/state`]);
    expect(s.sources).toHaveLength(2);
    expect(s.source).not.toBe(first);
    // A late event of the closed stream changes nothing
    first.send(UPDATED);
    expect(repository.summary?.version).toBe(12);
    s.source.send(UPDATED);
    expect(repository.summary?.version).toBe(13);
  });

  it('waits longer with each failure in a row, and from the start again once the stream opened', async () => {
    s.answer('/state', { status: 200, body: SUMMARY });
    const repository = new WatchRepository(TOKEN, s.deps);
    await repository.start();
    s.source.fail();
    s.timers[0]!.run();
    await settle();
    s.source.fail();
    expect(s.timers[1]!.ms).toBeGreaterThanOrEqual(4_000);
    expect(s.timers[1]!.ms).toBeLessThan(5_000);
    s.timers[1]!.run();
    await settle();
    s.source.open();
    s.source.fail();
    expect(s.timers[2]!.ms).toBeGreaterThanOrEqual(2_000);
    expect(s.timers[2]!.ms).toBeLessThan(3_000);
    repository.stop();
  });

  it('stops following where the link went during the wait', async () => {
    s.answer('/state', { status: 200, body: SUMMARY }, { status: 404 });
    const repository = new WatchRepository(TOKEN, s.deps);
    await repository.start();
    s.source.open();
    s.source.fail();
    s.timers[0]!.run();
    await settle();
    expect(repository.gone).toBe(true);
    expect(s.sources).toHaveLength(1);
    // What was shown stays known; the page shows the message in its place
    expect(repository.summary?.version).toBe(12);
  });

  it('asks nothing more once stopped', async () => {
    s.answer('/state', { status: 200, body: SUMMARY });
    const repository = new WatchRepository(TOKEN, s.deps);
    await repository.start();
    s.source.fail();
    repository.stop();
    expect(s.timers[0]!.cleared).toBe(true);
    s.timers[0]!.run();
    await settle();
    expect(s.asked).toHaveLength(1);
    expect(s.sources).toHaveLength(1);
  });

  it('asks for a slot and for ranges under the link\'s path', async () => {
    s.answer('/player/1', { status: 200, body: fixture('player-1.json') });
    s.answer('/events?kind=all&from=0&count=50&q=Mothwing%20Cloak', { status: 200, body: fixture('events.json') });
    const repository = new WatchRepository(TOKEN, s.deps);
    const detail = await repository.player(1);
    expect(detail?.name).toBe('Alice');
    expect(detail?.availableTotal).toBe(2);
    const range = await repository.range('events?kind=all', 0, 50, ' Mothwing Cloak ', (json) => json.length);
    expect(range).toBeGreaterThan(0);
    expect(await repository.player(2)).toBeNull();
  });

  it('asks for a slot\'s pack map and its logic under the link\'s path', async () => {
    s.answer('/player/1/pack', { status: 200, body: fixture('pack-map.json') });
    s.answer('/player/3/pack', { status: 404 });
    s.answer('/player/1/pack/logic?items=true', { status: 200, body: fixture('pack-logic.json') });
    const repository = new WatchRepository(TOKEN, s.deps);
    expect((await repository.pack(1)).kind).toBe('found');
    expect((await repository.pack(3)).kind).toBe('none');
    expect((await repository.pack(2)).kind).toBe('failed');
    expect(await repository.packLogic(1, true)).not.toBeNull();
    expect(await repository.packLogic(1, false)).toBeNull();
  });
});
