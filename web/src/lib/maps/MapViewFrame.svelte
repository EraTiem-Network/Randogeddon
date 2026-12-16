<!--
  The frame of a slot's Map tab (dashboard/MapViewFrame.kt), the same for its three views and both its sizes (the
  panel, over the window): the views as tabs joined to it ([views]; `null`: none, the slot's game has no pack's map)
  with [tail] at the row's end (the size buttons, the item grid's), a strip at its top ([strip]) for what belongs to
  the view shown, the map ([children]: in the panel as tall as it makes itself, [large] over the window all the room
  left), a strip at its foot ([foot]) with what the colours mean, then [line] (one line's room always, so nothing moves
  as it changes) and [below]. The tabs are laid out at their own width first: where they don't fit beside [tail], with
  less room at their sides (never wrapped).
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { viewTabsNarrow, type ViewTabJs } from '#lib/shared.ts';
  import Tip from '#lib/ui/Tip.svelte';
  import { chooseView } from './maps.svelte.ts';

  let {
    views,
    view,
    large,
    tail,
    strip,
    foot,
    line = null,
    below,
    children,
  }: {
    views: ViewTabJs[] | null;
    view: string;
    large: boolean;
    tail: Snippet;
    strip?: Snippet;
    foot?: Snippet;
    line?: string | null;
    below?: Snippet;
    children: Snippet;
  } = $props();

  /** A tab's room at its sides: at their own width, and less where the three don't fit. */
  const TAB_PADDING = 14;
  const TAB_PADDING_NARROW = 8;

  let rowWidth = $state(0);
  let tabsWidth = $state(0);
  let tailWidth = $state(0);
  let narrow = $state(false);
  // The tabs' width at their own room: measured narrow, it is that much wider
  const ownWidth = $derived(
    narrow ? tabsWidth + 2 * (TAB_PADDING - TAB_PADDING_NARROW) * (views?.length ?? 0) : tabsWidth,
  );
  $effect(() => {
    if (rowWidth > 0 && tabsWidth > 0) narrow = viewTabsNarrow(ownWidth, tailWidth, rowWidth);
  });
</script>

<div class="frame-column" class:large data-testid="map-frame">
  <div class="tabs-row" bind:clientWidth={rowWidth}>
    {#if views}
      <div class="tabs" role="tablist" aria-label={t().dialogs.tab('map')} bind:offsetWidth={tabsWidth}>
        {#each views as tab (tab.value)}
          {@const active = tab.value === view}
          <Tip text={tab.tip}>
            <button
              type="button"
              role="tab"
              aria-selected={active}
              class="tab fades"
              class:active
              class:hand={!active}
              style:padding-inline="{narrow ? TAB_PADDING_NARROW : TAB_PADDING}px"
              data-testid="map-view-{tab.value}"
              onclick={() => {
                if (!active) chooseView(tab.value);
              }}
            >
              {tab.label}
            </button>
          </Tip>
        {/each}
      </div>
    {/if}
    <div class="tail" bind:offsetWidth={tailWidth}>{@render tail()}</div>
  </div>
  <div class="frame" class:tabbed={views !== null}>
    {#if strip}
      <div class="strip ground">{@render strip()}</div>
      <div class="divider"></div>
    {/if}
    <div class="area">{@render children()}</div>
    {#if foot}
      <div class="divider"></div>
      <div class="foot ground">{@render foot()}</div>
    {/if}
  </div>
  <p class="line" data-testid="map-line">{line ?? ' '}</p>
  {#if below}<div class="below">{@render below()}</div>{/if}
</div>

<style>
  .frame-column {
    display: flex;
    flex-direction: column;
    width: 100%;
    min-width: 0;
  }

  .frame-column.large {
    height: 100%;
    min-height: 0;
  }

  .tabs-row {
    display: flex;
    align-items: flex-end;
    justify-content: space-between;
    gap: 8px;
    min-width: 0;
  }

  .tabs {
    display: flex;
    flex: none;
    gap: 2px;
  }

  /* A view's tab on the frame below it: the one shown in the frame's ground with the accent's line on top, so it runs
     into the frame; the others faint, their text muted */
  .tab {
    height: 34px;
    border-radius: var(--r-10) var(--r-10) 0 0;
    background-color: color-mix(in srgb, var(--c-panel-alt) 45%, transparent);
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 500;
    line-height: 1.4;
    white-space: nowrap;
  }

  .tab:hover:not(.active) {
    background-color: color-mix(in srgb, var(--c-accent) 12%, transparent);
  }

  .tab.active {
    background-color: color-mix(in srgb, var(--c-text) 4%, var(--c-panel-alt));
    box-shadow: inset 0 2px 0 var(--c-accent);
    color: var(--c-text);
    font-weight: 600;
  }

  .tail {
    display: flex;
    flex: none;
    align-self: center;
    align-items: center;
    gap: 2px;
    margin-left: auto;
  }

  .frame {
    display: flex;
    flex-direction: column;
    margin-top: 6px;
    border-radius: var(--r-12);
    background-color: var(--c-panel-alt);
    overflow: hidden;
  }

  .frame.tabbed {
    margin-top: 0;
    border-top-left-radius: 0;
  }

  .large .frame {
    flex: 1;
    min-height: 0;
  }

  /* The strips' ground: a shade off the frame's (the chosen tab's too) */
  .ground {
    background-color: color-mix(in srgb, var(--c-text) 4%, var(--c-panel-alt));
  }

  .strip {
    padding: 6px 10px;
  }

  .foot {
    padding: 7px 10px;
  }

  .area {
    position: relative;
    min-width: 0;
  }

  .large .area {
    flex: 1;
    min-height: 0;
  }

  .line {
    overflow: hidden;
    padding: 6px 0 0 2px;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: pre;
  }

  .below {
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding-top: 4px;
  }
</style>
