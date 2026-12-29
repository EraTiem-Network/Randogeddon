<!-- [pills] in a row that wraps, 4 px apart. -->
<script lang="ts">
  import type { PillJs } from '#lib/shared.ts';
  import PillView from './PillView.svelte';

  let { pills }: { pills: PillJs[] } = $props();
</script>

<div class="pills">
  {#each pills as pill, i (i)}
    <PillView {pill} />
  {/each}
</div>

<style>
  .pills {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 4px;
  }
</style>
