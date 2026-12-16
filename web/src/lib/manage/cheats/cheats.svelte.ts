// The cheats of the Session-Management panel and support's help (manage/AdminCheats.kt's CheatSection), as the old
// app asks and sends them: the cheats' view (`GET …/manage/cheat`, support's `GET …/support`) at once and every
// 10 s until every check is done, again from the start when the game server's state or seed changes; the slot's names
// (`GET …/names?slot=`) when the slot is picked and whenever the view changed, every 5 s while "available" is on; a
// cheat (`POST` to the same path) one at a time, the view asked for again after it. The form, what it shows, the
// request it sends and what is said after are the library's (shared's web/manage/Cheats.kt); an item hint's copy and
// detail are kept in this browser under the old app's keys. The last view of a session stays in the panel's cache
// (a switch back shows it at once).
import { call, unexpected, type Requester } from '#lib/app/call.ts';
import { t } from '#lib/i18n.svelte.ts';
import { pollWait } from '#lib/maps/maps.svelte.ts';
import {
  cheatForm,
  cheatLimits,
  cheatNamesPath,
  cheatPath,
  cheatSend,
  decodeCheatNames,
  decodeCheatView,
  type CheatFormJs,
  type CheatNamesJs,
  type CheatViewJs,
} from '#lib/shared.ts';
import { browserPanelDeps, repeat, type PanelDeps } from '../manage.svelte.ts';

export const cheatLimitsShown = cheatLimits();

/** What this browser keeps (the old app's Platform settings): the browser's storage, or the tests'. */
export interface Settings {
  load(key: string): string | null;
  save(key: string, value: string | null): void;
}

export const browserSettings: Settings = {
  load(key) {
    try {
      return globalThis.localStorage?.getItem(key) ?? null;
    } catch {
      return null;
    }
  },
  save(key, value) {
    try {
      if (value === null) globalThis.localStorage?.removeItem(key);
      else globalThis.localStorage?.setItem(key, value);
    } catch {
      // Storage refused: kept for this page only
    }
  },
};

/** The cheats' last views by session, per panel cache (the old AdminCache's `cheats`). */
const keptViews = new WeakMap<object, Map<string, CheatViewJs>>();

function viewsOf(cache: object | null): Map<string, CheatViewJs> | null {
  if (!cache) return null;
  let views = keptViews.get(cache);
  if (!views) {
    views = new Map();
    keptViews.set(cache, views);
  }
  return views;
}

/** A plain wait of [ms] (not stopped by a hidden page), ended early by [stop]. */
export function delay(deps: PanelDeps, ms: number, stop?: AbortSignal): Promise<void> {
  return new Promise((resolve) => {
    if (stop?.aborted) return resolve();
    const timer = deps.setTimeout(() => {
      stop?.removeEventListener('abort', done);
      resolve();
    }, ms);
    const done = () => {
      deps.clearTimeout(timer);
      resolve();
    };
    stop?.addEventListener('abort', done, { once: true });
  });
}

/**
 * The cheats of session [id] for its Session-Managers ([support] false) or its support: the view, the slot's names, the
 * form, a cheat sent ([busy]) and how it went ([outcome]: `[true, text]` done, `[false, text]` refused), why the view
 * couldn't be loaded ([loadProblem], apart from the outcome).
 */
export class CheatState {
  view = $state.raw<CheatViewJs | null>(null);
  names = $state.raw<CheatNamesJs | null>(null);
  form = $state.raw<CheatFormJs>(cheatForm(null, null));
  loadProblem = $state<string | null>(null);
  busy = $state(false);
  outcome = $state<[boolean, string] | null>(null);
  readonly path: string;
  private readonly views: Map<string, CheatViewJs> | null;
  /** The view's answer last had: the same again doesn't load the names again (the old app's LaunchedEffect keys). */
  private lastBody: string | null = null;
  private serverKey: string | null = null;
  private viewRun: AbortController | null = null;
  private availableRun: AbortController | null = null;
  /** Raised with each slot: a name list for another slot is dropped. */
  private namesRound = 0;

  constructor(
    private readonly app: Requester,
    readonly id: string,
    readonly support: boolean,
    cache: object | null = null,
    private readonly deps: PanelDeps = browserPanelDeps,
    private readonly settings: Settings = browserSettings,
  ) {
    this.path = cheatPath(id, support);
    this.views = viewsOf(cache);
    this.view = this.views?.get(id) ?? null;
    this.form = cheatForm(
      settings.load(cheatLimitsShown.hintPickKey),
      settings.load(cheatLimitsShown.hintDetailKey),
    );
  }

  /** The view loaded again; its problem kept until the next answer. */
  async load() {
    const answer = await call(this.app, 'GET', this.path);
    if (!answer.ok) {
      this.loadProblem = answer.message;
      return;
    }
    const view = decodeCheatView(answer.body);
    if (!view) {
      this.loadProblem = unexpected();
      return;
    }
    this.loadProblem = null;
    const changed = answer.body !== this.lastBody;
    this.lastBody = answer.body;
    if (!changed && this.view) return;
    this.view = view;
    this.views?.set(this.id, view);
    // A slot that isn't one to pick any more goes; a changed view loads the slot's names again
    this.update(this.form.withView(view));
    const slot = this.form.slot;
    if (slot != null) void this.loadNames(slot);
  }

  /**
   * Asks for the view at once and every 10 s until every check is done; another game server state or seed
   * ([serverKey], `cheatServerKey`) starts it again.
   */
  start(serverKey: string) {
    if (this.viewRun && serverKey === this.serverKey) return;
    this.serverKey = serverKey;
    this.viewRun?.abort();
    const run = new AbortController();
    this.viewRun = run;
    repeat(this.deps, run.signal, async () => {
      await this.load();
      if (this.view?.done) run.abort();
      return cheatLimitsShown.askMs;
    });
  }

  stop() {
    this.viewRun?.abort();
    this.viewRun = null;
    this.availableRun?.abort();
    this.availableRun = null;
  }

  /** The slot's names; dropped where another slot was picked meanwhile, kept as they were where they failed. */
  async loadNames(slot: string) {
    const round = this.namesRound;
    const answer = await call(this.app, 'GET', cheatNamesPath(this.id, this.support, slot));
    if (!answer.ok || round !== this.namesRound || this.form.slot !== slot) return;
    const names = decodeCheatNames(answer.body);
    if (!names) return;
    this.names = names;
    this.update(this.form.withNames(names, t()));
  }

  /** The form changed: another slot starts without names (they are loaded); "available" asks every 5 s while on. */
  update(next: CheatFormJs) {
    const before = this.form;
    if (next.same(before)) return;
    this.form = next;
    if (next.slot !== before.slot) {
      this.namesRound++;
      this.names = null;
      if (next.slot != null) void this.loadNames(next.slot);
    }
    if (next.slot !== before.slot || next.onlyAvailable !== before.onlyAvailable) this.followAvailable();
  }

  private followAvailable() {
    this.availableRun?.abort();
    this.availableRun = null;
    const slot = this.form.slot;
    if (slot == null || !this.form.onlyAvailable) return;
    const run = new AbortController();
    this.availableRun = run;
    void (async () => {
      while (!run.signal.aborted && this.form.onlyAvailable && this.form.slot === slot) {
        await this.loadNames(slot);
        if (run.signal.aborted) return;
        await pollWait(this.deps, cheatLimitsShown.availableMs, run.signal);
      }
    })();
  }

  /** An item hint's copy (`RANDOM`, `NEXT`), kept in this browser. */
  chooseHintPick(name: string) {
    this.update(this.form.withHintPick(name));
    this.settings.save(cheatLimitsShown.hintPickKey, name);
  }

  /** An item hint's detail (`SLOT`, `LOCATION`), kept in this browser. */
  chooseHintDetail(name: string) {
    this.update(this.form.withHintDetail(name, this.names));
    this.settings.save(cheatLimitsShown.hintDetailKey, name);
  }

  /**
   * The button: two or more for a cheat for several are asked about once more first ([asks]); else the cheat is sent.
   */
  press(asks: boolean, playthrough: boolean) {
    if (asks) this.update(this.form.asking(true));
    else void this.send(playthrough);
  }

  /** Sends the cheat the form holds (one at a time); the view is asked for again after it. */
  async send(playthrough: boolean) {
    if (this.busy) return;
    const sent = cheatSend(t(), this.form, this.view, this.names, playthrough);
    if (!sent) return;
    const several = this.form.pickCount > 0;
    if (several) this.update(this.form.asking(false));
    this.busy = true;
    this.outcome = null;
    const answer = await call(this.app, 'POST', this.path, sent.body);
    this.outcome = answer.ok ? [true, sent.done] : [false, answer.message];
    // Picked anew: what was checked leaves the list as the names are loaded again (with the view)
    if (several) this.update(this.form.sent());
    this.busy = false;
    await this.load();
  }
}
