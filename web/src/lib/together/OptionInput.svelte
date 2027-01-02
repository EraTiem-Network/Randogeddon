<!--
  How one option of a game is set, by its kind: a choice or a switch, a number on a slider and in a field (with its names
  beside it; each also drawn by chance, a number between two ends), a text, some of a few things, or lines. What the
  kinds are and make is lib/shared's (`optionField`); [onchange]: its new value.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    drawnValue,
    drawOf,
    linesValue,
    optionField,
    pickedValue,
    rangeValue,
    switchedValue,
    valueOf,
    type GameOptionJs,
    type OptionValue,
    type SlotForm,
  } from '#lib/shared.ts';
  import Check from '#lib/ui/Check.svelte';
  import NumberField from '#lib/ui/NumberField.svelte';
  import RangeSlider from '#lib/ui/RangeSlider.svelte';
  import Select from '#lib/ui/Select.svelte';
  import StepSlider from '#lib/ui/StepSlider.svelte';
  import TextArea from '#lib/ui/TextArea.svelte';
  import TextField from '#lib/ui/TextField.svelte';

  let {
    form,
    option,
    onchange,
  }: { form: SlotForm; option: GameOptionJs; onchange: (value: OptionValue) => void } = $props();

  const w = $derived(t().together);
  const field = $derived(optionField(t(), form, option));
  /** What is typed while it is no value yet (a number out of its range, a name without its value). */
  let typed = $state<string | null>(null);
  /** The same of a drawn number's ends. */
  let typedEnd = $state<{ end: 'low' | 'high'; text: string } | null>(null);

  // Set from elsewhere (a preset, back to the default): what was typed is of no interest any more
  $effect(() => {
    const value = JSON.stringify(valueOf(form, option));
    untrack(() => {
      const own = typed !== null && field.kind === 'lines' && JSON.stringify(linesValue(option, typed)) === value;
      if (!own) typed = null;
      typedEnd = null;
    });
  });

  function number(text: string) {
    const value = rangeValue(option, text);
    if (value === null) typed = text;
    else {
      typed = null;
      onchange(value);
    }
  }

  function between(low: number, high: number) {
    typedEnd = null;
    onchange(drawnValue(option, drawOf(option, valueOf(form, option))?.how ?? 'random', low, high));
  }

  /** One end typed: taken once it is a number of the range and not past the other end. */
  function end(which: 'low' | 'high', text: string, { low, high }: { low: number; high: number }) {
    const value = rangeValue(option, text);
    if (value === null || (which === 'low' ? value > high : value < low)) typedEnd = { end: which, text };
    else between(which === 'low' ? value : low, which === 'low' ? high : value);
  }

  function lines(text: string) {
    typed = text;
    const value = linesValue(option, text);
    if (value !== null) onchange(value);
  }
</script>

{#snippet picks({ picks: all, picked }: Extract<typeof field, { kind: 'range' }>)}
  <div class="row" role="group" aria-label={option.label} data-testid="option-names">
    {#each all as pick (pick.value)}
      {@const on = pick.value === picked}
      <button
        type="button"
        class="pick hand fades"
        class:on
        aria-pressed={on}
        onclick={() => onchange(pickedValue(form, option, on ? null : pick.value))}>{pick.label}</button
      >
    {/each}
  </div>
{/snippet}

{#if field.kind === 'range' && field.drawn}
  {@const { from, to, drawn } = field}
  <div class="row">
    <span class="slider">
      <RangeSlider
        low={drawn.low}
        high={drawn.high}
        first={from}
        last={to}
        labels={{ low: `${option.label}: ${w.atLeast}`, high: `${option.label}: ${w.atMost}` }}
        onchange={between}
        testid="option-range"
      />
    </span>
    <span class="ends">
      {#each ['low', 'high'] as const as which (which)}
        <NumberField
          value={typedEnd?.end === which ? typedEnd.text : String(drawn[which])}
          min={which === 'low' ? from : drawn.low}
          max={which === 'low' ? drawn.high : to}
          width={96}
          minHeight={34}
          label={`${option.label}: ${which === 'low' ? w.atLeast : w.atMost}`}
          onchange={(text) => end(which, text, drawn)}
          testid={`option-${which}`}
        />
        {#if which === 'low'}<span class="muted">–</span>{/if}
      {/each}
    </span>
    <span class="muted">{t().games.fromTo(from, to)}</span>
    {#if typedEnd}
      <span class="problem">
        {typedEnd.end === 'low' ? w.rangeProblem(from, drawn.high) : w.rangeProblem(drawn.low, to)}
      </span>
    {/if}
  </div>
  {@render picks(field)}
{:else if field.kind === 'range'}
  <div class="row">
    <span class="slider" class:off={field.number === null}>
      <StepSlider
        value={field.number ?? field.from}
        first={field.from}
        last={field.to}
        label={option.label}
        onchange={(value) => onchange(value)}
        testid="option-slider"
      />
    </span>
    <NumberField
      value={typed ?? String(field.number ?? '')}
      min={field.from}
      max={field.to}
      width={96}
      minHeight={34}
      label={option.label}
      onchange={number}
      testid="option-number"
    />
    <span class="muted">{t().games.fromTo(field.from, field.to)}</span>
    {#if typed !== null}<span class="problem">{w.rangeProblem(field.from, field.to)}</span>{/if}
  </div>
  {@render picks(field)}
{:else if field.kind === 'pick'}
  <div class="row">
    <Select
      options={field.picks}
      selected={field.picked}
      onselect={(picked) => onchange(pickedValue(form, option, picked))}
      label={option.label}
      minHeight={34}
      maxLabel={260}
      testid="option-pick"
    />
    {#if field.own !== null}
      <span class="own">
        <TextField bind:value={() => field.own ?? '', onchange} label={option.label} minHeight={34} />
      </span>
    {/if}
  </div>
{:else if field.kind === 'text'}
  <TextField bind:value={() => field.text, onchange} label={option.label} minHeight={34} />
{:else if field.kind === 'several'}
  <div class="several">
    {#each field.choices as choice (choice.value)}
      <Check
        label={choice.value}
        checked={choice.on}
        controlled
        onchange={(on) => onchange(switchedValue(form, option, choice.value, on))}
      />
    {/each}
  </div>
{:else if field.kind === 'lines'}
  <TextArea
    value={typed ?? field.lines}
    label={option.label}
    rows={3}
    placeholder={field.pairs ? w.pairPerLine : w.onePerLine}
    onchange={lines}
    testid="option-lines"
  />
  {#if typed !== null && linesValue(option, typed) === null}<p class="problem">{w.pairPerLine}</p>{/if}
  {#if option.values.length > 0}<p class="muted">{w.possible(option.values.join(', '))}</p>{/if}
{:else}
  <p class="muted">{w.onlyInYaml}</p>
{/if}

<style>
  .row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .slider {
    display: flex;
    flex: 1 1 180px;
    min-width: 0;
    max-width: 360px;
  }

  .ends {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  /* Drawn by chance: no number to show */
  .slider.off {
    opacity: 0.45;
  }

  .pick {
    min-height: 28px;
    padding: 4px 10px;
    border-radius: var(--r-pill);
    box-shadow: inset 0 0 0 1px var(--c-border);
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .pick.on {
    background-color: var(--c-accent);
    box-shadow: none;
    color: var(--c-on-brand);
  }

  .own {
    display: flex;
    flex: 1 1 160px;
    min-width: 0;
    max-width: 320px;
  }

  .own > :global(*) {
    flex: 1;
  }

  .several {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(min(200px, 100%), 1fr));
    gap: 4px 12px;
  }

  .muted,
  .problem {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    overflow-wrap: anywhere;
  }

  .problem {
    color: var(--c-trap);
  }
</style>
