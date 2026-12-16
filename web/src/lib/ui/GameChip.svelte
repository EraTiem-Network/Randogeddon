<!--
  A rounded square for a game (ui/Surfaces.kt's GameChip): its [initials] ("HK") in its [hue] (CSS) on that hue's tint;
  a locked slot's in the locked colour. The games' uploaded icons are for those logged in (`api/gameicons`, the
  frame's GameIcons): [game]'s icon fills the square where it has one ([dimmed]: grey and faded, a locked slot's),
  its initials where it has none or the picture doesn't load. Where the page has no icons, as on a share link's page,
  the initials stand in their place, as they do in the old app there.
-->
<script lang="ts">
  import { gameIcons } from '#lib/app/gameicons.svelte.ts';

  let {
    initials,
    hue,
    size = 34,
    label,
    game,
    dimmed = false,
  }: {
    initials: string;
    hue: string;
    size?: number;
    label?: string;
    /** The game, for its icon; none: the initials always. */
    game?: string;
    dimmed?: boolean;
  } = $props();

  const icons = gameIcons();
  $effect(() => {
    if (game) icons?.ensure();
  });

  const path = $derived(icons?.path(game) ?? null);
  /** The picture that didn't load: its initials instead. */
  let failed = $state<string | null>(null);
  const shown = $derived(path !== null && path !== failed ? path : null);
</script>

<span
  class="chip"
  role={label ? 'img' : undefined}
  aria-label={label}
  aria-hidden={label ? undefined : 'true'}
  style:--hue={hue}
  style:width="{size}px"
  style:height="{size}px"
  data-testid={shown ? 'game-icon' : undefined}
>
  {#if shown}
    <img src={shown} alt="" class:dimmed draggable="false" onerror={() => (failed = shown)} />
  {:else}
    {initials}
  {/if}
</span>

<style>
  .chip {
    display: inline-flex;
    flex: none;
    align-items: center;
    justify-content: center;
    overflow: hidden;
    border-radius: var(--r-10);
    background-color: color-mix(in srgb, var(--hue) 16%, transparent);
    color: var(--hue);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
    white-space: nowrap;
  }

  img {
    display: block;
    width: 100%;
    height: 100%;
    object-fit: contain;
  }

  img.dimmed {
    opacity: 0.55;
    filter: grayscale(1);
  }
</style>
