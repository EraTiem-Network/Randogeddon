<!--
  The *Generated* view of a slot's Map tab in the map's frame (dashboard/WorldMap.kt's GeneratedView): the slot's
  generated map ([world]; `null`: none known, the frame says so) with the button for all the connections besides the
  tree and the filter in the frame's top strip and what its colours mean in its foot; [views] the views' tabs on the
  frame (`null`: none, the slot's game has no pack's map, as on a share link); [line] under it; [tail] the size
  buttons. The pinned panels are the slot's [state]'s, the panel's and the window's.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import type { ViewTabJs, WorldMapJs } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';
  import { chooseLinks, mapSettings, type SlotMapState } from './maps.svelte.ts';
  import FilterChoice from './FilterChoice.svelte';
  import LegendItem from './LegendItem.svelte';
  import MapViewFrame from './MapViewFrame.svelte';
  import StripRow from './StripRow.svelte';
  import WorldMap from './WorldMap.svelte';

  let {
    world,
    views,
    line,
    state,
    large,
    tail,
  }: {
    world: WorldMapJs | null;
    views: ViewTabJs[] | null;
    line: string;
    state: SlotMapState;
    large: boolean;
    tail: Snippet;
  } = $props();

  const d = $derived(t().dialogs);
</script>

{#snippet connections()}
  <IconButton
    icon="LINK"
    label={d.mapConnectionsToggle}
    size={28}
    tint={mapSettings.links ? 'var(--c-on-brand)' : 'var(--c-muted)'}
    background={mapSettings.links ? 'var(--c-accent)' : undefined}
    testid="map-links"
    onclick={() => chooseLinks(!mapSettings.links)}
  />
{/snippet}

{#snippet filter()}
  <FilterChoice filter={state.filter} onchange={(f) => (state.filter = f)} />
{/snippet}

{#snippet strip()}
  <StripRow labels={[]} index={0} onpick={() => {}} after={connections} {filter} />
{/snippet}

{#snippet foot()}
  <div class="legend" data-testid="map-legend">
    {#each world!.legend as item, i (i)}<LegendItem {item} />{/each}
  </div>
{/snippet}

<MapViewFrame
  {views}
  view="GENERATED"
  {large}
  {tail}
  strip={world ? strip : undefined}
  foot={world ? foot : undefined}
  {line}
>
  {#if world}
    <WorldMap {world} filter={state.filter} {large} {state} all={mapSettings.links} />
  {:else}
    <p class="none">{d.mapNone}</p>
  {/if}
</MapViewFrame>

<style>
  .legend {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 4px 14px;
  }

  .none {
    padding: 12px;
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
