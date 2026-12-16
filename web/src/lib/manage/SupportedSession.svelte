<!--
  A session for its support (manage/Admin.kt's SupportedSession): how it stands (its state, their part, the session,
  how far, its slots) with its dashboard, the spoiler log's run (support looks on), the cheats and what blocks a check,
  and who watches it: adding watchers and taking them away, and the share link.
-->
<script lang="ts">
  import type { Requester } from '#lib/app/call.ts';
  import WatchersSection from '#lib/dashboard/WatchersSection.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import type { ManageEntryJs } from '#lib/shared.ts';
  import Pill from '#lib/ui/Pill.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import BlockedSection from './blocked/BlockedSection.svelte';
  import CheatSection from './cheats/CheatSection.svelte';
  import type { PanelDeps } from './manage.svelte.ts';
  import SpoilerRunSection from './SpoilerRunSection.svelte';

  let {
    app,
    entry,
    ondashboard,
    onspoiler,
    deps,
  }: {
    app: Requester;
    entry: ManageEntryJs;
    ondashboard: () => void;
    onspoiler: (confirmed: boolean) => void;
    deps?: PanelDeps;
  } = $props();
</script>

<div class="card supported" data-testid="supported-session">
  <div class="main">
    <div class="head">
      <span class="title">{entry.title}</span>
      <Pill text={entry.statusText} color={entry.statusColor} />
      <Pill text={t().people.role('support')} color="var(--c-accent)" />
    </div>
    <p class="line">{entry.supportLine}</p>
  </div>
  <Tip text={t().tips.dashboard}>
    <span data-testid="session-dashboard">
      <SmallButton onclick={ondashboard}>{t().sessionAdmin.dashboard}</SmallButton>
    </span>
  </Tip>
</div>
<SpoilerRunSection {app} id={entry.id} base="support" {deps} />
<CheatSection
  {app}
  id={entry.id}
  support
  {onspoiler}
  playthrough={entry.spoilerReady}
  spoilerAsks={!entry.finished}
  {deps}
/>
{#if !entry.finished}<BlockedSection {app} id={entry.id} support {deps} />{/if}
<WatchersSection {app} id={entry.id} />

<style>
  .supported {
    display: flex;
    align-items: center;
    gap: 10px;
    padding: 16px;
  }

  .main {
    display: flex;
    flex: 1;
    flex-direction: column;
    gap: 4px;
    min-width: 0;
  }

  .head {
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
  }

  .title {
    overflow: hidden;
    font-size: calc(15px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .line {
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
</style>
