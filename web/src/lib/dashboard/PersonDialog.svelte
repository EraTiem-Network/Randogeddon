<!--
  One person at a glance: their numbers and facts, their slots (each opens that slot in this dialog, with a button
  back), their open hints, their connections (from their slots' details, each loaded again only when that slot's numbers
  changed) and their recent activity (by ranges from the server, new ones on top). [logicRunning]: the session's logic
  runs (the share link: taken as running).
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import {
    decodeEventRange,
    liveEvents,
    personPanel,
    type FeedEventJs,
    type PlayerDetailJs,
    type SummaryJs,
  } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import Dialog from '#lib/ui/Dialog.svelte';
  import DialogSection from '#lib/ui/DialogSection.svelte';
  import Dot from '#lib/ui/Dot.svelte';
  import GameChip from '#lib/ui/GameChip.svelte';
  import HoverRow from '#lib/ui/HoverRow.svelte';
  import TwoColumns from '#lib/ui/TwoColumns.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import { WindowedRows } from '#lib/ui/windowed.svelte.ts';
  import Bars from './Bars.svelte';
  import Fact from './Fact.svelte';
  import FeedRow from './FeedRow.svelte';
  import ItemText from './ItemText.svelte';
  import { dayAbove, followLive } from './live.svelte.ts';
  import PillView from './PillView.svelte';
  import Pills from './Pills.svelte';
  import PlayerDetail from './PlayerDetail.svelte';
  import type { SessionSource } from './source.ts';

  let {
    name,
    summary,
    now,
    repository,
    logicRunning = true,
    onclose,
  }: {
    name: string;
    summary: SummaryJs;
    now: number;
    repository: SessionSource;
    logicRunning?: boolean;
    onclose: () => void;
  } = $props();

  let openWorld = $state<number | null>(null);
  let windowWidth = $state(typeof window === 'undefined' ? 1024 : window.innerWidth);
  /** Each slot's detail as last had: its connections. */
  let details = $state.raw<Map<number, PlayerDetailJs>>(new Map());
  /** The summary each slot's detail was asked for with (not had: asked again with the next change). */
  const asked = new Map<number, SummaryJs>();

  const panel = $derived(personPanel(summary, name, t(), now, logicRunning));
  const dialogs = $derived(t().dialogs);
  const two = $derived(windowWidth - 32 >= 760);

  // Gone from the session (its file changed while it was open): closed
  $effect(() => {
    if (!panel) onclose();
  });

  // A slot's connections come with its detail: loaded again only when that slot changed, kept where it failed
  $effect(() => {
    const s = summary;
    for (const slot of panel?.slots ?? []) {
      const had = asked.get(slot);
      if (had && s.sameSlot(had, slot)) continue;
      asked.set(slot, s);
      void repository.player(slot).then((detail) => {
        if (!detail) {
          if (asked.get(slot) === s) asked.delete(slot);
          return;
        }
        details = new Map(details).set(slot, detail);
      });
    }
  });

  const sessions = $derived(
    (panel?.slots ?? [])
      .flatMap((slot) => details.get(slot)?.connections(t(), now) ?? [])
      .sort((a, b) => b.start - a.start),
  );

  // Their activity by ranges from the server (all the feed keeps), the newest on top as they come
  const slotsKey = $derived((panel?.slots ?? []).join(','));
  const activity = $derived.by(() => {
    const path = `events?slots=${slotsKey}`;
    return new WindowedRows<FeedEventJs>((from, count) =>
      repository.range(path, from, count, '', decodeEventRange),
    );
  });
  followLive(
    () => activity,
    () => summary,
    (s, after) => liveEvents(s, after, panel?.slots ?? [], 'all', ''),
  );
</script>

<svelte:window bind:innerWidth={windowWidth} />

{#if panel}
  {#if openWorld !== null}
    <PlayerDetail
      slot={openWorld}
      {summary}
      {now}
      {repository}
      {logicRunning}
      {onclose}
      back={() => (openWorld = null)}
    />
  {:else}
    <Dialog open title={panel.name} {onclose} maxWidth={960}>
      {#snippet head()}
        <Avatar initial={panel.initial} hue={panel.hue} avatar={panel.avatar} size={44} />
        <div class="titles">
          <h2 class="name heading">{panel.name}</h2>
          <p class="line" class:online={panel.online}>{panel.line}</p>
        </div>
        <span class="percent heading">{panel.percent}</span>
      {/snippet}
      <div class="person" data-testid="person-detail">
        <Bars bars={panel.bars} height={8} />
        <Pills pills={panel.pills} />
        <div class="facts">
          {#each panel.facts as fact, i (i)}<Fact {fact} />{/each}
        </div>
        <TwoColumns {two} gap={18}>
          {#snippet left()}
            <DialogSection title={dialogs.slots} />
            {#each panel.worlds as world (world.slot)}
              <HoverRow onclick={() => (openWorld = world.slot)}>
                <div class="world">
                  <GameChip initials={world.initials} hue={world.hue} game={world.game} dimmed={world.locked} />
                  <div class="world-main">
                    <div class="world-head">
                      <span class="game">{world.game}</span>
                      {#if world.finishable}<PillView pill={world.finishable} />{/if}
                      <PillView pill={world.status} />
                    </div>
                    <span class="world-line">{world.line}</span>
                    <div class="space"></div>
                    <Bars bars={world.bars} height={4} dimmed={world.locked} />
                  </div>
                </div>
              </HoverRow>
            {/each}
            {#if panel.showOpenHints}
              <div class="gap"></div>
              <DialogSection title={panel.openHintsTitle} />
              {#if panel.openHints.length === 0}<p class="note">{dialogs.none}</p>{/if}
              <WindowedColumn items={panel.openHints}>
                {#snippet row(hint)}
                  <div class="hint">
                    <div class="hint-head">
                      <span class="grow"><ItemText name={hint.item} color={hint.itemColor} key={hint.key} /></span>
                      <PillView pill={hint.status} />
                    </div>
                    <span class="hint-where">{hint.where}</span>
                  </div>
                  <div class="divider"></div>
                {/snippet}
              </WindowedColumn>
            {/if}
          {/snippet}
          {#snippet right()}
            <DialogSection title={dialogs.connections(sessions.length)} />
            {#if sessions.length === 0}<p class="note">{dialogs.noClientYet}</p>{/if}
            <WindowedColumn items={sessions}>
              {#snippet row(connection)}
                <div class="connection">
                  <Dot color={connection.open ? 'var(--c-ok)' : 'var(--c-muted)'} size={7} />
                  <div class="grow">
                    <span class="world-name">{connection.world}</span>
                    <span class="connection-line">{connection.line}</span>
                  </div>
                  <span class="duration">{connection.time}</span>
                </div>
                <div class="divider"></div>
              {/snippet}
            </WindowedColumn>
            <div class="gap"></div>
            <DialogSection title={dialogs.recentActivity} />
            <WindowedColumn rows={activity} label={dialogs.recentActivity}>
              {#snippet empty()}<p class="note">{dialogs.nothingYet}</p>{/snippet}
              {#snippet row(event, index)}
                <FeedRow {event} day={dayAbove(activity, event, index)} />
              {/snippet}
            </WindowedColumn>
          {/snippet}
        </TwoColumns>
      </div>
    </Dialog>
  {/if}
{/if}

<style>
  .titles {
    flex: 1;
    min-width: 0;
  }

  .name {
    overflow: hidden;
    font-size: calc(18px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .line {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .line.online {
    color: var(--c-ok);
  }

  .percent {
    flex: none;
    background: linear-gradient(135deg, var(--c-brand-start), var(--c-brand-end));
    background-clip: text;
    -webkit-background-clip: text;
    color: transparent;
    font-size: calc(22px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .person {
    display: flex;
    flex-direction: column;
    gap: 14px;
    min-width: 0;
  }

  .facts {
    display: flex;
    gap: 8px;
  }

  .world {
    display: flex;
    flex: 1;
    align-items: center;
    gap: 10px;
    min-width: 0;
    padding: 8px;
  }

  .world-main {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .world-head {
    display: flex;
    align-items: center;
    gap: 6px;
  }

  .game {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .world-line {
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .space {
    height: 4px;
  }

  .gap {
    height: 10px;
  }

  .note {
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .hint {
    display: flex;
    flex-direction: column;
    padding: 5px 0;
  }

  .hint-head {
    display: flex;
    align-items: center;
    gap: 6px;
  }

  .grow {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .hint-where,
  .connection-line {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .connection {
    display: flex;
    align-items: center;
    gap: 8px;
    padding: 4px 0;
  }

  .world-name {
    overflow: hidden;
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .duration {
    flex: none;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
