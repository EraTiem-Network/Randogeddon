// The spoiler log page's state with a made-up server and timers that move only when told: the log asked for only
// once it may be (a finished session's at once, a running one's after its warning, kept for the tab), its failures;
// the settings; a list's search asked a moment after the last key (an emptied one at once) and its slot; the log's
// lines by ranges; the log's search (too short: none; its findings from the line shown on, stepped round; an answer
// to an older search dropped). The answers are the e2e tests' fixtures, decoded by the library.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeAll, describe, expect, it } from 'vitest';
import type { Requester } from '#lib/app/call.ts';
import { i18n } from '#lib/i18n.svelte.ts';
import { decodeSpoilerPlacements, texts, type SpoilerStepJs } from '#lib/shared.ts';
import {
  consentGiven,
  forgetConsent,
  limits,
  logLines,
  SpoilerListing,
  SpoilerPageState,
  SpoilerSearch,
  SpoilerSettingsState,
  type Timers,
} from './spoiler.svelte.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const BASE = '/api/sessions/Testrun/spoiler';

beforeAll(() => {
  i18n.lang = 'en';
  i18n.t = texts('en');
});

afterEach(() => forgetConsent());

/** Answers by method and path (`null`: none; a function: by the path's query); what was asked. */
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

/** Timers that run only when told. */
class FakeTimers implements Timers {
  private timers = new Map<number, { at: number; run: () => void }>();
  private next = 1;
  time = 0;

  setTimeout(run: () => void, ms: number) {
    const id = this.next++;
    this.timers.set(id, { at: this.time + ms, run });
    return id;
  }

  clearTimeout(timer: unknown) {
    this.timers.delete(timer as number);
  }

  get pending(): number {
    return this.timers.size;
  }

  advance(ms: number) {
    this.time += ms;
    for (const [id, timer] of Array.from(this.timers)) {
      if (timer.at > this.time) continue;
      this.timers.delete(id);
      timer.run();
    }
  }
}

const settled = () => new Promise((resolve) => setTimeout(resolve, 0));

describe('the spoiler log page', () => {
  it('asks for a finished session\'s log at once, a running one\'s only after its warning, kept for the tab', () => {
    const s = server({});
    const page = new SpoilerPageState(s.requester, 'Testrun');
    expect(page.opens(false)).toBe(true);
    expect(page.opens(true)).toBe(false);
    // Not known yet: nothing is asked meanwhile
    expect(page.opens(null)).toBe(false);
    page.confirm();
    expect(page.opens(true)).toBe(true);
    expect(consentGiven('Testrun')).toBe(true);
    expect(new SpoilerPageState(s.requester, 'Testrun').opens(true)).toBe(true);
    expect(new SpoilerPageState(s.requester, 'Nightrun').opens(true)).toBe(false);
  });

  it('has the log\'s outline, or says why not', async () => {
    const s = server({ [`GET ${BASE}`]: ok(fixture('spoiler.json')) });
    const page = new SpoilerPageState(s.requester, 'Testrun');
    await page.load();
    expect(page.spoiler?.seedName).toBe('12345678901234567890');
    expect(Array.from(page.spoiler?.slots ?? [])).toEqual(['Alice', 'Bob']);
    expect(page.problem).toBeNull();
    s.answers[`GET ${BASE}`] = null;
    await page.load();
    expect(page.problem).toBe(texts('en').common.serverUnreachable);
    s.answers[`GET ${BASE}`] = ok('not json');
    await page.load();
    expect(page.problem).toBe(texts('en').common.unexpectedAnswer);
  });

  it('has the seed\'s settings, keeping them over a failure', async () => {
    const s = server({ [`GET ${BASE}/settings`]: ok(fixture('spoiler-settings.json')) });
    const settings = new SpoilerSettingsState(s.requester, 'Testrun');
    await settings.load();
    expect(settings.settings?.empty).toBe(false);
    expect(Array.from(settings.settings?.slots ?? []).map((slot) => slot.name)).toEqual(['Alice', 'Bob']);
    s.answers[`GET ${BASE}/settings`] = { status: 500, body: '' };
    await settings.load();
    expect(settings.problem).not.toBeNull();
    expect(settings.settings).not.toBeNull();
  });
});

describe('a spoiler list', () => {
  function placements(s: ReturnType<typeof server>, timers: FakeTimers) {
    return new SpoilerListing<SpoilerStepJs>(
      s.requester,
      'Testrun',
      'placements',
      limits.placements,
      (json) => {
        const answer = decodeSpoilerPlacements(json);
        return answer ? { total: answer.total, from: answer.from, rows: Array.from(answer.rows) } : null;
      },
      timers,
    );
  }

  it('asks a moment after the last key, at once when emptied, and for its slot', async () => {
    const s = server({});
    const timers = new FakeTimers();
    const listing = placements(s, timers);
    const first = listing.rows;
    listing.search('Moo');
    listing.search('Moon');
    expect(listing.settled).toBe('');
    timers.advance(limits.searchDelay - 1);
    expect(listing.settled).toBe('');
    timers.advance(1);
    expect(listing.settled).toBe('Moon');
    expect(listing.rows).not.toBe(first);
    listing.search('');
    expect(listing.settled).toBe('');
    expect(timers.pending).toBe(0);
    listing.pick('Bob');
    s.answers[`GET ${BASE}/placements?from=0&count=${limits.placements}&slot=Bob`] = ok(
      fixture('spoiler-placements.json'),
    );
    const answer = await listing.rows.load(0, limits.placements);
    expect(answer?.total).toBe(3);
    expect(answer?.rows[0]?.item).toBe('Moon Pearl');
    expect(listing.problem).toBeNull();
    expect(s.asked).toEqual([`GET ${BASE}/placements?from=0&count=${limits.placements}&slot=Bob`]);
  });

  it('says why a range failed', async () => {
    const s = server({});
    const listing = placements(s, new FakeTimers());
    expect(await listing.rows.load(0, 10)).toBeNull();
    expect(listing.problem).not.toBeNull();
  });
});

describe('the log as text', () => {
  it('has its lines by ranges, or says why not', async () => {
    const s = server({ [`GET ${BASE}/log?from=0&count=${limits.logPage}`]: ok(fixture('spoiler-lines.json')) });
    let problem: string | null = 'none yet';
    const rows = logLines(s.requester, 'Testrun', (p) => (problem = p));
    const answer = await rows.load(0, limits.logPage);
    expect(answer?.total).toBe(40);
    expect(answer?.rows[3]).toBe('Line 3: Moon');
    expect(problem).toBeNull();
    expect(await rows.load(40, limits.logPage)).toBeNull();
    expect(problem).not.toBeNull();
  });

  it('searches a moment after the last key, from the line shown on, stepping round', async () => {
    const s = server({ [`GET ${BASE}/search?q=Moon`]: ok(fixture('spoiler-findings.json')) });
    const timers = new FakeTimers();
    let top = 10;
    const search = new SpoilerSearch(s.requester, 'Testrun', () => top, timers);
    // Too short: no search
    search.type('M');
    expect(search.searching).toBe(false);
    expect(timers.pending).toBe(0);
    search.type('Moon');
    expect(search.searching).toBe(true);
    expect(s.asked).toEqual([]);
    timers.advance(limits.searchDelay);
    await settled();
    expect(s.asked).toEqual([`GET ${BASE}/search?q=Moon`]);
    expect(search.searching).toBe(false);
    expect(Array.from(search.found?.lines ?? [])).toEqual([3, 13, 23, 33]);
    // The first from line 10 on
    expect(search.current).toBe(1);
    expect(search.line).toBe(13);
    search.step(1);
    search.step(1);
    search.step(1);
    expect(search.line).toBe(3);
    search.step(-1);
    expect(search.line).toBe(33);
    top = 0;
    search.type('Moon ');
    timers.advance(limits.searchDelay);
    await settled();
    expect(search.line).toBe(3);
  });

  it('drops an answer to an older search, and says why one failed', async () => {
    const s = server({});
    const timers = new FakeTimers();
    let answer: (value: { status: number; body: string }) => void = () => {};
    s.requester.request = (method, path) => {
      s.asked.push(`${method} ${path}`);
      if (path.endsWith('q=Moon')) return new Promise((resolve) => (answer = resolve));
      return Promise.resolve({ status: 500, body: '' });
    };
    const search = new SpoilerSearch(s.requester, 'Testrun', () => 0, timers);
    search.type('Moon');
    timers.advance(limits.searchDelay);
    search.type('Sun');
    answer(ok(fixture('spoiler-findings.json')));
    await settled();
    expect(search.found).toBeNull();
    timers.advance(limits.searchDelay);
    await settled();
    expect(search.problem).not.toBeNull();
    expect(search.found).toBeNull();
  });
});
