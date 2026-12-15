<!--
  A labelled bar (ui/Surfaces.kt's LabeledBar, with its icon): [icon] with [label] as its tip, the bar ([fraction] of 1;
  `null`: none, only the value) [height] px high, grey while [dimmed], and [value] at the end.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import type { IconName } from '#lib/icons/icons.ts';
  import ProgressBar from './ProgressBar.svelte';
  import Tip from './Tip.svelte';

  let {
    label,
    icon,
    fraction,
    value,
    height = 5,
    dimmed = false,
  }: {
    label: string;
    icon: IconName;
    fraction: number | null;
    value: string;
    height?: number;
    dimmed?: boolean;
  } = $props();
</script>

<div class="labeled-bar">
  <Tip text={label}>
    <span class="mark" role="img" aria-label={label}><Icon name={icon} size={12} color="var(--c-muted)" /></span>
  </Tip>
  <span class="bar">
    {#if fraction !== null}<ProgressBar {fraction} {height} {dimmed} {label} />{/if}
  </span>
  <span class="value">{value}</span>
</div>

<style>
  .labeled-bar {
    display: flex;
    align-items: center;
    gap: 8px;
    width: 100%;
    min-width: 0;
  }

  .mark {
    display: inline-flex;
  }

  .bar {
    display: flex;
    flex: 1;
    min-width: 0;
  }

  .value {
    flex: none;
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }
</style>
