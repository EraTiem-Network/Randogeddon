<!--
  A button of a switch between pages (the panel's, the spoiler log's tabs); the page shown is filled ([active]).
  [attention]: it breathes (a little bigger and brighter, and back), while it is the one thing to do here. A tab to
  assistive tools ([controls]: the ID of what it shows); Tabs.svelte puts several in a row. [large]: as a heading.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let {
    active,
    attention = false,
    onclick,
    onkeydown,
    tabindex,
    large = false,
    id,
    controls,
    children,
  }: {
    active: boolean;
    attention?: boolean;
    onclick: () => void;
    onkeydown?: (event: KeyboardEvent) => void;
    tabindex?: number;
    large?: boolean;
    id?: string;
    controls?: string;
    children: Snippet;
  } = $props();
</script>

<button
  type="button"
  role="tab"
  {id}
  aria-controls={controls}
  aria-selected={active}
  class="page-button press hand"
  class:heading={large}
  class:active
  class:large
  class:attention={attention && !active}
  {tabindex}
  {onclick}
  {onkeydown}
>
  {@render children()}
</button>

<style>
  .page-button {
    display: inline-flex;
    /* The text at the top of the 34 px, under the padding, not centred in what is left */
    align-items: flex-start;
    justify-content: center;
    flex: none;
    min-height: var(--field-h);
    padding: 8px 14px;
    border-radius: var(--r-10);
    background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
    color: var(--c-accent);
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: normal;
    white-space: nowrap;
    transition:
      background-color var(--fade),
      color var(--fade);
  }

  .page-button.large {
    align-items: center;
    padding: 9px 18px;
    border-radius: var(--r-12);
    font-size: calc(16px * var(--font-heading-scale));
    font-weight: 700;
  }

  .page-button.active {
    background-color: var(--c-accent);
    color: var(--c-on-brand);
  }

  .page-button.attention {
    animation: breathe 900ms ease-in-out infinite alternate;
  }

  @keyframes breathe {
    from {
      transform: scale(1);
      background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
    }
    to {
      transform: scale(1.07);
      background-color: color-mix(in srgb, var(--c-accent) 32%, transparent);
    }
  }

  @media (prefers-reduced-motion: reduce) {
    .page-button.attention {
      animation: none;
      background-color: color-mix(in srgb, var(--c-accent) 32%, transparent);
    }
  }
</style>
