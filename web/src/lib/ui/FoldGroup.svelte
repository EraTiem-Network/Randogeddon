<!--
  A group of a form that folds: a card whose head (FoldRow.svelte) has its [title] and a [summary] of what is set in it
  ([alert]: in the warning's colour, something in it is wrong); open ([open], bound), its [children] below. [inset]: a
  frame instead of a card, inside one. [testid] marks it, `<testid>-fold` its head.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import FoldRow from './FoldRow.svelte';

  let {
    title,
    summary = '',
    alert = false,
    open = $bindable(false),
    inset = false,
    testid,
    children,
  }: {
    title: string;
    summary?: string;
    alert?: boolean;
    open?: boolean;
    inset?: boolean;
    testid?: string;
    children: Snippet;
  } = $props();
</script>

<section class="fold-group" class:card={!inset} class:inset data-testid={testid}>
  <FoldRow {open} ontoggle={() => (open = !open)} testid={testid && `${testid}-fold`}>
    <span class="texts">
      <span class="title">{title}</span>
      {#if summary}<span class="summary" class:alert>{summary}</span>{/if}
    </span>
  </FoldRow>
  {#if open}<div class="body">{@render children()}</div>{/if}
</section>

<style>
  .fold-group {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .inset {
    border-radius: var(--r-12);
    box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--c-border) 70%, transparent);
  }

  /* The summary beside the title, or below it where there is no room */
  .texts {
    display: flex;
    flex: 1;
    flex-wrap: wrap;
    align-items: baseline;
    gap: 6px 12px;
    min-width: 0;
  }

  .title {
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .summary {
    flex: 1 1 220px;
    min-width: 0;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.45;
    overflow-wrap: anywhere;
  }

  .summary.alert {
    color: var(--c-trap);
  }

  .body {
    display: flex;
    flex-direction: column;
    gap: 12px;
    min-width: 0;
    padding: 14px 16px 16px;
    border-top: 1px solid color-mix(in srgb, var(--c-border) 70%, transparent);
  }
</style>
