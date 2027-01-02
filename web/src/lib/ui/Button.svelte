<!--
  A form's button: filled in the accent colour, red if [danger]; [quiet]: the accent's text on its tint, beside the one
  that matters most; grey and out of the Tab order while not [enabled]. [type] `submit` sends the form it is in.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let {
    enabled = true,
    danger = false,
    quiet = false,
    type = 'button',
    onclick,
    children,
  }: {
    enabled?: boolean;
    danger?: boolean;
    quiet?: boolean;
    type?: 'button' | 'submit';
    onclick?: () => void;
    children: Snippet;
  } = $props();
</script>

<button {type} class="button press" class:danger class:quiet class:hand={enabled} disabled={!enabled} {onclick}>
  {@render children()}
</button>

<style>
  /* A block, not a flex box: the text's line trimmed above and below (app.css); a flex box would be 3 px taller */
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
  }

  .button.danger {
    background-color: var(--c-danger-fill);
  }

  .button.quiet {
    background-color: color-mix(in srgb, var(--c-accent) 12%, transparent);
    color: var(--c-accent);
  }

  .button:disabled {
    background-color: var(--c-panel-alt);
    color: var(--c-muted);
  }
</style>
