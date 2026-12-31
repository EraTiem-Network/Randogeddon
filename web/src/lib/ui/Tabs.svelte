<!--
  A switch between pages as a row of PageButtons, the one shown filled. Tab reaches the one shown; the arrow keys,
  Home and End go through the others (and show them), as tabs do. [id] ties them to their TabPanel.svelte; [large]: a
  page's main switch, above others; an option's [count]: how many things wait there (none for 0).
-->
<script lang="ts" generics="T">
  import PageButton from './PageButton.svelte';
  import { tabId, tabPanelId } from './tabs.ts';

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

<div class="tabs" role="tablist" aria-label={label} bind:this={row}>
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
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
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
