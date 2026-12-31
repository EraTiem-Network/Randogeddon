<!--
  A long list in a box at most [maxHeight] high (`null`: as high as its place) that scrolls. Of [rows] (a range route's,
  loaded around what is shown) only the rows near what is shown are drawn: the others count with their measured height,
  else the average one, so the scroll bar knows the whole list and doesn't jump; a row not loaded yet says *Loading…*.
  Rows that come in on top move the list down by as many, unless it is on top (it follows the newest: the rows shown
  slide down to make room, the new ones fade in). [items]: a list
  the page has whole instead, drawn whole; [windowed] (a long one: a log, a sphere's steps): drawn as [rows] are, only
  near what is shown, its rows' heights kept by [key] (rows that come in on top keep the ones shown where they are,
  unless it is on top). [empty]: shown instead of a list without rows. The keys (Page up and down, Home, End, arrows)
  move it once it has the focus. [scrollToRow] shows a row on top (a search's finding), [firstShown] says which row is.
-->
<script lang="ts" generics="T">
  import type { Snippet } from 'svelte';
  import { tick, untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { pushed } from './motion.ts';
  import type { WindowedRows } from './windowed.svelte.ts';

  let {
    rows,
    items,
    windowed = false,
    key,
    maxHeight = 420,
    empty,
    row,
    label,
  }: {
    rows?: WindowedRows<T>;
    items?: T[];
    /** [items] drawn only near what is shown. */
    windowed?: boolean;
    /** An item's key (its measured height stays with it); none: its place. */
    key?: (item: T) => unknown;
    maxHeight?: number | null;
    empty?: Snippet;
    row: Snippet<[T, number]>;
    /** What the list is, for assistive tools. */
    label?: string;
  } = $props();

  /** Rows drawn beyond those shown, each way. */
  const OVERSCAN = 4;

  let viewport: HTMLElement | undefined = $state();
  /** The rows drawn of a range route's list. */
  let pane: HTMLElement | undefined = $state();
  let scrollTop = $state(0);
  let viewHeight = $state(0);
  /** Grows with every new measured height: the rows' places follow it. */
  let measures = $state(0);
  let lastFirst = 0;

  const total = $derived(rows ? (rows.total ?? 0) : (items?.length ?? 0));
  const known = $derived(rows ? rows.total !== null : true);
  /** Drawn only near what is shown: the rows of a range route, or [items] so asked for. */
  const windowing = $derived(rows !== undefined || (windowed && items !== undefined));

  /** A windowed item's height by its key, and the measured ones' sum and count (the average for the others). */
  const itemHeights = new Map<unknown, number>();
  let measuredSum = 0;
  let measuredCount = 0;
  /** A windowed item's height before it is measured, before any is. */
  const ITEM_ESTIMATE = 20;

  function itemKey(index: number): unknown {
    const item = items?.[index];
    return key && item !== undefined ? key(item) : index;
  }

  function heightOf(index: number): number {
    if (rows) return rows.list.height(index);
    return itemHeights.get(itemKey(index)) ?? (measuredCount > 0 ? measuredSum / measuredCount : ITEM_ESTIMATE);
  }

  // Where each row starts (and the end): measured heights, else the average
  const tops = $derived.by(() => {
    if (!windowing) return new Float64Array(0);
    if (rows) void rows.version;
    else void items;
    void measures;
    const out = new Float64Array(total + 1);
    for (let i = 0; i < total; i++) out[i + 1] = out[i]! + heightOf(i);
    return out;
  });

  /** The last row starting at or above [y]. */
  function rowAt(y: number): number {
    let lo = 0;
    let hi = Math.max(0, total - 1);
    while (lo < hi) {
      const mid = (lo + hi + 1) >> 1;
      if (tops[mid]! <= y) lo = mid;
      else hi = mid - 1;
    }
    return lo;
  }

  // The rows shown: before the first layout, as many as a batch could show
  const first = $derived(windowing && total > 0 ? rowAt(scrollTop) : 0);
  const last = $derived.by(() => {
    if (!windowing || total === 0) return 0;
    if (viewHeight === 0) return Math.min(total - 1, (rows?.list.batch ?? 50) - 1);
    return rowAt(scrollTop + viewHeight);
  });
  const from = $derived(Math.max(0, first - OVERSCAN));
  const to = $derived(Math.min(total - 1, last + OVERSCAN));
  const drawn = $derived.by(() => {
    if (!windowing) return [];
    if (rows) void rows.version;
    const out: number[] = [];
    for (let i = from; i <= to; i++) out.push(i);
    return out;
  });

  // Asks for what is shown and a batch ahead, drops what is far away: after each scroll, resize, answer and change,
  // and after each failed range (its wait over), so that a failure is asked again without a scroll
  $effect(() => {
    if (!rows) return;
    void rows.version;
    void rows.failures;
    const shownFirst = first;
    const shownLast = last;
    untrack(() => {
      const forward = shownFirst >= lastFirst;
      lastFirst = shownFirst;
      if (rows.list.drop(shownFirst, shownLast) > 0) rows.version = rows.list.version;
      const request = rows.list.next(shownFirst, shownLast, forward);
      if (request) void rows.fetch(request);
    });
  });

  // Rows in on top: where the list isn't on top, it moves down by as many (the rows shown stay where they were)
  $effect(() => {
    if (!rows) return;
    const list = rows;
    list.onInsert = (count) => {
      const box = viewport;
      if (!box) return;
      if (box.scrollTop <= 0) {
        // On top: once they are drawn, they push the rows shown down
        void tick().then(() => {
          if (pane && list === rows) pushed(pane, Array.from(pane.children).slice(0, count), box.clientHeight);
        });
        return;
      }
      const added = list.list.estimate * count;
      requestAnimationFrame(() => (box.scrollTop += added));
    };
    return () => {
      if (list.onInsert) list.onInsert = null;
    };
  });

  // Windowed items in on top (the first one shown before is further down now): where the list isn't on top, it moves
  // down by their heights, so the rows shown stay where they were
  let firstKey: unknown = undefined;
  $effect(() => {
    if (rows || !windowed || !items) return;
    const list = items;
    untrack(() => {
      const before = firstKey;
      firstKey = list.length > 0 ? itemKey(0) : undefined;
      const box = viewport;
      if (!key || before === undefined || !box || box.scrollTop <= 0) return;
      let added = 0;
      for (let i = 0; i < list.length && itemKey(i) !== before; i++) added += heightOf(i);
      if (added > 0 && added < (tops[total] ?? 0)) box.scrollTop += added;
    });
  });

  /** Keeps [index]'s drawn height (a windowed item's by its key). */
  function measure(index: number) {
    return (element: HTMLElement) => {
      const observer = new ResizeObserver(() => {
        const height = element.offsetHeight;
        if (height <= 0) return;
        if (rows) {
          if (rows.list.height(index) === height) return;
          rows.list.measured(index, height);
        } else {
          const k = itemKey(index);
          const had = itemHeights.get(k);
          if (had === height) return;
          if (had === undefined) measuredCount++;
          measuredSum += height - (had ?? 0);
          itemHeights.set(k, height);
        }
        measures++;
      });
      observer.observe(element);
      return () => observer.disconnect();
    };
  }

  /** Shows row [index] on top (the list scrolled to it), [above] px of the rows before it still in sight. */
  export function scrollToRow(index: number, above = 0) {
    const box = viewport;
    if (!box || !windowing || total === 0) return;
    const at = Math.min(Math.max(0, index), total - 1);
    box.scrollTop = Math.max(0, (tops[at] ?? 0) - above);
    scrollTop = box.scrollTop;
  }

  /** The row on top of what is shown. */
  export function firstShown(): number {
    return first;
  }

  function scrolled() {
    if (viewport) scrollTop = viewport.scrollTop;
  }
</script>

{#if known && total === 0 && empty}
  {@render empty()}
{:else}
  <!-- Focusable for its keys: a list that scrolls -->
  <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
  <div
    class="windowed"
    class:fill={maxHeight === null}
    style:max-height={maxHeight === null ? undefined : `${maxHeight}px`}
    role="list"
    aria-label={label}
    tabindex="0"
    bind:this={viewport}
    bind:clientHeight={viewHeight}
    onscroll={scrolled}
  >
    {#if rows}
      <div class="space" style:height="{tops[total] ?? 0}px">
        <div class="window" bind:this={pane} style:transform="translateY({tops[from] ?? 0}px)">
          {#each drawn as index (index)}
            {@const item = rows.row(index)}
            <div class="row" role="listitem" {@attach measure(index)}>
              {#if item === undefined}
                <div class="loading" style:height="{rows.list.estimate}px">{t().dialogs.loading}</div>
              {:else}
                {@render row(item, index)}
              {/if}
            </div>
          {/each}
        </div>
      </div>
    {:else if items && windowed}
      <div class="space" style:height="{tops[total] ?? 0}px">
        <div class="window" style:transform="translateY({tops[from] ?? 0}px)">
          {#each drawn as index (itemKey(index))}
            <div class="row" role="listitem" {@attach measure(index)}>{@render row(items[index]!, index)}</div>
          {/each}
        </div>
      </div>
    {:else if items}
      {#each items as item, index (index)}
        <div class="row" role="listitem">{@render row(item, index)}</div>
      {/each}
    {/if}
  </div>
{/if}

<style>
  .windowed {
    position: relative;
    min-height: 0;
    overflow-y: auto;
    overscroll-behavior: contain;
  }

  .windowed.fill {
    flex: 1;
  }

  .windowed:focus-visible {
    outline-offset: -2px;
  }

  .space {
    position: relative;
  }

  .window {
    position: absolute;
    top: 0;
    right: 0;
    left: 0;
  }

  .row {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .loading {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
