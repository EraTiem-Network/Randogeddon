<!--
  The Players section: each person's card, sorted as chosen (kept in this browser), with a button that puts oneself
  ([me], the account's ID) first where one plays. They stand in as many columns of at least 330 px as fit, each card
  in the column that is shortest so far (no gaps, no stretched cards, the sort's order read left to right). Columns
  don't widen for few cards.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { masonry, masonryColumns, peopleCards, peopleSorts, type SummaryJs } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';
  import Section from '#lib/ui/Section.svelte';
  import Select from '#lib/ui/Select.svelte';
  import PersonCard from './PersonCard.svelte';
  import { dashboardSettings, showMeFirst, sortPeople } from './settings.svelte.ts';

  let {
    summary,
    now,
    logicRunning = true,
    me = null,
    onopen,
    onopenperson,
  }: {
    summary: SummaryJs;
    now: number;
    /** The available counts are current (else greyed, the last known). */
    logicRunning?: boolean;
    /** The account's ID; `null`: nobody is logged in here (a share link). */
    me?: string | null;
    onopen: (slot: number) => void;
    onopenperson: (name: string) => void;
  } = $props();

  const GAP = 16;
  const MIN_WIDTH = 330;

  let width = $state(0);
  /** The cards' heights by their person's name. */
  let heights = $state<Record<string, number>>({});

  const d = $derived(t().dashboard);
  const sorts = $derived(peopleSorts(t()));
  const plays = $derived(me !== null && summary.data.people.some(({ userId }) => userId === me));
  const first = $derived(plays && dashboardSettings.meFirst);
  const cards = $derived(
    peopleCards(summary, t(), now, dashboardSettings.peopleSort, logicRunning, first ? me : null),
  );
  const columns = $derived(width > 0 ? masonryColumns(Math.floor(width), MIN_WIDTH, GAP) : 1);
  const columnWidth = $derived(Math.max(0, (width - GAP * (columns - 1)) / columns));
  const placed = $derived(masonry(cards.map((card) => heights[card.name] ?? 0), columns, GAP));

  /** Keeps [name]'s card's height: the cards are placed by them. */
  function measure(name: string) {
    return (element: HTMLElement) => {
      const observer = new ResizeObserver(() => {
        const height = element.offsetHeight;
        if (heights[name] !== height) heights[name] = height;
      });
      observer.observe(element);
      return () => observer.disconnect();
    };
  }
</script>

<Section title={d.players} subtitle={d.playersSubtitle(summary.people.length, summary.players.length)}>
  {#snippet actions()}
    {#if plays}
      <IconButton
        icon="PIN"
        label={first ? d.unpinMe : d.pinMe}
        onclick={() => showMeFirst(!first)}
        size={26}
        tint={first ? 'var(--c-accent)' : undefined}
        testid="people-me-first"
      />
    {/if}
    <Select
      options={sorts}
      selected={dashboardSettings.peopleSort}
      onselect={(value) => sortPeople(value)}
      label={d.players}
      testid="people-sort"
    />
  {/snippet}
  {#if cards.length === 0}
    <div class="card waiting">{d.waitingForServer}</div>
  {:else}
    <div class="masonry" bind:clientWidth={width} style:height="{placed.height}px">
      {#each cards as person, i (person.name)}
        <div
          class="cell"
          style:width="{columnWidth}px"
          style:left="{(placed.columns[i] ?? 0) * (columnWidth + GAP)}px"
          style:top="{placed.tops[i] ?? 0}px"
          {@attach measure(person.name)}
        >
          <PersonCard {person} {onopen} {onopenperson} />
        </div>
      {/each}
    </div>
  {/if}
</Section>

<style>
  .waiting {
    padding: 16px;
    color: var(--c-muted);
  }

  .masonry {
    position: relative;
    width: 100%;
  }

  .cell {
    position: absolute;
  }
</style>
