<!--
  The Blocked check's picture over the whole window, and in full screen: what was asked about above it with its buttons,
  the picture filling the height the rest leaves it ([children] lays it out). Its own buttons take it back, as does
  Escape ([onclose]; from full screen the browser's Escape leaves full screen first). It arrives and leaves as app.css'
  `dialog.sheet`.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import { leaves } from '#lib/ui/motion.ts';

  let { label, onclose, children }: { label: string; onclose: () => void; children: Snippet } = $props();

  let dialog: HTMLDialogElement | undefined = $state();

  /** Shown (again, if its owner wants it back while it leaves). */
  function show() {
    if (dialog && !dialog.open) dialog.showModal();
  }

  $effect(show);

  function cancel(event: Event) {
    event.preventDefault();
    onclose();
  }
</script>

<dialog
  bind:this={dialog}
  class="window sheet"
  aria-label={label}
  oncancel={cancel}
  data-testid="blocked-window"
  in:leaves|global
  out:leaves|global
  onintrostart={show}
  onoutrostart={() => dialog?.close()}
>
  {@render children()}
</dialog>

<style>
  .window {
    width: 100vw;
    max-width: 100vw;
    height: 100dvh;
    max-height: 100dvh;
    margin: 0;
    padding: 12px;
    border: 0;
    background-color: var(--c-panel);
    color: var(--c-text);
  }

  .window[open] {
    display: flex;
    flex-direction: column;
    gap: 10px;
  }

  .window::backdrop {
    background-color: rgb(0 0 0 / 32%);
  }
</style>
