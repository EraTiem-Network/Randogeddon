// A new session's locks: the bar of how many slots start open, the slots that open together (SyncLocks)

/** The numbers a bar goes from and to; `first` above `last`: none. */
export interface Bar {
  first: number;
  last: number;
}

/**
 * How many slots start open in all, at least: from 1 (or the ones set open for sure) to all of the `random` ones, but
 * one of them where no slot is locked for sure (else nothing would be locked). `null`: nothing is left to chance.
 */
export function openBar(random: number, open: number, locked: number): Bar | null {
  return random <= 0 ? null : { first: Math.max(1, open), last: open + random - (locked === 0 ? 1 : 0) };
}

/** The number the bar shows: `chosen`, else about half of the slots. */
export function openShown(chosen: number | null, slots: number, { first, last }: Bar): number {
  return Math.min(Math.max(chosen ?? Math.trunc(slots / 2), first), last);
}

/** A slot's own number of keys, as the form offers them (`least-most`). */
export const KEY_CHOICES = ['1', '2', '3', '4', '1-2', '1-3', '2-4'];

/** Slots by the number of their SyncLock: 1, 2, … without gaps. */
export type SyncLocks = ReadonlyMap<string, number>;

/** How many slots each number has, by the number. */
function sizes(locks: SyncLocks): Map<number, number> {
  const numbers = [...locks.values()].sort((a, b) => a - b);
  return new Map(numbers.map((number) => [number, numbers.filter((one) => one === number).length]));
}

/**
 * The numbers `slot` can choose: every one there is, and the next once the last has two slots; one of only two slots
 * stays (the other would be alone).
 */
export function offeredSyncs(locks: SyncLocks, slot: string): number[] {
  const slots = sizes(locks);
  const own = locks.get(slot);
  if (own !== undefined && slots.get(own)! <= 2) return [own];
  const highest = Math.max(0, ...slots.keys());
  const next = highest === 0 || (slots.get(highest) ?? 0) >= 2;
  return Array.from({ length: highest + (next ? 1 : 0) }, (_, i) => i + 1);
}

/** The numbers closed up, in their order: one no slot has is gone. */
export function closedUp(locks: SyncLocks): SyncLocks {
  const numbers = [...sizes(locks).keys()];
  return new Map([...locks].map(([slot, number]) => [slot, numbers.indexOf(number) + 1]));
}

/** The numbers with a single slot: each needs a second one, or none. */
export function lonelySyncs(locks: SyncLocks): number[] {
  return [...sizes(locks)].flatMap(([number, slots]) => (slots === 1 ? [number] : []));
}
