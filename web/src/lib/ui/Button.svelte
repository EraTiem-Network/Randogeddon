<!--
  A form's button (ui/Buttons.kt's Button): filled in the accent colour, red if [danger]; grey and out of the Tab order
  while not [enabled]. [type] `submit` sends the form it is in.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let {
    enabled = true,
    danger = false,
    type = 'button',
    onclick,
    children,
  }: {
    enabled?: boolean;
    danger?: boolean;
    type?: 'button' | 'submit';
    onclick?: () => void;
    children: Snippet;
  } = $props();
</script>

<button {type} class="button press" class:danger class:hand={enabled} disabled={!enabled} {onclick}>
  {@render children()}
</button>

<style>
  /* A block, not a flex box: the text's line trimmed above and below (app.css), as Compose's Txt is (as a flex box
     it was 3 px taller than the old one) */
  .button {
    display: inline-block;
    flex: none;
    text-align: center;
    padding: 8px 14px;
    border-radius: var(--r-10);
    background-color: var(--c-accent);
    color: var(--c-on-brand);
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
    transition:
      background-color var(--fade),
      color var(--fade);
  }

  .button.danger {
    background-color: var(--c-trap);
  }

  .button:disabled {
    background-color: var(--c-panel-alt);
    color: var(--c-muted);
  }
</style>
