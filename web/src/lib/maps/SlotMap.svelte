<!--
  A slot's *Map* tab (dashboard/PackMap.kt's SlotMap and SlotMapViews): its three views (the browser's choice) as the
  tabs of the map's frame where its game has a tracker pack with maps; else the generated map alone in the same frame
  (a share link: always). While the pack's maps are asked for, nothing else in their place. Where the pack has an item
  grid, it is with the pack's views, not with the generated map (lib/shared's `itemGridWith`): below the map in the
  panel; over the window beside it on the right where there is more room across than down and the layout shown is large
  enough there (`itemsBesideMap`), else below it, shown or hidden by a button after the size buttons. [state]: what
  both of its places (the panel, the window) share; [size] `PANEL`, `WINDOW` or `FULL_SCREEN`.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import {
    generatedLine,
    itemGridMeasures,
    itemGridWith,
    mapViews,
    packView,
    worldMap,
    type PlayerDetailJs,
  } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';
  import GeneratedView from './GeneratedView.svelte';
  import { chooseItems, mapSettings, type SlotMapState } from './maps.svelte.ts';
  import MapViewFrame from './MapViewFrame.svelte';
  import PackItemGrid from './PackItemGrid.svelte';
  import PackView from './PackView.svelte';
  import { inspectColour } from './paint.svelte.ts';
  import SizeButtons from './SizeButtons.svelte';

  let {
    detail,
    state: mapState,
    size,
    onsize,
  }: { detail: PlayerDetailJs; state: SlotMapState; size: string; onsize: (size: string) => void } = $props();

  const G = itemGridMeasures();
  const d = $derived(t().dialogs);
  const found = $derived(mapState.pack?.kind === 'found' ? mapState.pack.map : null);
  const packMaps = $derived(found?.hasMaps ?? false);
  const view = $derived(mapSettings.view);
  const items = $derived(found?.items && itemGridWith(view, packMaps) ? found.items : null);
  const large = $derived(size !== 'PANEL');
  const views = $derived(Array.from(mapViews(t())));
  const world = $derived(worldMap(detail, t()) ?? null);
  const pack = $derived(
    found && packMaps && view !== 'GENERATED'
      ? (packView(
          detail,
          found,
          view,
          mapState.mapLogic,
          mapState.logic?.status ?? null,
          mapState.answered,
          t(),
          inspectColour(),
        ) ?? null)
      : null,
  );

  let areaWidth = $state(0);
  let areaHeight = $state(0);
  const beside = $derived(
    items !== null && items.besideMap(mapSettings.compactItems, areaWidth, areaHeight),
  );
  const columnWidth = $derived(items ? items.columnWidth(mapSettings.compactItems, areaWidth) : 0);
</script>

{#snippet tail()}
  <SizeButtons {size} {onsize} />
  {#if large && items}
    <IconButton
      icon="GRID"
      label={d.itemsToggle}
      size={30}
      tint={mapSettings.items ? 'var(--c-on-brand)' : 'var(--c-muted)'}
      background={mapSettings.items ? 'var(--c-accent)' : undefined}
      testid="map-items"
      onclick={() => chooseItems(!mapSettings.items)}
    />
  {/if}
{/snippet}

{#snippet map()}
  {#if !packMaps && view !== 'GENERATED' && mapState.pack === null}
    <!-- The game's map first: while it is asked for, nothing else in its place -->
    <MapViewFrame views={null} {view} {large} {tail}>
      <p class="quiet">{d.loading}</p>
    </MapViewFrame>
  {:else if pack}
    <PackView {pack} {views} {view} state={mapState} {large} {tail} />
  {:else}
    <GeneratedView {world} views={packMaps ? views : null} line={generatedLine(t())} state={mapState} {large} {tail} />
  {/if}
{/snippet}

<div class="slot-map" class:large data-testid="slot-map" data-size={size}>
  {#if items === null}
    {@render map()}
  {:else if !large}
    <!-- In the panel below the map, across its width -->
    <div class="below panel">
      {@render map()}
      <PackItemGrid {items} state={mapState} most={G.mostPanel} />
    </div>
  {:else if !mapSettings.items}
    {@render map()}
  {:else}
    <div class="area" bind:clientWidth={areaWidth} bind:clientHeight={areaHeight}>
      {#if beside}
        <!-- Beside the map: as wide as the grid needs (within bounds), scrolled down where it is taller -->
        <div class="beside">
          <div class="map-part">{@render map()}</div>
          <div class="column" style:width="{columnWidth}px">
            <div class="room"><PackItemGrid {items} state={mapState} most={G.mostBeside} /></div>
          </div>
        </div>
      {:else}
        <!-- Below the map: across the width, a part of the height at most, scrolled down where it is taller -->
        <div class="below">
          <div class="map-part">{@render map()}</div>
          <div class="column" style:max-height="{areaHeight * G.belowShare}px">
            <div class="room"><PackItemGrid {items} state={mapState} most={G.mostBeside} /></div>
          </div>
        </div>
      {/if}
    </div>
  {/if}
</div>

<style>
  .slot-map {
    display: flex;
    flex-direction: column;
    width: 100%;
    min-width: 0;
  }

  .slot-map.large {
    flex: 1;
    min-height: 0;
  }

  .slot-map.large > :global(*) {
    flex: 1;
    min-height: 0;
  }

  .area {
    display: flex;
    width: 100%;
    height: 100%;
    min-height: 0;
  }

  .beside {
    display: flex;
    gap: 12px;
    width: 100%;
    height: 100%;
  }

  .below {
    display: flex;
    flex-direction: column;
    gap: 12px;
    width: 100%;
    height: 100%;
  }

  .below.panel {
    gap: 16px;
    height: auto;
  }

  .map-part {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
    min-height: 0;
  }

  .column {
    flex: none;
    overflow-y: auto;
  }

  .room {
    padding-right: 10px;
  }

  .quiet {
    padding: 12px;
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
