<!--
  The new session's form: while it generates, the generation (Generating.svelte); otherwise how the last one ended
  (cancelled, lost, or failed with why and its output, to read or download, and *Back to the form*), then the YAMLs
  (picked, checked, removed: asked once more) or an Administrator's seed from elsewhere, what was refused and what's
  wrong; once there are slots the players' step (the locks, how many start open, each slot's row), the options, and
  *Generate and start* ([id]: the session's ID; it waits for [view]'s `canGenerate`), a refusal below it. What it shows
  is lib/shared's ([view]); the state and the requests [session]'s.
-->
<script lang="ts">
  import { download } from '#lib/app/download.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    creationLogFile,
    newSessionTexts,
    newSessionTips,
    removeQuestion,
    type NewSessionViewJs,
  } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Check from '#lib/ui/Check.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import FilePicker from '#lib/ui/FilePicker.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Select from '#lib/ui/Select.svelte';
  import StepSlider from '#lib/ui/StepSlider.svelte';
  import Generating from './Generating.svelte';
  import GenerationError from './GenerationError.svelte';
  import GenerationLog from './GenerationLog.svelte';
  import Labeled from './Labeled.svelte';
  import { limits, type NewSession } from './newsession.svelte.ts';
  import SlotRow from './SlotRow.svelte';
  import YamlChip from './YamlChip.svelte';

  let {
    session,
    view,
    id,
    now,
    ongenerate = () => void session.generate(id),
  }: {
    session: NewSession;
    view: NewSessionViewJs;
    id: string;
    now: number;
    /** Another request than a new session's own. */
    ongenerate?: () => void;
  } = $props();

  let yamlPicker: FilePicker | undefined = $state();
  let seedPicker: FilePicker | undefined = $state();

  const s = $derived(t().sessionAdmin);
  const n = $derived(newSessionTexts(t()));
  const tips = $derived(newSessionTips(t()));
  const removal = $derived(
    session.removing === null ? null : removeQuestion(t(), session.removing || null, session.form.yamlCount),
  );
  const versions = $derived(view.versions ? Array.from(view.versions, (v) => ({ value: v, label: v })) : null);

  function meanings(list: ArrayLike<{ name: string; meaning: string }>) {
    return Array.from(list, (m) => ({ name: m.name, meaning: m.meaning }));
  }

  function options(choices: ArrayLike<string>) {
    return Array.from(choices, (choice) => ({ value: choice, label: choice }));
  }
</script>

<FilePicker
  bind:this={yamlPicker}
  kind="yaml"
  accept=".yaml,.yml"
  maxBytes={limits.yamlBytes}
  multiple
  onproblem={(file, problem) => session.pickFailed(file, problem, limits.yamlBytes)}
  onpicked={(files) => session.picked(files)}
  testid="new-yaml-input"
/>
<FilePicker
  bind:this={seedPicker}
  kind="seed"
  accept=".zip"
  binary
  maxBytes={limits.seedBytes}
  onproblem={(file, problem) => session.pickFailed(file, problem, limits.seedBytes)}
  onpicked={(files) => void session.seedPicked(files)}
  testid="new-seed-input"
/>

{#snippet removeConfirm()}
  {#if removal}
    {@const file = session.removing ?? ''}
    <Confirm
      question={removal.text}
      yes={removal.yes}
      danger={removal.danger}
      onyes={() => session.remove(file)}
      oncancel={() => (session.removing = null)}
      testid="new-remove-confirm"
    />
  {/if}
{/snippet}

{#if session.busy}
  <Generating {session} id={session.sentId ?? id} {now} />
{:else}
  {#if session.cancelledNote}<p class="muted" data-testid="new-cancelled">{n.generationCancelled}</p>{/if}
  {#if session.lostNote}<p class="trap" data-testid="new-lost">{n.generationLost}</p>{/if}
  {#if session.failedId != null}
    {@const failed = session.failedId}
    {#if session.error}<GenerationError message={session.error.message} detail={session.error.detail} />{/if}
    {#if session.log.size > 0}<GenerationLog log={session.log} />{/if}
    <div class="buttons">
      <span data-testid="new-download-log">
        <Button onclick={() => download(creationLogFile(failed))}>{n.downloadLog}</Button>
      </span>
      <span data-testid="new-back">
        <Button onclick={() => session.backToForm()}>{n.backToForm}</Button>
      </span>
    </div>
  {/if}

  {#if view.step !== null}
    <p class="step">{view.step}</p>
    <div class="buttons">
      {#if view.addYamls}
        <span data-testid="new-add-yamls">
          <Button
            onclick={() => {
              session.picking();
              yamlPicker?.pick();
            }}>{n.addYamls}</Button
          >
        </span>
      {/if}
      {#if view.clearAll && session.removing === null}
        <span data-testid="new-clear-all">
          <Button danger onclick={() => (session.removing = '')}>{n.clearAll}</Button>
        </span>
      {/if}
      {#if view.useSeed}
        <span data-testid="new-use-seed">
          <Button
            enabled={!session.seedChecking}
            onclick={() => {
              session.picking();
              seedPicker?.pick();
            }}>{n.useSeed}</Button
          >
        </span>
      {/if}
    </div>
  {/if}
  {#each session.pickProblems as problem, i (i)}<p class="trap" data-testid="new-pick-problem">{problem}</p>{/each}
  {#if session.seedChecking}<p class="muted" data-testid="new-seed-checking">{n.seedChecking}</p>{/if}
  {#if view.seed}
    <div class="chips">
      <YamlChip
        fileName={view.seed.file}
        remove={s.removeItem(view.seed.file)}
        onremove={() => session.removeSeed()}
      />
    </div>
    <p class="text" data-testid="new-seed-found">{view.seed.found}</p>
    <p class="small muted">{view.seed.notes}</p>
    {#if view.seed.noSpoiler != null}<p class="small warn">{view.seed.noSpoiler}</p>{/if}
  {/if}
  {#if session.removing === ''}{@render removeConfirm()}{/if}
  {#if view.chips.length > 0}
    <div class="chips">
      {#each view.chips as chip (chip.fileName)}
        <YamlChip
          fileName={chip.fileName}
          games={chip.games ?? null}
          remove={chip.remove}
          onremove={() => (session.removing = chip.fileName)}
        />
      {/each}
    </div>
  {/if}
  {#if session.removing}{@render removeConfirm()}{/if}
  {#each view.refused as line, i (i)}<p class="trap" data-testid="new-refused">{line}</p>{/each}
  {#each view.problems as line, i (i)}<p class="trap" data-testid="new-problem">{line}</p>{/each}
  {#if view.missing != null}<p class="warn" data-testid="new-missing">{view.missing}</p>{/if}

  {#if view.slots.length > 0}
    <div class="titled">
      <span class="step">{view.stepSlots}</span>
      {#if view.slotsHint !== null}<InfoTip text={tips.players} />{/if}
    </div>
    {#if view.slotsHint !== null}<p class="small muted">{view.slotsHint}</p>{/if}
    {#if view.locks}
      <span class="hook lone" data-testid="new-locks">
        <Check
          label={view.locks.label}
          checked={view.locks.checked}
          tip={view.locks.tip ?? undefined}
          controlled
          onchange={(on) => (session.form = session.form.withLocks(on))}
        />
      </span>
      {#if view.bar}
        {@const bar = view.bar}
        <div class="bar" data-testid="new-open-bar">
          <span class="muted nowrap">{n.startOpen}</span>
          <InfoTip text={tips.openSlots} />
          {#if bar.slider}
            <span class="end">{bar.first}</span>
            <StepSlider
              value={bar.value}
              first={bar.first}
              last={bar.last}
              label={n.startOpen}
              onchange={(count) => (session.form = session.form.withOpenCount(count))}
              testid="new-open-slider"
            />
            <span class="end">{bar.last}</span>
          {:else}
            <span class="grow"></span>
          {/if}
          <span class="count" data-testid="new-open-count">{bar.text}</span>
        </div>
        {#if view.byChance}
          {@const byChance = view.byChance}
          <span class="hook lone" data-testid="new-by-chance">
            <Check
              label={byChance.label}
              checked={byChance.checked}
              tip={byChance.tip ?? undefined}
              controlled
              onchange={(on) => (session.form = session.form.withCheck(byChance.key, on))}
            />
          </span>
        {/if}
      {/if}
      {#each view.lonely as line, i (i)}<p class="small trap" data-testid="new-lonely">{line}</p>{/each}
    {/if}
    <div class="slots">
      {#each view.slots as row (row.name)}
        <SlotRow {row} {session} />
      {/each}
    </div>

    <p class="step">{view.stepOptions}</p>
    <div class="flow">
      {#each view.checks as check (check.key)}
        <span class="hook" data-testid="new-check-{check.key}">
          <Check
            label={check.label}
            checked={check.checked}
            tip={check.tip ?? undefined}
            controlled
            onchange={(on) => (session.form = session.form.withCheck(check.key, on))}
          />
        </span>
      {/each}
    </div>
    {#if view.lockNumbers.length > 0 || view.accessibility}
      <div class="flow">
        {#each view.lockNumbers as number (number.key)}
          <Labeled
            label={number.label}
            tip={number.tip ?? null}
            number={number.value}
            onnumber={(value) => (session.form = session.form.withNumber(number.key, value))}
            testid="new-number-{number.key}"
          />
        {/each}
        {#if view.accessibility}
          {@const select = view.accessibility}
          <Labeled label={select.label} tip={select.tip} meanings={meanings(select.meanings)}>
            <Select
              options={options(select.choices)}
              selected={select.value}
              onselect={(value) => (session.form = session.form.withSelect(select.key, value))}
              label={select.label}
              minHeight={34}
              testid="new-select-{select.key}"
            />
          </Labeled>
        {/if}
      </div>
    {/if}
    <div class="flow">
      {#each view.hintNumbers as number (number.key)}
        <Labeled
          label={number.label}
          tip={number.tip ?? null}
          number={number.value}
          onnumber={(value) => (session.form = session.form.withNumber(number.key, value))}
          testid="new-number-{number.key}"
        />
      {/each}
      {#each view.selects as select (select.key)}
        <Labeled label={select.label} tip={select.tip} meanings={meanings(select.meanings)}>
          <Select
            options={options(select.choices)}
            selected={select.value}
            onselect={(value) => (session.form = session.form.withSelect(select.key, value))}
            label={select.label}
            minHeight={34}
            testid="new-select-{select.key}"
          />
        </Labeled>
      {/each}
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
    </div>
    {#if view.gameVersions.length > 0}
      <div class="flow middle" data-testid="new-game-versions">
        <span class="titled">
          <span class="muted">{n.gameVersions}</span>
          <InfoTip text={tips.gameVersions} />
        </span>
        {#each view.gameVersions as one (one.game)}
          <Labeled label={one.game}>
            <Select
              options={one.options}
              selected={one.picked}
              onselect={(hash) => (session.form = session.form.withGameVersion(one.game, hash))}
              label={one.game}
              minHeight={34}
              testid="new-game-version"
            />
          </Labeled>
        {/each}
      </div>
    {/if}
    {#if view.plando.length > 0}
      <div class="flow middle">
        <span class="titled">
          <span class="muted">{n.plando}</span>
          <InfoTip text={tips.plando} />
        </span>
        {#each view.plando as check (check.key)}
          <span class="hook" data-testid="new-check-{check.key}">
            <Check
              label={check.label}
              checked={check.checked}
              controlled
              onchange={(on) => (session.form = session.form.withCheck(check.key, on))}
            />
          </span>
        {/each}
      </div>
    {/if}
    {#if view.generation.length > 0}
      <div class="flow middle">
        <span class="muted">{n.generation}</span>
        {#each view.generation as check (check.key)}
          <span class="hook" data-testid="new-check-{check.key}">
            <Check
              label={check.label}
              checked={check.checked}
              tip={check.tip ?? undefined}
              controlled
              onchange={(on) => (session.form = session.form.withCheck(check.key, on))}
            />
          </span>
        {/each}
      </div>
    {/if}
    {#if view.noRelease != null}<p class="trap" data-testid="new-no-release">{view.noRelease}</p>{/if}
    {#if view.unplayed != null}<p class="warn" data-testid="new-unplayed">{view.unplayed}</p>{/if}
    <div class="buttons">
      <span data-testid="new-generate">
        <Button enabled={view.canGenerate} onclick={ongenerate}>{view.generate}</Button>
      </span>
    </div>
    {#if session.failedId == null && session.error}
      <GenerationError message={session.error.message} detail={session.error.detail} />
    {/if}
  {/if}
{/if}

<style>
  .step {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .titled {
    display: inline-flex;
    align-items: center;
    gap: 6px;
  }

  .buttons {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .chips {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .text {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .muted,
  .trap,
  .warn {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .muted {
    color: var(--c-muted);
  }

  .trap {
    color: var(--c-trap);
  }

  .warn {
    color: var(--c-warn);
  }

  .small {
    font-size: calc(12px * var(--font-text-scale));
  }

  /* On a line of its own: room for the slider on a phone */
  .bar {
    display: flex;
    align-items: center;
    gap: 8px;
    width: 100%;
    max-width: 480px;
    min-height: var(--field-h);
  }

  .nowrap {
    white-space: nowrap;
  }

  .end {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .grow {
    flex: 1;
  }

  .count {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .slots {
    display: contents;
  }

  .flow {
    display: flex;
    flex-wrap: wrap;
    gap: 8px 16px;
  }

  .flow.middle {
    align-items: center;
  }

  /* A check box's test hook as a flex box: as a block, its line (the page's 14 px at 1.4) would make the box
     4 px taller than the check box in it */
  .hook {
    display: flex;
  }

  .lone {
    align-self: flex-start;
  }
</style>
