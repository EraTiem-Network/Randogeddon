// A session for the logged-in user: its summary, first asked for beside its live stream and then pushed by it, *Your
// connection* (where to connect, the user's slots and their passwords) and the seed's files, a slot's detail and the
// long lists by ranges, the slot's choice of the logic that counts its available checks, and its game's maps from its
// tracker pack with the pack's own logic. One repository a session, stopped when the dashboard shows another or none.
//
// A dropped stream asks again who is logged in (an ended login shows the login), waits
// `retryDelay(failures)` and opens the stream alone again while someone is logged in; once it is open after a
// failure, the connection and the files are loaded again (the tracker may have restarted with the seed's slots). A
// summary is shown only where it replaces the one shown; one whose slots or end changed loads the connection and the
// sessions' list again. Requests go through the app's state (`AppState.request`), so any answer saying the login
// ended shows the login. The paths are the origin's (`/api/sessions/…`).
import type { Answer } from '#lib/app/http.ts';
import type { AppState } from '#lib/app/app.svelte.ts';
import type { PackAnswer, SessionSource } from '#lib/dashboard/source.ts';
import {
  availableByBody,
  decodeConnection,
  decodePackLogic,
  decodePackMap,
  decodePlayerDetail,
  decodeSlotFiles,
  decodeSummary,
  pathSegment,
  rangePath,
  retryDelay,
  type PackLogicJs,
  type PlayerDetailJs,
  type SessionConnectionJs,
  type SlotFilesJs,
  type SummaryJs,
} from '#lib/shared.ts';
import type { StreamSource } from '#lib/watch/watch.svelte.ts';

/** What the repository takes from the app and the browser: replaced in the tests. */
export interface SessionDeps {
  /** A request to the API ([path] from the origin); `null`: no answer. */
  request(method: string, path: string, body?: string | null): Promise<Answer | null>;
  stream(url: string): StreamSource;
  setTimeout(run: () => void, ms: number): unknown;
  clearTimeout(timer: unknown): void;
  /** Someone is logged in still: only then is a dropped stream opened again. */
  loggedIn(): boolean;
  /** Asks again who is logged in (a dropped stream may be an ended login: the login shows then). */
  checkLogin(): void;
  /** The sessions' list again (the seed got its slots, or the session finished). */
  refreshSessions(): void;
}

export class SessionRepository implements SessionSource {
  /** The summary shown; `null` until the first one. */
  summary = $state.raw<SummaryJs | null>(null);
  /** The live stream is open (not whether the tracker reaches the game server). */
  streamOpen = $state(false);
  /** Where the user's game clients connect, with their slots' passwords; `null`: not had (yet). */
  connection = $state.raw<SessionConnectionJs | null>(null);
  /** The seed's files the user may download; `null`: not had (yet). */
  files = $state.raw<SlotFilesJs | null>(null);

  /** The session's path under the API: its ID as one segment of it. */
  readonly base: string;

  private source: StreamSource | null = null;
  private retry: unknown = null;
  private running = false;
  /** The stream's failures in a row: each waits longer before it is opened again ([retryDelay]). */
  private failures = 0;

  constructor(
    readonly id: string,
    private readonly deps: SessionDeps,
  ) {
    this.base = `/api/sessions/${pathSegment(id)}`;
  }

  /** The state and the connection asked for beside the stream (the state shows the page sooner), then the stream. */
  start() {
    if (this.running) return;
    this.running = true;
    void this.loadState();
    void this.loadConnection();
    this.open();
  }

  stop() {
    this.running = false;
    this.close();
    if (this.retry !== null) this.deps.clearTimeout(this.retry);
    this.retry = null;
  }

  async player(slot: number): Promise<PlayerDetailJs | null> {
    const answer = await this.deps.request('GET', `${this.base}/player/${slot}`);
    return answer?.status === 200 ? (decodePlayerDetail(answer.body) ?? null) : null;
  }

  async range<T>(
    path: string,
    from: number,
    count: number,
    q: string,
    decode: (json: string) => T | null | undefined,
  ): Promise<T | null> {
    const answer = await this.deps.request('GET', rangePath(`${this.base}/${path}`, from, count, q));
    return answer?.status === 200 ? (decode(answer.body) ?? null) : null;
  }

  async replay(): Promise<string | null> {
    const answer = await this.deps.request('GET', `${this.base}/replay`);
    return answer?.status === 200 ? answer.body : null;
  }

  /** 2xx: set (the next summary has the panel load the slot again); anything else: not taken. */
  async availableBy(slot: number, by: string): Promise<boolean> {
    const answer = await this.deps.request('PUT', `${this.base}/player/${slot}/available-by`, availableByBody(by));
    return answer !== null && answer.status >= 200 && answer.status < 300;
  }

  /** The pack's maps: 404 its game has none in use; any other failure is asked again later. */
  async pack(slot: number): Promise<PackAnswer> {
    const answer = await this.deps.request('GET', `${this.base}/player/${slot}/pack`);
    if (answer?.status === 404) return { kind: 'none' };
    const map = answer?.status === 200 ? decodePackMap(answer.body) : null;
    return map ? { kind: 'found', map } : { kind: 'failed' };
  }

  /** The pack's own logic (`?items=true` while its item grid shows); anything but 200: none. */
  async packLogic(slot: number, items: boolean): Promise<PackLogicJs | null> {
    const path = `${this.base}/player/${slot}/pack/logic${items ? '?items=true' : ''}`;
    const answer = await this.deps.request('GET', path);
    return answer?.status === 200 ? (decodePackLogic(answer.body) ?? null) : null;
  }

  /** *Your connection* and the files again. */
  async loadConnection() {
    const answer = await this.deps.request('GET', `${this.base}/connection`);
    if (!this.running) return;
    this.connection = answer?.status === 200 ? (decodeConnection(answer.body) ?? null) : null;
    const files = await this.deps.request('GET', `${this.base}/files`);
    if (!this.running) return;
    const decoded = files?.status === 200 ? decodeSlotFiles(files.body) : null;
    if (decoded) this.files = decoded;
  }

  private async loadState() {
    const answer = await this.deps.request('GET', `${this.base}/state`);
    if (this.running && answer?.status === 200) this.accept(answer.body);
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
      // Back after a failure (the tracker restarted, perhaps with the seed's slots now): what was loaded may be old
      if (this.failures > 0) {
        this.failures = 0;
        void this.loadConnection();
      }
    };
    source.addEventListener('state', (event) => {
      if (this.source === source) this.accept(event.data);
    });
    // The browser gives up on a stream the server refused (an ended login, a 502 while the tracker restarts): it is
    // opened again here, once the login is known to hold, each failure in a row a little later
    source.onerror = () => {
      if (this.source !== source) return;
      this.close();
      this.deps.checkLogin();
      this.failures++;
      this.retry = this.deps.setTimeout(() => this.again(), retryDelay(this.failures));
    };
  }

  private again() {
    this.retry = null;
    if (this.running && this.source === null && this.deps.loggedIn()) this.open();
  }

  private accept(json: string) {
    const next = decodeSummary(json);
    if (!next) return;
    const previous = this.summary;
    if (next.replaces(previous)) this.summary = next;
    // The seed got its slots (or the session finished): the passwords and the list change with it
    if (next.reloadsConnection(previous)) {
      void this.loadConnection();
      this.deps.refreshSessions();
    }
  }
}

/** The app's requests and login, the browser's stream and timers. */
export function browserSessionDeps(app: AppState): SessionDeps {
  return {
    request: (method, path, body = null) => app.request(method, path, body),
    stream: (url) => new EventSource(url) as unknown as StreamSource,
    setTimeout: (run, ms) => setTimeout(run, ms),
    clearTimeout: (timer) => clearTimeout(timer as ReturnType<typeof setTimeout>),
    loggedIn: () => app.me !== null,
    checkLogin: () => void app.checkLogin(),
    refreshSessions: () => void app.refreshSessions(),
  };
}
