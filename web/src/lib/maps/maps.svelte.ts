// A slot's maps' state (the old app's dashboard/PackMap.kt's MapSource and SlotMapState, WorldMap.kt's MapSizing,
// PlayerDialog.kt's polling): what the browser keeps of the Map tab, one choice of each for all slots; what a slot's
// map keeps while its panel is open, for the panel and the map over the window alike (the pack's answer, the pack's
// own logic and the one the map shows, the map chosen, the filter, each map's zoom, the pins, the item grid's states
// and tabs); the map's size with the page's full screen; asking for the pack's logic every few seconds, paused while
// the page is hidden. The rules are shared's (`web/PackMapViews.kt`, `web/MapDraw.kt`), through the library.
import type { PackAnswer } from '#lib/dashboard/source.ts';
import {
  keptLogic,
  keptUntil,
  logicPollMs,
  mapChoiceSettings,
  mapChoices as storedChoices,
  mapSizeLarger,
  type FrameViewJs,
  type ItemStatesJs,
  type PackLogicJs,
} from '#lib/shared.ts';

/** The clock, the timers and the page's visibility: the browser's, replaced in the tests. */
export interface MapDeps {
  now(): number;
  setTimeout(run: () => void, ms: number): unknown;
  clearTimeout(timer: unknown): void;
  /** The page is hidden (another tab, minimised). */
  hidden(): boolean;
  /** Calls [listener] when the page is shown or hidden; the answer stops it. */
  onVisibility(listener: () => void): () => void;
}

export const browserMapDeps: MapDeps = {
  now: () => Date.now(),
  setTimeout: (run, ms) => setTimeout(run, ms),
  clearTimeout: (timer) => clearTimeout(timer as ReturnType<typeof setTimeout>),
  hidden: () => typeof document !== 'undefined' && document.hidden,
  onVisibility: (listener) => {
    if (typeof document === 'undefined') return () => {};
    document.addEventListener('visibilitychange', listener);
    return () => document.removeEventListener('visibilitychange', listener);
  },
};

function load(key: string): string | null {
  try {
    return globalThis.localStorage?.getItem(key) ?? null;
  } catch {
    return null;
  }
}

function save(key: string, value: string | null) {
  try {
    if (value === null) globalThis.localStorage?.removeItem(key);
    else globalThis.localStorage?.setItem(key, value);
  } catch {
    // Storage refused: kept for this page only
  }
}

/** The Map tab's choices as the browser keeps them ([view] `GENERATED`, `MIXED` or `PACK_LOGIC`). */
export interface MapChoiceValues {
  view: string;
  follow: boolean;
  autoFit: boolean;
  items: boolean;
  compactItems: boolean;
  links: boolean;
}

/** The choices kept in this browser; [none]: the defaults (nothing kept). */
function kept(none = false): MapChoiceValues {
  const c = storedChoices((key) => (none ? null : load(key)));
  return {
    view: c.view,
    follow: c.follow,
    autoFit: c.autoFit,
    items: c.items,
    compactItems: c.compactItems,
    links: c.links,
  };
}

/**
 * What a slot's Map tab shows, one choice of each for all slots (the old MapSource): its view (the pack's logic by
 * default); whether the pack's map follows the one the pack shows and is kept whole in its frame (auto-fit); where the
 * pack has an item grid, whether it shows beside the large map and in its compact layout; whether the generated map
 * draws all its connections besides the tree at once. A logout forgets them (look.ts).
 */
export const mapSettings: MapChoiceValues = $state(kept());

function keep() {
  const c = mapSettings;
  for (const setting of mapChoiceSettings(c.view, c.follow, c.autoFit, c.items, c.compactItems, c.links)) {
    save(setting.key, setting.value ?? null);
  }
}

/** [view]: `GENERATED`, `MIXED`, `PACK_LOGIC`; once one is chosen, the settings before the views are gone. */
export function chooseView(view: string) {
  mapSettings.view = view;
  keep();
}

export function chooseFollow(on: boolean) {
  mapSettings.follow = on;
  keep();
}

export function chooseAutoFit(on: boolean) {
  mapSettings.autoFit = on;
  keep();
}

export function chooseItems(on: boolean) {
  mapSettings.items = on;
  keep();
}

export function chooseItemsLayout(compact: boolean) {
  mapSettings.compactItems = compact;
  keep();
}

export function chooseLinks(on: boolean) {
  mapSettings.links = on;
  keep();
}

/** Back to the defaults (without a login; the keys themselves are removed with the others). */
export function resetMapSettings() {
  Object.assign(mapSettings, kept(true));
}

/** [ms], or, if the page is hidden meanwhile, until it shows again (the old app's pollWait); [stop] ends it at once. */
export function pollWait(deps: MapDeps, ms: number, stop: AbortSignal): Promise<void> {
  return new Promise((resolve) => {
    let stopWatching: () => void = () => {};
    let timer: unknown = null;
    const done = () => {
      deps.clearTimeout(timer);
      stopWatching();
      stop.removeEventListener('abort', done);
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
    if (stop.aborted) return resolve();
    stop.addEventListener('abort', done);
    timer = deps.setTimeout(done, ms);
    stopWatching = deps.onVisibility(changed);
    changed();
  });
}

/**
 * What a slot's map keeps while its panel is open, for the panel and the map over the window alike: the pack's answer
 * (`null`: not asked yet), the pack's own logic's last answer and the one the map shows ([mapLogic]), the map chosen
 * (`null`: the first one shown), the filter, each map's view zoomed or moved by hand, the generated map's pins, whether
 * the checks on no map are unfolded; for the item grid its items' last states and its tabs chosen.
 */
export class SlotMapState {
  pack = $state.raw<PackAnswer | null>(null);
  /** The pack's logic's last answer (`null`: none, or a failure). */
  logic = $state.raw<PackLogicJs | null>(null);
  /**
   * The pack's logic the map shows: the last answer, but PopTracker's last running one for a few seconds after it came
   * while the answers since aren't running ([keptLogic]), so one failed answer between two doesn't turn the map.
   */
  mapLogic = $state.raw<PackLogicJs | null>(null);
  /** An answer of the pack's logic came (or failed) since the panel opened. */
  answered = $state(false);
  /** The item grid's states as they came last with some items in them, and when PopTracker reported them. */
  items = $state.raw<ItemStatesJs | null>(null);
  itemsAt = $state<number | null>(null);
  /** The last answer had the items as PopTracker has them now: no line about them. */
  itemsLive = $state(false);
  /** The pack's logic answered running or starting once: the Follow toggle shows from then on. */
  logicSeen = $state(false);
  /** The pack's map followed last (`followMap`); not drawn. */
  followed: string | null = null;
  chosen = $state<number | null>(null);
  /** `ALL`, `OPEN`, `AVAILABLE`. */
  filter = $state('ALL');
  /** The generated map's pinned panels, by their keys. */
  pins = $state.raw<string[]>([]);
  /** Each map's view zoomed or moved by hand, by the map's index (none: fitted to its frame). */
  views = $state.raw<Record<number, FrameViewJs>>({});
  unplacedOpen = $state(false);
  /** The tab chosen in each tabs node of the item grid, by its path in its layout's tree (none: the first). */
  itemTabs = $state.raw<Record<string, number>>({});

  private running: PackLogicJs | null = null;
  private runningAt = 0;
  private settleTimer: unknown = null;

  constructor(private readonly deps: MapDeps = browserMapDeps) {}

  /** The pack's logic's answer, as it came (`null`: none, a 404 or a failure). */
  take(answer: PackLogicJs | null) {
    this.logic = answer;
    this.answered = true;
    if (answer?.running) {
      this.running = answer;
      this.runningAt = this.deps.now();
    }
    this.settle();
    const fresh = answer?.items ?? null;
    if (fresh) {
      this.items = fresh;
      this.itemsAt = answer?.itemsAt ?? null;
    }
    this.itemsLive = fresh !== null && answer?.running === true;
    if (answer?.seen) this.logicSeen = true;
  }

  /** [mapLogic] as of now: a running answer kept is let go once its time is up (also without another answer). */
  settle() {
    this.mapLogic = keptLogic(this.logic, this.running, this.runningAt, this.deps.now()) ?? null;
    this.deps.clearTimeout(this.settleTimer);
    this.settleTimer = null;
    const until = keptUntil(this.logic, this.running, this.runningAt);
    if (until != null && this.mapLogic === this.running) {
      this.settleTimer = this.deps.setTimeout(() => this.settle(), Math.max(0, until - this.deps.now()));
    }
  }

  /** A map's view zoomed or moved by hand; `null`: back to its fit. */
  setView(index: number, view: FrameViewJs | null) {
    const next = { ...this.views };
    if (view) next[index] = view;
    else delete next[index];
    this.views = next;
  }

  /** Every view but [index]'s back to its fit (auto-fit: another map shown starts fitted). */
  keepOnlyView(index: number) {
    const own = this.views[index];
    this.views = own ? { [index]: own } : {};
  }

  setItemTab(path: string, tab: number) {
    this.itemTabs = { ...this.itemTabs, [path]: tab };
  }

  /**
   * Asks [ask] for the pack's logic (with the item grid's states where [items]) at once and again after each answer
   * (`logicPollMs`: 3 s, 15 s while there is none), paused while the page is hidden; until the answer is called.
   */
  poll(ask: (items: boolean) => Promise<PackLogicJs | null>, items: boolean): () => void {
    const stop = new AbortController();
    void (async () => {
      while (!stop.signal.aborted) {
        const logic = await ask(items);
        if (stop.signal.aborted) return;
        this.take(logic);
        await pollWait(this.deps, logicPollMs(logic), stop.signal);
      }
    })();
    return () => stop.abort();
  }

  /** The panel closed: no timer left. */
  dispose() {
    this.deps.clearTimeout(this.settleTimer);
    this.settleTimer = null;
  }
}

/** The page's full screen: the browser's, replaced in the tests. */
export interface FullScreen {
  set(on: boolean): void;
  /** Calls [listener] when the page enters ([on]) or leaves full screen; the answer stops it. */
  onChange(listener: (on: boolean) => void): () => void;
}

export const browserFullScreen: FullScreen = {
  set(on) {
    const page = document.documentElement;
    if (on) {
      if (!document.fullscreenElement && page.requestFullscreen) page.requestFullscreen().catch(() => {});
    } else if (document.fullscreenElement && document.exitFullscreen) {
      document.exitFullscreen().catch(() => {});
    }
  },
  onChange(listener) {
    const changed = () => listener(document.fullscreenElement !== null);
    document.addEventListener('fullscreenchange', changed);
    return () => document.removeEventListener('fullscreenchange', changed);
  },
};

/**
 * A map's size (`PANEL`, `WINDOW`, `FULL_SCREEN`) with the page's full screen going along (the old MapSizing): [change]
 * takes the page into full screen and out of it on the way to and from `FULL_SCREEN` (the browser allows the way in
 * only from a click). Esc leaves full screen past the page: the size is over the window then. [dispose] (the view
 * goes) leaves full screen.
 */
export class MapSizing {
  size = $state('PANEL');
  private readonly stop: () => void;

  constructor(private readonly screen: FullScreen = browserFullScreen) {
    this.stop = screen.onChange((on) => {
      if (!on && this.size === 'FULL_SCREEN') this.size = 'WINDOW';
    });
  }

  change(to: string) {
    if ((to === 'FULL_SCREEN') !== (this.size === 'FULL_SCREEN')) this.screen.set(to === 'FULL_SCREEN');
    this.size = to;
  }

  /** A step larger. */
  larger() {
    this.change(mapSizeLarger(this.size));
  }

  dispose() {
    this.stop();
    if (this.size === 'FULL_SCREEN') this.screen.set(false);
  }
}
