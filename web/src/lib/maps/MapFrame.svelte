<!--
  The frame's view onto a map's image (dashboard/PackMap.kt's MapFrame): [imageWidth] by [imageHeight] pixels,
  [picture] draws it at a scale. The whole image in it while auto-fit is on and it isn't zoomed or moved by hand (the
  state's views), else as it was left (with auto-fit off, a change of the frame's size leaves the view as it was), kept
  on the frame. The wheel and a pinch zoom at the pointer, a drag moves it, a double click shows it whole; a bar in its
  corner zooms, shows it whole and switches auto-fit. In the panel as tall as the image at its width (within bounds),
  [large] over the window all there is. [over]: above the image (that it loads).
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    fitView,
    keepInFrame,
    leastZoom,
    mostZoom,
    panBy,
    panelFrameHeight,
    wheelZoom,
    zoomAt,
    zoomIn,
    zoomOut,
    type FrameViewJs,
  } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';
  import { chooseAutoFit, mapSettings, type SlotMapState } from './maps.svelte.ts';

  let {
    state: mapState,
    index,
    imageWidth,
    imageHeight,
    large,
    over,
    picture,
  }: {
    state: SlotMapState;
    index: number;
    imageWidth: number;
    imageHeight: number;
    large: boolean;
    over?: Snippet;
    picture: Snippet<[number]>;
  } = $props();

  let frame: HTMLElement | undefined = $state();
  let frameWidth = $state(0);
  let frameHeight = $state(0);

  const fitted = $derived(fitView(frameWidth, frameHeight, imageWidth, imageHeight));
  const manual = $derived(mapState.views[index] ?? null);
  const view = $derived(
    manual ? keepInFrame(manual, frameWidth, frameHeight, imageWidth, imageHeight) : fitted,
  );
  const least = $derived(leastZoom(fitted.scale));
  const most = $derived(mostZoom(fitted.scale));
  const fitting = $derived(mapSettings.autoFit && manual === null);
  const d = $derived(t().dialogs);

  // The frame's size; with auto-fit off the view stays as it was shown before the frame changed
  $effect(() => {
    const box = frame;
    if (!box) return;
    const observer = new ResizeObserver(() => {
      const width = box.clientWidth;
      const height = box.clientHeight;
      if (width === frameWidth && height === frameHeight) return;
      if (!mapSettings.autoFit && !mapState.views[index] && frameWidth > 0) {
        mapState.setView(index, fitView(frameWidth, frameHeight, imageWidth, imageHeight));
      }
      frameWidth = width;
      frameHeight = height;
    });
    observer.observe(box);
    return () => observer.disconnect();
  });

  function show(next: FrameViewJs) {
    if (!next.same(view)) mapState.setView(index, next);
  }

  function zoomTo(scale: number, atX = frameWidth / 2, atY = frameHeight / 2) {
    show(zoomAt(view, scale, atX, atY, frameWidth, frameHeight, imageWidth, imageHeight));
  }

  function whole() {
    mapState.setView(index, null);
  }

  function autoFit() {
    if (fitting) chooseAutoFit(false);
    else if (mapSettings.autoFit) whole();
    else {
      chooseAutoFit(true);
      mapState.views = {};
    }
  }

  /** Where [event] is in the frame (px from its top left corner). */
  function inFrame(event: { clientX: number; clientY: number }) {
    const box = frame!.getBoundingClientRect();
    return { x: event.clientX - box.left, y: event.clientY - box.top };
  }

  // The wheel zooms at the pointer: a listener of its own, since the page mustn't scroll under it
  $effect(() => {
    const box = frame;
    if (!box) return;
    const wheel = (event: WheelEvent) => {
      if (event.ctrlKey && event.deltaY === 0) return;
      event.preventDefault();
      const turn = event.deltaMode === 1 ? event.deltaY / 3 : event.deltaMode === 2 ? event.deltaY : event.deltaY / 100;
      const at = inFrame(event);
      zoomTo(wheelZoom(view.scale, turn, least, most), at.x, at.y);
    };
    box.addEventListener('wheel', wheel, { passive: false });
    return () => box.removeEventListener('wheel', wheel);
  });

  // A drag moves the view, two fingers zoom it at their middle (and move it with it)
  const pointers = new Map<number, { x: number; y: number }>();
  /** The pointers dragging: taken by the frame only once they moved (a click on a place keeps its note). */
  const dragging = new Set<number>();
  /** How far a pointer moves before it drags (px), as Compose's touch slop. */
  const SLOP = 3;

  function middle() {
    const all = Array.from(pointers.values());
    const x = all.reduce((sum, p) => sum + p.x, 0) / all.length;
    const y = all.reduce((sum, p) => sum + p.y, 0) / all.length;
    const [a, b] = all;
    const spread = a && b ? Math.hypot(a.x - b.x, a.y - b.y) : 0;
    return { x, y, spread };
  }

  function down(event: PointerEvent) {
    if (event.pointerType === 'mouse' && event.button !== 0) return;
    if ((event.target as HTMLElement).closest('.bar')) return;
    pointers.set(event.pointerId, inFrame(event));
  }

  function move(event: PointerEvent) {
    const start = pointers.get(event.pointerId);
    if (!start) return;
    if (!dragging.has(event.pointerId)) {
      const at = inFrame(event);
      if (Math.hypot(at.x - start.x, at.y - start.y) < SLOP) return;
      dragging.add(event.pointerId);
      frame?.setPointerCapture(event.pointerId);
    }
    const before = middle();
    pointers.set(event.pointerId, inFrame(event));
    const after = middle();
    let next = view;
    if (pointers.size >= 2 && before.spread > 0 && after.spread > 0) {
      const wanted = next.scale * (after.spread / before.spread);
      const scale = Math.min(Math.max(wanted, Math.min(least, next.scale)), Math.max(most, next.scale));
      next = zoomAt(next, scale, after.x, after.y, frameWidth, frameHeight, imageWidth, imageHeight);
    }
    const dx = after.x - before.x;
    const dy = after.y - before.y;
    if (dx !== 0 || dy !== 0) next = panBy(next, dx, dy, frameWidth, frameHeight, imageWidth, imageHeight);
    show(next);
  }

  function up(event: PointerEvent) {
    pointers.delete(event.pointerId);
    dragging.delete(event.pointerId);
  }
</script>

<!-- svelte-ignore a11y_no_static_element_interactions -->
<div
  class="map-frame"
  class:large
  bind:this={frame}
  style:height={large ? undefined : `${panelFrameHeight(frameWidth || 600, imageWidth, imageHeight)}px`}
  data-testid="map-image-frame"
  data-scale={view.scale}
  data-x={Math.round(view.x)}
  data-y={Math.round(view.y)}
  onpointerdown={down}
  onpointermove={move}
  onpointerup={up}
  onpointercancel={up}
  ondblclick={whole}
>
  {#if frameWidth > 0}
    <div class="placed" style:transform="translate({view.x}px, {view.y}px)">{@render picture(view.scale)}</div>
  {/if}
  {@render over?.()}
  <!-- The view's bar: smaller, larger, the whole map, and auto-fit (filled while it holds this view) -->
  <div class="bar card">
    <IconButton
      icon="ZOOM_OUT"
      label={d.mapZoomOut}
      size={30}
      background="var(--c-panel)"
      testid="map-zoom-out"
      onclick={() => zoomTo(zoomOut(view.scale, least))}
    />
    <IconButton
      icon="ZOOM_IN"
      label={d.mapZoomIn}
      size={30}
      background="var(--c-panel)"
      testid="map-zoom-in"
      onclick={() => zoomTo(zoomIn(view.scale, most))}
    />
    <IconButton
      icon="ZOOM_FIT"
      label={d.mapFit}
      size={30}
      tint={manual === null ? 'var(--c-muted)' : undefined}
      background="var(--c-panel)"
      testid="map-fit"
      onclick={whole}
    />
    <span class="bar-divider"></span>
    <IconButton
      icon="AUTO_FIT"
      label={d.mapAutoFit}
      size={30}
      tint={fitting ? 'var(--c-on-brand)' : 'var(--c-muted)'}
      background={fitting ? 'var(--c-accent)' : 'var(--c-panel)'}
      testid="map-auto-fit"
      onclick={autoFit}
    />
  </div>
</div>

<style>
  .map-frame {
    position: relative;
    width: 100%;
    overflow: hidden;
    touch-action: none;
    user-select: none;
  }

  .map-frame.large {
    height: 100%;
  }

  .placed {
    position: absolute;
    top: 0;
    left: 0;
    transform-origin: 0 0;
  }

  .bar {
    position: absolute;
    right: 8px;
    bottom: 8px;
    display: flex;
    align-items: center;
    gap: 2px;
    padding: 3px;
    border-radius: var(--r-10);
  }

  .bar-divider {
    width: 1px;
    height: 20px;
    margin: 0 2px;
    background-color: var(--c-border);
  }
</style>
