<!--
  One of a map's legend's states (dashboard/MapViewFrame.kt's LegendItem): its mark (a dot in its colour, or a lock for
  the generated map's regions not reached now), its name muted and how many of the map's checks are in it.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import type { LegendItemJs } from '#lib/shared.ts';
  import Dot from '#lib/ui/Dot.svelte';

  let { item }: { item: LegendItemJs } = $props();
</script>

<span class="item" data-testid="legend-item">
  {#if item.lock}
    <Icon name="LOCK" size={11} color="var(--c-muted)" />
  {:else}
    <Dot color={item.paint.css} size={9} />
  {/if}
  <span class="text"><span class="name">{item.name}</span> <span class="count">{item.countText}</span></span>
</span>

<style>
  .item {
    display: inline-flex;
    align-items: center;
    gap: 5px;
  }

  .text {
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .name {
    color: var(--c-muted);
  }

  .count {
    font-weight: 600;
  }
</style>
