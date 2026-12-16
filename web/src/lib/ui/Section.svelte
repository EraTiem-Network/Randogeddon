<!--
  A titled block of the page (ui/Surfaces.kt's Section): the heading (title, subtitle, [actions] on the right) above its
  content, which brings its own card. Where the actions don't fit beside the whole title, they go below it. [fill]:
  as high as its place (in a column), its content taking what the heading leaves.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let {
    title,
    subtitle,
    actions,
    fill = false,
    children,
  }: { title: string; subtitle?: string; actions?: Snippet; fill?: boolean; children: Snippet } = $props();
</script>

<section class="section" class:fill>
  <div class="head">
    <div class="titles">
      <h2 class="title heading">{title}</h2>
      {#if subtitle}<p class="subtitle">{subtitle}</p>{/if}
    </div>
    {#if actions}<div class="actions">{@render actions()}</div>{/if}
  </div>
  {@render children()}
</section>

<style>
  .section {
    display: flex;
    flex-direction: column;
    gap: 10px;
    min-width: 0;
  }

  .section.fill {
    flex: 1;
    min-height: 0;
  }

  .head {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    min-height: var(--field-h);
  }

  /* The whole title or nothing: the actions wrap below it rather than squeezing it */
  .titles {
    flex: 0 1 auto;
    min-width: min(100%, max-content);
  }

  .title {
    font-size: calc(17px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }

  .subtitle {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }

  .actions {
    display: flex;
    align-items: center;
    gap: 8px;
  }
</style>
