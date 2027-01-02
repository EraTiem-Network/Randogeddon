<!--
  The new session's form: while it generates, the generation (Generating.svelte); otherwise how the last one ended
  (GenerationEnd.svelte), then the YAMLs (picked, checked, removed: asked once more) or an Administrator's seed from
  elsewhere, what was refused and what's wrong; once there are slots the players' step (the locks: LockSettings.svelte;
  each slot's row), the options by topic (OptionGroups.svelte), and *Generate and start* ([id]: the session's ID; it
  waits for [view]'s `canGenerate`), a refusal below it. What it shows is lib/shared's ([view]); the state and the
  requests [session]'s.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { newSessionTexts, newSessionTips, removeQuestion, type NewSessionViewJs } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import FilePicker from '#lib/ui/FilePicker.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Generating from './Generating.svelte';
  import GenerationEnd from './GenerationEnd.svelte';
  import GenerationError from './GenerationError.svelte';
  import LockSettings from './LockSettings.svelte';
  import { limits, type NewSession } from './newsession.svelte.ts';
  import OptionGroups from './OptionGroups.svelte';
  import SlotRow from './SlotRow.svelte';
  import YamlChip from './YamlChip.svelte';

  let { session, view, id, now }: { session: NewSession; view: NewSessionViewJs; id: string; now: number } = $props();

  let yamlPicker: FilePicker | undefined = $state();
  let seedPicker: FilePicker | undefined = $state();

  const s = $derived(t().sessionAdmin);
  const n = $derived(newSessionTexts(t()));
  const tips = $derived(newSessionTips(t()));
  const removal = $derived(
    session.removing === null ? null : removeQuestion(t(), session.removing || null, session.form.yamlCount),
  );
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
  <GenerationEnd {session} />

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
      <span class="step">{n.stepPlayers}</span>
      <InfoTip text={tips.players} />
    </div>
    <p class="small muted">{n.playersHint}</p>
    <LockSettings {session} {view} />
    <div class="slots">
      {#each view.slots as row (row.name)}
        <SlotRow {row} {session} />
      {/each}
    </div>

    <p class="step">{n.stepOptions}</p>
    <div class="groups">
      <OptionGroups {session} {view} inset />
    </div>
    {#if view.noRelease != null}<p class="trap" data-testid="new-no-release">{view.noRelease}</p>{/if}
    {#if view.unplayed != null}<p class="warn" data-testid="new-unplayed">{view.unplayed}</p>{/if}
    <div class="buttons">
      <span data-testid="new-generate">
        <Button enabled={view.canGenerate} onclick={() => void session.generate(id)}>{view.generate}</Button>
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
    color: var(--c-warn-text);
  }

  .small {
    font-size: calc(12px * var(--font-text-scale));
  }

  .slots {
    display: contents;
  }

  .groups {
    display: flex;
    flex-direction: column;
    gap: 8px;
    min-width: 0;
  }
</style>
