<!--
  Generate.py's output (manage/GenerationViews.kt's GenerationLog): its heading, then the log newest on top with its
  search, 320 px high; what ran and the gateway's own notes stand out (the library marks them: `generationLog`).
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { newSessionTexts, type LogJs } from '#lib/shared.ts';
  import LogView from '#lib/ui/LogView.svelte';

  let { log }: { log: LogJs } = $props();
</script>

<p class="title">{newSessionTexts(t()).generationLog}</p>
<div data-testid="new-log">
  <LogView {log} empty={t().panel.nothingYet} height={320} accentGateway />
</div>

<style>
  .title {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }
</style>
