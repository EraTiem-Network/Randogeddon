<!--
  A row that folds what follows it open and shut (ui/Lists.kt's FoldRow): a chevron (pointing down while open, right
  while shut) and the row's content, the whole row the button; [narrow]: less room at its sides.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import Icon from '#lib/icons/Icon.svelte';

  let {
    open,
    ontoggle,
    narrow = false,
    testid,
    children,
  }: {
    open: boolean;
    ontoggle: () => void;
    narrow?: boolean;
    testid?: string;
    children: Snippet;
  } = $props();
</script>

<button type="button" class="fold hand" class:narrow aria-expanded={open} data-testid={testid} onclick={ontoggle}>
  <span class="chevron" class:open><Icon name="CHEVRON" size={14} color="var(--c-muted)" /></span>
  <span class="content">{@render children()}</span>
</button>

<style>
  .fold {
    display: flex;
    align-items: center;
    gap: 10px;
    width: 100%;
    padding: 10px 16px;
    border-radius: var(--r-8);
  }

  .fold.narrow {
    padding: 10px 12px;
  }

  /* The ring inside: such rows fill their card to its edges */
  .fold:focus-visible {
    outline-offset: -2px;
  }

  .chevron {
    display: inline-flex;
    flex: none;
    transform: rotate(-90deg);
  }

  .chevron.open {
    transform: none;
  }

  /* Its parts 10 px apart, as the old row's */
  .content {
    display: flex;
    flex: 1;
    align-items: center;
    gap: 10px;
    min-width: 0;
  }
</style>
