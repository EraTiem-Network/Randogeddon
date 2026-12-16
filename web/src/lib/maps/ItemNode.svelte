<!--
  A node of a pack's item layout at [scale] (px a pack pixel), its margin included, and below it its children where
  shared places them (`packChildrenOf`; dashboard/PackItemGrid.kt's ItemNode): a grid's or an item's cells, a text, a
  group's header, a tabs node's strip (the only thing on the grid to click; its tab chosen kept by its [path]).
-->
<script lang="ts">
  import type { ItemNodeJs } from '#lib/shared.ts';
  import ItemCells from './ItemCells.svelte';
  import ItemNode from './ItemNode.svelte';
  import { DIM, HEADER, LIGHT, STRIP, TAB_ON, type ItemContext } from './items.ts';

  let { node, path, scale, ctx }: { node: ItemNodeJs; path: string; scale: number; ctx: ItemContext } = $props();

  /** A pack font's size (11 pack pixels), a group's header and a tab strip's height. */
  const FONT = 11;
  const GROUP_HEADER = 24;
  const TAB_STRIP = 28;

  const tabs = $derived(Array.from(node.tabs));
  const tab = $derived(
    node.kind === 'TABS' ? Math.min(ctx.state.itemTabs[path] ?? 0, Math.max(0, tabs.length - 1)) : 0,
  );
  const children = $derived(Array.from(node.children(tab)));
  const font = $derived(`${FONT * scale}px`);
</script>

<div class="node" style:width="{node.width * scale}px" style:height="{node.height * scale}px">
  {#if node.kind === 'GRID' || node.kind === 'ITEM'}
    <ItemCells {node} {path} {scale} {ctx} />
  {:else if node.kind === 'TEXT'}
    <div
      class="text"
      style:left="{node.boxX * scale}px"
      style:top="{node.boxY * scale}px"
      style:width="{node.boxWidth * scale}px"
      style:height="{node.boxHeight * scale}px"
      style:font-size={font}
      style:color={LIGHT}
    >
      {node.title}
    </div>
  {:else if node.kind === 'GROUP'}
    <div
      class="text header"
      style:left="{node.boxX * scale}px"
      style:top="{node.boxY * scale}px"
      style:width="{node.boxWidth * scale}px"
      style:height="{GROUP_HEADER * scale}px"
      style:padding="0 {6 * scale}px"
      style:border-radius="{4 * scale}px"
      style:background-color={HEADER}
      style:font-size={font}
      style:color={LIGHT}
    >
      {node.title}
    </div>
  {:else if node.kind === 'TABS'}
    <div
      class="strip"
      role="tablist"
      style:left="{node.boxX * scale}px"
      style:top="{node.boxY * scale}px"
      style:width="{node.boxWidth * scale}px"
      style:height="{TAB_STRIP * scale}px"
      style:background-color={STRIP}
    >
      {#each tabs as title, i (i)}
        {@const on = i === tab}
        <button
          type="button"
          role="tab"
          aria-selected={on}
          class="tab"
          class:on
          class:hand={!on}
          style:padding="0 {8 * scale}px"
          style:border-radius="{6 * scale}px {6 * scale}px 0 0"
          style:background-color={on ? TAB_ON : 'transparent'}
          style:color={on ? LIGHT : DIM}
          style:font-size={font}
          data-testid="item-tab"
          onclick={() => {
            if (!on) ctx.state.setItemTab(path, i);
          }}
        >
          {title}
        </button>
      {/each}
    </div>
  {/if}
  {#each children as child, i (node.kind === 'TABS' ? `${path}/t${tab}` : `${path}/${i}`)}
    <div class="child" style:left="{child.x * scale}px" style:top="{child.y * scale}px">
      <ItemNode
        node={child.node}
        path={node.kind === 'TABS' ? `${path}/t${tab}` : `${path}/${i}`}
        {scale}
        {ctx}
      />
    </div>
  {/each}
</div>

<style>
  .node {
    position: relative;
  }

  .text {
    position: absolute;
    display: flex;
    align-items: center;
    overflow: hidden;
    line-height: 1.2;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .header {
    font-weight: 600;
  }

  .strip {
    position: absolute;
    display: flex;
    overflow-x: auto;
    scrollbar-width: none;
  }

  .tab {
    flex: none;
    height: 100%;
    font-weight: 500;
    line-height: 1.2;
    white-space: nowrap;
  }

  .tab.on {
    box-shadow: inset 0 2px 0 var(--c-accent);
    font-weight: 600;
  }

  .child {
    position: absolute;
  }
</style>
