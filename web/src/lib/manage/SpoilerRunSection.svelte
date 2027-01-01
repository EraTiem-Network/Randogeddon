<!--
  The spoiler log's run as the gateway completes it after the seed: its level, and how it goes (working, paused,
  waiting, stopped and why); its log a tab of *Logs*. [base] `manage` or `support` (support's view: the log here). A
  stopped run is tried again (after a fix) by its Session-Managers and Administrators; support looks on. Complete (no
  run): no section.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import { limits, SpoilerRunState, type PanelDeps, type PanelLogs } from './manage.svelte.ts';
  import SectionLog from './SectionLog.svelte';
  import StateLine from './StateLine.svelte';

  let {
    app,
    id,
    base,
    logs = null,
    deps,
  }: { app: Requester; id: string; base: 'manage' | 'support'; logs?: PanelLogs | null; deps?: PanelDeps } = $props();

  const runs = untrack(() => new SpoilerRunState(app, id, base, deps));
  $effect(() => {
    runs.start();
    return () => runs.stop();
  });

  const run = $derived(runs.run);
  const line = $derived(run?.line(t()) ?? null);
  $effect(() => logs?.trouble('spoiler', run?.retry(base) ? 1 : 0));
</script>

{#if run?.known && line}
  <Section title={t().sessionAdmin.spoilerSection} subtitle={t().sessionAdmin.spoilerSectionSubtitle}>
    <div class="card run" data-testid="spoiler-run">
      <p class="level">{run.level(t())}</p>
      <StateLine {line} testid="spoiler-run-line" />
      {#if run.retry(base)}
        <span class="retry" data-testid="spoiler-retry">
          <SmallButton onclick={() => void runs.retry()}>{t().sessionAdmin.spoilerRetry}</SmallButton>
        </span>
      {/if}
      {#if runs.retrying.problem}<p class="problem" data-testid="spoiler-retry-problem">{runs.retrying.problem}</p>{/if}
      {#if runs.log.size > 0}
        <SectionLog
          key="spoiler"
          title={t().sessionAdmin.spoilerSection}
          order={limits.orderSpoiler}
          log={runs.log}
          {logs}
        />
      {/if}
    </div>
  </Section>
{/if}

<style>
  .run {
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 16px;
  }

  .retry {
    align-self: flex-start;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .level {
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
