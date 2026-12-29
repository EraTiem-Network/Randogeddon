<!--
  The feed itself: filtered by slot, by kind and by a search, its events by ranges from the server (all it keeps,
  filtered there as a whole), new ones on top as they come; in a list at most 520 px high below the rest ([position]
  `BELOW`), 640 px elsewhere, or filling its place ([fillHeight]: beside the players, the pinned feed's window). A
  line's game icon where the game has one (the frame's GameIcons), its room kept on every line once any slot's game has
  one, so the lines start alike. A date between two events of different days.
-->
<script lang="ts">
  import { gameIcons } from '#lib/app/gameicons.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { decodeEventRange, feedKinds, liveEvents, type FeedEventJs, type SummaryJs } from '#lib/shared.ts';
  import Select from '#lib/ui/Select.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import { WindowedRows } from '#lib/ui/windowed.svelte.ts';
  import { dayAbove, followLive } from './live.svelte.ts';
  import FeedRow from './FeedRow.svelte';
  import type { SessionSource } from './source.ts';

  let {
    summary,
    repository,
    position = 'BELOW',
    fillHeight = false,
  }: {
    summary: SummaryJs;
    repository: SessionSource;
    /** `RIGHT`, `LEFT`, `BELOW`. */
    position?: string;
    fillHeight?: boolean;
  } = $props();

  let who = $state<number | null>(null);
  let kind = $state('all');
  let query = $state('');

  const icons = gameIcons();
  const q = $derived(query.trim());
  const f = $derived(t().feed);
  const slots = $derived([
    { value: null as number | null, label: f.everyone },
    ...summary.players.map((player) => ({ value: player.slot as number | null, label: player.name })),
  ]);
  const kinds = $derived(feedKinds(t()).map((option) => ({ value: option.value, label: option.label })));
  const all = $derived(who === null && kind === 'all' && q === '');
  const most = $derived(fillHeight ? null : position === 'BELOW' ? 520 : 640);
  /** Each slot's game, for the lines' icons. */
  const games = $derived(new Map(summary.players.map((player) => [player.slot, player.game])));
  const iconRoom = $derived(icons?.any(games.values()) ?? false);

  $effect(() => {
    icons?.ensure();
  });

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

  function iconOf(event: FeedEventJs): string | null {
    const slot = event.slot;
    return slot == null ? null : (icons?.path(games.get(slot)) ?? null);
  }
</script>

<div class="feed" class:fill={fillHeight} data-testid="feed">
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
  <div class="list" class:fill={fillHeight}>
    <WindowedColumn {rows} maxHeight={most} label={f.title}>
      {#snippet empty()}
        <p class="nothing">{all ? f.nothingYet : f.nothingFound}</p>
      {/snippet}
      {#snippet row(event, index)}
        <FeedRow {event} icon={iconOf(event)} {iconRoom} day={dayAbove(rows, event, index)} />
      {/snippet}
    </WindowedColumn>
  </div>
</div>

<style>
  .feed {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .feed.fill {
    flex: 1;
    min-height: 0;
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

  .list.fill {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-height: 0;
  }

  .nothing {
    padding: 16px;
    color: var(--c-muted);
  }
</style>
