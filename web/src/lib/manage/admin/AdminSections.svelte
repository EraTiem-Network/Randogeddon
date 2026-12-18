<!--
  The Administrators' sections below the finished sessions (manage/Admin.kt's AdminView): the accounts with the
  settings for everyone, the APWorlds, the game icons, the tracker packs, the versions; nothing for anyone else (not
  even a request). [onchanged]: the panel's list asked for again (an account invited or changed); [ondashboard]: a
  session's dashboard (from an account's panel). [deps]: the panel's timers (an upload's pills going by themselves).
-->
<script lang="ts">
  import type { Requester } from '#lib/app/call.ts';
  import { browserPanelDeps, type PanelDeps } from '../manage.svelte.ts';
  import type { Wait } from './admin.svelte.ts';
  import ApworldsSection from './ApworldsSection.svelte';
  import GameIconsSection from './GameIconsSection.svelte';
  import type { ImageTools } from './images.ts';
  import TrackerPacksSection from './TrackerPacksSection.svelte';
  import UsersSection from './UsersSection.svelte';
  import VersionsSection from './VersionsSection.svelte';

  let {
    app,
    administrator,
    onchanged,
    ondashboard,
    deps = browserPanelDeps,
    images,
  }: {
    app: Requester;
    administrator: boolean;
    onchanged: () => void;
    ondashboard: (id: string) => void;
    deps?: PanelDeps;
    /** A game icon's picture measured and compacted (the browser's; the tests' own). */
    images?: ImageTools;
  } = $props();

  const wait: Wait = (ms) => new Promise((resolve) => deps.setTimeout(resolve, ms));
</script>

{#if administrator}
  <UsersSection {app} {onchanged} {ondashboard} />
  <ApworldsSection {app} {wait} />
  <GameIconsSection {app} {images} />
  <TrackerPacksSection {app} {wait} />
  <VersionsSection {app} />
{/if}
