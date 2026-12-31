<!--
  A progress bar with the brand gradient: green once [fraction] reaches 1, grey while [dimmed] (locked worlds). Moves
  between values, and fills from nothing when it first shows.
-->
<script lang="ts">
  import { fills } from './motion.ts';

  let {
    fraction,
    height = 8,
    dimmed = false,
    label,
  }: { fraction: number; height?: number; dimmed?: boolean; label?: string } = $props();

  const shown = $derived(Math.min(1, Math.max(0, fraction)));
</script>

<div
  class="bar fades"
  role="progressbar"
  aria-label={label}
  aria-valuemin={0}
  aria-valuemax={100}
  aria-valuenow={Math.round(shown * 100)}
  style:height="{height}px"
>
  <div class="fill" class:done={fraction >= 1} class:dimmed style:width="{shown * 100}%" {@attach fills}></div>
</div>

<style>
  .bar {
    width: 100%;
    overflow: hidden;
    border-radius: var(--r-pill);
    background-color: var(--c-bar-background);
  }

  .fill {
    height: 100%;
    border-radius: var(--r-pill);
    background: var(--g-brand);
    transform-origin: 0 50%;
    transition: width var(--t-slow) var(--ease-out);
  }

  .fill.done {
    background: var(--c-ok);
  }

  .fill.dimmed {
    background: var(--c-locked);
  }
</style>
