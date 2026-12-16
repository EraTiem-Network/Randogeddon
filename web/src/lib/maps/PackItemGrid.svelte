<!--
  The pack's item grid (dashboard/PackItemGrid.kt's PackItemGrid): a head line (the switch between its two layouts
  where it has both; a line where the items aren't PopTracker's now: as it last saw them, or why nothing is known),
  then the layout on its dark surface, centred, as large as fits its width up to [most] px a pack pixel. Each item drawn
  as PopTracker says it looks now; its sheets loaded once a path (with the maps' images), the cells empty meanwhile.
  The note of the cell under the pointer beside it, kept in the window.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { itemFitScale, itemGridMeasures, itemsLine, notePlace, type PackItemsJs } from '#lib/shared.ts';
  import Segments from '#lib/ui/Segments.svelte';
  import { loadImage } from './images.ts';
  import ItemNode from './ItemNode.svelte';
  import { SURFACE, type ItemContext, type ItemHover } from './items.ts';
  import { chooseItemsLayout, mapSettings, type SlotMapState } from './maps.svelte.ts';

  let { items, state: mapState, most }: { items: PackItemsJs; state: SlotMapState; most: number } = $props();

  const G = itemGridMeasures();
  const d = $derived(t().dialogs);
  const root = $derived(items.root(mapSettings.compactItems) ?? null);
  const both = $derived(items.hasCompact && items.hasAll);

  // The sheets, loaded once a path
  let sheets = $state.raw<Record<number, HTMLImageElement>>({});
  $effect(() => {
    let current = true;
    Array.from(items.sheets).forEach((path, i) => {
      void loadImage(path).then((image) => {
        if (current && image) sheets = { ...sheets, [i]: image };
      });
    });
    return () => {
      current = false;
    };
  });

  // The line's time: again every half a minute
  let now = $state(Date.now());
  $effect(() => {
    const timer = setInterval(() => (now = Date.now()), 30_000);
    return () => clearInterval(timer);
  });
  const line = $derived(
    itemsLine(
      t(),
      mapState.itemsLive,
      mapState.items !== null,
      mapState.itemsAt,
      mapState.answered,
      mapState.logic?.status ?? null,
      Math.max(now, mapState.itemsAt ?? 0),
    ) ?? null,
  );

  let width = $state(0);
  const scale = $derived(root ? itemFitScale(root.width, Math.max(0, width - 2 * G.surfacePad), most) : 1);

  let hovered = $state<ItemHover | null>(null);
  let noteWidth = $state(0);
  let noteHeight = $state(0);
  const ctx: ItemContext = $derived({
    items,
    states: mapState.items,
    sheets,
    state: mapState,
    hover: (at, source) => {
      if (at) hovered = at;
      else if (hovered?.source === source) hovered = null;
    },
  });
  const note = $derived(hovered ? items.note(hovered.item, mapState.items, t()) : null);
  const noteAt = $derived(
    hovered
      ? notePlace(hovered.x, hovered.y, noteWidth, noteHeight, window.innerWidth, window.innerHeight, 0)
      : null,
  );
  const layoutOptions = $derived([
    { value: true, label: d.itemsCompact },
    { value: false, label: d.itemsAll },
  ]);
</script>

{#if root}
  <div class="grid" data-testid="item-grid">
    {#if both || line}
      <div class="head">
        {#if both}
          <Segments
            options={layoutOptions}
            selected={mapSettings.compactItems}
            onselect={chooseItemsLayout}
            label={d.itemsToggle}
          />
        {/if}
        {#if line}<span class="line" data-testid="items-line">{line}</span>{/if}
      </div>
    {/if}
    <div class="room" bind:clientWidth={width}>
      <div class="surface" style:background-color={SURFACE} style:padding="{G.surfacePad}px">
        <ItemNode node={root} path={mapSettings.compactItems ? 'compact' : 'all'} {scale} {ctx} />
      </div>
    </div>
  </div>
  {#if note && noteAt}
    <div
      class="note"
      style:left="{noteAt.x}px"
      style:top="{noteAt.y}px"
      bind:offsetWidth={noteWidth}
      bind:offsetHeight={noteHeight}
      data-testid="item-note"
    >
      <span class="name">{note.name}</span>
      {#if note.count}<span class="count">{note.count}</span>{/if}
    </div>
  {/if}
{/if}

<style>
  .grid {
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 8px;
    width: 100%;
  }

  .head {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: center;
    gap: 6px 10px;
    width: 100%;
  }

  .line {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .room {
    display: flex;
    justify-content: center;
    width: 100%;
  }

  .surface {
    border-radius: var(--r-12);
  }

  .note {
    position: fixed;
    z-index: var(--z-popup);
    display: flex;
    flex-direction: column;
    width: max-content;
    max-width: 280px;
    padding: 6px 10px;
    border: 1px solid var(--c-border);
    border-radius: var(--r-8);
    background-color: var(--c-panel);
    pointer-events: none;
  }

  .name {
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .count {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
