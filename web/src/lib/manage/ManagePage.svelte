<!--
  The management panel: the sessions (SessionManagement.svelte), and for an Administrator, as a second tab, *General*:
  what concerns every session (admin/AdminSections.svelte). The route says what shows: [picked] a session or the new
  session's page, [general] a section of *General*. [onpage] goes to another session, [ontab] to a tab (its session, or
  its section), [onspoiler] to a spoiler log (`true`: its question answered here), [ondashboard] to a dashboard,
  [onback] back.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { GENERAL_SECTIONS, type GeneralSection } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';
  import TabPanel from '#lib/ui/TabPanel.svelte';
  import Tabs from '#lib/ui/Tabs.svelte';
  import { builds } from '#lib/ui/motion.ts';
  import AdminSections from './admin/AdminSections.svelte';
  import { browserPanelDeps, type PanelDeps } from './manage.svelte.ts';
  import SessionManagement from './SessionManagement.svelte';

  let {
    app,
    administrator,
    picked,
    general,
    onpage,
    ontab,
    onspoiler,
    ondashboard,
    onback,
    deps = browserPanelDeps,
  }: {
    app: Requester;
    administrator: boolean;
    picked: string | null;
    general: GeneralSection | null;
    onpage: (id: string) => void;
    ontab: (id: string | null, general: GeneralSection | null) => void;
    onspoiler: (id: string, confirmed: boolean) => void;
    ondashboard: (id: string) => void;
    onback: () => void;
    deps?: PanelDeps;
  } = $props();

  const tabs = $props.id();
  let sessions: SessionManagement | undefined = $state();

  // Each tab keeps its place while the other one shows
  let lastPicked = untrack(() => picked);
  let lastSection: GeneralSection = GENERAL_SECTIONS[0];
  /** *General*'s section while it shows; nobody else has the tab. */
  const section = $derived(administrator ? general : null);
  const shownPicked = $derived(section === null ? (lastPicked = picked) : lastPicked);
  const shownSection = $derived(section === null ? lastSection : (lastSection = section));

  function page(id: string) {
    // A session made while *General* shows doesn't take its reader away: it waits in its tab
    if (section === null) onpage(id);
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
    <Tabs
      id={tabs}
      large
      label={t().panel.tabs}
      options={[
        { value: 'sessions', label: t().panel.sessions },
        { value: 'general', label: t().panel.general },
      ]}
      selected={section === null ? 'sessions' : 'general'}
      onselect={(tab) => ontab(lastPicked, tab === 'general' ? shownSection : null)}
    />
  {/if}
  <TabPanel tabs={administrator ? tabs : undefined} value="sessions" active={section === null}>
    <SessionManagement
      bind:this={sessions}
      {app}
      {administrator}
      picked={shownPicked}
      onpage={page}
      {onspoiler}
      {ondashboard}
      {deps}
    />
  </TabPanel>
  {#if administrator}
    <TabPanel {tabs} value="general" active={section !== null}>
      <AdminSections
        {app}
        section={shownSection}
        onsection={(to) => ontab(lastPicked, to)}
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
