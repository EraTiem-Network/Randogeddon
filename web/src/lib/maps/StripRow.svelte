<!--
  The frame's top strip (dashboard/MapViewFrame.kt's StripRow): the pack's maps to pick from ([labels], [index] the one
  shown; none where there are fewer than two) as chips in a row where they all fit beside [after], else one dropdown;
  then [after] (Follow, the connections' button; none: absent); [filter] at the strip's end, or on a second line where
  one line is too narrow for all of it (lib/shared's `stripFit`). The chips are measured apart, never shown, so no frame
  shows the chips and then the dropdown.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { stripFit } from '#lib/shared.ts';
  import Select from '#lib/ui/Select.svelte';

  let {
    labels,
    index,
    onpick,
    after,
    filter,
  }: {
    labels: string[];
    index: number;
    onpick: (index: number) => void;
    after?: Snippet;
    filter: Snippet;
  } = $props();

  /** Between the strip's parts, and between its chips. */
  const PART_GAP = 8;

  let most = $state(0);
  let chipsWidth = $state(0);
  let afterWidth = $state(0);
  let filterWidth = $state(0);

  const chips = $derived(labels.length >= 2);
  const fit = $derived(
    most > 0
      ? stripFit(most, chips ? chipsWidth : 0, after ? afterWidth + PART_GAP : 0, filterWidth)
      : null,
  );
  const useChips = $derived(fit?.chips ?? true);
  const oneLine = $derived(fit?.oneLine ?? true);
  const options = $derived(labels.map((label, i) => ({ value: i, label })));
</script>

{#snippet chipRow(measure: boolean)}
  <div class="chips" class:measure role={measure ? undefined : 'tablist'} aria-hidden={measure ? 'true' : undefined}>
    {#each labels as label, i (i)}
      {@const active = i === index}
      <button
        type="button"
        role={measure ? undefined : 'tab'}
        aria-selected={measure ? undefined : active}
        tabindex={measure ? -1 : 0}
        class="chip fades"
        class:active
        class:hand={!active}
        data-testid={measure ? undefined : `map-chip-${i}`}
        onclick={() => {
          if (!active) onpick(i);
        }}
      >
        {label}
      </button>
    {/each}
  </div>
{/snippet}

<div class="strip" bind:clientWidth={most}>
  {#if chips}
    <div class="measurer" bind:offsetWidth={chipsWidth}>{@render chipRow(true)}</div>
  {/if}
  <div class="first" class:wrap={!oneLine}>
    {#if chips && useChips}
      {@render chipRow(false)}
    {:else if chips}
      <div class="dropdown" style:max-width="{fit?.dropdownWidth ?? 0}px" data-testid="map-dropdown">
        <Select
          {options}
          selected={index}
          onselect={onpick}
          label={t().dialogs.tab('map')}
          minHeight={28}
          maxLabel={fit?.dropdownLabel ?? 160}
        />
      </div>
    {/if}
    {#if after}<span class="part" bind:offsetWidth={afterWidth}>{@render after()}</span>{/if}
    {#if oneLine}<span class="end" bind:offsetWidth={filterWidth}>{@render filter()}</span>{/if}
  </div>
  {#if !oneLine}
    <div class="second"><span class="end" bind:offsetWidth={filterWidth}>{@render filter()}</span></div>
  {/if}
</div>

<style>
  .strip {
    position: relative;
    display: flex;
    flex-direction: column;
    gap: 6px;
    min-width: 0;
  }

  .measurer {
    position: absolute;
    top: 0;
    left: 0;
    visibility: hidden;
    pointer-events: none;
  }

  .first {
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
  }

  .second {
    display: flex;
    justify-content: flex-end;
  }

  .chips {
    display: flex;
    flex: none;
    gap: 4px;
  }

  .chips.measure {
    width: max-content;
  }

  /* One of the pack's maps: the one shown filled in the accent */
  .chip {
    height: 28px;
    padding: 0 10px;
    border-radius: var(--r-8);
    background-color: var(--c-panel-alt);
    box-shadow: inset 0 0 0 1px var(--c-border);
    color: var(--c-text);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .chip.active {
    background-color: var(--c-accent);
    box-shadow: inset 0 0 0 1px var(--c-accent);
    color: var(--c-on-brand);
    font-weight: 600;
  }

  .dropdown {
    min-width: 0;
  }

  .part {
    display: inline-flex;
    flex: none;
    align-items: center;
  }

  .end {
    display: inline-flex;
    flex: none;
    margin-left: auto;
  }
</style>
