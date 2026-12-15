<!--
  A row that opens something (ui/Tips.kt's HoverRow): the panel's second colour under the pointer, a click, Enter or
  Space does [onclick]. Its text can still be selected: a click that ends a selection in it opens nothing.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let { onclick, label, children }: { onclick: () => void; label?: string; children: Snippet } = $props();

  let row: HTMLElement | undefined = $state();

  function click() {
    const selection = window.getSelection();
    // A text selected in it by the drag that ended here: kept, nothing opened
    if (selection && !selection.isCollapsed && row && selection.containsNode(row, true)) return;
    onclick();
  }

  function key(event: KeyboardEvent) {
    if (event.target !== row) return;
    if (event.key === 'Enter' || event.key === ' ') {
      event.preventDefault();
      onclick();
    }
  }
</script>

<div
  class="hover-row hand"
  role="button"
  tabindex="0"
  aria-label={label}
  bind:this={row}
  onclick={click}
  onkeydown={key}
>
  {@render children()}
</div>

<style>
  .hover-row {
    display: flex;
    align-items: center;
    min-width: 0;
    border-radius: var(--r-12);
    transition: background-color var(--fade);
  }

  .hover-row:hover {
    background-color: var(--c-panel-alt);
  }

  .hover-row:focus-visible {
    outline-offset: 1px;
  }
</style>
