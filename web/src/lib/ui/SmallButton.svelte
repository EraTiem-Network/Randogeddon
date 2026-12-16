<!-- A small text button, e.g. "Copy" (ui/Icons.kt's SmallButton): the accent's text on its tint, round ends. -->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let { onclick, children }: { onclick: () => void; children: Snippet } = $props();
</script>

<button type="button" class="small-button press hand" {onclick}>{@render children()}</button>

<style>
  /* A block, not a flex box: the text's line trimmed above and below (app.css), as Compose's Txt is */
  .small-button {
    display: inline-block;
    flex: none;
    padding: 4px 10px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
    color: var(--c-accent);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }
</style>
