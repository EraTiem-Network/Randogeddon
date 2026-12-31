<!--
  The Overview's tiles: in rows of as many columns of at least 160 px as fit, the rows as even as can be (3 + 3 rather
  than 5 + 1), a row's tiles as tall as its tallest. Each tile: its icon on its colour's tint, its label, its value
  (what it says as its tip, where it has one), then its line, or its parts as pills one below the other. [fillHeight]:
  the rows share the height it is given (beside *Your connection*).
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import type { IconName } from '#lib/icons/icons.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { gridColumns, statTiles, type SummaryJs } from '#lib/shared.ts';
  import Section from '#lib/ui/Section.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import { builds } from '#lib/ui/motion.ts';
  import PillView from './PillView.svelte';

  let {
    summary,
    now,
    fillHeight = false,
  }: { summary: SummaryJs; now: number; fillHeight?: boolean } = $props();

  let width = $state(0);
  const tiles = $derived(statTiles(summary, t(), now));
  const columns = $derived(width > 0 ? gridColumns(tiles.length, width, 160, 12, true) : 1);
</script>

<Section title={t().dashboard.overview} fill={fillHeight}>
  <div
    class="grid"
    class:fill={fillHeight}
    bind:clientWidth={width}
    style:grid-template-columns="repeat({columns}, minmax(0, 1fr))"
    {@attach builds()}
  >
    {#each tiles as tile, i (i)}
      <div class="card tile">
        <span class="icon" style:--tile={tile.color}>
          <Icon name={tile.icon as IconName} size={16} color={tile.color} />
        </span>
        <div class="texts">
          <span class="label">{tile.label}</span>
          {#if tile.tip}
            <Tip text={tile.tip}><span class="value heading">{tile.value}</span></Tip>
          {:else}
            <span class="value heading">{tile.value}</span>
          {/if}
          {#if tile.pills.length === 0}
            <span class="sub">{tile.sub}</span>
          {:else}
            <div class="pills">
              {#each tile.pills as pill, j (j)}
                <PillView {pill} />
              {/each}
            </div>
          {/if}
        </div>
      </div>
    {/each}
  </div>
</Section>

<style>
  .grid {
    display: grid;
    gap: 12px;
  }

  .grid.fill {
    flex: 1;
    grid-auto-rows: 1fr;
  }

  .tile {
    display: flex;
    gap: 12px;
    min-width: 0;
    padding: 14px;
  }

  .icon {
    display: inline-flex;
    flex: none;
    align-items: center;
    justify-content: center;
    width: 36px;
    height: 36px;
    border-radius: var(--r-10);
    background-color: color-mix(in srgb, var(--tile) 15%, transparent);
  }

  .texts {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    min-width: 0;
  }

  .label {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 500;
    line-height: 1.4;
  }

  .value {
    display: block;
    max-width: 100%;
    overflow: hidden;
    font-size: calc(22px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .sub {
    display: -webkit-box;
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
  }

  .pills {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 4px;
    padding-top: 3px;
  }
</style>
