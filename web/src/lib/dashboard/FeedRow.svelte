<!--
  An event of the feed: its mark (an icon, else a dot) in its colour, its line (at most six lines, a long chat line ends
  in an ellipsis), a death's cause or the item's location below it, and its time. A key found and a goal on their
  colour's tint. The line's game icon after its mark ([icon]: its slot's game's, see GameIcons), its room kept where
  another line has one ([iconRoom]), so the lines start alike. [day]: the date above it where another day begins.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import type { IconName } from '#lib/icons/icons.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { feedLine, type FeedEventJs } from '#lib/shared.ts';
  import Dot from '#lib/ui/Dot.svelte';
  import Parts from './Parts.svelte';

  let {
    event,
    icon = null,
    iconRoom = false,
    day = null,
  }: { event: FeedEventJs; icon?: string | null; iconRoom?: boolean; day?: string | null } = $props();

  /** The icon that didn't load: its room only. */
  let failed = $state<string | null>(null);

  const line = $derived(feedLine(event, t()));
</script>

{#if day}<p class="day" data-testid="feed-day">{day}</p>{/if}
<div class="outer">
  <div class="event" class:highlight={line.highlight} style:--event={line.color}>
    <span class="mark">
      {#if line.icon}
        <Icon name={line.icon as IconName} size={14} color={line.color} />
      {:else}
        <Dot color={line.color} size={8} />
      {/if}
    </span>
    {#if icon && icon !== failed}
      <img class="game" src={icon} alt="" draggable="false" data-testid="feed-icon" onerror={() => (failed = icon)} />
    {:else if iconRoom || icon}
      <span class="game"></span>
    {/if}
    <div class="texts">
      <p class="line"><Parts parts={line.parts} /></p>
      {#if line.cause}<p class="small">{line.cause}</p>{/if}
      {#if line.location}<p class="small">{line.location}</p>{/if}
    </div>
    <span class="clock">{t().clock(event.ts)}</span>
  </div>
</div>

<style>
  /* The date between two lines */
  .day {
    display: flex;
    align-items: center;
    gap: 10px;
    padding: 8px 16px 4px;
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .day::before,
  .day::after {
    flex: 1;
    height: 1px;
    background-color: var(--c-border);
    content: '';
  }

  .outer {
    padding: 2px 8px;
  }

  .event {
    display: flex;
    gap: 10px;
    padding: 7px 8px;
    border-radius: var(--r-10);
  }

  .event.highlight {
    background-color: color-mix(in srgb, var(--event) 10%, transparent);
  }

  .mark {
    display: flex;
    flex: none;
    align-items: center;
    justify-content: center;
    width: 18px;
    height: 18px;
    margin-top: 3px;
  }

  .game {
    flex: none;
    width: 18px;
    height: 18px;
    border-radius: var(--r-10);
    object-fit: contain;
  }

  .texts {
    flex: 1;
    min-width: 0;
  }

  .line {
    display: -webkit-box;
    overflow: hidden;
    font-size: calc(13.5px * var(--font-text-scale));
    line-height: 18.9px;
    overflow-wrap: anywhere;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 6;
    line-clamp: 6;
  }

  .small {
    display: -webkit-box;
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
  }

  .clock {
    flex: none;
    padding-top: 2px;
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }
</style>
