<!--
  *Logs* (manage/Admin.kt's LogSection and PanelLogs.kt's LogTabs): the game server's log (its gateway's lines in the
  accent), then every section's that its viewer may read, as tabs; the chosen one below, newest on top, searchable
  (LogView).
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import type { LogJs } from '#lib/shared.ts';
  import LogView from '#lib/ui/LogView.svelte';
  import PageButton from '#lib/ui/PageButton.svelte';
  import Section from '#lib/ui/Section.svelte';
  import { limits, type PanelLog, type PanelLogs } from './manage.svelte.ts';

  let { log, logs }: { log: LogJs; logs: PanelLogs } = $props();

  let chosen = $state<string | null>(null);

  // The game server's is always there, and first
  const all = $derived<[string, PanelLog][]>([
    ['game-server', { title: t().panel.gameServer, order: limits.orderGameServer, log, accentGateway: true }],
    ...logs.all,
  ]);
  const shown = $derived(all.find(([key]) => key === chosen) ?? all[0]!);
</script>

<Section title={t().panel.log} subtitle={t().panel.logSubtitle}>
  <div class="logs" data-testid="logs">
    {#if all.length > 1}
      <div class="tabs" role="group" aria-label={t().panel.log}>
        {#each all as [key, panelLog] (key)}
          <span data-testid="log-tab">
            <PageButton active={key === shown[0]} onclick={() => (chosen = key)}>{panelLog.title}</PageButton>
          </span>
        {/each}
      </div>
    {/if}
    {#key shown[0]}
      <LogView log={shown[1].log} empty={t().panel.nothingYet} accentGateway={shown[1].accentGateway ?? false} />
    {/key}
  </div>
</Section>

<style>
  .logs {
    display: flex;
    flex-direction: column;
    gap: 10px;
  }

  .tabs {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }
</style>
