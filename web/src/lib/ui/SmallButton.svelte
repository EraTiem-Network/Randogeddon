<!-- A small text button, e.g. "Copy": the accent's text on its tint, round ends. [href]: a link, in a new tab. -->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let { children, ...does }: { children: Snippet } & ({ onclick: () => void } | { href: string }) = $props();
</script>

{#if 'href' in does}
  <a class="small-button press hand" href={does.href} target="_blank">{@render children()}</a>
{:else}
  <button type="button" class="small-button press hand" onclick={does.onclick}>{@render children()}</button>
{/if}

<style>
  /* A block, not a flex box: the text's line trimmed above and below (app.css) */
  .small-button {
    display: inline-block;
    flex: none;
    padding: 5px 10px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
    color: var(--c-accent);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-decoration: none;
    white-space: nowrap;
  }
</style>
