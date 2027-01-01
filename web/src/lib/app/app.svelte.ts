// Who is logged in and their sessions: asked for at the start (`/api/me`), again after a login; the sessions every 30
// seconds while the page shows. A 401 or 403 shows the login (a 401 also forgets this browser's settings); no answer, a
// 5xx or an answer of another shape says the server can't be reached and asks again after 5 seconds. Any answer saying
// the login ended (401, NOT_LOGGED_IN) while someone is logged in asks again, which shows the login.
import {
  decodeDrafts,
  decodeMe,
  decodeSessions,
  draftsPath,
  errorText,
  loginEnded,
  serverMessage,
  type DraftEntry,
  type MeJs,
  type SessionEntryJs,
  type Texts,
} from '#lib/shared.ts';
import { browserFetch, send, type Answer, type Fetcher } from './http.ts';

/** How often the sessions are asked for again while the page shows. */
export const SESSIONS_EVERY_MS = 30_000;
/** How long the server gets before it is asked again while it can't be reached. */
export const RETRY_MS = 5_000;

/** What the state takes from the browser: replaced in the tests. */
export interface AppDeps {
  fetch: Fetcher;
  setTimeout: (run: () => void, ms: number) => unknown;
  clearTimeout: (timer: unknown) => void;
  /** The page is hidden (another tab, minimised). */
  hidden: () => boolean;
  /** Calls [listener] when the page is shown or hidden; the answer stops it. */
  onVisibility: (listener: () => void) => () => void;
  /** Forgets what this browser keeps of the person (look.ts). */
  resetLocalSettings: () => void;
  /** The texts now, for a refusal's words. */
  texts: () => Texts;
  /**
   * Shows the login, saying [message]; at once, while the address bar still has the link it may follow (a reset
   * link put back by *Log out to reset*).
   */
  showLogin: (message: string | null) => void;
}

/** The login as it shows: what it says first (a 403's reason, `null`: nothing). */
export interface LoginShown {
  message: string | null;
}

export class AppState {
  /** Who is logged in; `null` before it is known and without a login. */
  me = $state.raw<MeJs | null>(null);
  /** Their sessions (an Administrator's: all of them); `null` until loaded. */
  sessions = $state.raw<SessionEntryJs[] | null>(null);
  /** Those they put together with others (not loaded: none). */
  drafts = $state.raw<DraftEntry[]>([]);
  /** The server didn't answer as it should the last time it was asked who is logged in. */
  unreachable = $state(false);
  /** The login shows; `null`: it doesn't (logged in, or not known yet). */
  login = $state.raw<LoginShown | null>(null);

  /** Each start of the asking: a stop ends the ones before. */
  private run = 0;
  private checking = false;
  private polling = false;

  constructor(private readonly deps: AppDeps) {}

  /** Asks who is logged in. */
  start() {
    void this.checkLogin();
  }

  /** Stops asking (the page goes). */
  stop() {
    this.run++;
    this.polling = false;
  }

  /**
   * A request to the API ([path] from the origin, `/api/…`); an answer saying the login ended shows the login, once,
   * whichever request noticed it.
   */
  async request(method: string, path: string, body: string | null = null): Promise<Answer | null> {
    const answer = await send(this.deps.fetch, method, path, body);
    if (answer && this.me && loginEnded(answer.status, answer.body)) void this.checkLogin();
    return answer;
  }

  /** The login form logged someone in: who it is, and their sessions. */
  loggedIn() {
    this.login = null;
    void this.checkLogin();
  }

  /** Who is logged in, again (after a rename). */
  async reloadMe() {
    const answer = await this.request('GET', '/api/me');
    const me = answer?.status === 200 ? decodeMe(answer.body) : null;
    if (!me) return;
    this.me = me;
    await this.refreshSessions();
  }

  /** The sessions again; a list that arrives after the logout isn't kept. */
  async refreshSessions() {
    const [answer, others] = await Promise.all([
      this.request('GET', '/api/sessions'),
      this.request('GET', draftsPath),
    ]);
    const list = answer?.status === 200 ? decodeSessions(answer.body) : null;
    if (!list || !this.me) return;
    // First: whether a session opens by itself depends on them
    this.drafts = (others?.status === 200 ? decodeDrafts(others.body) : null) ?? this.drafts;
    this.sessions = Array.from(list);
  }

  /**
   * Logs out: whether the server took it (a 401: the login had ended already). Only then is everything dropped, this
   * browser's settings forgotten and the login shown; a logout that didn't reach the server leaves the login valid.
   */
  async logout(): Promise<boolean> {
    const answer = await send(this.deps.fetch, 'POST', '/api/logout');
    if (!answer || ((answer.status < 200 || answer.status > 299) && answer.status !== 401)) return false;
    this.stop();
    this.forget();
    this.deps.resetLocalSettings();
    this.showLogin(null);
    return true;
  }

  private showLogin(message: string | null) {
    this.login = { message };
    this.deps.showLogin(message);
  }

  private forget() {
    this.me = null;
    this.sessions = null;
    this.drafts = [];
  }

  /** Asks the server who is logged in until it answers: their sessions, or the login. */
  async checkLogin() {
    if (this.checking) return;
    this.checking = true;
    const run = this.run;
    try {
      while (run === this.run) {
        const answer = await send(this.deps.fetch, 'GET', '/api/me');
        if (run !== this.run) return;
        const me = answer?.status === 200 ? decodeMe(answer.body) : null;
        // An answer of another shape (a tracker of another version, while it is deployed) counts as unreachable
        this.unreachable = answer === null || answer.status >= 500 || (answer.status === 200 && me === null);
        if (me) {
          this.me = me;
          this.login = null;
          await this.refreshSessions();
          this.startPolling();
          return;
        }
        if (answer && (answer.status === 401 || answer.status === 403)) {
          this.stop();
          this.forget();
          // 403: logged in, but refused (its reason shows on the login); 401: the login ended
          const message =
            answer.status === 403 && serverMessage(answer.body) !== null
              ? errorText(this.deps.texts(), answer.status, answer.body)
              : null;
          if (answer.status === 401) this.deps.resetLocalSettings();
          this.showLogin(message);
          return;
        }
        await this.wait(RETRY_MS);
      }
    } finally {
      this.checking = false;
    }
  }

  private wait(ms: number): Promise<void> {
    return new Promise((resolve) => this.deps.setTimeout(resolve, ms));
  }

  /** The sessions every 30 seconds while the page shows; a page shown again asks at once. */
  private startPolling() {
    if (this.polling) return;
    this.polling = true;
    const run = this.run;
    void (async () => {
      while (run === this.run && this.polling) {
        await this.pollWait(SESSIONS_EVERY_MS);
        if (run !== this.run || !this.polling) return;
        await this.refreshSessions();
      }
    })();
  }

  /** [ms], or, if the page is hidden meanwhile, until it shows again. */
  private pollWait(ms: number): Promise<void> {
    const deps = this.deps;
    return new Promise((resolve) => {
      let stopWatching: () => void = () => {};
      let timer: unknown = null;
      const done = () => {
        deps.clearTimeout(timer);
        stopWatching();
        resolve();
      };
      const whenShown = () => {
        if (!deps.hidden()) done();
      };
      const changed = () => {
        if (!deps.hidden()) return;
        deps.clearTimeout(timer);
        stopWatching();
        stopWatching = deps.onVisibility(whenShown);
      };
      timer = deps.setTimeout(done, ms);
      stopWatching = deps.onVisibility(changed);
      changed();
    });
  }
}

/** The browser's: its fetch, timers and page visibility; the rest as given. */
export function browserDeps(own: Pick<AppDeps, 'resetLocalSettings' | 'texts' | 'showLogin'>): AppDeps {
  return {
    ...own,
    fetch: browserFetch,
    setTimeout: (run, ms) => setTimeout(run, ms),
    clearTimeout: (timer) => clearTimeout(timer as ReturnType<typeof setTimeout>),
    hidden: () => document.hidden,
    onVisibility: (listener) => {
      document.addEventListener('visibilitychange', listener);
      return () => document.removeEventListener('visibilitychange', listener);
    },
  };
}
