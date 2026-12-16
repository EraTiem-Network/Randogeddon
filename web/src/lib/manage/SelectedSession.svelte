<!--
  One session's sections for its Session-Managers (manage/Admin.kt's SelectedSession), read-only: its state with its
  game server (over its stream while it is shown; its state and log kept in the panel's cache for a switch back), its
  people and slots, the sections that ask by themselves, its files, and every section's log in one place as tabs.
  One per session ({#key} around it).
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { overviewServer, type AdminOverviewJs, type ManageEntryJs } from '#lib/shared.ts';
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
    onspoiler,
    ondashboard,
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
    onspoiler: (confirmed: boolean) => void;
    ondashboard: () => void;
    deps?: PanelDeps;
  } = $props();

  const repository = untrack(() => cache.repository(id));
  const logs = new PanelLogs();
  let problem = $state<string | null>(null);

  $effect(() => {
    repository.start();
    // The view: the one loaded last at once, loaded again behind
    void cache.loadView(id).then((answer) => (problem = answer));
    return () => repository.stop();
  });

  const view = $derived(cache.views.get(id) ?? null);
</script>

<SessionState
  {view}
  {problem}
  lines={overview ? Array.from(overview.stateLines(t(), id)) : []}
  running={entry ? !entry.finished : true}
  server={repository.state ?? overviewServer(overview, id) ?? null}
  serverProblem={repository.problem}
  log={repository.log}
  {now}
  {onspoiler}
  {ondashboard}
/>
<PeopleSection {app} {id} {now} />
<SlotsSection {view} />
<SpoilerRunSection {app} {id} base="manage" {logs} {deps} />
<LogicSection {app} {id} {administrator} {logs} {deps} />
<MinecraftSection {app} {id} {administrator} {logs} {deps} />
<PatchFilesSection {app} {id} />
<LogSection log={repository.log} {logs} />
