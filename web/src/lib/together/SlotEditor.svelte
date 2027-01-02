<!--
  A slot set up: its game, its name, and its options, in the form or as a YAML: the game's template with what the form
  sets. Once the text is changed or a YAML uploaded, that text is the slot's own: the form shows what it sets and writes
  into it. [slot]: the one changed, `null`: a new one, [owner]'s (`null`: one's own). Left with changes: asked
  once more.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { GamesState } from '#lib/games/games.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    canBeSlot,
    changedOptions,
    draftSlotBody,
    formYaml,
    gamesHash,
    hue,
    initials,
    namedTemplate,
    newSessionLimits,
    pickProblem,
    slotFormReady,
    slotNameProblem,
    yamlForm,
    yamlHead,
    yamlWith,
    type DraftPersonRow,
    type DraftSlot,
    type SlotForm,
  } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import FilePicker from '#lib/ui/FilePicker.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import SearchableSelect from '#lib/ui/SearchableSelect.svelte';
  import Segments from '#lib/ui/Segments.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TextArea from '#lib/ui/TextArea.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import { builds } from '#lib/ui/motion.ts';
  import OptionForm from './OptionForm.svelte';
  import type { Together } from './together.svelte.ts';

  let {
    app,
    together,
    slot,
    owner,
    onclose,
  }: {
    app: Requester;
    together: Together;
    slot: DraftSlot | null;
    owner: DraftPersonRow | null;
    onclose: () => void;
  } = $props();

  /** As much as one of the YAMLs of a session may have. */
  const MOST_BYTES = Math.min(newSessionLimits().yamlBytes, 1024 * 1024);

  const games = untrack(() => new GamesState(app));
  const first = untrack<SlotForm>(() => slot?.form ?? { name: slot?.name ?? '', game: slot?.game ?? '', options: {} });
  let form = $state.raw<SlotForm>(first);
  let mode = $state<'form' | 'yaml'>(untrack(() => (slot && !slot.form ? 'yaml' : 'form')));
  /** The slot's own YAML; `null`: it is the form's. */
  let own = $state(untrack(() => (slot && !slot.form ? (slot.yaml ?? '') : null)));
  let fileName = $state(untrack(() => `${slot?.name ?? 'slot'}.yaml`));
  let changed = $state(false);
  let leaving = $state(false);
  let problem = $state<string | null>(null);
  let picker: FilePicker | undefined = $state();

  const w = $derived(t().together);
  const nameProblem = $derived(slotNameProblem(t(), form.name));
  const guide = $derived(games.guide?.game === form.game ? games.guide : null);
  const yaml = $derived(own ?? (form.game === '' ? '' : formYaml(form, guide?.template ?? '')));
  /** What the form can show of the slot's own YAML. */
  const shown = $derived(own === null || !guide ? null : yamlForm(own, guide));
  /** The file the server lacks to generate the slot's game. */
  const needsFile = $derived(games.index?.games.find(({ game }) => game === form.game)?.needsFile ?? null);
  const ready = $derived(needsFile === null && (own === null ? slotFormReady(form) : own.trim() !== ''));
  const options = $derived(
    (games.index?.games ?? [])
      .filter(({ game }) => canBeSlot(game))
      .map(({ game, about, needsFile }) => ({
        value: game,
        label: game,
        detail: needsFile === null ? (about.split('\n')[0] ?? '') : t().games.needsRom,
        off: needsFile !== null,
        chip: { initials: initials(game), hue: hue(game), game },
      })),
  );

  $effect(() => untrack(() => void games.load()));
  $effect(() => {
    const game = form.game;
    if (game !== '') untrack(() => void games.open(game));
  });

  // The form follows the slot's own YAML
  $effect(() => {
    const text = own;
    if (text === null) return;
    const head = yamlHead(text);
    const read = shown?.form;
    untrack(() => (form = read ?? { name: head?.name ?? form.name, game: head?.game ?? '', options: {} }));
  });

  function set(next: SlotForm) {
    changed = true;
    // Another game: nothing of the text is its
    if (own !== null && next.game !== form.game) own = null;
    if (own !== null) own = yamlWith(own, next.name, guide ? changedOptions(form, next, guide) : {}) ?? own;
    else form = next;
  }

  function write(text: string) {
    own = text;
    changed = true;
  }

  async function save() {
    if (!ready || together.busy) return;
    const content = own === null ? { form: { ...form, name: form.name.trim() } } : { yaml: own, fileName };
    problem = await together.change(
      slot ? 'PUT' : 'POST',
      slot ? ['slots', slot.id] : ['slots'],
      draftSlotBody(content, slot || !owner || owner.you ? null : owner.id),
    );
    // Said here, beside the button
    together.refused = null;
    if (problem === null) onclose();
  }

  function leave() {
    if (changed) leaving = true;
    else onclose();
  }
</script>

<FilePicker
  bind:this={picker}
  kind="yaml"
  accept=".yaml,.yml"
  maxBytes={MOST_BYTES}
  onproblem={(file, why) => (problem = pickProblem(t(), file, why, MOST_BYTES))}
  onpicked={([file]) => {
    if (!file) return;
    problem = null;
    fileName = file.fileName;
    write(file.content);
    mode = 'yaml';
  }}
  testid="slot-yaml-input"
/>

<div class="editor" data-testid="slot-editor" {@attach builds()}>
  <div class="head">
    <IconButton icon="BACK" label={t().dialogs.back} onclick={leave} testid="slot-back" />
    <div class="titles">
      <h1 class="title heading">{slot ? slot.name : w.newSlot}</h1>
      {#if owner && !owner.you}<p class="muted">{w.slotFor(owner.name)}</p>{/if}
    </div>
    <SmallButton onclick={() => picker?.pick()}>{w.uploadYaml}</SmallButton>
  </div>

  <div class="card basics">
    <div class="field">
      <span class="label">{w.game}</span>
      {#if games.index}
        <SearchableSelect
          {options}
          selected={form.game}
          onselect={(game) => {
            if (game !== form.game) set({ ...form, game, options: {} });
          }}
          label={w.game}
          placeholder={w.pickGame}
          minHeight={40}
          testid="slot-game"
        />
      {:else if games.indexProblem}
        <p class="problem">{games.indexProblem}</p>
        <SmallButton onclick={() => void games.load()}>{t().games.tryAgain}</SmallButton>
      {:else}
        <p class="muted">{t().games.loading}</p>
      {/if}
      {#if needsFile !== null}
        <p class="warn" data-testid="slot-needs-file">{t().games.needsFile(needsFile)}</p>
      {/if}
      {#if form.game !== ''}
        <a class="about" href={gamesHash(form.game)} target="_blank">{w.aboutGame}</a>
      {/if}
    </div>
    <div class="field">
      <span class="label">{w.slotName} <InfoTip text={w.slotNameTip} /></span>
      <span class="name" data-testid="slot-name">
        <TextField
          bind:value={() => form.name, (name) => set({ ...form, name })}
          label={w.slotName}
          minHeight={40}
          onsubmit={() => void save()}
        />
      </span>
      {#if nameProblem}<p class="problem">{nameProblem}</p>{/if}
    </div>
  </div>

  {#if form.game !== '' || own !== null}
    <span>
      <Segments
        options={[
          { value: 'form' as const, label: w.options },
          { value: 'yaml' as const, label: w.yaml },
        ]}
        selected={mode}
        onselect={(next) => (mode = next)}
        label={w.howSet}
        testid="slot-mode"
      />
    </span>
  {/if}
  {#if mode === 'yaml'}
    <p class="muted">{w.yamlNote}</p>
    <TextArea value={yaml} label={w.yaml} rows={20} mono onchange={write} testid="slot-yaml" />
    {#if guide?.template && own !== null}
      <span>
        <SmallButton onclick={() => write(namedTemplate(guide.template, form.name))}>{w.template}</SmallButton>
      </span>
    {/if}
  {:else if own !== null && form.game === ''}
    <p class="warn" data-testid="slot-yaml-only">{w.yamlOnly}</p>
  {:else if form.game !== ''}
    {#if own !== null && shown}
      <p class="muted">{w.yamlIsOwn}</p>
      {#if shown.unshown.length > 0}
        <p class="warn" data-testid="slot-unshown">{w.unshown(shown.unshown.join(', '))}</p>
      {/if}
    {/if}
    {#if guide && own !== null && !shown}
      <p class="warn" data-testid="slot-yaml-only">{w.yamlOnly}</p>
    {:else if guide}
      {#key guide.game}<OptionForm {guide} {form} onchange={set} />{/key}
    {:else if games.guideProblem}
      <p class="problem">{games.guideProblem}</p>
    {:else}
      <p class="muted">{t().games.loadingGame}</p>
    {/if}
  {/if}

  <div class="card foot">
    {#if problem}<p class="problem" role="alert" data-testid="slot-problem">{problem}</p>{/if}
    {#if leaving}
      <Confirm
        question={w.discardQuestion}
        yes={w.yesDiscard}
        danger
        onyes={onclose}
        oncancel={() => (leaving = false)}
        testid="slot-discard"
      />
    {:else}
      <span class="buttons">
        <span data-testid="slot-save">
          <Button enabled={ready && !together.busy} onclick={() => void save()}>{w.save}</Button>
        </span>
        <SmallButton onclick={leave}>{w.cancel}</SmallButton>
      </span>
    {/if}
  </div>
</div>

<style>
  .editor {
    display: flex;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
  }

  .head {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  .titles {
    flex: 1;
    min-width: 0;
  }

  .title {
    overflow: hidden;
    font-size: calc(20px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
  }

  .basics {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(min(280px, 100%), 1fr));
    gap: 16px;
    padding: 16px;
  }

  .field {
    display: flex;
    flex-direction: column;
    gap: 6px;
    min-width: 0;
  }

  .name {
    display: flex;
  }

  .name > :global(*) {
    flex: 1;
    min-width: 0;
  }

  .label {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .about {
    align-self: flex-start;
    color: var(--c-accent);
    font-size: calc(12.5px * var(--font-text-scale));
  }

  .muted,
  .warn,
  .problem {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.45;
  }

  .warn {
    color: var(--c-warn-text);
  }

  .problem {
    color: var(--c-trap);
  }

  /* Within reach however long the options are */
  .foot {
    position: sticky;
    bottom: 12px;
    z-index: 1;
    display: flex;
    flex-direction: column;
    gap: 8px;
    padding: 12px 16px;
  }

  .buttons {
    display: flex;
    align-items: center;
    gap: 10px;
  }
</style>
