<!--
  A card with an optional header row (ui/Surfaces.kt's Panel): its [title] (and [subtitle]), then [actions] on the
  right, a divider below them; then [children].
-->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let {
    title,
    subtitle,
    actions,
    children,
  }: { title?: string; subtitle?: string; actions?: Snippet; children: Snippet } = $props();
</script>

<section class="card panel">
  {#if title}
    <div class="head">
      <div class="titles">
        <h3 class="title">{title}</h3>
        {#if subtitle}<p class="subtitle">{subtitle}</p>{/if}
      </div>
      {@render actions?.()}
    </div>
    <div class="divider"></div>
  {/if}
  {@render children()}
</section>

<style>
  .panel {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .head {
    display: flex;
    align-items: center;
    gap: 8px;
    padding: 12px 12px 10px 16px;
  }

  .titles {
    flex: 1;
    min-width: 0;
  }

  .title {
    font-size: calc(15px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .subtitle {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
</style>
