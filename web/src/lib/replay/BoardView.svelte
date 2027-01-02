<!-- The replay as the dashboard: every person's card with their slots, beside them what just happened. -->
<script lang="ts">
  import Parts from '#lib/dashboard/Parts.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import Icon from '#lib/icons/Icon.svelte';
  import { hue, replayLine } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import Dot from '#lib/ui/Dot.svelte';
  import GameChip from '#lib/ui/GameChip.svelte';
  import type { ReplayPlayer } from './player.svelte.ts';

  let { player, avatars }: { player: ReplayPlayer; /** By their names. */ avatars: Record<string, string> } = $props();

  const LINES = 24;

  const replay = $derived(player.replay);
  const now = $derived(player.shown);
  const people = $derived.by(() => {
    const slots = new Map<string, number[]>();
    replay.slots.forEach(({ person }, i) => slots.set(person, [...(slots.get(person) ?? []), i]));
    return [...slots].map(([name, own]) => ({ name, own })).sort((a, b) => a.name.localeCompare(b.name));
  });
  const lines = $derived(
    replay.latest(now.rows, LINES).map((row) => ({ row, line: replayLine(replay, row, t()) })),
  );
  /** Of some slots together, as each one's own share counts. */
  function share(own: number[]): number {
    const steps = own.map((i) => replay.slots[i]!.total + 1);
    const made = own.map((i, k) => replay.share(now, i) * steps[k]!);
    return made.reduce((sum, n) => sum + n, 0) / steps.reduce((sum, n) => sum + n, 0);
  }
</script>

<div class="board" data-testid="replay-board">
  <div class="people">
    {#each people as { name, own } (name)}
      <section class="person">
        <div class="head">
          <Avatar initial={name.slice(0, 1).toUpperCase()} hue={hue(name)} avatar={avatars[name] ?? null} size={28} />
          <h3>{name}</h3>
          <span class="percent">{Math.floor(share(own) * 100 + 1e-9)} %</span>
        </div>
        {#each own as i (i)}
          {@const slot = replay.slots[i]!}
          {@const done = now.goal[i] || now.released[i]}
          <div class="slot" class:locked={!now.open[i]}>
            <GameChip initials={slot.initials} hue={slot.hue} game={slot.game} size={24} />
            <div class="texts">
              <div class="line">
                <span class="game">{slot.game}</span>
                <span class="count" class:done>
                  {#if !now.open[i]}
                    {t().replay.locked}
                  {:else if now.goal[i]}
                    {t().replay.goal}
                  {:else if now.released[i]}
                    {t().replay.released}
                  {:else}
                    {t().number(now.checked[i]!)} / {t().number(slot.total)}
                  {/if}
                </span>
              </div>
              <div class="bar">
                <div
                  class="fill"
                  style:width="{replay.share(now, i) * 100}%"
                  style:background-color={done ? 'var(--c-ok)' : slot.hue}
                ></div>
              </div>
            </div>
          </div>
        {/each}
      </section>
    {/each}
  </div>
  <section class="feed" aria-label={t().replay.feed}>
    <h3>{t().replay.feed}</h3>
    {#each lines as { row, line } (row)}
      <div class="event">
        <span class="mark">
          {#if line.icon}<Icon name={line.icon} size={13} color={line.color} />{/if}
          {#if !line.icon}<Dot color={line.color} size={7} />{/if}
        </span>
        <p><Parts parts={line.parts} /></p>
      </div>
    {/each}
  </section>
</div>

<style>
  .board {
    display: flex;
    gap: 12px;
    height: 100%;
  }

  .people {
    flex: 1;
    min-width: 0;
    overflow-y: auto;
    columns: 260px;
    column-gap: 12px;
  }

  .person,
  .feed {
    border-radius: var(--r-14, 14px);
    background-color: var(--c-panel-alt);
  }

  .person {
    display: flex;
    flex-direction: column;
    gap: 10px;
    margin-bottom: 12px;
    padding: 12px;
    break-inside: avoid;
  }

  .head,
  .slot,
  .line,
  .event {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  h3 {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    font-weight: 600;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .percent {
    color: var(--c-accent);
    font-weight: 700;
  }

  .slot.locked {
    opacity: 0.45;
  }

  .texts {
    flex: 1;
    min-width: 0;
  }

  .game {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    font-size: calc(12.5px * var(--font-text-scale));
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .count {
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    white-space: nowrap;
  }

  .count.done {
    color: var(--c-ok-text);
    font-weight: 600;
  }

  .bar {
    height: 6px;
    margin-top: 6px;
    overflow: hidden;
    border-radius: var(--r-pill);
    background-color: var(--c-bar-background);
  }

  .fill {
    height: 100%;
    border-radius: var(--r-pill);
    transition: width 120ms linear;
  }

  .feed {
    display: flex;
    flex: none;
    flex-direction: column;
    gap: 10px;
    width: 320px;
    padding: 14px;
    overflow: hidden;
  }

  .feed h3 {
    flex: none;
  }

  .event {
    flex: none;
    align-items: flex-start;
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .event p {
    min-width: 0;
    overflow-wrap: anywhere;
  }

  .mark {
    display: flex;
    flex: none;
    align-items: center;
    justify-content: center;
    width: 14px;
    height: 14px;
  }

  @media (max-width: 760px) {
    .board {
      flex-direction: column;
    }

    .feed {
      width: auto;
      height: 34%;
    }
  }

  @media (prefers-reduced-motion: reduce) {
    .fill {
      transition: none;
    }
  }
</style>
