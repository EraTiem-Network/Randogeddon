// A long list's rows from a range route (ui/Windowed.kt's WindowedRows), kept by the library's WindowedListJs (shared's
// WindowedList): loaded around what is shown, dropped far from it. Made anew for each filter; WindowedColumn.svelte
// shows them and asks for what it shows.
import { WindowedListJs, type RangeRequestJs } from '#lib/shared.ts';

/** A range route's answer: [rows] from [from] of [total] in all. */
export interface RangeAnswer<T> {
  total: number;
  from: number;
  rows: T[];
}

/** How long a failed range waits before it is asked for again. */
export const RETRY_MS = 3_000;

export class WindowedRows<T> {
  readonly list: WindowedListJs;
  /** Follows the list's version: what shows its rows reads it. */
  version = $state(0);
  /** Grows with every failed range, after its wait: a column shown asks again then. */
  failures = $state(0);
  /** Set by the column showing it: rows are about to come in on top (it keeps its place). */
  onInsert: ((count: number) => void) | null = null;

  /** [load]: the rows from `from`, at most `count`; `null`: it failed (asked again later). */
  constructor(
    readonly load: (from: number, count: number) => Promise<RangeAnswer<T> | null>,
    batch = 50,
  ) {
    this.list = new WindowedListJs(batch);
  }

  /** How many rows there are; `null` until the first answer. */
  get total(): number | null {
    void this.version;
    return this.list.total ?? null;
  }

  /** The row at [index] if it is loaded (the first: the newest of a feed). */
  row(index: number): T | undefined {
    void this.version;
    return (this.list.row(index) ?? undefined) as T | undefined;
  }

  /** [rows] came in live on top (the first of them on top): the list stays where it is shown, unless it is on top. */
  insert(rows: T[]) {
    if (rows.length === 0 || this.list.total == null) return;
    this.onInsert?.(rows.length);
    this.list.inserted(rows);
    this.version = this.list.version;
  }

  /** What the server has changed: the rows shown are asked for again, the list stays where it is. */
  refresh() {
    this.list.refresh();
    this.version = this.list.version;
  }

  /**
   * Asks for [request] and keeps its answer. A failure waits [RETRY_MS], then frees the range and raises [failures]:
   * a column shown asks again by itself.
   */
  async fetch(request: RangeRequestJs) {
    let answer: RangeAnswer<T> | null = null;
    try {
      answer = await this.load(request.from, request.count);
    } catch {
      answer = null;
    }
    if (answer === null) {
      await new Promise((done) => setTimeout(done, RETRY_MS));
      this.list.failed(request);
      this.failures++;
    } else {
      this.list.received(request, answer.total, answer.from, answer.rows);
    }
    this.version = this.list.version;
  }
}

/** What a WindowedColumn shown lets its owner do (bind:this): show a row on top, say which row is. */
export interface ScrollingList {
  scrollToRow(index: number, above?: number): void;
  firstShown(): number;
}
