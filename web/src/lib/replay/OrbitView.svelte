<!-- The replay as an orbit (orbit.ts), in the theme's colours, the games by their icons where the page has them. -->
<script lang="ts">
  import { untrack } from 'svelte';
  import { prefersReducedMotion } from 'svelte/motion';
  import { gameIcons } from '#lib/app/gameicons.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { cssColour, pageLook } from '#lib/maps/paint.svelte.ts';
  import { Orbit, type Palette } from './orbit.ts';
  import type { ReplayPlayer } from './player.svelte.ts';

  let { player }: { player: ReplayPlayer } = $props();

  let canvas: HTMLCanvasElement | undefined = $state();

  const icons = gameIcons();
  $effect(() => icons?.ensure());
  const replay = $derived(player.replay);
  const orbit = $derived(new Orbit(replay, prefersReducedMotion.current));

  const look = $derived.by((): Palette => {
    void pageLook.mode;
    return {
      text: cssColour('--c-text'),
      muted: cssColour('--c-muted'),
      panel: cssColour('--c-panel-alt'),
      ring: cssColour('--c-bar-background'),
      ok: cssColour('--c-ok'),
      key: cssColour('--c-key'),
      progression: cssColour('--c-progression'),
      useful: cssColour('--c-useful'),
      trap: cssColour('--c-trap'),
      hues: replay.slots.map(({ hue }) => cssColour(hue.slice('var('.length, -1))),
      font: getComputedStyle(document.body).fontFamily,
    };
  });

  /** The games' pictures, each loaded once; one that doesn't load is none. */
  const pictures = $derived.by(() => {
    const byPath = new Map<string, HTMLImageElement>();
    return replay.slots.map(({ game }) => {
      const path = icons?.path(game) ?? null;
      if (path === null) return null;
      let image = byPath.get(path);
      if (!image) {
        image = new Image();
        image.src = path;
        byPath.set(path, image);
      }
      return image;
    });
  });
  const picture = (slot: number) => {
    const image = pictures[slot];
    return image?.complete && image.naturalWidth > 0 ? image : null;
  };

  const percentOf = (share: number) => `${Math.floor(share * 100)} %`;
  const whole = $derived(percentOf(replay.percent(player.shown) / 100));

  // A jump: what was on its way is gone
  $effect(() => {
    void player.jumps;
    untrack(() => orbit.clear());
  });

  /** The events `from` to before `to` are heard, and the picture is drawn as it is at `now`. */
  export function frame(from: number, to: number, now: number) {
    const x = canvas?.getContext('2d');
    if (!canvas || !x) return;
    orbit.hear(from, to, now);
    const [width, height, scale] = [canvas.clientWidth, canvas.clientHeight, devicePixelRatio || 1];
    const [w, h] = [Math.round(width * scale), Math.round(height * scale)];
    if (canvas.width !== w || canvas.height !== h) [canvas.width, canvas.height] = [w, h];
    x.setTransform(scale, 0, 0, scale, 0, 0);
    const { shown } = player;
    const checked = shown.checked.reduce((sum, n) => sum + n, 0);
    const total = replay.slots.reduce((sum, slot) => sum + slot.total, 0);
    const below = t().replay.checksOf(t().number(checked), t().number(total));
    orbit.draw(x, width, height, now, shown, look, [whole, below], picture, (i) =>
      percentOf(replay.share(shown, i)),
    );
  }
</script>

<div role="img" aria-label={t().replay.picture(whole)} data-testid="replay-orbit">
  <canvas bind:this={canvas}></canvas>
</div>

<style>
  div,
  canvas {
    display: block;
    width: 100%;
    height: 100%;
  }
</style>
