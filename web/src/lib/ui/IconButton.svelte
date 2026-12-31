<!--
  A small square button with one of the drawn icons: 34 px unless [size] says otherwise, the icon about half of it (at
  most 16 px). [label]: what it does, for assistive tools, and its tip. Another icon grows into the place of the one
  before (a copy taken, the mode changed).
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import Icon from '#lib/icons/Icon.svelte';
  import type { IconName } from '#lib/icons/icons.ts';
  import Tip from './Tip.svelte';
  import { swaps } from './motion.ts';

  let {
    icon,
    face,
    label,
    onclick,
    size = 34,
    tint,
    background,
    disabled = false,
    tip = true,
    testid,
  }: {
    icon: IconName;
    /** Shown in place of the icon. */
    face?: Snippet;
    label: string;
    onclick: () => void;
    size?: number;
    tint?: string;
    background?: string;
    disabled?: boolean;
    /** Without its own tip: inside a [Tip] that says it already. */
    tip?: boolean;
    testid?: string;
  } = $props();

  const iconSize = $derived(Math.min(16, size * 0.47));
</script>

{#snippet button()}
  <button
    type="button"
    class="icon-button press hand"
    aria-label={label}
    {disabled}
    data-testid={testid}
    style:width="{size}px"
    style:height="{size}px"
    style:background-color={background}
    style:color={tint}
    {onclick}
  >
    {#if face}
      {@render face()}
    {:else}
      {#key icon}<span class="glyph" in:swaps><Icon name={icon} size={iconSize} /></span>{/key}
    {/if}
  </button>
{/snippet}

{#if tip}
  <Tip text={label}>{@render button()}</Tip>
{:else}
  {@render button()}
{/if}

<style>
  .icon-button {
    display: inline-flex;
    flex: none;
    align-items: center;
    justify-content: center;
    border-radius: var(--r-10);
    background-color: var(--c-panel-alt);
    color: var(--c-text);
  }

  .glyph {
    display: inline-flex;
  }

  .icon-button:disabled {
    cursor: default;
    opacity: 0.45;
  }
</style>
