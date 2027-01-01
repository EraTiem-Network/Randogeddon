<!--
  The management panel: the sessions (SessionManagement.svelte), and for an Administrator, as a second tab, *General*:
  what concerns every session (admin/AdminSections.svelte). The route says what shows: [picked] a session with its tab
  [part], or the new session's page; [general] a section of *General*. [onpage] goes to another session, [ontab] to a
  tab (its session and that one's tab, or its section), [onspoiler] to a spoiler log (`true`: its question answered
  here), [ondashboard] to a dashboard, [ontogether] to one put
  together, [onback] back.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { GENERAL_SECTIONS, newPage, type GeneralSection, type SessionPart } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';
  import TabPanel from '#lib/ui/TabPanel.svelte';
  import Tabs from '#lib/ui/Tabs.svelte';
  import { builds } from '#lib/ui/motion.ts';
  import AdminSections from './admin/AdminSections.svelte';
  import BackupNotice from './admin/BackupNotice.svelte';
  import { browserPanelDeps, type PanelDeps } from './manage.svelte.ts';
  import SessionManagement from './SessionManagement.svelte';

  let {
    app,
    administrator,
    picked,
    general,
    part,
    onpage,
    ontab,
    onspoiler,
    ondashboard,
    ontogether,
    onback,
    deps = browserPanelDeps,
  }: {
    app: Requester;
    administrator: boolean;
    picked: string | null;
    general: GeneralSection | null;
    part: SessionPart;
    onpage: (id: string, part: SessionPart) => void;
    ontab: (id: string | null, part: SessionPart, general: GeneralSection | null) => void;
    onspoiler: (id: string, confirmed: boolean) => void;
    ondashboard: (id: string) => void;
    ontogether: (id: string) => void;
    onback: () => void;
    deps?: PanelDeps;
  } = $props();

  const tabs = $props.id();
  let sessions: SessionManagement | undefined = $state();

  // Each tab keeps its place while the other one shows
  let lastPicked = untrack(() => picked);
  let lastPart = untrack(() => part);
  let lastSection: GeneralSection = GENERAL_SECTIONS[0];
  /** *General*'s section while it shows; nobody else has the tab. */
  const section = $derived(administrator ? general : null);
  const shownPicked = $derived(section === null ? (lastPicked = picked) : lastPicked);
  /** The session's tab: kept for the next session too. */
  const shownPart = $derived(section === null && picked !== newPage() ? (lastPart = part) : lastPart);
  const shownSection = $derived(section === null ? lastSection : (lastSection = section));

  function page(id: string) {
    // A session made while *General* shows doesn't take its reader away: it waits in its tab
    if (section === null) onpage(id, shownPart);
    else lastPicked = id;
  }
</script>

<div class="manage" data-testid="manage" {@attach builds()}>
  <div class="head">
    <IconButton icon="BACK" label={t().dialogs.back} onclick={onback} testid="manage-back" />
    <h1 class="title heading" data-testid="manage-title">
      {administrator ? t().panel.titleAdministrator : t().panel.title}
    </h1>
  </div>
  {#if administrator}
    <BackupNotice {app} />
    <Tabs
      id={tabs}
      large
      label={t().panel.tabs}
      options={[
        { value: 'sessions', label: t().panel.sessions },
        { value: 'general', label: t().panel.general },
      ]}
      selected={section === null ? 'sessions' : 'general'}
      onselect={(tab) => ontab(lastPicked, shownPart, tab === 'general' ? shownSection : null)}
    />
  {/if}
  <TabPanel tabs={administrator ? tabs : undefined} value="sessions" active={section === null}>
    <SessionManagement
      bind:this={sessions}
      {app}
      {administrator}
      picked={shownPicked}
      part={shownPart}
      onpage={page}
      onpart={(id, to) => ontab(id, to, null)}
      {onspoiler}
      {ondashboard}
      {ontogether}
      {deps}
    />
  </TabPanel>
  {#if administrator}
    <TabPanel {tabs} value="general" active={section !== null}>
      <AdminSections
        {app}
        section={shownSection}
        onsection={(to) => ontab(lastPicked, shownPart, to)}
        onchanged={() => sessions?.reload()}
        {ondashboard}
        {deps}
      />
    </TabPanel>
  {/if}
</div>

<style>
  .manage {
    display: flex;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
  }

  .head {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  .title {
    font-size: calc(20px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }
</style>
