<!--
  The way to every item of the playthrough (dashboard/SpoilerViews.kt's SpoilerPathsView): a row a location, folded;
  unfolded, the regions passed from the start to it, in order. Narrowed to a slot and searched (location, slot,
  region), a range at a time from the tracker (windowed); which ones are unfolded is forgotten with the list.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import Icon from '#lib/icons/Icon.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { decodeSpoilerPaths, spoilerSlotFilters, type SpoilerPathJs } from '#lib/shared.ts';
  import FoldRow from '#lib/ui/FoldRow.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import Section from '#lib/ui/Section.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import SearchAndFilter from './SearchAndFilter.svelte';
  import SlotTag from './SlotTag.svelte';
  import { limits, SpoilerListing } from './spoiler.svelte.ts';

  let { app, id, slots, narrow }: { app: Requester; id: string; slots: string[]; narrow: boolean } = $props();

  const listing = untrack(
    () =>
      new SpoilerListing<SpoilerPathJs>(app, id, 'paths', limits.paths, (json) => {
        const answer = decodeSpoilerPaths(json);
        return answer ? { total: answer.total, from: answer.from, rows: Array.from(answer.rows) } : null;
      }),
  );
  $effect(() => () => listing.stop());

  const s = $derived(t().spoiler);
  const filters = $derived(Array.from(spoilerSlotFilters(t(), slots)));
  const total = $derived(listing.rows.total);
  // Folded at first, and again for another slot or search
  let open = $state<Set<number>>(new Set());
  $effect(() => {
    void listing.rows;
    untrack(() => (open = new Set()));
  });

  function toggle(i: number) {
    const next = new Set(open);
    if (next.has(i)) next.delete(i);
    else next.add(i);
    open = next;
  }
</script>

{#snippet search(wide: boolean)}
  <SearchAndFilter
    query={listing.query}
    onquery={(text) => listing.search(text)}
    placeholder={s.searchPaths}
    chosen={listing.slot}
    {filters}
    onslot={(slot) => listing.pick(slot)}
    {wide}
    testid="paths-search"
  />
{/snippet}

{#snippet actions()}{@render search(false)}{/snippet}

<Section title={s.paths} subtitle={s.pathsSubtitle} actions={narrow ? undefined : actions}>
  {#if narrow}<div class="narrow-search">{@render search(true)}</div>{/if}
  {#if listing.problem}<p class="problem">{listing.problem}</p>{/if}
  <div class="card list" data-testid="paths">
    {#if total === null && !listing.problem}<p class="note">{t().dialogs.loading}</p>{/if}
    {#if total === 0}<p class="note">{t().common.nothingFound}</p>{/if}
    <!-- Another slot or search: another list, from its top -->
    {#key listing.rows}
      <WindowedColumn rows={listing.rows} maxHeight={600} label={s.paths}>
        {#snippet row(path, i)}
          {#if i > 0}<div class="divider"></div>{/if}
          <FoldRow open={open.has(i)} ontoggle={() => toggle(i)} {narrow} testid="path">
            <SlotTag name={path.slot} hue={path.hue} />
            <span class="title">{path.location}</span>
            <Pill text={s.regions(path.regions.length)} color="var(--c-muted)" />
          </FoldRow>
          {#if open.has(i)}
            <div class="regions" class:narrow data-testid="path-regions">
              {#each path.regions as region, j (j)}
                {#if j > 0}<span class="chevron"><Icon name="CHEVRON" size={11} color="var(--c-muted)" /></span>{/if}
                <span class="region" class:last={j === path.regions.length - 1}>{region}</span>
              {/each}
            </div>
          {/if}
        {/snippet}
      </WindowedColumn>
    {/key}
  </div>
</Section>

<style>
  /* As the old SearchAndFilter in the section's column: the search, the slot's dropdown below it at its own width */
  .narrow-search {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 10px;
  }

  .list {
    display: flex;
    flex-direction: column;
  }

  .title {
    flex: 1;
    min-width: 0;
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-align: left;
  }

  .regions {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px;
    padding: 0 16px 12px 38px;
  }

  .regions.narrow {
    padding-left: 12px;
  }

  .chevron {
    display: inline-flex;
    transform: rotate(-90deg);
  }

  .region {
    padding: 3px 8px;
    border-radius: var(--r-8);
    background-color: var(--c-panel-alt);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .region.last {
    font-weight: 600;
  }

  .note {
    padding: 16px;
    color: var(--c-muted);
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
  }
</style>
