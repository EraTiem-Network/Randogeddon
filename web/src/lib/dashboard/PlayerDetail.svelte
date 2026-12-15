<!--
  One slot as a dialog (dashboard/PlayerDialog.kt's WorldDetail), read-only as the share link is: its game, numbers,
  bars and pills, its facts, then in tabs its checks (available now, the rest remaining), its map, its items (sent,
  received) and its connections. Its detail is loaded again when its own numbers in the summary change (a change of
  another slot doesn't load this one's), its long lists by ranges from the server, searched there as a whole. [back]:
  shown inside a person's panel, its button goes back there instead of closing.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    decodeCheckRange,
    decodeReceivedItemRange,
    decodeSentItemRange,
    playerPanel,
    type ItemJs,
    type PlayerDetailJs,
    type SummaryJs,
  } from '#lib/shared.ts';
  import Dialog from '#lib/ui/Dialog.svelte';
  import DialogSection from '#lib/ui/DialogSection.svelte';
  import Dot from '#lib/ui/Dot.svelte';
  import GameChip from '#lib/ui/GameChip.svelte';
  import PageButton from '#lib/ui/PageButton.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import TwoColumns from '#lib/ui/TwoColumns.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import { WindowedRows } from '#lib/ui/windowed.svelte.ts';
  import type { WatchRepository } from '#lib/watch/watch.svelte.ts';
  import Bars from './Bars.svelte';
  import Fact from './Fact.svelte';
  import Pills from './Pills.svelte';
  import WarningBanner from './WarningBanner.svelte';

  let {
    slot,
    summary,
    now,
    repository,
    onclose,
    back,
  }: {
    slot: number;
    summary: SummaryJs;
    now: number;
    repository: WatchRepository;
    onclose: () => void;
    back?: () => void;
  } = $props();

  const TABS = ['checks', 'map', 'transported', 'connections'] as const;

  let detail = $state.raw<PlayerDetailJs | null>(null);
  let chosen = $state<(typeof TABS)[number]>('checks');
  let checksQuery = $state('');
  let itemsQuery = $state('');
  let windowWidth = $state(typeof window === 'undefined' ? 1024 : window.innerWidth);

  // Loaded again when the slot's own numbers in the summary change; its lists asked again where shown
  let loadedWith: SummaryJs | null = null;
  $effect(() => {
    const s = summary;
    if (loadedWith && s.sameSlot(loadedWith, slot)) return;
    const again = loadedWith !== null;
    loadedWith = s;
    void repository.player(slot).then((answer) => {
      if (answer) detail = answer;
    });
    if (again) for (const rows of [availableRows, restRows, sentRows, receivedRows]) rows.refresh();
  });

  function checks(list: string, q: string) {
    return new WindowedRows<string>((from, count) =>
      repository.range(`player/${slot}/checks?list=${list}`, from, count, q, (json) => {
        const range = decodeCheckRange(json);
        return range ? { total: range.total, from: range.from, rows: range.rows } : null;
      }),
    );
  }

  function items(list: string, q: string, decode: typeof decodeSentItemRange) {
    return new WindowedRows<ItemJs>((from, count) =>
      repository.range(`player/${slot}/items?list=${list}`, from, count, q, (json) => {
        const range = decode(json);
        return range ? { total: range.total, from: range.from, rows: range.rows } : null;
      }),
    );
  }

  const availableRows = $derived(checks('available', checksQuery));
  const restRows = $derived(checks('missing', checksQuery));
  const sentRows = $derived(items('sent', itemsQuery, decodeSentItemRange));
  const receivedRows = $derived(items('received', itemsQuery, decodeReceivedItemRange));

  /** A list's count: all of it without a search; with one, the server's count of what it found (once it answered). */
  function shownCount(query: string, all: number, rows: WindowedRows<unknown>): number {
    return query.trim() === '' ? all : (rows.total ?? all);
  }

  const panel = $derived(detail ? playerPanel(detail, summary, t(), now) : null);
  const connections = $derived(detail ? detail.connections(t(), now) : []);
  const dialogs = $derived(t().dialogs);
  const two = $derived(windowWidth - 32 >= 700);
  // Its logic's rebuild doesn't fit its seed: the warning above its checks and its map (without why on a share link)
  const mismatch = $derived.by(() => {
    const reason = detail?.logicMismatch;
    return reason == null ? null : t().dashboard.mismatchBanner(reason);
  });
  const packTip = $derived(
    detail?.packLive ? t().dashboard.availablePackTip : t().dashboard.availablePackLastKnown,
  );
  const rowColor = $derived(detail?.byPack && !detail.packLive ? 'var(--c-muted)' : 'var(--c-ok)');
</script>

<svelte:window bind:innerWidth={windowWidth} />

<Dialog open title={detail?.name ?? '…'} {onclose} {back} maxWidth={900}>
  {#snippet head()}
    {#if detail}<GameChip initials={detail.initials} hue={detail.hue} size={40} />{/if}
    <div class="titles">
      <h2 class="name heading">{detail?.name ?? '…'}</h2>
      {#if panel}<p class="heading-line">{panel.heading}</p>{/if}
    </div>
  {/snippet}
  {#if !detail || !panel}
    <p class="loading">{dialogs.loading}</p>
  {:else}
    <div class="detail" data-testid="player-detail">
      <Bars bars={panel.bars} height={8} />
      <Pills pills={panel.pills} />
      <div class="facts">
        {#each panel.facts as fact, i (i)}<Fact {fact} />{/each}
      </div>
      <div class="tabs" role="tablist">
        {#each TABS as tab (tab)}
          <PageButton active={tab === chosen} onclick={() => (chosen = tab)}>{dialogs.tab(tab)}</PageButton>
        {/each}
      </div>
      {#if chosen === 'checks'}
        {#if mismatch}<WarningBanner text={mismatch} />{/if}
        <TextField bind:value={checksQuery} placeholder={dialogs.filter} label={dialogs.filter} />
        <TwoColumns {two} gap={16}>
          {#snippet left()}
            {@const count = shownCount(checksQuery, detail!.availableTotal, availableRows)}
            {#if detail!.byPack}
              <div class="marked">
                <DialogSection title={dialogs.availableChecks(count)} />
                <span class="mark">
                  <Tip text={packTip}><Icon name="MAP" size={12} color={rowColor} /></Tip>
                </span>
              </div>
            {:else}
              <DialogSection title={dialogs.availableChecks(count)} />
            {/if}
            {#if detail!.availableUnknown}
              <p class="note">{dialogs.availableUnknown}</p>
            {:else}
              <WindowedColumn rows={availableRows} label={dialogs.availableChecks(count)}>
                {#snippet empty()}<p class="note">{dialogs.nothingYet}</p>{/snippet}
                {#snippet row(location)}
                  <div class="list-row">
                    <span class="available">
                      <Tip text={detail!.byPack ? packTip : t().dashboard.availableTip}>
                        <Icon name="SIGNPOST" size={12} color={rowColor} />
                      </Tip>
                      <span class="text" style:color={rowColor}>{location}</span>
                    </span>
                  </div>
                  <div class="divider"></div>
                {/snippet}
              </WindowedColumn>
            {/if}
          {/snippet}
          {#snippet right()}
            {@const count = shownCount(checksQuery, detail!.restTotal, restRows)}
            <DialogSection title={dialogs.remainingChecks(count)} />
            {#if detail!.allDone}
              <p class="note done">{dialogs.allDone}</p>
            {:else}
              <WindowedColumn rows={restRows} label={dialogs.remainingChecks(count)}>
                {#snippet empty()}<p class="note">{dialogs.nothingYet}</p>{/snippet}
                {#snippet row(location)}
                  <div class="list-row"><span class="text">{location}</span></div>
                  <div class="divider"></div>
                {/snippet}
              </WindowedColumn>
            {/if}
          {/snippet}
        </TwoColumns>
      {:else if chosen === 'map'}
        {#if mismatch}<WarningBanner text={mismatch} />{/if}
        <p class="note">{t().next.building}</p>
      {:else if chosen === 'transported'}
        <TextField bind:value={itemsQuery} placeholder={dialogs.filter} label={dialogs.filter} />
        <TwoColumns {two} gap={16}>
          {#snippet left()}
            {@const count = shownCount(itemsQuery, detail!.sentTotal, sentRows)}
            <DialogSection title={dialogs.sentItems(count)} />
            <WindowedColumn rows={sentRows} label={dialogs.sentItems(count)}>
              {#snippet empty()}<p class="note">{dialogs.nothingYet}</p>{/snippet}
              {#snippet row(item)}
                <div class="list-row">
                  <span class="text"
                    ><span class="item" style:color={item.color}>{item.item}</span><span class="muted"
                      >{dialogs.to(item.who, item.location)}</span
                    ></span
                  >
                </div>
                <div class="divider"></div>
              {/snippet}
            </WindowedColumn>
          {/snippet}
          {#snippet right()}
            {@const count = shownCount(itemsQuery, detail!.receivedTotal, receivedRows)}
            <DialogSection title={dialogs.receivedItems(count)} />
            <WindowedColumn rows={receivedRows} label={dialogs.receivedItems(count)}>
              {#snippet empty()}<p class="note">{dialogs.nothingYet}</p>{/snippet}
              {#snippet row(item)}
                <div class="list-row">
                  <span class="text"
                    ><span class="item" style:color={item.color}>{item.item}</span><span class="muted"
                      >{dialogs.from(item.who, item.location === '' ? null : item.location)}</span
                    ></span
                  >
                </div>
                <div class="divider"></div>
              {/snippet}
            </WindowedColumn>
          {/snippet}
        </TwoColumns>
      {:else}
        <div class="connections">
          <DialogSection title={dialogs.connections(detail.connectionCount)} />
          {#if connections.length === 0}<p class="note">{dialogs.noClientYet}</p>{/if}
          <WindowedColumn items={connections}>
            {#snippet row(connection)}
              <div class="list-row">
                <span class="connection">
                  <Dot color={connection.open ? 'var(--c-ok)' : 'var(--c-muted)'} size={7} />
                  <span class="text grow">{connection.line}</span>
                  <span class="duration">{connection.time}</span>
                </span>
              </div>
              <div class="divider"></div>
            {/snippet}
          </WindowedColumn>
        </div>
      {/if}
    </div>
  {/if}
</Dialog>

<style>
  .titles {
    flex: 1;
    min-width: 0;
  }

  .name {
    overflow: hidden;
    font-size: calc(17px * var(--font-heading-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .heading-line {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .loading {
    color: var(--c-muted);
  }

  .detail {
    display: flex;
    flex-direction: column;
    gap: 14px;
    min-width: 0;
  }

  .facts {
    display: flex;
    gap: 8px;
  }

  .tabs {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .marked {
    display: flex;
    align-items: center;
    gap: 6px;
  }

  .mark {
    display: inline-flex;
    padding-bottom: 8px;
  }

  .note {
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .note.done {
    color: var(--c-ok);
  }

  .list-row {
    padding: 4px 0;
  }

  .available,
  .connection {
    display: flex;
    align-items: center;
    gap: 6px;
  }

  .connection {
    gap: 8px;
  }

  .text {
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    overflow-wrap: anywhere;
  }

  .grow {
    flex: 1;
    min-width: 0;
  }

  .item {
    font-weight: 600;
  }

  .muted {
    color: var(--c-muted);
    white-space: pre-wrap;
  }

  .duration {
    flex: none;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .connections {
    display: flex;
    flex-direction: column;
  }
</style>
