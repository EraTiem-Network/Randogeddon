<!--
  Where every item of the seed lies (dashboard/SpoilerViews.kt's SpoilerPlacementsView): a row a location as the
  playthrough has them (whose item, the item, the slot and location it lies at; checked ones marked), narrowed to a
  slot (its items, and what lies in its world) and searched, a range at a time from the tracker (windowed).
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { decodeSpoilerPlacements, spoilerSlotFilters, type SpoilerStepJs } from '#lib/shared.ts';
  import Section from '#lib/ui/Section.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import SearchAndFilter from './SearchAndFilter.svelte';
  import { limits, SpoilerListing } from './spoiler.svelte.ts';
  import StepHeader from './StepHeader.svelte';
  import StepRow from './StepRow.svelte';

  let { app, id, slots, narrow }: { app: Requester; id: string; slots: string[]; narrow: boolean } = $props();

  const listing = untrack(
    () =>
      new SpoilerListing<SpoilerStepJs>(app, id, 'placements', limits.placements, (json) => {
        const answer = decodeSpoilerPlacements(json);
        return answer ? { total: answer.total, from: answer.from, rows: Array.from(answer.rows) } : null;
      }),
  );
  $effect(() => () => listing.stop());

  const s = $derived(t().spoiler);
  const filters = $derived(Array.from(spoilerSlotFilters(t(), slots)));
  const total = $derived(listing.rows.total);
</script>

{#snippet search(wide: boolean)}
  <SearchAndFilter
    query={listing.query}
    onquery={(text) => listing.search(text)}
    placeholder={s.searchSteps}
    chosen={listing.slot}
    {filters}
    onslot={(slot) => listing.pick(slot)}
    {wide}
    testid="placements-search"
  />
{/snippet}

{#snippet actions()}{@render search(false)}{/snippet}

<Section title={s.placements} subtitle={s.placementsSubtitle} actions={narrow ? undefined : actions}>
  {#if narrow}<div class="narrow-search">{@render search(true)}</div>{/if}
  {#if listing.problem}<p class="problem">{listing.problem}</p>{/if}
  <div class="card list" data-testid="placements">
    {#if total === null && !listing.problem}<p class="note">{t().dialogs.loading}</p>{/if}
    {#if total === 0}<p class="note">{t().common.nothingFound}</p>{/if}
    <div class="rows" class:shown={total !== null && total > 0} class:narrow>
      {#if !narrow && total !== null && total > 0}<StepHeader />{/if}
      <!-- Another slot or search: another list, from its top -->
      {#key listing.rows}
        <WindowedColumn rows={listing.rows} maxHeight={600} label={s.placements}>
          {#snippet row(step, j)}<StepRow {step} odd={j % 2 === 1} {narrow} />{/snippet}
        </WindowedColumn>
      {/key}
    </div>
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

  .rows.shown {
    padding: 10px 16px;
  }

  .rows.shown.narrow {
    padding: 10px 8px;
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
