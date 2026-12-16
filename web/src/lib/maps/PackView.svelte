<!--
  The game's maps from its tracker pack in the map's frame, coloured as the view says (dashboard/PackMap.kt's
  PackView): in the top strip the pack's maps to pick from where it has several (each with how many of its checks are
  available now by the view's logic; chips, or a dropdown where they don't fit), the Follow toggle once the pack's
  logic was seen, and the filter; the map's image with a square for each place; in the foot what the colours mean with
  this map's counts; under it the line on the view, then the slot's checks on none of the maps. The first map shown is
  fixed once; following the pack, a map it moves on to is shown; with auto-fit another map shown starts fitted.
-->
<script lang="ts">
  import { untrack, type Snippet } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { followMap, type PackViewJs, type ViewTabJs } from '#lib/shared.ts';
  import Check from '#lib/ui/Check.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import { cachedImage, loadImage } from './images.ts';
  import { chooseFollow, mapSettings, type SlotMapState } from './maps.svelte.ts';
  import FilterChoice from './FilterChoice.svelte';
  import LegendItem from './LegendItem.svelte';
  import MapFrame from './MapFrame.svelte';
  import MapViewFrame from './MapViewFrame.svelte';
  import PackPicture from './PackPicture.svelte';
  import PlaceText from './PlaceText.svelte';
  import StripRow from './StripRow.svelte';
  import UnplacedChecks from './UnplacedChecks.svelte';

  let {
    pack,
    views,
    view,
    state: mapState,
    large,
    tail,
  }: {
    pack: PackViewJs;
    views: ViewTabJs[];
    view: string;
    state: SlotMapState;
    large: boolean;
    tail: Snippet;
  } = $props();

  const d = $derived(t().dialogs);
  const names = $derived(Array.from(pack.names));
  const index = $derived(Math.min(Math.max(mapState.chosen ?? pack.first, 0), names.length - 1));
  const map = $derived(pack.map(index));

  // The first shown is fixed once: a map doesn't change under the viewer when its last available check is done
  $effect(() => {
    if (mapState.chosen === null) mapState.chosen = pack.first;
  });

  // Following the pack: a map it moves on to is shown (with that map's own zoom); one picked by hand stays until then
  $effect(() => {
    const next = followMap(mapState.followed, mapState.logic?.map ?? null, mapSettings.follow, names[index] ?? null);
    mapState.followed = next.followed ?? null;
    if (next.show != null && next.show !== names[index]) {
      const at = names.indexOf(next.show);
      if (at >= 0) mapState.chosen = at;
    }
  });

  // Auto-fit: another map shown starts fitted (one zoomed by hand before goes back to its fit too)
  let fittedFor = -1;
  $effect(() => {
    const shown = index;
    if (shown === fittedFor) return;
    fittedFor = shown;
    untrack(() => {
      if (mapSettings.autoFit) mapState.keepOnlyView(shown);
    });
  });

  // The map's image: on its way, decoded, or not to be had (none, or it didn't load or decode)
  let image = $state.raw<HTMLImageElement | null>(null);
  let imageState = $state<'loading' | 'shown' | 'missing'>('loading');
  $effect(() => {
    const path = map.image;
    if (path == null) {
      image = null;
      imageState = 'missing';
      return;
    }
    const cached = cachedImage(path);
    if (cached) {
      image = cached;
      imageState = 'shown';
      return;
    }
    image = null;
    imageState = 'loading';
    let current = true;
    void loadImage(path).then((loaded) => {
      if (!current) return;
      image = loaded;
      imageState = loaded ? 'shown' : 'missing';
    });
    return () => {
      current = false;
    };
  });

  const width = $derived(map.width ?? image?.naturalWidth ?? null);
  const height = $derived(map.height ?? image?.naturalHeight ?? null);
  const listed = $derived(
    imageState === 'missing' || width === null || height === null ? map.listed(mapState.filter) : [],
  );
</script>

{#snippet follow()}
  <Tip text={d.mapFollowTip}>
    <Check label={d.mapFollow} checked={mapSettings.follow} onchange={chooseFollow} />
  </Tip>
{/snippet}

{#snippet filter()}
  <FilterChoice filter={mapState.filter} onchange={(f) => (mapState.filter = f)} />
{/snippet}

{#snippet strip()}
  <StripRow
    labels={Array.from(pack.labels)}
    {index}
    onpick={(i) => (mapState.chosen = i)}
    after={mapState.logicSeen ? follow : undefined}
    {filter}
  />
{/snippet}

{#snippet foot()}
  <div class="legend" data-testid="map-legend">
    {#each map.legend as item, i (i)}<LegendItem {item} />{/each}
  </div>
{/snippet}

{#snippet below()}
  <UnplacedChecks view={pack} state={mapState} {large} />
{/snippet}

<MapViewFrame {views} {view} {large} {tail} {strip} {foot} line={pack.line} {below}>
  {#if imageState === 'missing' || width === null || height === null}
    {#if imageState === 'loading'}
      <p class="quiet">{d.loading}</p>
    {:else}
      <!-- No image: what it would show, as a list -->
      <div class="missing" class:large data-testid="map-places">
        <p class="quiet-line">{d.mapImageMissing}</p>
        <WindowedColumn items={listed} maxHeight={large ? null : 420}>
          {#snippet row(place)}<div class="place-row"><PlaceText note={map.note(place, false)} /></div>{/snippet}
        </WindowedColumn>
      </div>
    {/if}
  {:else}
    <MapFrame state={mapState} {index} imageWidth={width} imageHeight={height} {large}>
      {#snippet over()}
        {#if imageState === 'loading'}<p class="quiet over">{d.loading}</p>{/if}
      {/snippet}
      {#snippet picture(scale)}
        <PackPicture {map} {image} {width} {height} {scale} filter={mapState.filter} />
      {/snippet}
    </MapFrame>
  {/if}
</MapViewFrame>

<style>
  .legend {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 4px 14px;
  }

  .quiet {
    padding: 12px;
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .over {
    position: absolute;
    top: 0;
    left: 0;
  }

  .missing {
    display: flex;
    flex-direction: column;
    padding: 12px;
  }

  .missing.large {
    height: 100%;
    overflow-y: auto;
  }

  .quiet-line {
    padding-bottom: 6px;
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .place-row {
    display: flex;
    flex-direction: column;
    gap: 2px;
    padding: 6px 0;
  }
</style>
