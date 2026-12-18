<!--
  A section's state line (manage/SpoilerRunSection.kt's and LogicSection.kt's rows): a dot in its colour or an arc going
  round while it works, the line in its colour, a pill after it.
-->
<script lang="ts">
  import type { StateLineJs } from '#lib/shared.ts';
  import Dot from '#lib/ui/Dot.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import Spinner from '#lib/ui/Spinner.svelte';

  let { line, testid }: { line: StateLineJs; testid?: string } = $props();
</script>

<div class="state" data-testid={testid}>
  {#if line.working}
    <Spinner size={12} color="var(--c-ok)" />
  {:else if line.dot}
    <Dot color={line.dot} />
  {/if}
  <span class="text" style:color={line.color}>{line.text}</span>
  {#if line.pill}<Pill text={line.pill} color="var(--c-ok)" />{/if}
</div>

<style>
  .state {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  /* As wide as its text, the pill right after it (the old rows have no weight on it); shrinks before the pill */
  .text {
    flex: 0 1 auto;
    min-width: 0;
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
