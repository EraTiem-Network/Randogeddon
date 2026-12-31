<!--
  The filled marker of a row of tabs (Tabs.svelte, Segments.svelte): behind the tab shown ([at] of [row]'s [count]
  tabs), it slides to the next one shown. Its place is the tab's, followed where the row is laid out anew (a resize, a
  font, a label). [radius]: its corners, the tabs'. [placed] says that it is there: until then the tab fills itself.
-->
<script lang="ts">
  import { untrack } from 'svelte';

  let {
    row,
    at,
    count,
    radius = 'var(--r-10)',
    placed = $bindable(false),
  }: { row: HTMLElement | undefined; at: number; count: number; radius?: string; placed?: boolean } = $props();

  let box = $state.raw<{ x: number; y: number; width: number; height: number } | null>(null);
  /** It slides from now on: not into its first place. */
  let slides = $state(false);

  $effect(() => {
    void count;
    const tabs = row ? Array.from(row.querySelectorAll<HTMLElement>('[role="tab"]')) : [];
    const tab = tabs[at];
    if (!row || !tab) {
      box = null;
      return;
    }
    // Not read as state here: a new place must not start this (and its observer) anew
    let now = untrack(() => box);
    const place = () => {
      const next = { x: tab.offsetLeft, y: tab.offsetTop, width: tab.offsetWidth, height: tab.offsetHeight };
      if (!now || now.x !== next.x || now.y !== next.y || now.width !== next.width || now.height !== next.height) {
        box = now = next;
      }
    };
    place();
    const observer = new ResizeObserver(place);
    observer.observe(row);
    for (const one of tabs) observer.observe(one);
    return () => observer.disconnect();
  });

  $effect(() => {
    placed = box !== null;
    if (box === null || slides) return;
    const frame = requestAnimationFrame(() => (slides = true));
    return () => cancelAnimationFrame(frame);
  });
</script>

{#if box}
  <span
    class="marker fades"
    class:slides
    aria-hidden="true"
    style:translate="{box.x}px {box.y}px"
    style:width="{box.width}px"
    style:height="{box.height}px"
    style:border-radius={radius}
  ></span>
{/if}

<style>
  .marker {
    position: absolute;
    top: 0;
    left: 0;
    background-color: var(--c-accent);
    pointer-events: none;
  }

  .marker.slides {
    transition:
      translate var(--t-move) var(--ease-move),
      width var(--t-move) var(--ease-move),
      height var(--t-move) var(--ease-move),
      background-color var(--fade);
  }
</style>
