<!--
  What runs now (manage/AdminUsers.kt's VersionsSection): the tracker's and the gateway's versions, this page's, and
  the Archipelago releases the gateway has; "…" until they are had, why not where they couldn't be.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { adminTexts, versionLines } from '#lib/shared.ts';
  import Section from '#lib/ui/Section.svelte';
  import { VersionsState } from './admin.svelte.ts';

  let { app }: { app: Requester } = $props();

  const versions = untrack(() => new VersionsState(app));

  $effect(() => {
    void versions.load();
  });

  const u = $derived(adminTexts(t()).users);
</script>

<Section title={u.versions} subtitle={u.versionsSubtitle}>
  <div class="card versions" data-testid="admin-versions">
    {#if versions.problem}<p class="problem">{versions.problem}</p>{/if}
    {#each versionLines(t(), versions.versions) as line, i (i)}
      <div class="line" data-testid="admin-version">
        <span class="label">{line.label}</span>
        <span class="value">{line.value}</span>
      </div>
    {/each}
  </div>
</Section>

<style>
  .versions {
    display: flex;
    flex-direction: column;
    gap: 8px;
    padding: 16px;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .line {
    display: flex;
    gap: 10px;
  }

  .label {
    width: 96px;
    flex: none;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .value {
    min-width: 0;
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    overflow-wrap: anywhere;
  }
</style>
