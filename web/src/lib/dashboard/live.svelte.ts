// The feed's lists. The events of the live state that are newer than a list loaded by ranges has, put on top of it as they come: those
// its filters show. Before the list's first answer: none (it has them).
import { untrack } from 'svelte';
import { t } from '#lib/i18n.svelte.ts';
import { feedDay, type FeedEventJs, type SummaryJs } from '#lib/shared.ts';
import type { WindowedRows } from '#lib/ui/windowed.svelte.ts';

/**
 * Follows [summary]'s events into [rows] (each made anew for a filter): [newer] gives those of a summary newer than
 * an event's ID that the filters show, newest first. Called while a component starts (its effect ends with it).
 */
export function followLive(
  rows: () => WindowedRows<FeedEventJs>,
  summary: () => SummaryJs,
  newer: (s: SummaryJs, after: number) => FeedEventJs[],
) {
  let list: WindowedRows<FeedEventJs> | null = null;
  let seen = 0;
  $effect(() => {
    const current = rows();
    const s = summary();
    const newest = s.newestEvent ?? 0;
    // Only once the list's first answer is in: before it, the answer has them
    const known = current.total !== null;
    untrack(() => {
      if (current !== list) {
        list = current;
        seen = newest;
      }
      if (!known) return;
      const after = Math.max(seen, current.row(0)?.id ?? 0);
      seen = Math.max(after, newest);
      current.insert(newer(s, after));
    });
  });
}

/** The date above `event`, the list's row `index`, where another day begins; none while the row above isn't loaded. */
export function dayAbove(rows: WindowedRows<FeedEventJs>, event: FeedEventJs, index: number): string | null {
  const newer = index === 0 ? null : rows.row(index - 1);
  return newer === undefined ? null : feedDay(event, newer, Date.now(), t());
}
