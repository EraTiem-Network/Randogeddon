// The panel's logs: kept as they grow, shown newest first, searched
import { contains, places } from '../any-case.ts';
import { decode, type Decoded, integer, list, object, or, record, string } from '../json.ts';
import { panelLimits } from './common.ts';

const logPart = object({ lines: list(object({ n: integer, text: string })), last: integer });
type LogPart = Decoded<typeof logPart>;

export interface LogLine {
  n: number;
  text: string;
  /** It stands out: the gateway wrote it itself. */
  gateway: boolean;
}

const { minQuery, serverLogLines, runLogLines } = panelLimits();

/** A log as far as it is had; each change makes a new one. */
export class Log {
  private newest: LogLine[] | null = null;

  constructor(
    /** Oldest first. */
    readonly lines: LogLine[] = [],
    /** What a polled log is asked with next (`since=`). */
    readonly last = 0,
    private readonly accent = (text: string) => text.startsWith('[gateway]'),
  ) {}

  get size(): number {
    return this.lines.length;
  }

  newestFirst(): LogLine[] {
    return (this.newest ??= this.lines.toReversed());
  }

  /** The lines that contain `query` (at least two characters), as places in `newestFirst`. */
  findings(query: string): number[] {
    const q = query.trim();
    if (q.length < minQuery) return [];
    return this.newestFirst().flatMap(({ text }, i) => (contains(text, q) ? [i] : []));
  }

  /** With a stream's `log` event; numbers that start again (the gateway was restarted) start the log over. */
  withStream(json: string): Log {
    const part = decode(logPart, json);
    return part ? this.with(this.isNew(part) ? [] : this.lines, part.lines, part.last, serverLogLines) : this;
  }

  /** With the answer to `since=` its last. */
  withPolled(json: string): Log {
    return this.withPart(json).log;
  }

  /** `withPolled`, and whether to ask on at once: it started over, or the answer was as long as one gets. */
  withPart(json: string): { log: Log; again: boolean } {
    const part = decode(logPart, json);
    if (!part) return { log: this, again: false };
    // Behind what was had: another run's, from its start next time
    if (part.last < this.last) return { log: new Log([], 0, this.accent), again: true };
    const log = this.with(this.isNew(part) ? [] : this.lines, part.lines, part.last, runLogLines);
    return { log, again: part.lines.length >= PART };
  }

  /** With what is new of `part`; `null`: its numbers started again. */
  withNew(part: LogPart): Log | null {
    if (part.last < this.last) return null;
    return this.with(this.lines, part.lines.filter(({ n }) => n > this.last), part.last, runLogLines);
  }

  private isNew({ lines: [first] }: LogPart): boolean {
    const had = this.lines.at(-1);
    return first !== undefined && had !== undefined && first.n <= had.n;
  }

  private with(had: LogLine[], more: LogPart['lines'], last: number, most: number): Log {
    const lines = more.map(({ n, text }) => ({ n, text, gateway: this.accent(text) }));
    return new Log([...had, ...lines].slice(-most), last, this.accent);
  }
}

/** The gateway answers at most this many lines at once. */
const PART = 1000;

export function emptyLog(): Log {
  return new Log();
}

/** Where `text` has `query` (at least two characters). */
export function logMarks(text: string, query: string): number[] {
  const q = query.trim();
  return q.length < minQuery ? [] : places(text, q);
}

/** Each hosted Minecraft server's log by its slot: each numbers its own lines. */
export class MinecraftLogs {
  constructor(private readonly logs: ReadonlyMap<string, Log> = new Map()) {}

  /** What to ask with (`since=`) for `slots`: the lowest any has. */
  since(slots: string[]): number {
    return slots.length === 0 ? 0 : Math.min(...slots.map((slot) => this.logs.get(slot)?.last ?? 0));
  }

  /** With an answer of `…/minecraft/log`. */
  with(json: string): MinecraftLogs {
    const answer = decode(object({ logs: or(record(logPart), {}) }), json);
    if (!answer) return this;
    const logs = new Map(this.logs);
    for (const [slot, part] of Object.entries(answer.logs)) {
      const log = (logs.get(slot) ?? new Log()).withNew(part);
      if (log) logs.set(slot, log);
      else logs.delete(slot);
    }
    return new MinecraftLogs(logs);
  }

  log(slot: string): Log | null {
    return this.logs.get(slot) ?? null;
  }
}

export function emptyMinecraftLogs(): MinecraftLogs {
  return new MinecraftLogs();
}
