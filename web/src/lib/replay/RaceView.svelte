<!-- The replay as a race: every slot a bar, the furthest on top; they overtake each other. -->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import GameChip from '#lib/ui/GameChip.svelte';
  import type { ReplayPlayer } from './player.svelte.ts';

  let { player }: { player: ReplayPlayer } = $props();

  let height = $state(0);

  const LEAST = 26;
  const MOST = 58;

  const replay = $derived(player.replay);
  const now = $derived(player.shown);
  const row = $derived(Math.min(MOST, Math.max(LEAST, Math.floor(height / Math.max(1, replay.slots.length)))));
  const shares = $derived(replay.slots.map((_, i) => replay.share(now, i)));
  /** Each slot's place, from the top. */
  const places = $derived.by(() => {
    const order = replay.slots.map((_, i) => i).sort((a, b) => shares[b]! - shares[a]! || a - b);
    const places: number[] = [];
    order.forEach((slot, place) => (places[slot] = place));
    return places;
  });
</script>

<div class="race" bind:clientHeight={height} data-testid="replay-race">
  <div class="lanes" style:height="{row * replay.slots.length}px">
    {#each replay.slots as slot, i (i)}
      {@const done = now.goal[i] || now.released[i]}
      <div
        class="lane"
        class:locked={!now.open[i]}
        style:height="{row}px"
        style:transform="translateY({places[i]! * row}px)"
        data-place={places[i]}
      >
        <GameChip initials={slot.initials} hue={slot.hue} game={slot.game} size={Math.min(30, row - 6)} />
        <div class="name">
          <p class="game">{slot.game}</p>
          {#if row >= 40}<p class="person">{slot.name}</p>{/if}
        </div>
        <div class="bar">
          <div class="fill" style:width="{shares[i]! * 100}%" style:background-color={done ? 'var(--c-ok)' : slot.hue}
          ></div>
        </div>
        <span class="share" class:done>
          {#if !now.open[i]}
            {t().replay.locked}
          {:else if now.goal[i]}
            {t().replay.goal}
          {:else if now.released[i]}
            {t().replay.released}
          {:else}
            {Math.floor(shares[i]! * 100)} %
          {/if}
        </span>
      </div>
    {/each}
  </div>
</div>

<style>
  .race {
    height: 100%;
    overflow-y: auto;
  }

  .lanes {
    position: relative;
  }

  .lane {
    position: absolute;
    top: 0;
    right: 0;
    left: 0;
    display: flex;
    align-items: center;
    gap: 10px;
    transition: transform 500ms ease;
  }

  .lane.locked {
    opacity: 0.45;
  }

  .name {
    flex: none;
    width: min(190px, 30%);
  }

  .game,
  .person {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .game {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
  }

  .person {
    margin-top: 5px;
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
  }

  .bar {
    flex: 1;
    height: 54%;
    overflow: hidden;
    border-radius: var(--r-pill);
    background-color: var(--c-bar-background);
  }

  .fill {
    height: 100%;
    border-radius: var(--r-pill);
    transition: width 120ms linear;
  }

  .share {
    flex: none;
    width: 76px;
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    white-space: nowrap;
  }

  .share.done {
    color: var(--c-ok-text);
  }

  @media (prefers-reduced-motion: reduce) {
    .lane,
    .fill {
      transition: none;
    }
  }
</style>
