<!--
  The session's hosted Minecraft servers: each slot's server, how it runs (an arc while it starts, a dot else) and who
  plays on it, or that it isn't hosted here; its log a tab of *Logs* (an Administrator's, for the ones hosted here). Its
  buttons (lib/shared's): *Don't host here* (its server stops), *Host here* (an Administrator's only), *Start* or *Stop*
  while hosted here; one at a time, why the last one went wrong under the server. None: no section.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import Dot from '#lib/ui/Dot.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import Spinner from '#lib/ui/Spinner.svelte';
  import { limits, MinecraftState, type PanelDeps, type PanelLogs } from './manage.svelte.ts';
  import SectionLog from './SectionLog.svelte';

  let {
    app,
    id,
    administrator,
    logs = null,
    deps,
  }: { app: Requester; id: string; administrator: boolean; logs?: PanelLogs | null; deps?: PanelDeps } = $props();

  const minecraft = untrack(() => new MinecraftState(app, id, administrator, deps));
  $effect(() => {
    minecraft.start();
    return () => minecraft.stop();
  });

  const servers = $derived(minecraft.servers);
  const rows = $derived(servers ? Array.from(servers.rows(t())) : []);
  $effect(() => logs?.trouble('minecraft', rows.filter((row) => row.problem !== null).length));
  const logged = $derived(new Set(servers ? Array.from(servers.logSlots(administrator)) : []));
</script>

{#if servers && rows.length > 0}
  <Section title={t().sessionAdmin.minecraftSection} subtitle={t().sessionAdmin.minecraftSectionSubtitle}>
    <div class="card minecraft" data-testid="minecraft">
      {#if !servers.hosting}<p class="problem">{t().sessionAdmin.minecraftNotHosted}</p>{/if}
      {#each rows as row (row.slot)}
        {@const log = minecraft.logs.log(row.slot)}
        <div class="row" data-testid="minecraft-server">
          {#if row.working}<Spinner size={12} color="var(--c-ok)" />{:else}<Dot color={row.dot} />{/if}
          <div class="main">
            <span class="slot">{row.slot}</span>
            <span class="line" style:color={row.lineColor}>{row.line}</span>
            {#if minecraft.problems.get(row.slot) ?? row.problem}
              <span class="problem" data-testid="minecraft-problem">
                {minecraft.problems.get(row.slot) ?? row.problem}
              </span>
            {/if}
          </div>
          {#each servers.buttons(t(), id, row.slot, administrator) as button (button.action)}
            <span data-testid="minecraft-{button.action}">
              <SmallButton onclick={() => void minecraft.press(row.slot, button)}>{button.label}</SmallButton>
            </span>
          {/each}
        </div>
        {#if logged.has(row.slot) && log && log.size > 0}
          <SectionLog
            key="minecraft:{row.slot}"
            title="{t().sessionAdmin.minecraftSection}: {row.slot}"
            order={limits.orderMinecraft}
            {log}
            {logs}
          />
        {/if}
      {/each}
    </div>
  </Section>
{/if}

<style>
  .minecraft {
    display: flex;
    flex-direction: column;
    gap: 12px;
    padding: 16px;
  }

  .row {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .main {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .slot {
    font-size: calc(13.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .line {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
