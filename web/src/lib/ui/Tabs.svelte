<!--
  A switch between pages as a row of PageButtons, the one shown filled: the filling slides to the next one shown
  (Marker.svelte). Tab reaches the one shown; the arrow keys, Home and End go through the others (and show them), as
  tabs do. [id] ties them to their TabPanel.svelte, which comes in from the side the switch went to; [large]: a page's
  main switch, above others; an option's [count]: how many things wait there (none for 0).
-->
<script lang="ts" generics="T">
  import { untrack } from 'svelte';
  import Marker from './Marker.svelte';
  import PageButton from './PageButton.svelte';
  import { tabId, tabMoves, tabPanelId } from './tabs.ts';

  let {
    options,
    selected,
    onselect,
    label,
    attention,
    id,
    large = false,
  }: {
    options: { value: T; label: string; count?: number }[];
    selected: T;
    onselect: (value: T) => void;
    /** What the tabs switch, for assistive tools. */
    label: string;
    /** The one tab that wants to be pressed now, if any. */
    attention?: T;
    id?: string;
    large?: boolean;
  } = $props();

  let row: HTMLElement | undefined = $state();
  let marked = $state(false);

  const shown = $derived(options.findIndex((option) => option.value === selected));

  // Which way the switch went: its panel comes in from there (before the panels are drawn)
  let before = untrack(() => shown);
  $effect.pre(() => {
    const now = shown;
    if (id && now !== before) tabMoves.set(id, Math.sign(now - before));
    before = now;
  });
  $effect(() => {
    const tabs = id;
    return () => {
      if (tabs) tabMoves.delete(tabs);
    };
  });

  function key(event: KeyboardEvent, at: number) {
    const last = options.length - 1;
    const to =
      event.key === 'ArrowRight' ? (at + 1) % options.length
      : event.key === 'ArrowLeft' ? (at + last) % options.length
      : event.key === 'Home' ? 0
      : event.key === 'End' ? last
      : -1;
    const option = options[to];
    if (!option) return;
    event.preventDefault();
    onselect(option.value);
    row?.querySelectorAll<HTMLElement>('[role="tab"]')[to]?.focus();
  }
</script>

<div class="tabs" class:marked role="tablist" aria-label={label} bind:this={row}>
  <Marker {row} at={shown} count={options.length} radius={large ? 'var(--r-12)' : undefined} bind:placed={marked} />
  {#each options as option, at (at)}
    <PageButton
      active={option.value === selected}
      {large}
      id={id && tabId(id, option.value)}
      controls={id && option.value === selected ? tabPanelId(id, option.value) : undefined}
      attention={attention !== undefined && option.value === attention}
      tabindex={option.value === selected ? 0 : -1}
      onclick={() => onselect(option.value)}
      onkeydown={(event) => key(event, at)}
    >
      {option.label}
      {#if option.count}<span class="count">{option.count}</span>{/if}
    </PageButton>
  {/each}
</div>

<style>
  .tabs {
    position: relative;
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  /* The marker behind it is its filling */
  .tabs.marked :global(.page-button.active) {
    background-color: transparent;
  }

  /* In the button's own colours, so it stands out on a tab shown and on one that isn't */
  .count {
    min-width: 18px;
    margin: -1px 0 -1px 6px;
    padding: 1px 5px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, currentcolor 20%, transparent);
    font-size: calc(11.5px * var(--font-text-scale));
    font-weight: 700;
    text-align: center;
  }
</style>
