<!--
  The *General* tab, the Administrators': its sections as tabs of their own ([section] from the route, [onsection] goes
  to another): the accounts, the server's settings and versions, the APWorlds, the game icons, the tracker packs. Each
  asks the server when it first shows. [onchanged]: the panel's list asked for again (an account invited or changed);
  [ondashboard]: a session's dashboard (from an account's panel). [deps]: the panel's timers (an upload's pills going by
  themselves).
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { adminTexts, GENERAL_SECTIONS, type GeneralSection } from '#lib/shared.ts';
  import TabPanel from '#lib/ui/TabPanel.svelte';
  import Tabs from '#lib/ui/Tabs.svelte';
  import { browserPanelDeps, type PanelDeps } from '../manage.svelte.ts';
  import { SettingsState, type Wait } from './admin.svelte.ts';
  import ApworldsSection from './ApworldsSection.svelte';
  import GameIconsSection from './GameIconsSection.svelte';
  import type { ImageTools } from './images.ts';
  import SettingsSection from './SettingsSection.svelte';
  import TrackerPacksSection from './TrackerPacksSection.svelte';
  import UsersSection from './UsersSection.svelte';
  import VersionsSection from './VersionsSection.svelte';

  let {
    app,
    section,
    onsection,
    onchanged,
    ondashboard,
    deps = browserPanelDeps,
    images,
  }: {
    app: Requester;
    section: GeneralSection;
    onsection: (section: GeneralSection) => void;
    onchanged: () => void;
    ondashboard: (id: string) => void;
    deps?: PanelDeps;
    /** A game icon's picture measured and compacted (the browser's; the tests' own). */
    images?: ImageTools;
  } = $props();

  const tabs = $props.id();
  const wait: Wait = (ms) => new Promise((resolve) => deps.setTimeout(resolve, ms));
  /** The server's settings; an account's panel shows its limit's default too. */
  const settings = untrack(() => new SettingsState(app));

  const a = $derived(adminTexts(t()));
  const labels = $derived<Record<GeneralSection, string>>({
    users: a.users.title,
    server: t().panel.server,
    archipelago: a.apworlds.title,
    icons: a.gameIcons.title,
    packs: a.trackerPacks.title,
  });
</script>

<div class="sections" data-testid="admin-general">
  <Tabs
    id={tabs}
    label={t().panel.general}
    options={GENERAL_SECTIONS.map((value) => ({ value, label: labels[value] }))}
    selected={section}
    onselect={onsection}
  />
  <TabPanel {tabs} value="users" active={section === 'users'}>
    <UsersSection {app} {settings} {onchanged} {ondashboard} />
  </TabPanel>
  <TabPanel {tabs} value="server" active={section === 'server'}>
    <div class="beside">
      <SettingsSection {settings} />
      <VersionsSection {app} />
    </div>
  </TabPanel>
  <TabPanel {tabs} value="archipelago" active={section === 'archipelago'}>
    <ApworldsSection {app} {wait} />
  </TabPanel>
  <TabPanel {tabs} value="icons" active={section === 'icons'}>
    <GameIconsSection {app} {images} />
  </TabPanel>
  <TabPanel {tabs} value="packs" active={section === 'packs'}>
    <TrackerPacksSection {app} {wait} />
  </TabPanel>
</div>

<style>
  .sections {
    display: flex;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
  }

  /* Side by side where both fit; no wider, so a field stays near its label */
  .beside {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(min(100%, 400px), 1fr));
    align-items: start;
    gap: 16px 24px;
    max-width: 1360px;
  }
</style>
