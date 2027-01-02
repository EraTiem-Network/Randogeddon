<!--
  [left] and [right] side by side ([gap] px apart), or [left] above [right] where there is no room for [two].
-->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let { two, gap, left, right }: { two: boolean; gap: number; left: Snippet; right: Snippet } = $props();
</script>

<div class="two-columns" class:two style:column-gap="{gap}px">
  <div class="column">{@render left()}</div>
  <div class="column">{@render right()}</div>
</div>

<style>
  .two-columns {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .two-columns:not(.two) {
    row-gap: 14px;
  }

  .two-columns.two {
    flex-direction: row;
    align-items: flex-start;
  }

  .column {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .two .column {
    flex: 1 1 0;
  }
</style>
