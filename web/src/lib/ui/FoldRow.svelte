<!--
  A row that folds what follows it open and shut: a chevron (pointing down while open, right while shut, turning) and
  the row's content, the whole row the button; [narrow]: less room at its sides. Folded open, the element right after
  it (what its owner shows then) comes down into its place.
-->
<script lang="ts">
  import { untrack, type Snippet } from 'svelte';
  import Icon from '#lib/icons/Icon.svelte';
  import { arrive, motion } from './motion.ts';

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

  let row: HTMLElement | undefined = $state();

  let was = untrack(() => open);
  $effect(() => {
    const now = open;
    const folded = row?.nextElementSibling;
    if (now && !was && folded) arrive(folded, { y: -motion().shift / 2 });
    was = now;
  });
</script>

<button
  type="button"
  class="fold hand"
  class:narrow
  aria-expanded={open}
  data-testid={testid}
  bind:this={row}
  onclick={ontoggle}
>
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
    transition: transform var(--t-quick) var(--ease-move);
  }

  .chevron.open {
    transform: none;
  }

  /* Its parts 10 px apart */
  .content {
    display: flex;
    flex: 1;
    align-items: center;
    gap: 10px;
    min-width: 0;
  }
</style>
