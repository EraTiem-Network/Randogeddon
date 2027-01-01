// The Session-Management panel's data: the sessions every 15 s (`api/manage`), a session's game server over its stream
// (`state`, `log`, `unreachable`; the browser's EventSource opens it again by itself) kept in the panel's cache while
// it is open (a switch back shows the last state at once), the session's own view (kept there too), its people, its
// files, and the sections that ask by themselves: the spoiler log's run, the logic, the Minecraft servers (every 3 s,
// rarely without one), their logs as they grow. A wait goes on while the page is hidden until it shows again
// (pollWait). What the panel shows is lib/shared's. And the sections' own actions: a person's part given or taken, the
// spoiler log's run tried again, the logic built again, a Minecraft server hosted, started or stopped (the session's
// own: actions.svelte.ts).
import { untrack } from 'svelte';
import { SvelteMap } from 'svelte/reactivity';
import { Action } from '#lib/app/action.svelte.ts';
import { call, unexpected, type Requester } from '#lib/app/call.ts';
import { browserMapDeps, pollWait, type MapDeps } from '#lib/maps/maps.svelte.ts';
import {
  decodeAdminOverview,
  decodeAdminSession,
  decodeGameServerState,
  decodeLogicState,
  decodeManagePeople,
  decodeMinecraft,
  decodeSlotFiles,
  decodeSpoilerRun,
  decodeSummary,
  decodeWatcherChoices,
  emptyLog,
  emptyMinecraftLogs,
  managePath,
  panelLimits,
  personPath,
  roleBody,
  type AdminOverviewJs,
  type AdminSessionJs,
  type GameServerStateJs,
  type LogicStateJs,
  type LogJs,
  type ManagePeopleJs,
  type MinecraftButtonJs,
  type MinecraftJs,
  type MinecraftLogsJs,
  type SlotFilesJs,
  type SpoilerRunJs,
  type SummaryJs,
  type WatcherChoicesJs,
} from '#lib/shared.ts';

export const limits = panelLimits();

/** What of an EventSource the panel uses (a fake one in the tests). */
export interface ManageStream {
  onerror: ((event: Event) => void) | null;
  addEventListener(type: string, listener: (event: MessageEvent<string>) => void): void;
  close(): void;
}

/** The clock, timers, the page's visibility (as the maps': [pollWait]) and the stream: the browser's, or the tests'. */
export interface PanelDeps extends MapDeps {
  stream(url: string): ManageStream;
}

export const browserPanelDeps: PanelDeps = {
  ...browserMapDeps,
  stream: (url) => new EventSource(url) as unknown as ManageStream,
};

/**
 * Asks [ask] again and again, waiting what it answers (ms) between, until [stop]. Started in an effect, its asking
 * isn't the effect's: what it reads doesn't start it again.
 */
export function repeat(deps: MapDeps, stop: AbortSignal, ask: () => Promise<number>) {
  untrack(() => {
    void (async () => {
      while (!stop.aborted) {
        const wait = await ask();
        if (stop.aborted) return;
        await pollWait(deps, wait, stop);
      }
    })();
  });
}

/** [path]'s answer decoded with [decode]; or why not. */
async function load<T>(
  app: Requester,
  path: string,
  decode: (json: string) => T | null | undefined,
): Promise<{ value: T } | { problem: string }> {
  const answer = await call(app, 'GET', path);
  if (!answer.ok) return { problem: answer.message };
  const value = decode(answer.body);
  return value == null ? { problem: unexpected() } : { value };
}

/** The panel's sessions (`GET /api/manage`), asked for every [limits.pollMs] ms while it is open. */
export class ManageOverview {
  overview = $state.raw<AdminOverviewJs | null>(null);
  problem = $state<string | null>(null);
  private running: AbortController | null = null;

  constructor(
    private readonly app: Requester,
    private readonly deps: PanelDeps = browserPanelDeps,
    /** After each answer: the running sessions (the cache loads them ahead). */
    private readonly onLoaded: (overview: AdminOverviewJs) => void = () => {},
  ) {}

  async load() {
    const answer = await load(this.app, '/api/manage', decodeAdminOverview);
    if ('problem' in answer) {
      this.problem = answer.problem;
      return;
    }
    this.overview = answer.value;
    this.problem = null;
    this.onLoaded(answer.value);
  }

  start() {
    if (this.running) return;
    const running = new AbortController();
    this.running = running;
    repeat(this.deps, running.signal, async () => {
      await this.load();
      return limits.pollMs;
    });
  }

  stop() {
    this.running?.abort();
    this.running = null;
  }
}

/** A session's game server: its state and its log over one stream, and why the gateway can't be reached. */
export class ServerRepository {
  state = $state.raw<GameServerStateJs | null>(null);
  /** Why the gateway can't be reached; `null` while it can. */
  problem = $state<string | null>(null);
  log = $state.raw<LogJs>(emptyLog());
  private source: ManageStream | null = null;

  constructor(
    readonly id: string,
    private readonly deps: PanelDeps,
  ) {}

  start() {
    if (this.source) return;
    const source = this.deps.stream(managePath(this.id, 'manage/stream'));
    this.source = source;
    source.addEventListener('state', (event) => {
      const state = decodeGameServerState(event.data);
      if (!state) return;
      this.state = state;
      this.problem = null;
    });
    // After a gateway restart the numbers start at 1 again (the log starts over)
    source.addEventListener('log', (event) => (this.log = this.log.withStream(event.data)));
    source.addEventListener('unreachable', (event) => (this.problem = event.data));
  }

  stop() {
    this.source?.close();
    this.source = null;
  }
}

/**
 * What the panel loaded per session, kept while it is open: a switch to a session shows its last state at once (its
 * sections load it again behind). The running sessions' views are loaded ahead, so the first switch doesn't wait
 * either; a game server's log starts with its stream.
 */
export class ManageCache {
  readonly views = new SvelteMap<string, AdminSessionJs>();
  private readonly repositories = new Map<string, ServerRepository>();

  constructor(
    private readonly app: Requester,
    private readonly deps: PanelDeps = browserPanelDeps,
  ) {}

  /** Session [id]'s game server; its stream runs while it is shown, its state and log stay after. */
  repository(id: string): ServerRepository {
    let repository = this.repositories.get(id);
    if (!repository) {
      repository = new ServerRepository(id, this.deps);
      this.repositories.set(id, repository);
    }
    return repository;
  }

  /** Session [id]'s view (`GET …/manage`), kept; its problem, or `null`. */
  async loadView(id: string): Promise<string | null> {
    const answer = await load(this.app, managePath(id, 'manage'), decodeAdminSession);
    if ('problem' in answer) return answer.problem;
    this.views.set(id, answer.value);
    return null;
  }

  /**
   * Loads what isn't there yet of the sessions [ids] (the ones the user manages), and forgets the sessions that are
   * gone: the ones not in [all] (the running ones; more than [ids] for someone who supports some).
   */
  prefetch(ids: string[], all: string[] = ids) {
    const kept = new Set(all);
    for (const id of Array.from(this.views.keys())) if (!kept.has(id)) this.views.delete(id);
    for (const [id, repository] of Array.from(this.repositories)) {
      if (kept.has(id)) continue;
      repository.stop();
      this.repositories.delete(id);
    }
    for (const id of ids) if (!this.views.has(id)) void this.loadView(id);
  }

  stop() {
    for (const repository of this.repositories.values()) repository.stop();
  }
}

/** A request whose answer only says whether it went through: why not, or `null`. */
export async function send(
  app: Requester,
  method: string,
  path: string,
  body: string | null = null,
): Promise<string | null> {
  const answer = await call(app, method, path, body);
  return answer.ok ? null : answer.message;
}

/**
 * The session's people (`GET …/people`) with the accounts that can be given a part (`…/people/choices`, asked for
 * together), someone given a part or another one, or theirs taken (the list asked for again either way), and, for a
 * person's panel, the session's state (how far each one is).
 */
export class PeopleState {
  people = $state.raw<ManagePeopleJs | null>(null);
  choices = $state.raw<WatcherChoicesJs | null>(null);
  problem = $state<string | null>(null);
  summary = $state.raw<SummaryJs | null>(null);

  constructor(
    private readonly app: Requester,
    readonly id: string,
  ) {}

  async load() {
    const answer = await load(this.app, managePath(this.id, 'people'), decodeManagePeople);
    if ('problem' in answer) this.problem = answer.problem;
    else {
      this.people = answer.value;
      this.problem = null;
    }
    const choices = await call(this.app, 'GET', managePath(this.id, 'people/choices'));
    if (choices.ok) this.choices = decodeWatcherChoices(choices.body) ?? this.choices;
  }

  /** Gives someone a part ([body]: lib/shared's `personAdd`); its problem, or `null` (the list asked for again). */
  async add(body: string): Promise<string | null> {
    const problem = await send(this.app, 'POST', managePath(this.id, 'people'), body);
    if (problem === null) await this.load();
    return problem;
  }

  /** Gives person [userId] part [role] (its code), or takes theirs (`null`); its problem, or `null`. */
  async change(userId: string, role: string | null): Promise<string | null> {
    const path = personPath(this.id, userId);
    const problem =
      role === null ? await send(this.app, 'DELETE', path) : await send(this.app, 'PUT', path, roleBody(role));
    await this.load();
    return problem;
  }

  /** The session's state for a person's panel (its failure leaves the panel without numbers). */
  async loadSummary() {
    const answer = await load(this.app, managePath(this.id, 'state'), decodeSummary);
    if ('value' in answer) this.summary = answer.value;
  }
}

/** Every slot's files from the seed (`GET …/files`). */
export class FilesState {
  files = $state.raw<SlotFilesJs | null>(null);
  problem = $state<string | null>(null);

  constructor(
    private readonly app: Requester,
    readonly id: string,
  ) {}

  async load() {
    const answer = await load(this.app, managePath(this.id, 'files'), decodeSlotFiles);
    if ('problem' in answer) this.problem = answer.problem;
    else {
      this.files = answer.value;
      this.problem = null;
    }
  }
}

/** A section that asks by itself while it is shown: [start] once, [stop] when it goes. */
abstract class Asking {
  private running: AbortController | null = null;

  constructor(protected readonly deps: PanelDeps) {}

  /** One round; how long to wait before the next (ms). */
  protected abstract ask(): Promise<number>;

  start() {
    if (this.running) return;
    const running = new AbortController();
    this.running = running;
    repeat(this.deps, running.signal, () => this.ask());
  }

  stop() {
    this.running?.abort();
    this.running = null;
  }
}

/**
 * The spoiler log's run as the gateway completes it after the seed ([base] `manage`, or `support` for its support):
 * its state and that run's log as it grows; complete (no run), asked for rarely.
 */
export class SpoilerRunState extends Asking {
  run = $state.raw<SpoilerRunJs | null>(null);
  log = $state.raw<LogJs>(emptyLog());
  /** A stopped run tried again (its Session-Managers and Administrators), one at a time; why it wasn't. */
  readonly retrying = new Action();

  constructor(
    private readonly app: Requester,
    readonly id: string,
    private readonly base: 'manage' | 'support',
    deps: PanelDeps = browserPanelDeps,
  ) {
    super(deps);
  }

  private async loadRun() {
    const answer = await load(this.app, managePath(this.id, `${this.base}/spoiler-run`), decodeSpoilerRun);
    if ('value' in answer) this.run = answer.value;
  }

  /** Tries the stopped run again (after a fix); its state asked for again either way. */
  retry() {
    return this.retrying.run(async () => {
      const problem = await send(this.app, 'POST', managePath(this.id, 'manage/spoiler-run/retry'));
      await this.loadRun();
      return problem;
    });
  }

  protected async ask(): Promise<number> {
    await this.loadRun();
    if (this.run?.known) {
      const path = managePath(this.id, `${this.base}/spoiler-run/log?since=${this.log.last}`);
      const part = await call(this.app, 'GET', path);
      // A new run's numbers start again: its lines from the start then
      if (part.ok) this.log = this.log.withPolled(part.body);
    }
    return this.run?.known ? limits.askMs : limits.askNoneMs;
  }
}

/**
 * The session's logic: its state (`…/manage/logic`), its log ([administrator] only) as it grows, and its slots whose
 * rebuild doesn't fit the seed (from the session's state, every [limits.mismatchesMs] ms while it has a logic).
 */
export class LogicState extends Asking {
  logic = $state.raw<LogicStateJs | null>(null);
  log = $state.raw<LogJs>(emptyLog());
  summary = $state.raw<SummaryJs | null>(null);
  /** *Build again*, one at a time; why it wasn't. */
  readonly rebuilding = new Action();
  private lastMismatches = -Infinity;

  constructor(
    private readonly app: Requester,
    readonly id: string,
    private readonly administrator: boolean,
    deps: PanelDeps = browserPanelDeps,
  ) {
    super(deps);
  }

  private async loadLogic() {
    const answer = await load(this.app, managePath(this.id, 'manage/logic'), decodeLogicState);
    if ('value' in answer) this.logic = answer.value;
  }

  /** Builds the logic again; its state asked for again either way. */
  rebuild() {
    return this.rebuilding.run(async () => {
      const problem = await send(this.app, 'POST', managePath(this.id, 'manage/logic/rebuild'));
      await this.loadLogic();
      return problem;
    });
  }

  protected async ask(): Promise<number> {
    await this.loadLogic();
    const known = this.logic?.known ?? false;
    // The log is Administrators' (the tracker refuses it to anyone else too)
    if (this.administrator && known) {
      const part = await call(this.app, 'GET', managePath(this.id, `manage/logic/log?since=${this.log.last}`));
      if (part.ok) this.log = this.log.withPolled(part.body);
    }
    if (known && this.deps.now() - this.lastMismatches >= limits.mismatchesMs) {
      this.lastMismatches = this.deps.now();
      const state = await load(this.app, managePath(this.id, 'state'), decodeSummary);
      if ('value' in state) this.summary = state.value;
    }
    return known ? limits.askMs : limits.askNoneMs;
  }
}

/** The session's hosted Minecraft servers and their logs ([administrator] only; each numbers its own lines). */
export class MinecraftState extends Asking {
  servers = $state.raw<MinecraftJs | null>(null);
  logs = $state.raw<MinecraftLogsJs>(emptyMinecraftLogs());
  /** One button at a time: a second click while one is sent is dropped. */
  readonly action = new Action();
  /** Why a server's last action went wrong, by its slot (over the server's own problem). */
  readonly problems = new SvelteMap<string, string>();

  constructor(
    private readonly app: Requester,
    readonly id: string,
    private readonly administrator: boolean,
    deps: PanelDeps = browserPanelDeps,
  ) {
    super(deps);
  }

  private async loadServers() {
    const answer = await load(this.app, managePath(this.id, 'manage/minecraft'), decodeMinecraft);
    if ('value' in answer) this.servers = answer.value;
  }

  /**
   * Slot [slot]'s [button]: its problem kept for the slot (a success takes it away where the button [clears] it), the
   * servers asked for again.
   */
  press(slot: string, button: MinecraftButtonJs) {
    return this.action.run(async () => {
      const problem = await send(this.app, 'POST', button.path, button.body ?? null);
      if (problem !== null) this.problems.set(slot, problem);
      else if (button.clears) this.problems.delete(slot);
      await this.loadServers();
      return null;
    });
  }

  protected async ask(): Promise<number> {
    await this.loadServers();
    const slots = Array.from(this.servers?.slots ?? []);
    if (this.administrator && slots.length > 0) {
      const since = this.logs.since(slots);
      const part = await call(this.app, 'GET', managePath(this.id, `manage/minecraft/log?since=${since}`));
      if (part.ok) this.logs = this.logs.with(part.body);
    }
    return slots.length > 0 ? limits.askMs : limits.askNoneMs;
  }
}

/** One log of the panel's *Logs*: its tab's title, its place among the tabs, its lines; the gateway's lines marked. */
export interface PanelLog {
  title: string;
  order: number;
  log: LogJs;
  accentGateway?: boolean;
}

/**
 * The logs of a session's sections, by key: each section puts its own here (only one its viewer may read; gone with the
 * section), and *Logs* shows them as tabs instead of a log in every section.
 */
export class PanelLogs {
  private readonly logs = new SvelteMap<string, PanelLog>();
  private readonly troubled = new SvelteMap<string, number>();

  /** How many things went wrong in section [key]; its effect's cleanup takes them away. */
  trouble(key: string, count: number): () => void {
    this.troubled.set(key, count);
    return () => this.troubled.delete(key);
  }

  /** In all sections together: their tab says so while another one shows. */
  get troubles(): number {
    return Array.from(this.troubled.values()).reduce((sum, count) => sum + count, 0);
  }

  put(key: string, log: PanelLog) {
    this.logs.set(key, log);
  }

  remove(key: string) {
    this.logs.delete(key);
  }

  /** In their order (the game server's first), then by title. */
  get all(): [string, PanelLog][] {
    return Array.from(this.logs.entries()).sort(
      ([, a], [, b]) => a.order - b.order || a.title.localeCompare(b.title),
    );
  }
}
