// A long list's rows as far as they are loaded, for the windowed lists

/** Rows asked for: `count` from `from`, when `shift` rows had come in on top of the list (in its `start`). */
export interface RangeRequest {
  from: number;
  count: number;
  start: number;
  shift: number;
}

/** How many batches beyond what is shown are kept each way before they are dropped. */
const KEEP = 3;
/** A row's height until any is measured (pixels). */
const DEFAULT_HEIGHT = 32;

/**
 * The list has `total` rows (from the server's first answer on). Those near what is shown are loaded `batch` at a time
 * in the direction of scrolling (`next`), those far away dropped (`drop`) and loaded again when scrolled back. Each
 * row's height is kept once measured, and the others are estimated from them, so that the scroll bar knows the whole
 * list and doesn't jump. One range is asked at a time; an answer that doesn't fill what is shown asks for the next.
 */
export class WindowedList {
  /** `null` before the first answer. */
  total: number | null = null;
  /** Grows with every change of the rows or the total: what is shown follows it. */
  version = 0;

  private rows = new Map<number, unknown>();
  private heights = new Map<number, number>();
  /** The measured heights, together and how many. */
  private measuredSum = 0;
  private measuredCount = 0;
  private pending: RangeRequest | null = null;
  /** Grows with every fresh start: an answer asked for before is dropped. */
  private start = 0;
  /** How many rows came in live on top in this start. */
  private shift = 0;

  constructor(readonly batch: number) {}

  /** The average of the measured heights, else the default. */
  get estimate(): number {
    return this.measuredCount === 0 ? DEFAULT_HEIGHT : this.measuredSum / this.measuredCount;
  }

  /** The row at `index`, `null` while it isn't loaded. */
  row(index: number): unknown {
    return this.rows.get(index) ?? null;
  }

  has(index: number): boolean {
    return this.rows.has(index);
  }

  /** `index`'s height: as measured, else the estimate. */
  height(index: number): number {
    return this.heights.get(index) ?? this.estimate;
  }

  /** `index` was drawn `height` high. */
  measured(index: number, height: number): void {
    if (height <= 0) return;
    const before = this.heights.get(index);
    this.heights.set(index, height);
    this.measuredSum += height - (before ?? 0);
    if (before === undefined) this.measuredCount++;
  }

  /**
   * The next range to ask for while rows `first` to `last` are shown (scrolling down: `forward`); `null`: all of them
   * are loaded (and a batch ahead), or a range is asked for already.
   */
  next(first: number, last: number, forward: boolean): RangeRequest | null {
    if (this.pending) return null;
    const { total, batch } = this;
    if (total === null) return this.ask(0, batch);
    if (total === 0) return null;
    const low = Math.min(Math.max(first, 0), total - 1);
    const high = Math.min(Math.max(last, low), total - 1);
    const half = Math.trunc(batch / 2);
    // What is shown, then a batch ahead in the direction of scrolling, then half a batch behind
    return forward
      ? (this.down(low, high) ?? this.down(high + 1, high + batch) ?? this.up(low - 1, low - half))
      : (this.up(high, low) ?? this.up(low - 1, low - batch) ?? this.down(high + 1, high + half));
  }

  /** The first missing row from `from` down to `to`, and those after it up to the next loaded one. */
  private down(from: number, to: number): RangeRequest | null {
    const end = this.total ?? 0;
    for (let i = from; i <= Math.min(to, end - 1); i++) {
      if (this.has(i)) continue;
      let count = 1;
      while (count < this.batch && i + count < end && !this.has(i + count)) count++;
      return this.ask(i, count);
    }
    return null;
  }

  /** The first missing row from `from` up to `to`, and those before it up to the next loaded one. */
  private up(from: number, to: number): RangeRequest | null {
    for (let i = from; i >= Math.max(to, 0); i--) {
      if (this.has(i)) continue;
      let count = 1;
      while (count < this.batch && i - count >= 0 && !this.has(i - count)) count++;
      return this.ask(i - count + 1, count);
    }
    return null;
  }

  private ask(from: number, count: number): RangeRequest {
    this.pending = { from, count, start: this.start, shift: this.shift };
    return this.pending;
  }

  /**
   * The answer to `request`: `rows` from `from` of `total`; false where it is of an older start (dropped). An empty
   * answer before the end ends the list there: it is never asked for again.
   */
  received(request: RangeRequest, total: number, from: number, rows: unknown[]): boolean {
    if (request.start !== this.start) return false;
    this.failed(request);
    // Rows that came in on top since it was asked for move it down; the total counts them already
    const moved = this.shift - request.shift;
    const first = from + moved;
    let end = moved === 0 ? total : Math.max(this.total ?? 0, total + moved);
    if (rows.length === 0) end = Math.min(end, first);
    this.total = end;
    rows.forEach((row, i) => this.rows.set(first + i, row));
    this.keepRows((index) => index < end);
    this.version++;
    return true;
  }

  /** `request` failed: it may be asked for again. */
  failed(request: RangeRequest): void {
    if (this.pending === request) this.pending = null;
  }

  /** Drops the rows far from `first` to `last`; how many. Their heights stay known. */
  drop(first: number, last: number): number {
    const far = KEEP * this.batch;
    const dropped = this.keepRows((index) => index >= first - far && index <= last + far);
    if (dropped > 0) this.version++;
    return dropped;
  }

  private keepRows(kept: (index: number) => boolean): number {
    const before = this.rows.size;
    for (const index of [...this.rows.keys()]) if (!kept(index)) this.rows.delete(index);
    return before - this.rows.size;
  }

  /**
   * `rows` came in live on top of the list (the first of them on top): the others move down. Nothing before the total
   * is known (the first answer has them).
   */
  inserted(rows: unknown[]): void {
    if (rows.length === 0 || this.total === null) return;
    const n = rows.length;
    const down = <T>(all: Map<number, T>) => new Map([...all].map(([index, one]) => [index + n, one] as const));
    this.rows = down(this.rows);
    this.heights = down(this.heights);
    rows.forEach((row, i) => this.rows.set(i, row));
    this.total += n;
    this.shift += n;
    this.version++;
  }

  /**
   * The list changed on the server: its rows are asked for again where they are shown, while its length and heights
   * stay, so that it doesn't move.
   */
  refresh(): void {
    this.rows.clear();
    this.pending = null;
    this.shift = 0;
    this.start++;
    this.version++;
  }

  /** Starts afresh (a new filter or search): nothing loaded, the total not known. */
  reset(): void {
    this.heights.clear();
    this.total = null;
    this.refresh();
  }
}
