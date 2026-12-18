<!--
  A setting on its line (account/Settings.kt's Labelled): its [label] in a column of its own, 96 px, as tall as a
  field, then the control (below it where the line has no room).
-->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let { label, children }: { label: string; children: Snippet } = $props();
</script>

<div class="labelled">
  <span class="label">{label}</span>
  {@render children()}
</div>

<style>
  .labelled {
    display: flex;
    flex-wrap: wrap;
    align-items: flex-start;
    gap: 4px 10px;
  }

  .label {
    display: flex;
    flex: none;
    align-items: center;
    width: 96px;
    min-height: var(--field-h);
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
