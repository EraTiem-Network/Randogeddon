<!--
  The slot's checks no place on the game's maps stands for (dashboard/PackMap.kt's UnplacedChecks; none the pack
  hides): a folded line with how many and how many of them are available now by the view's logic; unfolded, each with
  its state (over the window at most 220 px high, scrolled, so the image keeps the room). Nothing where there are none.
-->
<script lang="ts">
  import type { PackViewJs } from '#lib/shared.ts';
  import FoldRow from '#lib/ui/FoldRow.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import CheckLine from './CheckLine.svelte';
  import type { SlotMapState } from './maps.svelte.ts';

  let { view, state, large }: { view: PackViewJs; state: SlotMapState; large: boolean } = $props();
  const listed = $derived(Array.from(view.unplaced));
</script>

{#if listed.length > 0}
  <FoldRow
    open={state.unplacedOpen}
    ontoggle={() => (state.unplacedOpen = !state.unplacedOpen)}
    narrow
    testid="unplaced"
  >
    <span class="line">{view.unplacedLine}</span>
  </FoldRow>
  {#if state.unplacedOpen}
    <div class="list" data-testid="unplaced-list">
      <WindowedColumn items={listed} maxHeight={large ? 220 : null}>
        {#snippet row(line)}<div class="row"><CheckLine {line} /></div>{/snippet}
      </WindowedColumn>
    </div>
  {/if}
{/if}

<style>
  .line {
    flex: 1;
    min-width: 0;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .list {
    padding: 0 12px;
  }

  .row {
    padding-bottom: 4px;
  }
</style>
