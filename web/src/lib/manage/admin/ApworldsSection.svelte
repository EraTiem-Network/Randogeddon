<!--
  The gateway's APWorlds: its Archipelago releases as pills (the one picked shows its games; the newest until then),
  then the games it can generate and serve, bundled ones and custom ones (an uploaded APWorld's chip: its games and
  version, coloured by where it comes from), with the upload, the removal (its files picked, asked once more) and a
  search on their heading's row, a toggle for each source; the ones that didn't load; other releases' uploaded files to
  try with it; the older versions still kept, deleted after a question once unused. An upload's files as pills, what would replace something asked first; what a try or a removal does, then
  what it said, until cleared.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import Icon from '#lib/icons/Icon.svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { adminTexts, releaseView } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import FilePicker from '#lib/ui/FilePicker.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import { ApworldsState, limits, type Wait } from './admin.svelte.ts';
  import UploadPills from './UploadPills.svelte';

  let { app, wait }: { app: Requester; wait?: Wait } = $props();

  const apworlds = untrack(() => new ApworldsState(app, wait));
  let picker: FilePicker | undefined = $state();
  /** The release whose games show (the newest, until another is picked). */
  let shown = $state<string | null>(null);
  let filter = $state('');
  /** The games shown: bundled, custom (from an APWorld), all. */
  let source = $state<'all' | 'bundled' | 'custom'>('all');
  // Removing: the uploaded files can be picked, and the removal is asked once more
  let removing = $state(false);
  let picked = $state.raw<string[]>([]);
  let asking = $state(false);
  /** The older version whose deletion is asked once more, by its hash. */
  let deleting = $state<string | null>(null);

  $effect(() => {
    void apworlds.load();
  });

  const a = $derived(adminTexts(t()).apworlds);
  const view = $derived((apworlds.info ? releaseView(t(), apworlds.info, shown, filter, source) : null) ?? null);
  const enabled = $derived(apworlds.busy === null);
  const allPicked = $derived(
    view !== null && view.uploaded.length === picked.length && view.uploaded.every((file) => picked.includes(file)),
  );
  const done = $derived(
    apworlds.busy === null &&
      apworlds.asking === null &&
      (apworlds.pills.length > 0 || apworlds.outcome.length > 0),
  );

  function stopRemoving() {
    removing = false;
    picked = [];
    asking = false;
  }

  function toggle(file: string) {
    picked = picked.includes(file) ? picked.filter((one) => one !== file) : [...picked, file];
  }

  function remove() {
    if (!view) return;
    const release = view.version;
    const chosen = view.uploaded.filter((file) => picked.includes(file));
    stopRemoving();
    void apworlds.remove(release, chosen);
  }

  function upload() {
    apworlds.picking();
    picker?.pick();
  }
</script>

<FilePicker
  bind:this={picker}
  kind="apworld"
  accept=".apworld"
  binary
  maxBytes={limits.apworldBytes}
  multiple
  onproblem={(file, problem) => apworlds.pickProblem(file, problem)}
  onpicked={(files) => {
    if (view) void apworlds.upload(view.version, files);
  }}
  testid="admin-apworld-file"
/>

<Section title={a.title} subtitle={a.subtitle}>
  {#snippet actions()}<InfoTip text={a.tip} />{/snippet}
  <div class="card apworlds" data-testid="admin-apworlds">
    {#if apworlds.problem}<p class="line trap">{apworlds.problem}</p>{/if}
    <!-- A try or a removal says what it does; an upload has its pills. Not while an upload waits for its answer -->
    {#if apworlds.busy !== null && apworlds.asking === null && apworlds.pills.length === 0}
      <p class="line muted" data-testid="admin-apworlds-busy">{a.relisting(apworlds.busy)}</p>
    {/if}
    {#if apworlds.pills.length > 0}<UploadPills pills={apworlds.pills} />{/if}
    {#each apworlds.outcome as said, i (i)}
      <p class="line" class:ok={said.ok} class:trap={!said.ok} data-testid="admin-apworlds-said">{said.text}</p>
    {/each}
    <!-- Done: what it said goes away with a click (or by itself, after an upload without trouble) -->
    {#if done}
      <span class="row" data-testid="admin-apworlds-clear">
        <SmallButton onclick={() => apworlds.clear()}>{a.clearOutcome}</SmallButton>
      </span>
    {/if}
    {#if apworlds.asking}
      {@const held = apworlds.asking}
      <div class="column" data-testid="admin-apworlds-question">
        {#each held.about.conflictLines as line, i (i)}<p class="text">{line}</p>{/each}
        <div class="row">
          <span data-testid="admin-apworlds-replace">
            <Button danger onclick={() => held.answer(true)}>{a.replace}</Button>
          </span>
          <span data-testid="admin-apworlds-skip">
            <Button onclick={() => held.answer(false)}>{a.skip}</Button>
          </span>
        </div>
      </div>
    {/if}
    {#if apworlds.info === null}
      <p class="text muted">{apworlds.problem === null ? a.listing : '…'}</p>
    {:else if view === null}
      <p class="text trap">{a.noRelease}</p>
    {:else}
      <h3 class="heading-text">{a.supportedVersions}</h3>
      <div class="chips" role="tablist" aria-label={a.supportedVersions}>
        {#each view.pills as pill (pill.version)}
          {#if view.pills.length > 1}
            <button
              type="button"
              role="tab"
              aria-selected={pill.on}
              class="release press hand"
              class:on={pill.on}
              onclick={() => (shown = pill.version)}
              data-testid="admin-release"
            >
              {pill.version}
            </button>
          {:else}
            <span class="release" class:on={pill.on} data-testid="admin-release">{pill.version}</span>
          {/if}
        {/each}
      </div>
      {#if view.error != null}<p class="line trap">{view.error}</p>{/if}
      <!-- Its games: bundled ones as pills, the custom ones as their APWorld's chip -->
      <div class="games-head">
        <h3 class="heading-text">{view.heading}</h3>
        <InfoTip
          text={a.uploadedTip}
          options={[
            { name: a.gold, meaning: a.goldMeaning },
            { name: a.orange, meaning: a.orangeMeaning },
            { name: a.red, meaning: a.redMeaning },
            { name: a.grey, meaning: a.greyMeaning },
          ]}
        />
        <div class="tools">
          {#if enabled && !removing}
            <span data-testid="admin-apworlds-upload"><SmallButton onclick={upload}>{a.upload}</SmallButton></span>
            {#if view.uploaded.length > 0}
              <span data-testid="admin-apworlds-remove-some">
                <SmallButton onclick={() => (removing = true)}>{a.removeSome}</SmallButton>
              </span>
            {/if}
          {/if}
          <span class="search">
            <TextField bind:value={filter} placeholder={t().common.search} label={t().common.search} />
          </span>
        </div>
      </div>
      <!-- Click to show only those; again to show all -->
      <div class="row filters">
        <button
          type="button"
          role="checkbox"
          aria-checked={source === 'bundled'}
          class="source press hand"
          class:on={source === 'bundled'}
          style:--source="var(--c-muted)"
          onclick={() => (source = source === 'bundled' ? 'all' : 'bundled')}
          data-testid="admin-source-bundled"
        >
          {a.bundled}
        </button>
        <button
          type="button"
          role="checkbox"
          aria-checked={source === 'custom'}
          class="source press hand"
          class:on={source === 'custom'}
          style:--source="var(--c-key)"
          onclick={() => (source = source === 'custom' ? 'all' : 'custom')}
          data-testid="admin-source-custom"
        >
          {a.fromApworld}
        </button>
      </div>
      {#if view.noneYet}<p class="line muted">{a.noneYet}</p>{/if}
      <div class="chips">
        {#each view.chips as chip (chip.key)}
          {#if chip.file == null}
            <span class="chip bundled" data-testid="admin-apworld-chip">{chip.title}</span>
          {:else}
            {@const file = chip.file}
            {@const pickable = removing && !asking && chip.uploaded}
            {@const on = removing && chip.uploaded && picked.includes(file)}
            <Tip text={chip.tip ?? file}>
              {#if pickable}
                <button
                  type="button"
                  role="checkbox"
                  aria-checked={on}
                  class="chip custom pickable press hand"
                  class:on
                  style:--chip={chip.color}
                  onclick={() => toggle(file)}
                  data-testid="admin-apworld-chip"
                >
                  {@render chipContent(chip.title, chip.version, on)}
                </button>
              {:else}
                <span
                  class="chip custom"
                  class:on
                  class:pickable={removing && chip.uploaded}
                  style:--chip={chip.color}
                  data-testid="admin-apworld-chip"
                >
                  {@render chipContent(chip.title, chip.version, on)}
                </span>
              {/if}
            </Tip>
          {/if}
        {/each}
      </div>
      {#if removing}
        <!-- On their own lines, below the games: the question and the buttons -->
        <div class="column" data-testid="admin-apworlds-removing">
          {#if asking}
            <p class="text">{a.removeQuestion([...picked].sort().join(', '), view.version)}</p>
            <div class="row">
              <span data-testid="admin-apworlds-yes-remove">
                <Button danger onclick={remove}>{a.yesRemove}</Button>
              </span>
              <span data-testid="admin-apworlds-remove-cancel">
                <Button onclick={() => (asking = false)}>{t().common.cancel}</Button>
              </span>
            </div>
          {:else}
            <p class="line muted">{a.pickToRemove}</p>
            <div class="row wrap">
              <span data-testid="admin-apworlds-remove-count">
                <Button danger enabled={picked.length > 0} onclick={() => (asking = true)}>
                  {a.removeCount(picked.length)}
                </Button>
              </span>
              <!-- All of this release's uploaded files, or (when they all are) none -->
              <span data-testid="admin-apworlds-select">
                <Button onclick={() => (picked = allPicked ? [] : [...view.uploaded])}>
                  {allPicked ? a.selectNone : a.selectAll}
                </Button>
              </span>
              <span data-testid="admin-apworlds-picking-cancel">
                <Button onclick={stopRemoving}>{t().common.cancel}</Button>
              </span>
            </div>
          {/if}
        </div>
      {/if}
      {#each view.failed as failed, i (i)}<p class="failed">{failed}</p>{/each}
      {#if view.needsFile !== null}<p class="line muted" data-testid="admin-needs-file">{view.needsFile}</p>{/if}
      {#if view.others.length > 0}
        <h4 class="small-heading">{a.fromOtherReleases}</h4>
        {#each view.others as other (other.file)}
          <div class="other" data-testid="admin-apworld-other">
            <span class="other-line">{other.line}</span>
            {#if enabled}
              <span data-testid="admin-apworld-try">
                <SmallButton onclick={() => void apworlds.tryWith(view.version, other)}>
                  {a.tryWith(view.version)}
                </SmallButton>
              </span>
            {/if}
          </div>
        {/each}
      {/if}
      {#if view.older.length > 0}
        <div class="row older-head">
          <h4 class="small-heading">{a.olderVersions(view.older.length)}</h4>
          <InfoTip text={a.olderTip} />
        </div>
        {#each view.older as older (older.hash)}
          {#if deleting === older.hash}
            <Confirm
              question={a.deleteQuestion(older.title)}
              yes={a.yesDelete}
              danger
              onyes={() => {
                deleting = null;
                void apworlds.removeOlder(view.version, older);
              }}
              oncancel={() => (deleting = null)}
              testid="admin-apworld-delete"
            />
          {:else}
            <div class="other" data-testid="admin-apworld-older">
              <span class="other-line">{older.title} <span class="muted">{older.line}</span></span>
              {#if enabled && older.removable}
                <span data-testid="admin-apworld-delete-older">
                  <SmallButton onclick={() => (deleting = older.hash)}>{a.deleteVersion}</SmallButton>
                </span>
              {/if}
            </div>
          {/if}
        {/each}
      {/if}
    {/if}
  </div>
</Section>

{#snippet chipContent(title: string, version: string | null | undefined, on: boolean)}
  <span class="chip-title">{title}</span>
  {#if version != null}<span class="chip-version">– {version}</span>{/if}
  {#if on}<Icon name="CHECK" size={12} color="var(--chip)" />{/if}
{/snippet}

<style>
  .apworlds {
    display: flex;
    flex-direction: column;
    gap: 12px;
    padding: 16px;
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

  .row.wrap {
    flex-wrap: wrap;
  }

  .row.filters {
    gap: 6px;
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

  .heading-text {
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .chips {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .release {
    display: inline-block;
    padding: 3px 10px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--c-accent) 15%, transparent);
    color: var(--c-accent);
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .release.on {
    background-color: var(--c-accent);
    color: var(--c-on-brand);
  }

  /* The buttons and the search beside the heading, or below it where there is no room */
  .games-head {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .tools {
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
    margin-left: auto;
  }

  .search {
    display: flex;
    flex-direction: column;
    flex: 0 1 180px;
    min-width: 90px;
  }

  .source {
    display: inline-block;
    padding: 3px 9px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--source) 15%, transparent);
    color: color-mix(in srgb, var(--source) var(--ink), var(--c-text));
    font-size: calc(11.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .source.on {
    background-color: var(--source);
    color: var(--c-on-brand);
  }

  .chip {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    max-width: 100%;
    padding: 3px 10px;
    border-radius: var(--r-pill);
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .chip.bundled {
    display: inline-block;
    background-color: color-mix(in srgb, var(--c-muted) 15%, transparent);
    color: var(--c-muted);
  }

  .chip.custom {
    background-color: color-mix(in srgb, var(--chip) 15%, transparent);
    color: var(--chip);
  }

  /* While removing: an uploaded one not picked has a thin ring, a picked one a full one */
  .chip.custom.pickable {
    box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--chip) 40%, transparent);
  }

  .chip.custom.on {
    background-color: color-mix(in srgb, var(--chip) 32%, transparent);
    box-shadow: inset 0 0 0 1.5px var(--chip);
  }

  .chip-title {
    overflow: hidden;
    text-overflow: ellipsis;
  }

  .chip-version {
    color: color-mix(in srgb, var(--chip) 80%, transparent);
    font-size: calc(11.5px * var(--font-text-scale));
    font-weight: 400;
  }

  .failed {
    display: -webkit-box;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 4;
    line-clamp: 4;
    color: var(--c-trap);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .older-head {
    align-items: center;
  }

  .small-heading {
    padding-top: 4px;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .other {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .other-line {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
</style>
