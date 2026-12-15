<!--
  The live feed below the rest (dashboard/Feed.kt's Feed at FeedPosition.BELOW, without the buttons to place or hide
  it): filtered by slot, by kind and by a search, its events by ranges from the server (all it keeps, filtered there
  as a whole) in a list at most 520 px high, new ones on top as they come.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import {
    decodeEventRange,
    feedKinds,
    liveEvents,
    type FeedEventJs,
    type SummaryJs,
  } from '#lib/shared.ts';
  import Section from '#lib/ui/Section.svelte';
  import Select from '#lib/ui/Select.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import { WindowedRows } from '#lib/ui/windowed.svelte.ts';
  import type { WatchRepository } from '#lib/watch/watch.svelte.ts';
  import { followLive } from './live.svelte.ts';
  import FeedRow from './FeedRow.svelte';

  let { summary, repository }: { summary: SummaryJs; repository: WatchRepository } = $props();

  let who = $state<number | null>(null);
  let kind = $state('all');
  let query = $state('');

  const q = $derived(query.trim());
  const f = $derived(t().feed);
  const slots = $derived([
    { value: null as number | null, label: f.everyone },
    ...summary.players.map((player) => ({ value: player.slot as number | null, label: player.name })),
  ]);
  const kinds = $derived(feedKinds(t()).map((option) => ({ value: option.value, label: option.label })));
  const all = $derived(who === null && kind === 'all' && q === '');

  // Made anew for each filter: its rows asked for by the list that shows them
  const rows = $derived.by(() => {
    const slot = who === null ? '' : `&slots=${who}`;
    const path = `events?kind=${kind}${slot}`;
    const search = q;
    return new WindowedRows<FeedEventJs>((from, count) =>
      repository.range(path, from, count, search, decodeEventRange),
    );
  });

  followLive(
    () => rows,
    () => summary,
    (s, after) => liveEvents(s, after, who === null ? null : [who], kind, q),
  );
</script>

<Section title={f.title} subtitle={f.newestFirst}>
  <div class="card feed" data-testid="feed">
    <div class="filters">
      <div class="selects">
        <Select options={slots} selected={who} onselect={(value) => (who = value)} label={f.everyone} />
        <Select options={kinds} selected={kind} onselect={(value) => (kind = value)} label={f.title} />
      </div>
      <TextField
        bind:value={query}
        oninput={(value) => (query = value.slice(0, 100))}
        placeholder={t().common.search}
        label={t().common.search}
        clearable
      />
    </div>
    <div class="divider"></div>
    <div class="list">
      <WindowedColumn {rows} maxHeight={520} label={f.title}>
        {#snippet empty()}
          <p class="nothing">{all ? f.nothingYet : f.nothingFound}</p>
        {/snippet}
        {#snippet row(event)}
          <FeedRow {event} />
        {/snippet}
      </WindowedColumn>
    </div>
  </div>
</Section>

<style>
  .feed {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .filters {
    display: flex;
    flex-direction: column;
    gap: 8px;
    padding: 10px 16px;
  }

  .selects {
    display: flex;
    gap: 8px;
  }

  .list {
    padding: 4px 0;
  }

  .nothing {
    padding: 16px;
    color: var(--c-muted);
  }
</style>
