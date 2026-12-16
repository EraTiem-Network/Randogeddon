<!-- A section's card in *Your account* (account/Settings.kt): its parts in a column, 16 px in, 10 apart. -->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let { children }: { children: Snippet } = $props();
</script>

<div class="card settings-card">{@render children()}</div>

<style>
  .settings-card {
    display: flex;
    flex-direction: column;
    gap: 10px;
    min-width: 0;
    padding: 16px;
  }

  /* What a section says after a change: in the muted colour, or the trap's for what went wrong */
  .settings-card :global(.state) {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .settings-card :global(.problem) {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .settings-card :global(.row) {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .settings-card :global(.small) {
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
