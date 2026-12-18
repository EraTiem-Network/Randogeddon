<!--
  Every slot's files from the seed (manage/RunningSession.kt's PatchFilesSection): patches and mods, each with its
  slot, its name and size, to download (e.g. for someone who can't log in); a name the path can't carry (`.`, `..`)
  without a download.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { patchFiles, patchFilesSubtitle } from '#lib/shared.ts';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Mono from '#lib/ui/Mono.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import Section from '#lib/ui/Section.svelte';
  import { FilesState } from './manage.svelte.ts';

  let { app, id }: { app: Requester; id: string } = $props();

  const files = untrack(() => new FilesState(app, id));
  $effect(() => {
    void files.load();
  });

  const rows = $derived(files.files ? Array.from(patchFiles(t(), id, files.files)) : []);
</script>

{#snippet tip()}<InfoTip text="{t().sessionAdmin.filesTip} {t().connection.patchHowTo}" />{/snippet}

<Section title={t().sessionAdmin.patchFiles} subtitle={patchFilesSubtitle(t(), files.files)} actions={tip}>
  <div class="card files" data-testid="patch-files">
    {#if files.problem}<p class="problem">{files.problem}</p>{/if}
    {#if files.files && rows.length === 0}<p class="note">{t().sessionAdmin.noPatchFiles}</p>{/if}
    {#each rows as file, i (i)}
      <div class="file" data-testid="patch-file">
        <Pill text={file.slot} color={file.hue} />
        <span class="name"><Mono text={file.name} /></span>
        <span class="size">{file.size}</span>
        {#if file.path}
          <a class="small-button press hand" href={file.path} download={file.name}>{t().connection.download}</a>
        {/if}
      </div>
    {/each}
  </div>
</Section>

<style>
  .files {
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 16px;
  }

  .file {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .name {
    flex: 1;
    min-width: 0;
    overflow-wrap: anywhere;
  }

  .size {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .note {
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
  }

  /* A download as a small button (ui/Icons.kt's SmallButton) that is a link */
  .small-button {
    display: inline-flex;
    flex: none;
    align-items: center;
    padding: 4px 10px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
    color: var(--c-accent);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-decoration: none;
    white-space: nowrap;
  }
</style>
