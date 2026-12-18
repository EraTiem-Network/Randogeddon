<!--
  A switch between pages as a row of PageButtons, the one shown filled. Tab reaches the one shown; the arrow keys,
  Home and End go through the others (and show them), as tabs do.
-->
<script lang="ts" generics="T">
  import PageButton from './PageButton.svelte';

  let {
    options,
    selected,
    onselect,
    label,
    attention,
  }: {
    options: { value: T; label: string }[];
    selected: T;
    onselect: (value: T) => void;
    /** What the tabs switch, for assistive tools. */
    label: string;
    /** The one tab that wants to be pressed now, if any. */
    attention?: T;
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
      attention={attention !== undefined && option.value === attention}
      tabindex={option.value === selected ? 0 : -1}
      onclick={() => onselect(option.value)}
      onkeydown={(event) => key(event, at)}
    >
      {option.label}
    </PageButton>
  {/each}
</div>

<style>
  .tabs {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }
</style>
