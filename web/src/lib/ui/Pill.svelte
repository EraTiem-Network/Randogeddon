<!--
  A tinted pill: [text] in [color] on its tint, with an optional icon before it; [mark]: a second icon before that, the
  same size and colour, that says something about the number (where it comes from). Without a text: the icon alone.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import type { IconName } from '#lib/icons/icons.ts';

  let {
    text,
    color = 'var(--c-accent)',
    icon,
    mark,
  }: { text: string; color?: string; icon?: IconName; mark?: IconName } = $props();
</script>

<span class="pill" style:--pill={color}>
  {#if mark}<Icon name={mark} size={11} />{/if}
  {#if icon}<Icon name={icon} size={11} />{/if}
  {#if text}<span class="text">{text}</span>{/if}
</span>

<style>
  .pill {
    display: inline-flex;
    align-items: center;
    flex: none;
    gap: 4px;
    padding: 3px 9px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--pill) 15%, transparent);
    color: color-mix(in srgb, var(--pill) var(--ink), var(--c-text));
    font-size: calc(11.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
    transition:
      background-color var(--fade),
      color var(--fade);
  }

  .text {
    overflow: hidden;
    text-overflow: ellipsis;
  }
</style>
