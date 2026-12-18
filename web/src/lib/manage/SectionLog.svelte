<!--
  A section's log (manage/PanelLogs.kt's SectionLog): a tab of the panel's *Logs* ([logs]), or else shown here
  (support's view has no *Logs*). Only made while its viewer may read it, so nobody gets a tab they can't open; its tab
  goes with it.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import type { LogJs } from '#lib/shared.ts';
  import LogView from '#lib/ui/LogView.svelte';
  import type { PanelLogs } from './manage.svelte.ts';

  let {
    key,
    title,
    order,
    log,
    logs,
  }: { key: string; title: string; order: number; log: LogJs; logs: PanelLogs | null } = $props();

  // Put again as its lines grow (what is put isn't what this reads)
  $effect(() => {
    if (!logs) return;
    const shown = logs;
    const entry = { title, order, log };
    untrack(() => shown.put(key, entry));
  });

  $effect(() => {
    const shown = logs;
    const named = key;
    return () => shown?.remove(named);
  });
</script>

{#if !logs && log.size > 0}<LogView {log} empty={t().panel.nothingYet} height={260} />{/if}
