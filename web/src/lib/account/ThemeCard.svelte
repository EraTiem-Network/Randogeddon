<!--
  One theme to pick (account/Appearance.kt's ThemeCard): a small page in its colours as they show in the mode that
  shows now: the brand on top, a panel with text, the item and state colours, its name; a check while it is chosen
  (in the page's accent, 2 px). A radio of the group of all themes.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import { themeSwatch } from '#lib/shared.ts';

  let {
    theme,
    name,
    chosen,
    dark,
    onpick,
  }: { theme: string; name: string; chosen: boolean; dark: boolean; onpick: () => void } = $props();

  const c = $derived(themeSwatch(theme, dark));
</script>

<button
  type="button"
  role="radio"
  aria-checked={chosen}
  class="theme-card hand"
  class:chosen
  style:background-color={c.background}
  onclick={onpick}
  data-testid="theme-card"
  data-theme-id={theme}
>
  <span class="brand" style:background="linear-gradient(to right, {c.brandStart}, {c.brandEnd})"></span>
  <span class="inner">
    <span class="panel" style:background-color={c.panel} style:border-color={c.border}>
      <span class="sample" style:color={c.text}>Aa</span>
      <span class="bar" style:background-color={c.muted}></span>
    </span>
    <span class="swatches">
      {#each c.colors as colour, at (at)}<span class="swatch" style:background-color={colour}></span>{/each}
    </span>
    <span class="name-row">
      <span class="name" style:color={c.text}>{name}</span>
      {#if chosen}<Icon name="CHECK" size={14} color={c.brandEnd} />{/if}
    </span>
  </span>
</button>

<style>
  .theme-card {
    display: flex;
    flex: none;
    flex-direction: column;
    width: 150px;
    overflow: hidden;
    border-radius: var(--r-12);
    box-shadow: inset 0 0 0 1px var(--c-border);
    text-align: start;
  }

  .theme-card.chosen {
    box-shadow: inset 0 0 0 2px var(--c-accent);
  }

  .brand {
    display: block;
    height: 6px;
  }

  .inner {
    display: flex;
    flex-direction: column;
    gap: 6px;
    padding: 8px;
  }

  .panel {
    display: flex;
    flex-direction: column;
    padding: 4px 6px;
    border: 1px solid;
    border-radius: var(--r-6);
  }

  .sample {
    font-size: 12px;
    font-weight: 600;
    line-height: 1.4;
  }

  .bar {
    width: 64px;
    height: 4px;
    margin-top: 3px;
    border-radius: 2px;
  }

  .swatches {
    display: flex;
    gap: 4px;
  }

  .swatch {
    width: 12px;
    height: 12px;
    border-radius: 3px;
  }

  .name-row {
    display: flex;
    align-items: center;
    gap: 4px;
  }

  .name {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .chosen .name {
    font-weight: 600;
  }
</style>
