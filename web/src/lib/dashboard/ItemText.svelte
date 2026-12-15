<!--
  An item's name (dashboard/Hints.kt's ItemText): semibold in its kind's colour; a key's in the key's colour, with the
  key's icon before it.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';

  let { name, color, key = false }: { name: string; color: string; key?: boolean } = $props();
</script>

<span class="item" style:color>
  {#if key}<Icon name="KEY" size={12} />{/if}
  <span>{name}</span>
</span>

<style>
  .item {
    display: inline-flex;
    align-items: center;
    gap: 4px;
    min-width: 0;
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }
</style>
