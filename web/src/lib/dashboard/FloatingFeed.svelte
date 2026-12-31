<!--
  The pinned live feed: a window over the page on the dashboard (in place of its feed in the layout) and the views
  beside it (the panel, a spoiler log, *Your account*), at the window's bottom right until it is moved by its head,
  folded to its head and unfolded again, and back in its place on the dashboard with its pin taken off ([onunpin]). It
  keeps inside the window; where it was moved to, whether it is folded, kept in this browser
  (settings.svelte.ts). Its place is lib/shared's `floatingPlace`. It comes in from below when it shows and fades away
  when it goes; unfolded, its feed comes down out of its head.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { feedAtSetting, floatingPlace, type SummaryJs } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';
  import { appears, arrive, fades, motion } from '#lib/ui/motion.ts';
  import FeedBody from './FeedBody.svelte';
  import { dashboardSettings, foldFeed, moveFeed } from './settings.svelte.ts';
  import type { SessionSource } from './source.ts';

  let {
    summary,
    repository,
    onunpin,
  }: { summary: SummaryJs; repository: SessionSource; onunpin: () => void } = $props();

  /** The window's room without its scroll bars. */
  let windowWidth = $state(0);
  let windowHeight = $state(0);
  /** Its head's height (what is left of it folded). */
  let headHeight = $state(44);

  const f = $derived(t().feed);
  const folded = $derived(dashboardSettings.feedFolded);
  const place = $derived(
    floatingPlace(windowWidth, windowHeight, folded, headHeight || 44, dashboardSettings.feedAt ?? null),
  );

  function measure() {
    windowWidth = document.documentElement.clientWidth;
    windowHeight = document.documentElement.clientHeight;
  }

  // The window resized, or a scroll bar came or went
  $effect(() => {
    measure();
    const observer = new ResizeObserver(measure);
    observer.observe(document.documentElement);
    return () => observer.disconnect();
  });

  /** A drag of the head: where the pointer and the window's corner were when it began. */
  let drag: { pointer: number; x: number; y: number; startX: number; startY: number } | null = null;

  function start(event: PointerEvent) {
    // Its buttons are clicked, not dragged
    if (event.button !== 0 || (event.target as Element).closest('button')) return;
    event.preventDefault();
    (event.currentTarget as Element).setPointerCapture(event.pointerId);
    drag = { pointer: event.pointerId, x: event.clientX, y: event.clientY, startX: place.x, startY: place.y };
  }

  function move(event: PointerEvent) {
    if (!drag || event.pointerId !== drag.pointer) return;
    moveFeed(feedAtSetting(drag.startX + event.clientX - drag.x, drag.startY + event.clientY - drag.y), false);
  }

  function end(event: PointerEvent) {
    if (!drag || event.pointerId !== drag.pointer) return;
    drag = null;
    // Kept where it is shown: inside the window
    moveFeed(feedAtSetting(place.x, place.y), true);
  }
</script>

<svelte:window onresize={measure} />

{#if windowWidth > 0}
  <div
    class="card floating"
    class:folded
    style:left="{place.x}px"
    style:top="{place.y}px"
    style:width="{place.width}px"
    style:height={folded ? undefined : `${place.height}px`}
    data-testid="floating-feed"
    {@attach (node) => void arrive(node, { y: motion().shift })}
    out:fades|global
  >
    <!-- Dragged by the pointer; its buttons are what takes the focus and the keys -->
    <!-- svelte-ignore a11y_no_static_element_interactions -->
    <div
      class="head"
      bind:offsetHeight={headHeight}
      onpointerdown={start}
      onpointermove={move}
      onpointerup={end}
      onpointercancel={end}
      data-testid="floating-feed-head"
    >
      <h2 class="title">{f.title}</h2>
      <span class="turn" class:folded>
        <IconButton
          icon="CHEVRON"
          label={folded ? f.unfold : f.fold}
          onclick={() => foldFeed(!folded)}
          size={28}
          testid="floating-feed-fold"
        />
      </span>
      <IconButton
        icon="PIN"
        label={f.unpin}
        onclick={onunpin}
        size={28}
        tint="var(--c-accent)"
        testid="floating-feed-unpin"
      />
    </div>
    {#if !folded}
      <div class="divider"></div>
      <div class="body" in:appears>
        <FeedBody {summary} {repository} position="RIGHT" fillHeight />
      </div>
    {/if}
  </div>
{/if}

<style>
  .floating {
    position: fixed;
    z-index: 40;
    display: flex;
    flex-direction: column;
    overflow: hidden;
  }

  .head {
    display: flex;
    flex: none;
    align-items: center;
    gap: 6px;
    padding: 8px 8px 8px 16px;
    cursor: move;
    touch-action: none;
    user-select: none;
  }

  .title {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .turn {
    display: inline-flex;
    transition: transform var(--t-quick) var(--ease-move);
  }

  .turn.folded {
    transform: rotate(180deg);
  }

  .body {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-height: 0;
  }
</style>
