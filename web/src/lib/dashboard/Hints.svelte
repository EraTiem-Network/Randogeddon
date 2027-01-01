<!--
  The Hints section: filtered by person, by slot and by state (the open ones first), as a table (for, item, check, in
  slot, state) or, narrow ([compact]), each hint in two lines. What the states mean is the "i" in the table's head, or
  beside the filters where there is none. At most 600 px high, it scrolls. [onpick]: who reads it can pick one.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { hintRows, hintStates, hintWorlds, type SummaryJs } from '#lib/shared.ts';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Section from '#lib/ui/Section.svelte';
  import Select from '#lib/ui/Select.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import ItemText from './ItemText.svelte';
  import Parts from './Parts.svelte';
  import PillView from './PillView.svelte';

  let { summary, compact, onpick }: { summary: SummaryJs; compact: boolean; onpick?: (() => void) | undefined } =
    $props();

  let person = $state<string | null>(null);
  let world = $state<string | null>(null);
  let hintState = $state('OPEN');

  const d = $derived(t().dashboard);
  const people = $derived([
    { value: null as string | null, label: d.allPlayers },
    ...summary.people.map((name) => ({ value: name as string | null, label: name })),
  ]);
  const worlds = $derived([
    { value: null as string | null, label: d.allSlots },
    ...hintWorlds(summary, person).map((name) => ({ value: name as string | null, label: name })),
  ]);
  const states = $derived(hintStates(t()).map((option) => ({ value: option.value, label: option.label })));
  const rows = $derived(hintRows(summary, t(), person, world, hintState));
  const meanings = $derived([
    { name: d.pillOpen, meaning: d.hintOpenMeaning },
    { name: d.pillPriority, meaning: d.hintPriorityMeaning },
    { name: d.pillNoPriority, meaning: d.hintNoPriorityMeaning },
    { name: d.pillAvoid, meaning: d.hintAvoidMeaning },
    { name: d.pillFound, meaning: d.hintFoundMeaning },
  ]);
</script>

<Section title={d.hints} subtitle={d.hintsSubtitle(summary.hintsOpen, summary.hintsTotal)}>
  {#snippet actions()}
    {#if onpick}<span data-testid="pick-hint"><SmallButton onclick={onpick}>{d.pickHint}</SmallButton></span>{/if}
    {#if summary.people.length > 1}
      <Select
        options={people}
        selected={person}
        onselect={(value) => {
          person = value;
          world = null;
        }}
        label={d.allPlayers}
        testid="hints-person"
      />
    {/if}
    <Select options={worlds} selected={world} onselect={(value) => (world = value)} label={d.allSlots} />
    <Select options={states} selected={hintState} onselect={(value) => (hintState = value)} label={d.hints} />
    {#if compact}<InfoTip text={d.hintStateTip} options={meanings} />{/if}
  {/snippet}
  <div class="card hints" data-testid="hints">
    {#if rows.length === 0}
      <p class="nothing">{summary.hintsTotal === 0 ? d.noHintsYet : d.noHintsMatch}</p>
    {:else}
      {#if !compact}
        <div class="row columns">
          <span>{d.columnFor}</span>
          <span>{d.columnItem}</span>
          <span>{d.columnCheck}</span>
          <span>{d.columnInSlot}</span>
          <span><InfoTip text={d.hintStateTip} options={meanings} /></span>
        </div>
        <div class="divider"></div>
      {/if}
      <div class="list">
        {#each rows as hint, i (i)}
          {#if i > 0}<div class="divider"></div>{/if}
          {#if compact}
            <div class="compact">
              <div class="top">
                <span class="line"><Parts parts={hint.line} /></span>
                <PillView pill={hint.status} />
              </div>
              <span class="where">{hint.where}</span>
            </div>
          {:else}
            <div class="row">
              <span class="strong">{hint.receiver}</span>
              <span><ItemText name={hint.item} color={hint.itemColor} key={hint.key} /></span>
              <span class="check">
                {#if hint.slotOnly}
                  <span class="muted">{hint.somewhere}</span>
                {:else}
                  <span>{hint.location}</span>
                  {#if hint.entrance}<span class="entrance">{hint.entrance}</span>{/if}
                {/if}
              </span>
              <span class="strong">{hint.finder}</span>
              <span><PillView pill={hint.status} /></span>
            </div>
          {/if}
        {/each}
      </div>
    {/if}
  </div>
</Section>

<style>
  .hints {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .nothing {
    padding: 16px;
    color: var(--c-muted);
  }

  .row {
    display: grid;
    grid-template-columns: 1fr 1.5fr 2fr 1.2fr 0.7fr;
    gap: 8px;
    padding: 8px 16px;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .row > span {
    min-width: 0;
    overflow-wrap: anywhere;
  }

  .columns {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
  }

  .list {
    display: flex;
    flex-direction: column;
    max-height: 600px;
    overflow-y: auto;
  }

  .strong {
    font-weight: 600;
  }

  .check {
    display: flex;
    flex-direction: column;
  }

  .muted {
    color: var(--c-muted);
  }

  .entrance {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
  }

  .compact {
    display: flex;
    flex-direction: column;
    padding: 9px 16px;
  }

  .top {
    display: flex;
    align-items: center;
  }

  .line {
    flex: 1;
    min-width: 0;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .where {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
