<!--
  The tracker packs: the upload on the heading's row (a zip; one of the same pack and version is replaced only once that
  is confirmed), its pill, what a change does, what the last one said until cleared; then every pack as its card
  (PackCard.svelte), its game, variant and use set, its deletion.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { adminTexts } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import FilePicker from '#lib/ui/FilePicker.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import { limits, TrackerPacksState, type Wait } from './admin.svelte.ts';
  import PackCard from './PackCard.svelte';
  import UploadPills from './UploadPills.svelte';

  let { app, wait }: { app: Requester; wait?: Wait } = $props();

  const packs = untrack(() => new TrackerPacksState(app, wait));
  let picker: FilePicker | undefined = $state();

  $effect(() => {
    void packs.load();
  });

  const p = $derived(adminTexts(t()).trackerPacks);
  const done = $derived(
    packs.busy === null && packs.asking === null && (packs.pill !== null || packs.outcome !== null),
  );
</script>

<FilePicker
  bind:this={picker}
  kind="trackerpack"
  accept=".zip"
  binary
  maxBytes={limits.trackerPackBytes}
  onproblem={(file, problem) => packs.pickProblem(file, problem)}
  onpicked={(files) => {
    const file = files[0];
    if (file) void packs.upload(file);
  }}
  testid="admin-pack-file"
/>

<Section title={p.title} subtitle={p.subtitle}>
  {#snippet actions()}
    <InfoTip text={p.tip} />
    {#if packs.busy === null}
      <span data-testid="admin-packs-upload"><SmallButton onclick={() => picker?.pick()}>{p.upload}</SmallButton></span>
    {/if}
  {/snippet}
  <div class="card packs" data-testid="admin-packs">
    {#if packs.problem}<p class="line trap">{packs.problem}</p>{/if}
    {#if packs.list?.problem != null}<p class="line trap">{packs.list.problem}</p>{/if}
    {#if packs.pill}<UploadPills pills={[packs.pill]} />{/if}
    {#if packs.busy !== null && packs.pill === null}
      <p class="line muted" data-testid="admin-packs-busy">{packs.busy}</p>
    {/if}
    {#if packs.outcome}
      <p class="line" class:ok={packs.outcome.ok} class:trap={!packs.outcome.ok} data-testid="admin-packs-said">
        {packs.outcome.text}
      </p>
    {/if}
    {#if done}
      <span class="row" data-testid="admin-packs-clear">
        <SmallButton onclick={() => packs.clear()}>{p.clearOutcome}</SmallButton>
      </span>
    {/if}
    {#if packs.asking}
      {@const held = packs.asking}
      <div class="column" data-testid="admin-packs-question">
        <p class="text">{p.replaces(held.about.name(t()))}</p>
        <div class="row">
          <span data-testid="admin-packs-replace">
            <Button danger onclick={() => held.answer(true)}>{p.replace}</Button>
          </span>
          <span data-testid="admin-packs-skip"><Button onclick={() => held.answer(false)}>{p.skip}</Button></span>
        </div>
      </div>
    {/if}
    {#if packs.list === null}
      <p class="text muted">{packs.problem === null ? p.listing : '…'}</p>
    {:else if packs.list.packs.length === 0}
      <p class="text muted">{p.noneYet}</p>
    {:else}
      {@const list = packs.list}
      <div class="grid">
        {#each list.packs as pack (pack.id)}
          <PackCard
            {pack}
            games={Array.from(list.games)}
            release={list.release}
            enabled={packs.busy === null}
            onset={(body) => void packs.set(pack, body)}
            ondelete={() => void packs.remove(pack)}
          />
        {/each}
      </div>
    {/if}
  </div>
</Section>

<style>
  .packs {
    display: flex;
    flex-direction: column;
    gap: 12px;
    padding: 16px;
  }

  /* As many columns as fit */
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(min(100%, 480px), 1fr));
    gap: 12px;
  }

  .column {
    display: flex;
    flex-direction: column;
    gap: 8px;
  }

  .row {
    display: flex;
    gap: 8px;
  }

  .line {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .text {
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .muted {
    color: var(--c-muted);
  }

  .ok {
    color: var(--c-ok-text);
  }

  .trap {
    color: var(--c-trap);
  }
</style>
