// A session by its share link: its summary, first asked for, then over the live stream, and a slot's detail and the
// long lists by ranges. Read-only: the server answers no passwords, spoilers or accounts here. The paths are the
// origin's (`/api/watch/…`).
import type { PackAnswer } from '#lib/dashboard/source.ts';
import {
  decodePackLogic,
  decodePackMap,
  decodePlayerDetail,
  decodeSummary,
  pathSegment,
  rangePath,
  retryDelay,
  type PackLogicJs,
  type PlayerDetailJs,
  type SummaryJs,
} from '#lib/shared.ts';

/** What of an EventSource the repository uses (a fake one in the tests). */
export interface StreamSource {
  onopen: ((event: Event) => void) | null;
  onerror: ((event: Event) => void) | null;
  addEventListener(type: 'state', listener: (event: MessageEvent<string>) => void): void;
  close(): void;
}

/** What the repository takes from the browser: replaced in the tests. */
export interface WatchDeps {
  fetch: (url: string) => Promise<Response>;
  stream: (url: string) => StreamSource;
  setTimeout: (run: () => void, ms: number) => unknown;
  clearTimeout: (timer: unknown) => void;
}

const browser: WatchDeps = {
  fetch: (url) => fetch(url, { headers: { Accept: 'application/json' } }),
  stream: (url) => new EventSource(url) as unknown as StreamSource,
  setTimeout: (run, ms) => setTimeout(run, ms),
  clearTimeout: (timer) => clearTimeout(timer as ReturnType<typeof setTimeout>),
};

/** A request's answer: its status and text; `null`: no answer (the network). */
async function get(deps: WatchDeps, url: string): Promise<{ status: number; body: string } | null> {
  try {
    const response = await deps.fetch(url);
    return { status: response.status, body: response.ok ? await response.text() : '' };
  } catch {
    return null;
  }
}

export class WatchRepository {
  /** The summary shown; `null` until the first one. */
  summary = $state.raw<SummaryJs | null>(null);
  /** The live stream is open. */
  streamOpen = $state(false);
  /** The link is off, replaced or made up (the server knows no such token). */
  gone = $state(false);

  /** The share link's path under the API: its token as one segment of it. */
  readonly base: string;

  private source: StreamSource | null = null;
  private retry: unknown = null;
  private running = false;
  /** The stream's failures in a row: each waits longer before the next attempt ([retryDelay]). */
  private failures = 0;

  constructor(
    token: string,
    private readonly deps: WatchDeps = browser,
  ) {
    this.base = `/api/watch/${pathSegment(token)}`;
  }

  /** Asks for the summary, then follows the stream; again after each drop, until [stop] or the link is gone. */
  async start() {
    if (this.running) return;
    this.running = true;
    const answer = await get(this.deps, `${this.base}/state`);
    if (!this.running) return;
    if (answer?.status === 404) {
      this.gone = true;
      return;
    }
    if (answer?.status === 200) this.accept(answer.body);
    this.open();
  }

  stop() {
    this.running = false;
    this.close();
    if (this.retry !== null) this.deps.clearTimeout(this.retry);
    this.retry = null;
  }

  /** [slot]'s detail; `null`: not had (asked again with the next change). */
  async player(slot: number): Promise<PlayerDetailJs | null> {
    const answer = await get(this.deps, `${this.base}/player/${slot}`);
    return answer?.status === 200 ? (decodePlayerDetail(answer.body) ?? null) : null;
  }

  /**
   * A range of a long list under the link's path ([path]: a range route with its own query, `events?slots=1,2`): the
   * rows from [from], at most [count], [q] searched for, decoded by [decode]; `null`: it failed.
   */
  async range<T>(
    path: string,
    from: number,
    count: number,
    q: string,
    decode: (json: string) => T | null | undefined,
  ): Promise<T | null> {
    const answer = await get(this.deps, rangePath(`${this.base}/${path}`, from, count, q));
    return answer?.status === 200 ? (decode(answer.body) ?? null) : null;
  }

  /** The finished session's replay, as the server says it; `null`: it failed. */
  async replay(): Promise<string | null> {
    const answer = await get(this.deps, `${this.base}/replay`);
    return answer?.status === 200 ? answer.body : null;
  }

  /** [slot]'s maps from its game's tracker pack: 404 it has none in use; any other failure is asked again later. */
  async pack(slot: number): Promise<PackAnswer> {
    const answer = await get(this.deps, `${this.base}/player/${slot}/pack`);
    if (answer?.status === 404) return { kind: 'none' };
    const map = answer?.status === 200 ? decodePackMap(answer.body) : null;
    return map ? { kind: 'found', map } : { kind: 'failed' };
  }

  /** The pack's own logic (`?items=true` while its item grid shows); anything but 200: none. */
  async packLogic(slot: number, items: boolean): Promise<PackLogicJs | null> {
    const answer = await get(this.deps, `${this.base}/player/${slot}/pack/logic${items ? '?items=true' : ''}`);
    return answer?.status === 200 ? (decodePackLogic(answer.body) ?? null) : null;
  }

  private close() {
    this.source?.close();
    this.source = null;
    this.streamOpen = false;
  }

  private open() {
    const source = this.deps.stream(`${this.base}/stream`);
    this.source = source;
    source.onopen = () => {
      if (this.source !== source) return;
      this.streamOpen = true;
      this.failures = 0;
    };
    source.addEventListener('state', (event) => {
      if (this.source === source) this.accept(event.data);
    });
    // The browser gives up on a refused stream (and tries a dropped one on its own): followed anew while the link
    // works, each time a little later
    source.onerror = () => {
      if (this.source !== source) return;
      this.close();
      this.failures++;
      this.retry = this.deps.setTimeout(() => void this.again(), retryDelay(this.failures));
    };
  }

  private async again() {
    this.retry = null;
    if (!this.running) return;
    const answer = await get(this.deps, `${this.base}/state`);
    if (!this.running) return;
    if (answer?.status === 404) {
      this.gone = true;
      return;
    }
    this.open();
  }

  private accept(json: string) {
    const next = decodeSummary(json);
    if (next && next.replaces(this.summary)) this.summary = next;
  }
}
