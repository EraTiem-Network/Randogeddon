<!--
  The two bars (dashboard/Players.kt's Bars): the locations checked in its own world, and those of them that hold a
  progression item ("…" and no bar until they are known), [height] px high, grey while [dimmed].
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import type { BarsJs } from '#lib/shared.ts';
  import LabeledBar from '#lib/ui/LabeledBar.svelte';

  let { bars, height = 5, dimmed = false }: { bars: BarsJs; height?: number; dimmed?: boolean } = $props();
</script>

<div class="bars">
  <LabeledBar
    label={t().dashboard.checksBar}
    icon="CHECK"
    fraction={bars.checks}
    value={bars.checksValue}
    {height}
    {dimmed}
  />
  <LabeledBar
    label={t().dashboard.progressionChecksBar}
    icon="STAR"
    fraction={bars.progression ?? null}
    value={bars.progressionValue}
    {height}
    {dimmed}
  />
</div>

<style>
  .bars {
    display: flex;
    flex-direction: column;
    gap: 3px;
    min-width: 0;
  }
</style>
