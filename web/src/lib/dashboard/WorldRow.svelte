<!--
  A slot of a person's card: its game's chip (and a locked slot's badge below it), the game, its hint points, finishable
  and state pills, its name, the time of its state and its connections, its last check and connection, then its numbers
  as pills and its two bars. A click opens the slot. Its state pill pops when the state changes;
  a moment's effect (unlocked, done, released) plays over it.
-->
<script lang="ts">
  import type { WorldRowJs } from '#lib/shared.ts';
  import GameChip from '#lib/ui/GameChip.svelte';
  import HoverRow from '#lib/ui/HoverRow.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import { pops } from '#lib/ui/motion.ts';
  import Bars from './Bars.svelte';
  import LockBadge from './LockBadge.svelte';
  import MomentEffect from './MomentEffect.svelte';
  import PillView from './PillView.svelte';
  import Pills from './Pills.svelte';
  import { effects, rowOf } from './effects.svelte.ts';

  let { world, onopen }: { world: WorldRowJs; onopen: (slot: number) => void } = $props();

  const effect = $derived(effects[world.slot]);
</script>

<div class="world" data-testid="world-{world.slot}" {@attach rowOf(world.slot)}>
  {#if effect}{#key effect.run}<MomentEffect kind={effect.kind} />{/key}{/if}
  <HoverRow onclick={() => onopen(world.slot)}>
    <div class="inner">
      <div class="side">
        <span class:dimmed={world.locked}>
          <GameChip initials={world.initials} hue={world.hue} game={world.game} dimmed={world.locked} />
        </span>
        {#if world.lock}<LockBadge lock={world.lock} />{/if}
      </div>
      <div class="main">
        <div class="head">
          <span class="game" class:dimmed={world.locked}>{world.game}</span>
          {#if world.hintBubble}<Pill text={world.hintBubble} color="var(--c-progression)" />{/if}
          {#if world.finishable}<PillView pill={world.finishable} />{/if}
          {#if world.status}
            <span class="state" {@attach pops(() => world.status?.text)}><PillView pill={world.status} /></span>
          {/if}
        </div>
        <div class="line">
          <span class="name">{world.slotName}</span>
          {#if world.stateTime}<span class="time">{world.stateTime}</span>{/if}
          {#if world.connections}<span class="time connections">{world.connections}</span>{/if}
        </div>
        {#if world.lastSeen}<p class="seen" data-testid="last-seen">{world.lastSeen}</p>{/if}
        <div class="pills"><Pills pills={world.pills} /></div>
        <div class="space"></div>
        <Bars bars={world.bars} dimmed={world.locked} />
      </div>
    </div>
  </HoverRow>
</div>

<style>
  .world {
    position: relative;
    padding-top: 6px;
  }

  .world > :global(.hover-row) {
    align-items: stretch;
  }

  .inner {
    display: flex;
    flex: 1;
    gap: 10px;
    min-width: 0;
    padding: 6px;
  }

  .side {
    display: flex;
    flex-direction: column;
    gap: 4px;
  }

  .dimmed {
    opacity: 0.6;
  }

  .main {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .head {
    display: flex;
    align-items: center;
    gap: 6px;
  }

  .state {
    display: inline-flex;
    flex: none;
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

  .line {
    display: flex;
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .name {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    color: var(--c-muted);
    text-overflow: ellipsis;
  }

  .time {
    color: var(--c-muted);
  }

  .seen {
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .connections {
    color: var(--c-ok-text);
  }

  .pills {
    padding-top: 5px;
  }

  .space {
    height: 6px;
  }
</style>
