<!--
  One session's sections for its Session-Managers: its state and actions with its game server (over its stream while it
  is shown; its state and log kept in the panel's cache for a switch back), and in tabs ([part], [onpart] goes to
  another): its people and slots; the cheats; what blocks a check (while it runs); the sections that ask by themselves
  (they do from the start: their logs and what went wrong in them show elsewhere too) and its files; its game server's
  console and every section's log. After one of its actions its view is asked for again and the panel's list
  ([onchanged]). One per session ({#key} around it).
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    overviewServer,
    SESSION_PARTS,
    type AdminOverviewJs,
    type ManageEntryJs,
    type SessionPart,
  } from '#lib/shared.ts';
  import TabPanel from '#lib/ui/TabPanel.svelte';
  import Tabs from '#lib/ui/Tabs.svelte';
  import { SessionActions } from './actions.svelte.ts';
  import BlockedSection from './blocked/BlockedSection.svelte';
  import CheatSection from './cheats/CheatSection.svelte';
  import ConsoleSection from './ConsoleSection.svelte';
  import LogicSection from './LogicSection.svelte';
  import LogSection from './LogSection.svelte';
  import { PanelLogs, type ManageCache, type PanelDeps } from './manage.svelte.ts';
  import MinecraftSection from './MinecraftSection.svelte';
  import PatchFilesSection from './PatchFilesSection.svelte';
  import PeopleSection from './PeopleSection.svelte';
  import SessionState from './SessionState.svelte';
  import SlotsSection from './SlotsSection.svelte';
  import SpoilerRunSection from './SpoilerRunSection.svelte';

  let {
    app,
    id,
    administrator,
    entry,
    overview,
    cache,
    now,
    part,
    onpart,
    onspoiler,
    ondashboard,
    onchanged,
    deps,
  }: {
    app: Requester;
    id: string;
    administrator: boolean;
    /** The session in the panel's list; `null`: not there (yet). */
    entry: ManageEntryJs | null;
    /** The panel's list with this session's game server as its stream has it. */
    overview: AdminOverviewJs | null;
    cache: ManageCache;
    now: number;
    part: SessionPart;
    onpart: (part: SessionPart) => void;
    onspoiler: (confirmed: boolean) => void;
    ondashboard: () => void;
    /** One of its actions went (or not): the panel's list is asked for again. */
    onchanged: () => void;
    deps?: PanelDeps;
  } = $props();

  const tabs = $props.id();
  const repository = untrack(() => cache.repository(id));
  const logs = new PanelLogs();
  let problem = $state<string | null>(null);

  function loadView() {
    return cache.loadView(id).then((answer) => (problem = answer));
  }

  const actions = untrack(() => new SessionActions(app, id, loadView, () => onchanged()));

  $effect(() => {
    repository.start();
    // The view: the one loaded last at once, loaded again behind
    void loadView();
    return () => repository.stop();
  });

  const view = $derived(cache.views.get(id) ?? null);
  const running = $derived(entry ? !entry.finished : true);
  const parts = $derived(SESSION_PARTS.filter((one) => one !== 'blocked' || running));
  const shown = $derived(parts.includes(part) ? part : parts[0]!);
</script>

<SessionState
  {actions}
  {administrator}
  {view}
  {problem}
  lines={overview ? Array.from(overview.stateLines(t(), id)) : []}
  {running}
  server={repository.state ?? overviewServer(overview, id) ?? null}
  serverProblem={repository.problem}
  log={repository.log}
  {now}
  {onspoiler}
  {ondashboard}
/>
<Tabs
  id={tabs}
  label={t().panel.parts}
  options={parts.map((value) => ({
    value,
    label: value === 'blocked' ? t().sessionAdmin.blockedSection : t().panel.part[value],
    count: value === 'files' ? logs.troubles : 0,
  }))}
  selected={shown}
  onselect={onpart}
/>
<TabPanel {tabs} value="people" active={shown === 'people'}>
  <PeopleSection {app} {id} {now} />
  <SlotsSection {app} {id} {view} onsaved={() => void loadView()} />
</TabPanel>
<TabPanel {tabs} value="cheats" active={shown === 'cheats'}>
  <CheatSection
    {app}
    {id}
    server={repository.state ?? overviewServer(overview, id) ?? null}
    {cache}
    playthrough={entry?.spoilerReady !== false}
    {deps}
  />
</TabPanel>
{#if running}
  <TabPanel {tabs} value="blocked" active={shown === 'blocked'}>
    <BlockedSection {app} {id} {deps} />
  </TabPanel>
{/if}
<TabPanel {tabs} value="files" active={shown === 'files'} ahead>
  <SpoilerRunSection {app} {id} base="manage" {logs} {deps} />
  <LogicSection {app} {id} {administrator} {logs} {deps} />
  <MinecraftSection {app} {id} {administrator} {logs} {deps} />
  <PatchFilesSection {app} {id} />
</TabPanel>
<TabPanel {tabs} value="logs" active={shown === 'logs'}>
  <ConsoleSection {actions} />
  <LogSection log={repository.log} {logs} />
</TabPanel>
