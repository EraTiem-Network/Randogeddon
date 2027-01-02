<!--
  The options of a new session's form by topic, each a group that folds (FoldGroup.svelte) with what is set in it as its
  line: the hints (how they are got, the numbers of that way, automatic and cheat hints; open while that can't be),
  release and collect, and the generation (Archipelago's release, older APWorlds, Plando, balancing, race mode).
  [inset]: inside a card. What it shows is lib/shared's ([view]); every change goes to [session]'s form.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import {
    newSessionTexts,
    newSessionTips,
    type CheckViewJs,
    type NewSessionViewJs,
    type SelectViewJs,
  } from '#lib/shared.ts';
  import Check from '#lib/ui/Check.svelte';
  import FoldGroup from '#lib/ui/FoldGroup.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Segments from '#lib/ui/Segments.svelte';
  import Select from '#lib/ui/Select.svelte';
  import Labeled from './Labeled.svelte';
  import type { NewSession } from './newsession.svelte.ts';

  let { session, view, inset = false }: { session: NewSession; view: NewSessionViewJs; inset?: boolean } = $props();

  let hints = $state(false);
  let release = $state(false);
  let generation = $state(false);

  const n = $derived(newSessionTexts(t()));
  const tips = $derived(newSessionTips(t()));
  const versions = $derived(view.versions ? Array.from(view.versions, (v) => ({ value: v, label: v })) : null);
</script>

{#snippet check(one: CheckViewJs)}
  <span class="hook" data-testid="new-check-{one.key}">
    <Check
      label={one.label}
      checked={one.checked}
      tip={one.tip ?? undefined}
      controlled
      onchange={(on) => (session.form = session.form.withCheck(one.key, on))}
    />
  </span>
{/snippet}

{#snippet select(one: SelectViewJs)}
  <Labeled label={one.label} tip={one.tip} meanings={Array.from(one.meanings)} above>
    <Select
      options={Array.from(one.choices, (choice) => ({ value: choice, label: choice }))}
      selected={one.value}
      onselect={(value) => (session.form = session.form.withSelect(one.key, value))}
      label={one.label}
      minHeight={34}
      testid="new-select-{one.key}"
    />
  </Labeled>
{/snippet}

<FoldGroup
  title={view.hintMode.label}
  summary={view.summaries.hints}
  alert={view.hintProblem !== null}
  bind:open={() => hints || view.hintProblem !== null, (open) => (hints = open)}
  {inset}
  testid="new-group-hints"
>
  <div class="line">
    <Segments
      options={Array.from(view.hintMode.options)}
      selected={view.hintMode.value}
      onselect={(mode) => (session.form = session.form.withHintMode(mode))}
      label={view.hintMode.label}
      testid="new-hint-mode"
    />
    <InfoTip text={view.hintMode.tip} options={Array.from(view.hintMode.meanings)} />
  </div>
  {#if view.hintProblem}<p class="trap" data-testid="new-hint-problem">{view.hintProblem}</p>{/if}
  {#if view.hintNumbers.length > 0}
    <div class="grid">
      {#each view.hintNumbers as number (number.key)}
        <Labeled
          label={number.label}
          tip={number.tip ?? null}
          number={number.value}
          onnumber={(value) => (session.form = session.form.withNumber(number.key, value))}
          above
          testid="new-number-{number.key}"
        />
      {/each}
    </div>
  {/if}
  <div class="line">
    {#each view.hintChecks as one (one.key)}{@render check(one)}{/each}
  </div>
</FoldGroup>

<FoldGroup
  title={n.releaseAndCollect}
  summary={view.summaries.release}
  bind:open={release}
  {inset}
  testid="new-group-release"
>
  <div class="grid">
    {#each view.selects as one (one.key)}{@render select(one)}{/each}
  </div>
</FoldGroup>

<FoldGroup
  title={n.generation}
  summary={view.summaries.generation}
  bind:open={generation}
  {inset}
  testid="new-group-generation"
>
  <div class="line">
    {#if versions}
      <Labeled label={n.archipelago} tip={view.versionTip}>
        <Select
          options={versions}
          selected={session.form.version ?? ''}
          onselect={(version) => session.setVersion(version)}
          label={n.archipelago}
          minHeight={34}
          testid="new-version"
        />
      </Labeled>
    {:else if view.versionLabel != null}
      <Labeled label={view.versionLabel} tip={view.versionTip} testid="new-version-label" />
    {/if}
    {#each view.generation as one (one.key)}{@render check(one)}{/each}
  </div>
  {#if view.gameVersions.length > 0}
    <div class="part" data-testid="new-game-versions">
      <span class="titled">
        <span class="title">{n.gameVersions}</span>
        <InfoTip text={tips.gameVersions} />
      </span>
      <div class="grid">
        {#each view.gameVersions as one (one.game)}
          <Labeled label={one.game} above>
            <Select
              options={Array.from(one.options)}
              selected={one.picked}
              onselect={(hash) => (session.form = session.form.withGameVersion(one.game, hash))}
              label={one.game}
              minHeight={34}
              testid="new-game-version"
            />
          </Labeled>
        {/each}
      </div>
    </div>
  {/if}
  {#if view.plando.length > 0}
    <div class="part">
      <span class="titled">
        <span class="title">{n.plando}</span>
        <InfoTip text={tips.plando} />
      </span>
      <div class="line">
        {#each view.plando as one (one.key)}{@render check(one)}{/each}
      </div>
    </div>
  {/if}
</FoldGroup>

<style>
  .line {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px 24px;
  }

  /* Each option under its words, in columns as the page has room for */
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(min(100%, 200px), 1fr));
    align-items: end;
    gap: 12px 24px;
  }

  .part {
    display: flex;
    flex-direction: column;
    gap: 8px;
    min-width: 0;
  }

  .titled {
    display: inline-flex;
    align-items: center;
    gap: 6px;
  }

  .title {
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .trap {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  /* A check box's test hook as a flex box: as a block, its line would make it taller than the check box in it */
  .hook {
    display: flex;
  }
</style>
