// The long lists' rows on their own (ported from Kotlin's tests)
import { expect, it } from 'vitest';
import { type RangeRequest, WindowedList } from './windowed.ts';

/** The answer of a server whose list has `n` rows "r0", "r1", … */
function answer(list: WindowedList, request: RangeRequest, n: number) {
  const from = Math.min(request.from, n);
  const rows = Array.from({ length: Math.min(request.count, n - from) }, (_, i) => `r${from + i}`);
  list.received(request, n, from, rows);
}

/** Asks and answers until what `first` to `last` shows is loaded; how many ranges it took. */
function fill(list: WindowedList, first: number, last: number, n: number, forward = true): number {
  for (let asked = 0; asked < 100; asked++) {
    const request = list.next(first, last, forward);
    if (!request) return asked;
    answer(list, request, n);
  }
  throw new Error('Endless loading');
}

const loaded = (list: WindowedList) => Array.from({ length: 1100 }, (_, i) => i).filter((i) => list.has(i)).length;

it('asks for the first batch before the total is known, one range at a time', () => {
  const list = new WindowedList(10);
  const first = list.next(0, 0, true)!;
  expect(first).toMatchObject({ from: 0, count: 10 });
  expect(list.next(0, 0, true)).toBeNull();
  answer(list, first, 12_345);
  expect(list.total).toBe(12_345);
  expect(list.row(0)).toBe('r0');
  expect(loaded(list)).toBe(10);
});

it('loads batches in the direction of scrolling', () => {
  const list = new WindowedList(10);
  fill(list, 0, 5, 1000);
  // The rows shown and a batch below them
  expect(loaded(list)).toBe(20);
  const down = list.next(30, 35, true)!;
  expect(down.from).toBe(30);
  answer(list, down, 1000);
  expect(list.next(30, 35, true)!.from).toBe(40);
  // Scrolling up from far below: the batch ends at the last row shown, and the next one is above it
  const far = new WindowedList(10);
  fill(far, 0, 0, 1000);
  const up = far.next(500, 505, false)!;
  expect(up).toMatchObject({ from: 496, count: 10 });
  answer(far, up, 1000);
  const above = far.next(500, 505, false)!;
  expect(above.from + above.count).toBeLessThanOrEqual(496);
});

it('fills what is shown with as many batches as it takes', () => {
  const list = new WindowedList(5);
  expect(fill(list, 0, 22, 1000)).toBeGreaterThanOrEqual(5);
  for (let i = 0; i <= 22; i++) expect(list.has(i)).toBe(true);
  // After a resize (more rows shown) it goes on
  expect(list.next(0, 40, true)).not.toBeNull();
});

it('ends at a short list, and at an empty answer', () => {
  const short = new WindowedList(10);
  expect(fill(short, 0, 30, 3)).toBe(1);
  expect(short.total).toBe(3);
  const empty = new WindowedList(10);
  fill(empty, 0, 30, 0);
  expect(empty.total).toBe(0);
  expect(empty.next(0, 30, true)).toBeNull();
  // The list got shorter on the server, but its old total was answered
  const list = new WindowedList(10);
  fill(list, 0, 5, 100);
  const request = list.next(50, 55, true)!;
  list.received(request, 100, request.from, []);
  expect(list.total).toBe(50);
  fill(list, 50, 55, 50);
  expect(list.total).toBe(50);
});

it('drops rows far away, keeping their heights, and loads them again', () => {
  const list = new WindowedList(10);
  fill(list, 0, 9, 1000);
  list.measured(3, 50);
  fill(list, 500, 509, 1000);
  expect(list.drop(500, 509)).toBe(20);
  expect(list.row(3)).toBeNull();
  expect(list.row(500)).toBe('r500');
  expect(list.height(3)).toBe(50);
  fill(list, 0, 9, 1000, false);
  expect(list.row(3)).toBe('r3');
});

it('estimates the heights not measured from those that are', () => {
  const list = new WindowedList(10);
  expect(list.height(7)).toBe(32);
  list.measured(0, 40);
  list.measured(1, 60);
  expect(list.height(7)).toBe(50);
  list.measured(1, 40);
  expect(list.estimate).toBe(40);
});

it('moves down for live rows on top, also what was asked for before them', () => {
  const list = new WindowedList(10);
  fill(list, 0, 9, 100);
  list.measured(0, 77);
  const request = list.next(30, 35, true)!;
  list.inserted(['new1', 'new0']);
  expect(list.total).toBe(102);
  expect([list.row(0), list.row(2), list.height(2)]).toEqual(['new1', 'r0', 77]);
  // The server answered before the new rows: its rows 30.. are ours 32..
  answer(list, request, 100);
  expect(list.row(32)).toBe('r30');
  expect(list.total).toBe(102);
});

it('starts afresh with a new filter, dropping answers asked for before it', () => {
  const list = new WindowedList(10);
  fill(list, 0, 9, 100);
  const old = list.next(20, 25, true)!;
  list.reset();
  expect(list.total).toBeNull();
  expect(list.received(old, 100, old.from, ['x'])).toBe(false);
  expect(loaded(list)).toBe(0);
  answer(list, list.next(0, 5, true)!, 4);
  expect(list.total).toBe(4);
});

it('asks again for the rows shown after a refresh, keeping its length and heights', () => {
  const list = new WindowedList(10);
  fill(list, 0, 30, 1000);
  list.measured(25, 90);
  const old = list.next(0, 60, true)!;
  list.refresh();
  expect([list.total, loaded(list), list.height(25)]).toEqual([1000, 0, 90]);
  expect(list.received(old, 1000, old.from, ['x'])).toBe(false);
  expect(list.next(20, 30, true)!.from).toBe(20);
});

it('asks again for a range that failed', () => {
  const list = new WindowedList(10);
  const request = list.next(0, 5, true)!;
  list.failed(request);
  expect(list.next(0, 5, true)).toEqual(request);
});
