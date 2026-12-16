// A session's spoiler log page (dashboard/SpoilerView.kt, SpoilerViews.kt, SpoilerLog.kt): the log asked for once its
// warning is answered (a running session's; the answer kept for the tab, SpoilerConsent), its settings, the lists the
// tracker filters and pages (where every item lies, the paths: asked anew a moment after the last key or at once for
// another slot), and the log as text with its search (the server's, a moment after the last key; its findings
// stepped through). What the page says and every path are the library's (shared's web/spoiler/SpoilerViews.kt).
import { call, unexpected, type Requester } from '#lib/app/call.ts';
import {
  decodeSpoiler,
  decodeSpoilerFindings,
  decodeSpoilerLines,
  decodeSpoilerSettings,
  firstFindingFrom,
  spoilerLimits,
  spoilerLinesPath,
  spoilerListPath,
  spoilerOpen,
  spoilerPath,
  spoilerSearchPath,
  spoilerSettingsPath,
  stepFinding,
  type SpoilerFindingsJs,
  type SpoilerJs,
  type SpoilerSettingsJs,
} from '#lib/shared.ts';
import { WindowedRows, type RangeAnswer } from '#lib/ui/windowed.svelte.ts';

/** The timers the searches wait with: the browser's, replaced in the tests. */
export interface Timers {
  setTimeout(run: () => void, ms: number): unknown;
  clearTimeout(timer: unknown): void;
}

export const browserTimers: Timers = {
  setTimeout: (run, ms) => setTimeout(run, ms),
  clearTimeout: (timer) => clearTimeout(timer as ReturnType<typeof setTimeout>),
};

export const limits = spoilerLimits();

/**
 * The running sessions whose spoiler log was asked for after the warning in this tab (on the page, or by the panel's
 * button): it isn't asked again for them until the page is loaded anew.
 */
const consent = new Set<string>();

export function giveConsent(id: string) {
  consent.add(id);
}

export function consentGiven(id: string): boolean {
  return consent.has(id);
}

/** Forgets every answer (the tests). */
export function forgetConsent() {
  consent.clear();
}

/** The page's log: asked for once it may be ([opens]), its failure. */
export class SpoilerPageState {
  spoiler = $state.raw<SpoilerJs | null>(null);
  problem = $state<string | null>(null);
  /** The warning was answered on this page, or before in this tab. */
  answered = $state(false);

  constructor(
    private readonly app: Requester,
    readonly id: string,
  ) {
    this.answered = consentGiven(id);
  }

  /** The log may be asked for: a finished session's ([running] `false`), or after the warning. */
  opens(running: boolean | null): boolean {
    return spoilerOpen(running, this.answered);
  }

  /** The warning answered yes: kept for the tab. */
  confirm() {
    giveConsent(this.id);
    this.answered = true;
  }

  async load() {
    const answer = await call(this.app, 'GET', spoilerPath(this.id));
    if (!answer.ok) {
      this.problem = answer.message;
      return;
    }
    const decoded = decodeSpoiler(answer.body);
    if (decoded) {
      this.spoiler = decoded;
      this.problem = null;
    } else {
      this.problem = unexpected();
    }
  }
}

/** What the seed was made with; its failure where it would be. */
export class SpoilerSettingsState {
  settings = $state.raw<SpoilerSettingsJs | null>(null);
  problem = $state<string | null>(null);

  constructor(
    private readonly app: Requester,
    readonly id: string,
  ) {}

  async load() {
    const answer = await call(this.app, 'GET', spoilerSettingsPath(this.id));
    if (!answer.ok) {
      this.problem = answer.message;
      return;
    }
    const decoded = decodeSpoilerSettings(answer.body);
    this.settings = decoded ?? this.settings;
    this.problem = decoded ? null : unexpected();
  }
}

/**
 * A list of the log that the tracker filters and pages ([list] `placements` or `paths`, [count] rows a range): its
 * slot ([slot], `null`: every one) and its search ([query] as typed; asked for [limits.searchDelay] ms after the last
 * key, at once when emptied), its rows made anew for each ([rows]), why the last range failed.
 */
export class SpoilerListing<T> {
  query = $state('');
  slot = $state<string | null>(null);
  /** The search as asked for. */
  settled = $state('');
  problem = $state<string | null>(null);
  /** Made anew for each slot and search: its first range asked for by the list that shows it. */
  rows = $derived.by((): WindowedRows<T> => this.made());
  private timer: unknown = null;

  constructor(
    private readonly app: Requester,
    readonly id: string,
    private readonly list: string,
    private readonly count: number,
    private readonly decode: (json: string) => RangeAnswer<T> | null,
    private readonly timers: Timers = browserTimers,
  ) {}

  private made(): WindowedRows<T> {
    const slot = this.slot;
    const q = this.settled;
    return new WindowedRows<T>(async (from, n) => {
      const answer = await call(this.app, 'GET', spoilerListPath(this.id, this.list, from, n, slot, q));
      if (!answer.ok) {
        this.problem = answer.message;
        return null;
      }
      const rows = this.decode(answer.body);
      this.problem = rows ? null : unexpected();
      return rows;
    }, this.count);
  }

  /** The search typed: asked for a moment after the last key (an emptied one at once). */
  search(text: string) {
    this.query = text.slice(0, limits.maxQuery);
    const q = this.query.trim();
    this.timers.clearTimeout(this.timer);
    this.timer = null;
    if (q === '') {
      this.settled = '';
      return;
    }
    this.timer = this.timers.setTimeout(() => {
      this.timer = null;
      this.settled = q;
    }, limits.searchDelay);
  }

  pick(slot: string | null) {
    this.slot = slot;
  }

  stop() {
    this.timers.clearTimeout(this.timer);
    this.timer = null;
  }
}

/** The log as text: its lines by ranges ([limits.logPage] at a time), why a range failed. */
export function logLines(
  app: Requester,
  id: string,
  onProblem: (problem: string | null) => void,
): WindowedRows<string> {
  return new WindowedRows<string>(async (from, count) => {
    const answer = await call(app, 'GET', spoilerLinesPath(id, from, count));
    if (!answer.ok) {
      onProblem(answer.message);
      return null;
    }
    const lines = decodeSpoilerLines(answer.body);
    onProblem(lines ? null : unexpected());
    return lines ? { total: lines.total, from: lines.from, rows: Array.from(lines.rows) } : null;
  }, limits.logPage);
}

/**
 * The log's search: the server's, asked [limits.searchDelay] ms after the last key (the server spaces searches out
 * too); its findings ([found]; `null`: not asked, or not answered yet), the one shown ([current]: the first from the
 * line shown on, so a search doesn't jump back to the top), why it failed.
 */
export class SpoilerSearch {
  query = $state('');
  found = $state.raw<SpoilerFindingsJs | null>(null);
  current = $state(0);
  searching = $state(false);
  problem = $state<string | null>(null);
  private timer: unknown = null;
  /** Each search's number: an answer to an older one is dropped. */
  private asked = 0;

  constructor(
    private readonly app: Requester,
    readonly id: string,
    /** The line shown on top when the answer comes. */
    private readonly firstShown: () => number,
    private readonly timers: Timers = browserTimers,
  ) {}

  /** The line of the finding shown; `undefined`: none. */
  get line(): number | undefined {
    const lines = this.found?.lines;
    return lines && lines.length > 0 ? lines[this.current] : undefined;
  }

  type(text: string) {
    this.query = text.slice(0, limits.maxQuery);
    const q = this.query.trim();
    this.timers.clearTimeout(this.timer);
    this.timer = null;
    const number = ++this.asked;
    this.found = null;
    this.current = 0;
    this.problem = null;
    if (q.length < limits.minQuery) {
      this.searching = false;
      return;
    }
    this.searching = true;
    this.timer = this.timers.setTimeout(() => {
      this.timer = null;
      void this.ask(q, number);
    }, limits.searchDelay);
  }

  private async ask(q: string, number: number) {
    const answer = await call(this.app, 'GET', spoilerSearchPath(this.id, q));
    if (number !== this.asked) return;
    if (!answer.ok) {
      this.problem = answer.message;
    } else {
      const found = decodeSpoilerFindings(answer.body);
      if (found) {
        this.found = found;
        this.current = firstFindingFrom(found.lines, this.firstShown());
      } else {
        this.problem = unexpected();
      }
    }
    this.searching = false;
  }

  /** The finding [by] away, round at the ends. */
  step(by: number) {
    const count = this.found?.lines.length ?? 0;
    if (count > 0) this.current = stepFinding(this.current, by, count);
  }

  stop() {
    this.timers.clearTimeout(this.timer);
    this.timer = null;
    this.asked++;
  }
}
