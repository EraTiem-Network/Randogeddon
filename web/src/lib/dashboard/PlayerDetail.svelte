<!--
  One slot as a dialog: its game, numbers, bars and pills, its facts, then in tabs its checks (available now, the rest
  remaining), its map, its items (sent, received) and its connections. Its detail is loaded again when its own numbers
  in the summary change (a change of another slot doesn't load this one's), its long lists by ranges from the server,
  searched there as a whole. Whoever may change which logic counts its available checks (the slot's player, a
  Session-Manager) has the choice at the pills' end: shown at once, the detail's own again once it is loaded anew (or
  the change failed); a share link has none. [logicRunning]: the session's logic runs. The map
  (maps/): the game's maps from its tracker pack asked for once it is shown (again while that failed),
  the pack's own logic every few seconds while the game's map or the item grid shows (in the panel or over the window,
  one loop for both); larger than its panel it lies over the whole window, at its largest in full screen. [back]: shown
  inside a person's panel, its button goes back there instead of closing.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import Icon from '#lib/icons/Icon.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    decodeCheckRange,
    decodeReceivedItemRange,
    decodeSentItemRange,
    gridShown,
    logicAsked,
    playerPanel,
    type ItemJs,
    type PlayerDetailJs,
    type SummaryJs,
  } from '#lib/shared.ts';
  import Dialog from '#lib/ui/Dialog.svelte';
  import DialogSection from '#lib/ui/DialogSection.svelte';
  import Dot from '#lib/ui/Dot.svelte';
  import GameChip from '#lib/ui/GameChip.svelte';
  import Tabs from '#lib/ui/Tabs.svelte';
  import { tabId, tabMoves, tabPanelId } from '#lib/ui/tabs.ts';
  import { arrives } from '#lib/ui/motion.ts';
  import TextField from '#lib/ui/TextField.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import TwoColumns from '#lib/ui/TwoColumns.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import { WindowedRows } from '#lib/ui/windowed.svelte.ts';
  import MapWindow from '#lib/maps/MapWindow.svelte';
  import { mapSettings, MapSizing, SlotMapState } from '#lib/maps/maps.svelte.ts';
  import SlotMap from '#lib/maps/SlotMap.svelte';
  import Segments from '#lib/ui/Segments.svelte';
  import type { SessionSource } from './source.ts';
  import Bars from './Bars.svelte';
  import Fact from './Fact.svelte';
  import Pills from './Pills.svelte';
  import WarningBanner from './WarningBanner.svelte';

  let {
    slot,
    summary,
    now,
    repository,
    logicRunning,
    onclose,
    back,
  }: {
    slot: number;
    summary: SummaryJs;
    now: number;
    repository: SessionSource;
    logicRunning: boolean;
    onclose: () => void;
    back?: () => void;
  } = $props();

  const tabs = $props.id();
  const TABS = ['checks', 'map', 'transported', 'connections'] as const;

  let detail = $state.raw<PlayerDetailJs | null>(null);
  let chosen = $state<(typeof TABS)[number]>('checks');
  let checksQuery = $state('');
  let itemsQuery = $state('');
  let windowWidth = $state(typeof window === 'undefined' ? 1024 : window.innerWidth);
  /** Which logic counts its available checks, while a change of it is on the way. */
  let choosing = $state<string | null>(null);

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

  async function chooseAvailableBy(by: string) {
    if (choosing !== null || !repository.availableBy) return;
    choosing = by;
    if (await repository.availableBy?.(slot, by)) {
      const answer = await repository.player(slot);
      if (answer) detail = answer;
      availableRows.refresh();
      restRows.refresh();
    }
    choosing = null;
  }

  /** A list's count: all of it without a search; with one, the server's count of what it found (once it answered). */
  function shownCount(query: string, all: number, rows: WindowedRows<unknown>): number {
    return query.trim() === '' ? all : (rows.total ?? all);
  }

  // The map: the same in the panel and over the window; its size with the page's full screen (left when the panel
  // goes)
  const mapState = new SlotMapState();
  const sizing = new MapSizing();
  $effect(() => () => {
    mapState.dispose();
    sizing.dispose();
  });
  const mapShown = $derived(chosen === 'map' || sizing.size !== 'PANEL');
  // The game's map from its tracker pack: asked for once the map is shown, again while it couldn't be had (with the
  // slot's next change), not when its game has none
  $effect(() => {
    void summary;
    const own = mapState;
    const ask = repository.pack;
    const had = untrack(() => own.pack);
    // Without them: the generated map, without the views' tabs
    if (!ask) {
      if (had === null) own.pack = { kind: 'none' };
      return;
    }
    if (!mapShown) return;
    if (had !== null && had.kind !== 'failed') return;
    let current = true;
    const of = slot;
    untrack(() => {
      void ask.call(repository, of).then((answer) => {
        if (current) own.pack = answer;
      });
    });
    return () => {
      current = false;
    };
  });
  const packFound = $derived(mapState.pack?.kind === 'found' ? mapState.pack.map : null);
  const packMaps = $derived(packFound?.hasMaps ?? false);
  const gridOn = $derived(
    gridShown(packFound?.items != null, mapSettings.view, packMaps, sizing.size, chosen === 'map', mapSettings.items),
  );
  const asked = $derived(logicAsked(mapShown, mapSettings.view, packMaps, gridOn));
  // The pack's own logic while the game's map or the item grid shows: every 3 seconds, every 15 while there is none
  $effect(() => {
    const ask = repository.packLogic;
    const items = gridOn;
    const own = slot;
    if (!asked || !ask) return;
    return untrack(() => mapState.poll((withItems) => ask.call(repository, own, withItems), items));
  });

  const panel = $derived(detail ? playerPanel(detail, summary, t(), now, logicRunning) : null);
  const connections = $derived(detail ? detail.connections(t(), now) : []);
  const dialogs = $derived(t().dialogs);
  const two = $derived(windowWidth - 32 >= 700);
  /** The choice of the logic that counts (`PACK`, `OURS`), for whoever may change it; `null`: not shown. */
  const switched = $derived(
    repository.availableBy && detail?.availableByChangeable ? (choosing ?? detail.availableBy ?? null) : null,
  );
  const availableByOptions = $derived([
    { value: 'PACK', label: t().dashboard.availableByPack },
    { value: 'OURS', label: t().dashboard.availableByOurs },
  ]);
  // Its logic's rebuild doesn't fit its seed: the warning above its checks and its map (without why on a share link)
  const mismatch = $derived.by(() => {
    const reason = detail?.logicMismatch;
    return reason == null ? null : t().dashboard.mismatchBanner(reason);
  });
  const packTip = $derived(
    detail?.packLive ? t().dashboard.availablePackTip : t().dashboard.availablePackLastKnown,
  );
  const rowColor = $derived(detail?.byPack && !detail.packLive ? 'var(--c-muted)' : 'var(--c-ok-text)');
</script>

<svelte:window bind:innerWidth={windowWidth} />

{#snippet availableBy(value: string)}
  <span class="available-by" data-testid="available-by">
    <span class="available-by-label">{t().dashboard.availableBy}</span>
    <Tip text={t().dashboard.availableByTip}>
      <Segments
        options={availableByOptions}
        selected={value}
        onselect={(by) => void chooseAvailableBy(by)}
        label={t().dashboard.availableBy}
      />
    </Tip>
  </span>
{/snippet}

<!-- The map as wide as the window lets it be -->
<Dialog open title={detail?.name ?? '…'} {onclose} {back} maxWidth={chosen === 'map' ? 1600 : 900} resizes>
  {#snippet head()}
    {#if detail}<GameChip initials={detail.initials} hue={detail.hue} size={40} game={detail.game} />{/if}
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
      {#if switched !== null && two}
        <div class="pills-row">
          <div class="grow"><Pills pills={panel.pills} /></div>
          {@render availableBy(switched)}
        </div>
      {:else}
        <!-- Narrow: after the pills, on a line of its own where they leave no room -->
        <div class="pills-wrap">
          <Pills pills={panel.pills} />
          {#if switched !== null}{@render availableBy(switched)}{/if}
        </div>
      {/if}
      <div class="facts">
        {#each panel.facts as fact, i (i)}<Fact {fact} />{/each}
      </div>
      <Tabs
        id={tabs}
        label={dialogs.parts}
        options={TABS.map((value) => ({ value, label: dialogs.tab(value) }))}
        selected={chosen}
        onselect={(tab) => (chosen = tab)}
      />
      <div
        class="shown"
        id={tabPanelId(tabs, chosen)}
        role="tabpanel"
        aria-labelledby={tabId(tabs, chosen)}
        {@attach arrives(() => chosen, () => tabMoves.get(tabs) ?? 0)}
      >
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
          <SlotMap {detail} state={mapState} size="PANEL" onsize={(size) => sizing.change(size)} />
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
    </div>
  {/if}
</Dialog>

<!-- The map over the whole window (and in full screen): the slot's name above it, its own buttons take it back -->
{#if sizing.size !== 'PANEL' && detail && panel}
  <MapWindow
    {detail}
    heading={panel.heading}
    {mismatch}
    state={mapState}
    size={sizing.size}
    onsize={(size) => sizing.change(size)}
  />
{/if}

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
    flex-wrap: wrap;
    gap: 8px;
  }

  .shown {
    display: flex;
    flex-direction: column;
    gap: 14px;
    min-width: 0;
  }

  .pills-row {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .pills-wrap {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 4px;
  }

  .available-by {
    display: inline-flex;
    align-items: center;
    gap: 8px;
  }

  .available-by-label {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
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
    color: var(--c-ok-text);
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
