<!--
  A long list in a box at most [maxHeight] high (`null`: as high as its place) that scrolls (ui/Windowed.kt's
  WindowedColumn). Of [rows] (a range route's, loaded around what is shown) only the rows near what is shown are
  drawn: the others count with their measured height, else the average one, so the scroll bar knows the whole list and
  doesn't jump; a row not loaded yet says *Loading…*. Rows that come in on top move the list down by as many, unless it
  is on top (it follows the newest). [items]: a list the page has whole instead, drawn whole. [empty]: shown instead of
  a list without rows. The keys (Page up and down, Home, End, arrows) move it once it has the focus.
-->
<script lang="ts" generics="T">
  import type { Snippet } from 'svelte';
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import type { WindowedRows } from './windowed.svelte.ts';

  let {
    rows,
    items,
    maxHeight = 420,
    empty,
    row,
    label,
  }: {
    rows?: WindowedRows<T>;
    items?: T[];
    maxHeight?: number | null;
    empty?: Snippet;
    row: Snippet<[T, number]>;
    /** What the list is, for assistive tools. */
    label?: string;
  } = $props();

  /** Rows drawn beyond those shown, each way. */
  const OVERSCAN = 4;

  let viewport: HTMLElement | undefined = $state();
  let scrollTop = $state(0);
  let viewHeight = $state(0);
  /** Grows with every new measured height: the rows' places follow it. */
  let measures = $state(0);
  let lastFirst = 0;

  const total = $derived(rows ? (rows.total ?? 0) : (items?.length ?? 0));
  const known = $derived(rows ? rows.total !== null : true);

  // Where each row starts (and the end): measured heights, else the average
  const tops = $derived.by(() => {
    if (!rows) return new Float64Array(0);
    void rows.version;
    void measures;
    const out = new Float64Array(total + 1);
    for (let i = 0; i < total; i++) out[i + 1] = out[i]! + rows.list.height(i);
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
  const first = $derived(rows && total > 0 ? rowAt(scrollTop) : 0);
  const last = $derived.by(() => {
    if (!rows || total === 0) return 0;
    if (viewHeight === 0) return Math.min(total - 1, rows.list.batch - 1);
    return rowAt(scrollTop + viewHeight);
  });
  const from = $derived(Math.max(0, first - OVERSCAN));
  const to = $derived(Math.min(total - 1, last + OVERSCAN));
  const drawn = $derived.by(() => {
    if (!rows) return [];
    void rows.version;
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
      if (!box || box.scrollTop <= 0) return;
      const added = list.list.estimate * count;
      requestAnimationFrame(() => (box.scrollTop += added));
    };
    return () => {
      if (list.onInsert) list.onInsert = null;
    };
  });

  /** Keeps [index]'s drawn height. */
  function measure(index: number) {
    return (element: HTMLElement) => {
      const observer = new ResizeObserver(() => {
        const height = element.offsetHeight;
        if (!rows || height <= 0 || rows.list.height(index) === height) return;
        rows.list.measured(index, height);
        measures++;
      });
      observer.observe(element);
      return () => observer.disconnect();
    };
  }

  function scrolled() {
    if (viewport) scrollTop = viewport.scrollTop;
  }
</script>

{#if known && total === 0 && empty}
  {@render empty()}
{:else}
  <!-- Focusable for its keys, as the old app's lists are: a list that scrolls -->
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
        <div class="window" style:transform="translateY({tops[from] ?? 0}px)">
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
