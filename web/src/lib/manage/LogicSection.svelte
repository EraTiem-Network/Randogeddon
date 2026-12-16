<!--
  The session's logic (manage/LogicSection.kt): how it stands (starting, running, stopped, failed and why), the slots
  whose rebuild doesn't fit the seed, and its log as a tab of *Logs* (an Administrator's only). A session that can have
  none: no section. Rebuilding it is the old panel's still.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import WarningBanner from '#lib/dashboard/WarningBanner.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { logicMismatchWarning } from '#lib/shared.ts';
  import Section from '#lib/ui/Section.svelte';
  import { limits, LogicState, type PanelDeps, type PanelLogs } from './manage.svelte.ts';
  import SectionLog from './SectionLog.svelte';
  import StateLine from './StateLine.svelte';

  let {
    app,
    id,
    administrator,
    logs = null,
    deps,
  }: { app: Requester; id: string; administrator: boolean; logs?: PanelLogs | null; deps?: PanelDeps } = $props();

  const logic = untrack(() => new LogicState(app, id, administrator, deps));
  $effect(() => {
    logic.start();
    return () => logic.stop();
  });

  const line = $derived(logic.logic?.line(t()) ?? null);
  const warning = $derived(logicMismatchWarning(t(), logic.summary));
</script>

{#if line}
  <Section title={t().sessionAdmin.logicSection} subtitle={t().sessionAdmin.logicSectionSubtitle}>
    <div class="card logic" data-testid="logic">
      <StateLine {line} testid="logic-line" />
      {#if warning}<WarningBanner text={warning} />{/if}
      {#if administrator && logic.log.size > 0}
        <SectionLog
          key="logic"
          title={t().sessionAdmin.logicSection}
          order={limits.orderLogic}
          log={logic.log}
          {logs}
        />
      {/if}
    </div>
  </Section>
{/if}

<style>
  .logic {
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 16px;
  }
</style>
