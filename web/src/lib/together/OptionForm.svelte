<!--
  A game's options as a form, by their groups, each with what it does (its world's words) in its ⓘ: a preset to start
  from, a search, or only what is changed. A group folds (one its world folds starts folded). [onchange]: the form as
  changed.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { SvelteSet } from 'svelte/reactivity';
  import Markdown from '#lib/games/Markdown.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    findOptions,
    isChanged,
    readNote,
    unknownOptions,
    withOption,
    withoutUnknown,
    withPreset,
    type GameGuideJs,
    type SlotForm,
  } from '#lib/shared.ts';
  import Check from '#lib/ui/Check.svelte';
  import FoldRow from '#lib/ui/FoldRow.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Select from '#lib/ui/Select.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import OptionInput from './OptionInput.svelte';

  let {
    guide,
    form,
    onchange,
  }: { guide: GameGuideJs; form: SlotForm; onchange: (form: SlotForm) => void } = $props();

  let query = $state('');
  let changedOnly = $state(false);
  let preset = $state<string | null>(null);
  const folded = new SvelteSet(
    untrack(() => guide.groups.filter(({ collapsed }) => collapsed).map(({ name }) => name)),
  );

  const w = $derived(t().together);
  const unknown = $derived(unknownOptions(form, guide));
  const changed = $derived(Object.keys(form.options).length);
  const found = $derived(
    findOptions(guide.groups, query)
      .map((group) => ({
        ...group,
        options: changedOnly ? group.options.filter((option) => isChanged(form, option)) : group.options,
      }))
      .filter(({ options }) => options.length > 0),
  );
  const searching = $derived(query.trim() !== '' || changedOnly);
  const presets = $derived([
    { value: null, label: t().games.noPreset },
    ...guide.presets.map(({ name }) => ({ value: name, label: name })),
  ]);

  function pick(name: string | null) {
    preset = name;
    onchange(withPreset(form, guide, name));
  }
</script>

<p class="muted">{w.optionsNote}</p>
<div class="tools">
  {#if guide.presets.length > 0}
    <span class="muted">{t().games.preset}</span>
    <Select
      options={presets}
      selected={preset}
      onselect={pick}
      label={t().games.preset}
      minHeight={34}
      maxLabel={220}
      testid="option-preset"
    />
  {/if}
  <span class="search">
    <TextField
      bind:value={query}
      placeholder={t().games.findOption}
      label={t().games.findOption}
      clearable
      minHeight={34}
    />
  </span>
  {#if changed > 0 || changedOnly}
    <span data-testid="options-changed"><Check label={w.changedOnly(changed)} bind:checked={changedOnly} /></span>
  {/if}
</div>
{#if unknown.length > 0}
  <div class="tools" data-testid="options-unknown">
    <span class="warn">{w.unknownOptions(unknown.join(', '))}</span>
    <SmallButton onclick={() => onchange(withoutUnknown(form, guide))}>{w.dropThem}</SmallButton>
  </div>
{/if}
{#if guide.groups.length === 0}
  <p class="muted">{t().games.noOptions}</p>
{:else if found.length === 0}
  <p class="muted">{t().common.nothingFound}</p>
{/if}
{#each found as group (group.name)}
  {@const open = searching || !folded.has(group.name)}
  <section class="card" data-testid="option-group">
    <FoldRow
      {open}
      ontoggle={() => {
        if (!folded.delete(group.name)) folded.add(group.name);
      }}
    >
      <span class="group">{group.name}</span>
      <span class="muted">{t().number(group.options.length)}</span>
    </FoldRow>
    {#if open}
      <div class="options">
        {#each group.options as option (option.name)}
          {@const own = isChanged(form, option)}
          <div class="option" class:own data-testid="form-option" data-option={option.name}>
            <div class="name-row">
              <span class="name">{option.label}</span>
              {#if option.text}
                <InfoTip><Markdown blocks={readNote(option.text)} base={null} testid="option-text" /></InfoTip>
              {/if}
              {#if own}
                <SmallButton
                  onclick={() => {
                    const { [option.name]: _dropped, ...options } = form.options;
                    onchange({ ...form, options });
                  }}>{w.backToDefault}</SmallButton
                >
              {/if}
            </div>
            <OptionInput {form} {option} onchange={(value) => onchange(withOption(form, option, value))} />
          </div>
        {/each}
      </div>
    {/if}
  </section>
{/each}

<style>
  .tools {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px 12px;
  }

  .search {
    display: flex;
    flex: 1 1 200px;
    min-width: 0;
  }

  .search > :global(*) {
    flex: 1;
  }

  .group {
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 700;
  }

  .muted,
  .warn {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.45;
  }

  .warn {
    color: var(--c-warn-text);
  }

  .options {
    display: flex;
    flex-direction: column;
    padding: 0 16px 8px;
  }

  .option {
    display: flex;
    flex-direction: column;
    gap: 8px;
    margin: 0 -8px;
    padding: 12px 8px;
    border-top: 1px solid var(--c-border);
  }

  /* One changed stands out among the defaults */
  .option.own {
    box-shadow: inset 3px 0 0 var(--c-accent);
  }

  .name-row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 4px 10px;
  }

  .name {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }
</style>
