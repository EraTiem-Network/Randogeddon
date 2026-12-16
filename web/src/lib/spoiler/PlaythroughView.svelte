<!--
  The playthrough (dashboard/Playthrough.kt): the shortest way through the seed sphere by sphere, each foldable
  (folded at first), with how many of its checks are done and how many steps it has; narrowed to a slot (its items,
  and what lies in its world) and searched (item, check or slot, any case), which unfold what they leave. "Unfold all"
  until every sphere shown is unfolded (by hand too), then "Fold all". A sphere's steps windowed.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { spoilerSlotFilters, type PlaythroughJs } from '#lib/shared.ts';
  import FoldRow from '#lib/ui/FoldRow.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import SearchAndFilter from './SearchAndFilter.svelte';
  import StepHeader from './StepHeader.svelte';
  import StepRow from './StepRow.svelte';

  let { playthrough, narrow }: { playthrough: PlaythroughJs; narrow: boolean } = $props();

  let open = $state<Set<number>>(new Set());
  let slot = $state<string | null>(null);
  let query = $state('');

  const s = $derived(t().spoiler);
  const filters = $derived(Array.from(spoilerSlotFilters(t(), playthrough.slots)));
  const needle = $derived(query.trim().toLowerCase());
  // The spheres the slot and the search leave, each with its steps: worked out once for them, not on every fold
  const visible = $derived(Array.from(playthrough.shown(t(), slot, query)));
  const numbers = $derived(visible.map((sphere) => sphere.number));
  const allOpen = $derived(numbers.length > 0 && numbers.every((n) => open.has(n)));

  // A slot or a search unfolds what it leaves; without either, everything folds back
  $effect(() => {
    const filtered = slot !== null || needle !== '';
    const shown = numbers;
    untrack(() => (open = filtered ? new Set(shown) : new Set()));
  });

  function toggle(n: number) {
    const next = new Set(open);
    if (next.has(n)) next.delete(n);
    else next.add(n);
    open = next;
  }

  function foldAll() {
    const next = new Set(open);
    for (const n of numbers) {
      if (allOpen) next.delete(n);
      else next.add(n);
    }
    open = next;
  }
</script>

{#snippet search(wide: boolean)}
  <SearchAndFilter
    {query}
    onquery={(text) => (query = text)}
    placeholder={s.searchSteps}
    chosen={slot}
    {filters}
    onslot={(value) => (slot = value)}
    {wide}
    testid="playthrough-search"
  />
{/snippet}

{#snippet fold()}
  <span data-testid="fold-all"><SmallButton onclick={foldAll}>{allOpen ? s.foldAll : s.unfoldAll}</SmallButton></span>
{/snippet}

{#snippet actions()}
  {@render search(false)}
  {@render fold()}
{/snippet}

<Section title={s.playthrough} subtitle={s.playthroughSubtitle} actions={narrow ? undefined : actions}>
  {#if narrow}
    <div class="narrow-search">
      {@render search(true)}
      {@render fold()}
    </div>
  {/if}
  <div class="card list" data-testid="playthrough">
    {#if visible.length === 0}<p class="note">{playthrough.nothing(t(), slot, query)}</p>{/if}
    {#each visible as sphere, i (sphere.number)}
      {#if i > 0}<div class="divider"></div>{/if}
      <FoldRow open={open.has(sphere.number)} ontoggle={() => toggle(sphere.number)} {narrow} testid="sphere">
        <span class="title">{sphere.title}</span>
        <span class="pills">
          {#each sphere.pills as pill, j (j)}<Pill text={pill.text} color={pill.color} />{/each}
        </span>
      </FoldRow>
      {#if open.has(sphere.number)}
        <div class="steps" class:narrow>
          {#if !narrow}<StepHeader />{/if}
          <WindowedColumn items={Array.from(sphere.steps)} windowed label={sphere.title}>
            {#snippet row(step, j)}<StepRow {step} odd={j % 2 === 1} {narrow} />{/snippet}
          </WindowedColumn>
        </div>
      {/if}
    {/each}
  </div>
</Section>

<style>
  .narrow-search {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .list {
    display: flex;
    flex-direction: column;
  }

  .title {
    flex: 1;
    min-width: 0;
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-align: left;
  }

  /* FoldRow's own spacing between its parts (10 px in Lists.kt): the pills are its parts there */
  .pills {
    display: flex;
    flex: none;
    gap: 10px;
  }

  .steps {
    padding: 0 16px 12px 38px;
  }

  .steps.narrow {
    padding: 0 8px 10px;
  }

  .note {
    padding: 16px;
    color: var(--c-muted);
  }
</style>
