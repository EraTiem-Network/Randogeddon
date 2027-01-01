<!--
  The sessions' page: the sessions the user sees as cards, the running ones first, then the finished, each group a
  section, their own first (an Administrator sees the others too);
  one to three cards in a row (360 px at least, 16 apart). A card: its title and state, its ID and dates, how far it
  got, the user's slots and who is online; a click opens it. Without a session nothing shows (the top card says so).
  Above them the ones put together with others ([drafts]). The sections and their cards build up when the page shows.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { draftCard, pickerColumns, sessionGroups, type DraftEntry, type SessionEntryJs } from '#lib/shared.ts';
  import HoverRow from '#lib/ui/HoverRow.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import ProgressBar from '#lib/ui/ProgressBar.svelte';
  import Section from '#lib/ui/Section.svelte';
  import { builds } from '#lib/ui/motion.ts';

  let {
    sessions,
    drafts,
    onopen,
    ontogether,
  }: {
    sessions: SessionEntryJs[];
    drafts: DraftEntry[];
    onopen: (id: string) => void;
    ontogether: (id: string) => void;
  } = $props();

  let width = $state(0);
  const groups = $derived(Array.from(sessionGroups(sessions, t())));
  const columns = $derived(pickerColumns(width));
</script>

<div class="picker" bind:clientWidth={width} data-testid="sessions" {@attach builds()}>
  {#if drafts.length > 0}
    <Section title={t().together.title} subtitle={t().together.cardsSubtitle}>
      <div class="grid" style:grid-template-columns="repeat({columns}, minmax(0, 1fr))" {@attach builds()}>
        {#each drafts as draft (draft.id)}
          {@const card = draftCard(t(), draft)}
          <div class="card session" data-testid="draft-card">
            <HoverRow onclick={() => ontogether(card.id)} label={card.id}>
              <div class="inner">
                <div class="title-row">
                  <span class="title">{card.id}</span>
                  <Pill text={card.state} color={card.color} />
                </div>
                <div class="progress">
                  <span class="bar"><ProgressBar fraction={card.fraction} height={6} /></span>
                </div>
                <span class="muted one">{card.line}</span>
              </div>
            </HoverRow>
          </div>
        {/each}
      </div>
    </Section>
  {/if}
  {#each groups as group (group.title)}
    <Section title={group.title} subtitle={group.subtitle}>
      <div class="grid" style:grid-template-columns="repeat({columns}, minmax(0, 1fr))" {@attach builds()}>
        {#each group.cards as card (card.id)}
          <div class="card session" data-testid="session-card">
            <HoverRow onclick={() => onopen(card.id)} label={card.id}>
              <div class="inner">
                <div class="title-row">
                  <span class="title">{card.id}</span>
                  <Pill text={card.status} color={card.statusColor} />
                </div>
                {#if card.when}<span class="muted one">{card.when}</span>{/if}
                <div class="progress">
                  <span class="bar"><ProgressBar fraction={card.fraction} height={6} /></span>
                  <span class="percent">{card.percent}</span>
                </div>
                <span class="muted two">{card.people}</span>
              </div>
            </HoverRow>
          </div>
        {/each}
      </div>
    </Section>
  {/each}
</div>

<style>
  .picker {
    display: flex;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
  }

  .grid {
    display: grid;
    gap: 16px;
  }

  .session {
    display: flex;
    flex-direction: column;
    min-width: 0;
    padding: 4px;
  }

  .inner {
    display: flex;
    flex: 1;
    flex-direction: column;
    gap: 6px;
    min-width: 0;
    padding: 12px;
  }

  .title-row {
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
  }

  .title {
    min-width: 0;
    overflow: hidden;
    font-size: calc(15px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .muted {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    overflow: hidden;
  }

  .one {
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .two {
    display: -webkit-box;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
  }

  .progress {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  .bar {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .percent {
    background: var(--g-brand);
    background-clip: text;
    -webkit-background-clip: text;
    color: transparent;
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
  }
</style>
