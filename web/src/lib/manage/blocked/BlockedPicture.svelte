<!--
  The Blocked check's answer as a picture in its frame: slots as panels with their game's icon and name, checks as boxes
  (green: reachable now; checked: muted with a check mark; not followed: dashed; the check asked about with the accent's
  edge), items as pills in their classification's colour (the one asked about stronger, with its count of copies still
  to come), lines with arrow heads between them (many to checks shared by several: faint), "one of" or "all of" where
  a box's lines part. Laid out by lib/shared (its BlockedPicture), drawn here: shapes and lines by SVG, the texts by the
  browser. What the pointer is on stands out, its way a little less, the rest dimmed; a click keeps it ([pins], Ctrl or
  Command adds another, empty space lets go). A drag moves it, the wheel or a pinch zooms it, the button in its corner
  shows it whole again (faint while it is as shown first). [fill]: all the height it is given (over the window; a
  smaller picture in its middle), else as tall as it needs within bounds. [away]: shown over the window meanwhile, the
  frame alone.
-->
<script lang="ts">
  import { gameIcons } from '#lib/app/gameicons.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    blockedTexts,
    leastZoom,
    mapClick,
    mostZoom,
    pictureMeasures,
    PictureViewJs,
    wheelZoom,
    type BlockedPictureJs,
    type PictureSpotJs,
  } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';

  let {
    picture,
    pins,
    onpins,
    fill = false,
    away = false,
    testid = 'blocked-picture',
  }: {
    picture: BlockedPictureJs;
    pins: string[];
    onpins: (pins: string[]) => void;
    fill?: boolean;
    away?: boolean;
    testid?: string;
  } = $props();

  const M = pictureMeasures();
  const icons = gameIcons();

  let frame: HTMLElement | undefined = $state();
  let frameWidth = $state(0);
  let givenHeight = $state(0);
  /** Moved or zoomed by hand; `null`: as shown first. */
  let manual = $state.raw<PictureViewJs | null>(null);
  let hovered = $state.raw<PictureSpotJs | null>(null);

  const panels = $derived(Array.from(picture.panels));
  const boxes = $derived(Array.from(picture.boxes));
  const items = $derived(Array.from(picture.items));
  const words = $derived(Array.from(picture.words));

  // In a frame it is given, a picture smaller than the frame lies in its middle
  const centred = $derived(fill);
  const start = $derived(picture.start(Math.max(frameWidth, 1), fill ? Math.max(givenHeight, 1) : null));
  const frameHeight = $derived(start.height);
  const view = $derived(manual ? picture.keep(manual, frameWidth, frameHeight, centred) : start.view);
  const fit = $derived(picture.fit(frameWidth, frameHeight));
  const least = $derived(leastZoom(fit));
  const most = $derived(mostZoom(fit));

  // The way shown: the kept boxes' and pills' and the hovered one's; none: nothing dimmed
  const way = $derived(picture.way(pins, hovered));
  const paths = $derived(picture.paths(way));
  const wayBoxes = $derived(new Set(Array.from(way.boxes)));
  const wayItems = $derived(new Set(Array.from(way.items)));
  const hotBoxes = $derived(new Set(Array.from(way.hotBoxes)));
  const hotItems = $derived(new Set(Array.from(way.hotItems)));

  function strength(on: boolean, hot = false): number {
    if (!way.any || hot) return 1;
    return on ? M.onWay : M.dimmed;
  }

  const panelStrength = (own: number[]) =>
    strength(
      own.some((b) => wayBoxes.has(b)),
      own.some((b) => hotBoxes.has(b)),
    );

  $effect(() => {
    if (panels.length > 0) icons?.ensure();
  });

  // The frame's size: its width, and the height it is given where it fills
  $effect(() => {
    const box = frame;
    if (!box) return;
    const observer = new ResizeObserver(() => {
      frameWidth = box.clientWidth;
      givenHeight = box.clientHeight;
    });
    observer.observe(box);
    return () => observer.disconnect();
  });

  function show(next: PictureViewJs) {
    if (!next.same(view)) manual = next;
  }

  function zoomed(from: PictureViewJs, scale: number, atX: number, atY: number): PictureViewJs {
    return picture.zoomed(from, scale, atX, atY, frameWidth, frameHeight, centred);
  }

  /** Where [event] is in the frame (px from its top left corner). */
  function inFrame(event: { clientX: number; clientY: number }) {
    const box = frame!.getBoundingClientRect();
    return { x: event.clientX - box.left, y: event.clientY - box.top };
  }

  /** What of the picture lies at a point of the frame. */
  function spotAt(at: { x: number; y: number }): PictureSpotJs | null {
    return picture.at((at.x - view.x) / view.scale, (at.y - view.y) / view.scale) ?? null;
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
      show(zoomed(view, wheelZoom(view.scale, turn, least, most), at.x, at.y));
    };
    box.addEventListener('wheel', wheel, { passive: false });
    return () => box.removeEventListener('wheel', wheel);
  });

  // A drag moves it, two fingers zoom it at their middle; a press released within a few px of it is a click
  const pointers = new Map<number, { x: number; y: number }>();
  const dragging = new Set<number>();
  /** How far a pointer moves before it drags (px). */
  const SLOP = 3;
  /** Where the press that may be a click began on the page; `null`: none. */
  let press: { x: number; y: number } | null = null;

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
    if ((event.target as HTMLElement).closest('.fit')) return;
    pointers.set(event.pointerId, inFrame(event));
    press = pointers.size === 1 ? { x: event.clientX, y: event.clientY } : null;
    // The mouse's press begins no text selection in the card around it
    if (event.pointerType === 'mouse') event.preventDefault();
  }

  function move(event: PointerEvent) {
    if (event.pointerType !== 'touch') {
      const next = spotAt(inFrame(event));
      if (!sameSpot(next, hovered)) hovered = next;
    }
    const begun = pointers.get(event.pointerId);
    if (!begun) return;
    if (press && !mapClick(press.x, press.y, event.clientX, event.clientY)) press = null;
    if (!dragging.has(event.pointerId)) {
      const at = inFrame(event);
      if (Math.hypot(at.x - begun.x, at.y - begun.y) < SLOP) return;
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
      next = zoomed(next, scale, after.x, after.y);
    }
    const dx = after.x - before.x;
    const dy = after.y - before.y;
    if (dx !== 0 || dy !== 0) {
      next = picture.keep(new PictureViewJs(next.scale, next.x + dx, next.y + dy), frameWidth, frameHeight, centred);
    }
    show(next);
  }

  function up(event: PointerEvent) {
    const from = press;
    const was = pointers.has(event.pointerId);
    pointers.delete(event.pointerId);
    dragging.delete(event.pointerId);
    if (pointers.size === 0) press = null;
    if (!was || !from || !mapClick(from.x, from.y, event.clientX, event.clientY)) return;
    const at = inFrame(event);
    const x = (at.x - view.x) / view.scale;
    const y = (at.y - view.y) / view.scale;
    const next = Array.from(picture.clickPins(pins, x, y, event.ctrlKey || event.metaKey));
    if (next.length !== pins.length || next.some((p, i) => p !== pins[i])) onpins(next);
  }

  function cancel(event: PointerEvent) {
    pointers.delete(event.pointerId);
    dragging.delete(event.pointerId);
    press = null;
  }

  function sameSpot(a: PictureSpotJs | null, b: PictureSpotJs | null): boolean {
    return a === b || (a !== null && b !== null && a.item === b.item && a.index === b.index);
  }
</script>

<!-- svelte-ignore a11y_no_static_element_interactions -->
<div
  class="frame"
  class:fill
  bind:this={frame}
  style:height={fill ? undefined : `${frameHeight}px`}
  data-testid={testid}
  data-scale={view.scale}
  data-x={Math.round(view.x)}
  data-y={Math.round(view.y)}
  onpointerdown={down}
  onpointermove={move}
  onpointerup={up}
  onpointercancel={cancel}
  onpointerleave={() => (hovered = null)}
>
  {#if !away && frameWidth > 0}
    <div
      class="placed"
      style:width="{picture.width}px"
      style:height="{picture.height}px"
      style:transform="translate({view.x}px, {view.y}px) scale({view.scale})"
    >
      <svg class="layer" width={picture.width} height={picture.height} aria-hidden="true">
        <!-- The panels: a slot's checks in a column -->
        {#each panels as panel, k (k)}
          {@const a = panelStrength(Array.from(panel.boxes))}
          <rect
            x={panel.x}
            y={panel.y}
            width={panel.width}
            height={panel.height}
            rx="8"
            style:fill="var(--c-panel)"
            fill-opacity={a}
            style:stroke="var(--c-border)"
            stroke-opacity={a}
            stroke-width="1.2"
          />
        {/each}
        <!-- The lines: thin and quiet, the way shown in the accent and wider over them; one arrow head a far end -->
        <path
          d={paths.far}
          fill="none"
          style:stroke="var(--c-muted)"
          stroke-opacity={M.far * strength(false)}
          stroke-width={M.line}
          stroke-linecap="round"
          stroke-linejoin="round"
        />
        <path
          d={paths.quiet}
          fill="none"
          style:stroke="var(--c-muted)"
          stroke-opacity={0.75 * strength(false)}
          stroke-width={M.line}
          stroke-linecap="round"
          stroke-linejoin="round"
        />
        <path
          d={paths.shown}
          fill="none"
          style:stroke="var(--c-accent)"
          stroke-width={M.lineShown}
          stroke-linecap="round"
          stroke-linejoin="round"
        />
        <path d={paths.quietHeads} style:fill="var(--c-muted)" fill-opacity={0.75 * strength(false)} />
        <path d={paths.shownHeads} style:fill="var(--c-accent)" />
        <!-- The boxes: how each stands, a check mark on a checked one -->
        {#each boxes as box, b (b)}
          {@const hot = hotBoxes.has(b)}
          {@const a = strength(wayBoxes.has(b), hot)}
          <rect
            x={box.x}
            y={box.y}
            width={box.width}
            height={box.height}
            rx="6"
            style:fill={hot ? 'var(--hot-ground)' : box.reach ? 'var(--reach-ground)' : 'var(--box-ground)'}
            fill-opacity={a}
            style:stroke={box.edge}
            stroke-opacity={a}
            stroke-width={box.edgeWidth}
            stroke-dasharray={box.dashed ? '4 3' : undefined}
            data-testid="blocked-box"
          />
          {#if box.checked}
            {@const r = box.x + box.width - M.boxPadding}
            <path
              d="M{r - 10} {box.y + 12}L{r - 6.5} {box.y + 15.5}L{r} {box.y + 8}"
              fill="none"
              style:stroke="var(--c-muted)"
              stroke-opacity={a}
              stroke-width="1.7"
              stroke-linecap="round"
              stroke-linejoin="round"
            />
          {/if}
        {/each}
        <!-- The items' pills on the frame's ground -->
        {#each items as item, i (i)}
          {@const a = strength(wayItems.has(i), hotItems.has(i))}
          <g opacity={a}>
            <rect
              x={item.x}
              y={item.y}
              width={item.width}
              height={M.itemHeight}
              rx={M.itemHeight / 2}
              style:fill="var(--ground)"
            />
            <rect
              x={item.x}
              y={item.y}
              width={item.width}
              height={M.itemHeight}
              rx={M.itemHeight / 2}
              style:fill={item.color}
              fill-opacity={item.start ? 0.28 : 0.14}
              style:stroke={item.color}
              stroke-width={item.start ? 2 : 1.2}
              data-testid="blocked-item"
            />
          </g>
        {/each}
        <!-- What is hovered or kept: an edge in the accent round it -->
        {#each Array.from(way.hotBoxes) as b (`b${b}`)}
          {@const box = boxes[b]}
          {#if box}
            <rect
              x={box.x - 2}
              y={box.y - 2}
              width={box.width + 4}
              height={box.height + 4}
              rx="8"
              fill="none"
              style:stroke="var(--c-accent)"
              stroke-width="1.6"
              data-testid="blocked-hot"
            />
          {/if}
        {/each}
        {#each Array.from(way.hotItems) as i (`i${i}`)}
          {@const item = items[i]}
          {#if item}
            <rect
              x={item.x - 2}
              y={item.y - 2}
              width={item.width + 4}
              height={M.itemHeight + 4}
              rx={M.itemHeight / 2 + 2}
              fill="none"
              style:stroke="var(--c-accent)"
              stroke-width="1.6"
              data-testid="blocked-hot"
            />
          {/if}
        {/each}
      </svg>
      <!-- The texts, by the browser -->
      {#each panels as panel, k (k)}
        {@const path = icons?.path(panel.game) ?? null}
        <div
          class="heading"
          style:left="{panel.x + M.headingSide}px"
          style:top="{panel.y + M.panelHeader / 2 + 2 - 8}px"
          style:width="{panel.width - 2 * M.headingSide}px"
          style:opacity={panelStrength(Array.from(panel.boxes))}
        >
          {#if path}<img class="icon" src={path} alt="" draggable="false" />{/if}
          <span class="text name">{panel.slotName}</span>
          <span class="text game">{panel.game}</span>
        </div>
      {/each}
      {#each words as w (w.box)}
        <span
          class="words"
          style:left="{w.x - M.wordsPad}px"
          style:top="{w.bottom}px"
          style:padding="0 {M.wordsPad}px"
        >
          <span
            class="text"
            style:max-width="{w.text.width}px"
            style:color={w.text.color}
            style:font-size="calc({w.text.size}px * var(--font-text-scale))"
            style:font-weight={w.text.weight}
            style:opacity={strength(wayBoxes.has(w.box), hotBoxes.has(w.box))}>{w.text.text}</span
          >
        </span>
      {/each}
      {#each boxes as box, b (b)}
        {@const a = strength(wayBoxes.has(b), hotBoxes.has(b))}
        {#each Array.from(box.lines) as line, n (n)}
          <span
            class="text line"
            style:left="{box.x + M.boxPadding}px"
            style:top="{box.y + M.boxPadding + n * M.boxLine}px"
            style:height="{M.boxLine}px"
            style:line-height="{M.boxLine}px"
            style:max-width="{line.width}px"
            style:color={line.color}
            style:font-size="calc({line.size}px * var(--font-text-scale))"
            style:font-weight={line.weight}
            style:opacity={a}
            data-testid={n === 0 ? 'blocked-box-name' : undefined}>{line.text}</span
          >
        {/each}
        {#if box.chip}
          <span
            class="text chip"
            style:left="{box.x + 3}px"
            style:top="{box.y + box.height + 1.5}px"
            style:max-width="{box.chip.width}px"
            style:color={box.chip.color}
            style:font-size="calc({box.chip.size}px * var(--font-text-scale))"
            style:opacity={a}>{box.chip.text}</span
          >
        {/if}
      {/each}
      {#each items as item, i (i)}
        {@const a = strength(wayItems.has(i), hotItems.has(i))}
        <div
          class="label"
          style:left="{item.x + M.itemSide}px"
          style:top="{item.y}px"
          style:height="{M.itemHeight}px"
          style:max-width="{item.name.width}px"
          style:opacity={a}
        >
          <span
            class="text item-name"
            style:color={item.name.color}
            style:font-size="calc({item.name.size}px * var(--font-text-scale))"
            style:font-weight={item.name.weight}>{item.name.text}</span
          >
          {#if item.owner}
            <span
              class="text owner"
              style:max-width="{item.owner.width}px"
              style:color={item.owner.color}
              style:font-size="calc({item.owner.size}px * var(--font-text-scale))">{item.owner.text}</span
            >
          {/if}
        </div>
        {#if item.copies !== null}
          <span
            class="badge"
            style:left="{item.x + item.width - M.itemSide / 2}px"
            style:top="{item.y + M.itemHeight / 2 - M.badge / 2}px"
            style:height="{M.badge}px"
            style:padding="0 {M.badgeSide}px"
            style:background-color={item.color}
            style:opacity={a}>{item.copies}</span
          >
        {/if}
        {#if item.chip}
          <span
            class="text chip"
            style:left="{item.x + 4}px"
            style:top="{item.y + M.itemHeight + 1.5}px"
            style:max-width="{item.chip.width}px"
            style:color={item.chip.color}
            style:font-size="calc({item.chip.size}px * var(--font-text-scale))"
            style:opacity={a}>{item.chip.text}</span
          >
        {/if}
      {/each}
    </div>
    <!-- Shows the whole picture again (faint while it is as shown first) -->
    <span class="fit">
      <IconButton
        icon="ZOOM_FIT"
        label={blockedTexts(t()).blockedFit}
        size={28}
        tint={manual === null ? 'var(--c-muted)' : undefined}
        background="var(--c-panel)"
        testid="blocked-fit"
        onclick={() => (manual = picture.keep(new PictureViewJs(fit, 0, 0), frameWidth, frameHeight, centred))}
      />
    </span>
  {/if}
</div>

<style>
  .frame {
    /* On the card's ground a shade apart; a box's ground a shade off its panel's (as the map's inner panels) */
    --ground: color-mix(in srgb, var(--c-text) 3.5%, var(--c-panel));
    --box-ground: color-mix(in srgb, var(--c-text) 4.5%, var(--c-panel));
    --reach-ground: color-mix(in srgb, var(--c-ok) 13%, var(--c-panel));
    --hot-ground: color-mix(in srgb, var(--c-accent) 16%, var(--c-panel));
    position: relative;
    width: 100%;
    overflow: hidden;
    border-radius: var(--r-10);
    background-color: var(--ground);
    box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--c-border) 60%, transparent);
    touch-action: none;
    user-select: none;
  }

  :global(:root[data-mode='dark']) .frame {
    --ground: color-mix(in srgb, var(--c-text) 5%, var(--c-panel));
    --box-ground: color-mix(in srgb, var(--c-text) 6%, var(--c-panel));
  }

  .frame.fill {
    height: 100%;
  }

  .placed {
    position: absolute;
    top: 0;
    left: 0;
    transform-origin: 0 0;
    pointer-events: none;
  }

  .layer {
    position: absolute;
    top: 0;
    left: 0;
    overflow: visible;
  }

  .text {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .line,
  .chip {
    position: absolute;
    display: block;
    line-height: 1.4;
  }

  .chip {
    font-weight: 400;
  }

  .heading {
    position: absolute;
    display: flex;
    align-items: center;
    height: 16px;
    line-height: 16px;
  }

  .heading .name {
    flex: 0 1 auto;
    min-width: 0;
    color: var(--c-text);
    font-size: calc(11.5px * var(--font-text-scale));
    font-weight: 600;
  }

  /* The game where the name leaves room for it: it gives way first */
  .heading .game {
    flex: 0 1000 auto;
    min-width: 0;
    margin-left: 5px;
    color: var(--c-muted);
    font-size: calc(10px * var(--font-text-scale));
  }

  .icon {
    display: block;
    flex: none;
    width: 14px;
    height: 14px;
    margin-right: 5px;
    object-fit: contain;
  }

  .words {
    position: absolute;
    display: inline-flex;
    transform: translateY(-100%);
    border-radius: 3px;
    background-color: color-mix(in srgb, var(--ground) 85%, transparent);
    line-height: 1.3;
  }

  .label {
    position: absolute;
    display: flex;
    align-items: center;
    white-space: nowrap;
  }

  .item-name {
    flex: 0 1 auto;
    min-width: 0;
  }

  .owner {
    flex: none;
  }

  .badge {
    position: absolute;
    display: inline-flex;
    align-items: center;
    transform: translateX(-100%);
    border-radius: 7px;
    color: var(--c-on-brand);
    font-size: calc(10px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1;
  }

  .fit {
    position: absolute;
    right: 6px;
    bottom: 6px;
    display: flex;
  }
</style>
