<!--
  A slot's generated map, laid out by lib/shared's `layoutMap` as a tree of parent panels: its regions as boxes, what
  leads nowhere further as panels inside the box it is reached from, a tree from its start in one quiet colour, each
  location a dot (checked, open, available now), its name on hover; filtered by mapState. Where what opens a blocked
  region is known, a lock panel stands before it with those items' names, never where they are. The connections besides
  the tree are curves in the accent colour while the pointer is on a panel; a click pins them ([state]'s pins: another
  panel's instead, with Ctrl or Command both, empty space none); [all] draws every one faintly. The hovered and the
  pinned panels' own lines of the tree stand out in the text's colour. Boxes, lines and dots by SVG, the texts by the
  browser. A view onto it as tall as it at most (600 px in the panel, [large] all the room there is), scrolled by its
  bars or by dragging it; a name can be marked as text.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { mapClick, notePlace, worldMeasures, type WorldMapJs } from '#lib/shared.ts';
  import type { SlotMapState } from './maps.svelte.ts';

  let {
    world,
    filter,
    large,
    state: mapState,
    all,
  }: { world: WorldMapJs; filter: string; large: boolean; state: SlotMapState; all: boolean } = $props();

  const M = worldMeasures();
  /** Left free beside the boxes for the bars that scroll the map; the view at its tallest in the panel. */
  const SCROLL_BAR = 10;
  const MAP_VIEW = 600;
  /** A lock before a region's name, with the room after it. */
  const NAME_LOCK = 11;
  const TREE_STRENGTH = 0.55;
  const ALL_STRENGTH = 0.33;

  const nodes = $derived(Array.from(world.nodes));
  const lines = $derived(
    Array.from(world.lines).map((line) => ({ line, path: pathOf(Array.from(line.points)) })),
  );
  const order = $derived(Array.from(world.order));
  const pairs = $derived.by(() => {
    const flat = Array.from(world.connections);
    const out: [number, number][] = [];
    for (let i = 0; i + 1 < flat.length; i += 2) out.push([flat[i]!, flat[i + 1]!]);
    return out;
  });

  function pathOf(points: number[]): string {
    let d = '';
    for (let i = 0; i + 1 < points.length; i += 2) d += `${i === 0 ? 'M' : 'L'}${points[i]} ${points[i + 1]} `;
    return d.trim();
  }

  function curveOf(from: number, to: number): string {
    const c = Array.from(world.curve(from, to));
    return `M${c[0]} ${c[1]} C${c[2]} ${c[3]} ${c[4]} ${c[5]} ${c[6]} ${c[7]}`;
  }

  function shown(state: string): boolean {
    if (filter === 'OPEN') return state !== 'CHECKED';
    if (filter === 'AVAILABLE') return state === 'AVAILABLE';
    return true;
  }

  const BASE: Record<string, string> = { CHECKED: 'var(--c-muted)', OPEN: 'var(--c-text)', AVAILABLE: 'var(--c-ok)' };

  /** A lock's body and its shackle above (8 by 10), its top left at [x], [y]. */
  function lockShackle(x: number, y: number): string {
    return `M${x + 1.5} ${y + 3.5} A2.5 3.5 0 0 1 ${x + 6.5} ${y + 3.5}`;
  }

  // A pin whose region is gone (or whose lock opened) goes with it
  $effect(() => {
    const kept = Array.from(world.keptPins(mapState.pins));
    if (kept.length !== mapState.pins.length) mapState.pins = kept;
  });
  const pinned = $derived(Array.from(world.pinned(mapState.pins)));

  // What the pointer is on: a panel, and in it a location or none
  let hovered = $state<{ node: number; location: number | null } | null>(null);
  let pointer = $state({ x: 0, y: 0 });
  let noteHeight = $state(0);
  const hot = $derived(Array.from(new Set([...pinned, ...(hovered ? [hovered.node] : [])])));
  const hotLines = $derived(Array.from(new Set(hot.flatMap((n) => Array.from(world.treeLinesOf(n))))));
  const hotCurves = $derived.by(() => {
    const seen = new Set<string>();
    const out: [number, number][] = [];
    for (const n of hot) {
      for (const other of world.connectionsOf(n)) {
        const key = `${Math.min(n, other)}-${Math.max(n, other)}`;
        if (seen.has(key)) continue;
        seen.add(key);
        out.push([n, other]);
      }
    }
    return out;
  });
  const ends = $derived.by(() => {
    const own = new Set(hot);
    return Array.from(new Set(hot.flatMap((n) => Array.from(world.connectionsOf(n))))).filter((n) => !own.has(n));
  });
  const note = $derived(hovered ? world.note(hovered.node, hovered.location) : null);
  const noteAt = $derived(notePlace(pointer.x, pointer.y, 260, noteHeight, world.width, world.height, 4));

  function follow(event: PointerEvent) {
    const box = (event.currentTarget as HTMLElement).getBoundingClientRect();
    const x = event.clientX - box.left;
    const y = event.clientY - box.top;
    pointer = { x, y };
    const node = world.at(x, y) ?? null;
    const next = node === null ? null : { node, location: world.dotAt(node, x, y) ?? null };
    if (next?.node !== hovered?.node || next?.location !== hovered?.location) hovered = next;
  }

  // A click anywhere in the view pins the panel there, or clears the pins in empty space; a press the view's bars take,
  // or one that moves further than a few px before its release (the map dragged), is no click. A mouse drags the view,
  // but from a name it marks text
  let viewport: HTMLElement | undefined = $state();
  let mapArea: HTMLElement | undefined = $state();
  let press: { x: number; y: number; left: number; top: number; mouse: boolean } | null = null;

  function down(event: PointerEvent) {
    const view = viewport!;
    if (event.pointerType === 'mouse' && event.button !== 0) return;
    // On the view's own bars
    if (event.target === view && (event.offsetX > view.clientWidth || event.offsetY > view.clientHeight)) return;
    const text = (event.target as HTMLElement).closest('.name') !== null;
    const mouse = event.pointerType === 'mouse' && !text;
    press = { x: event.clientX, y: event.clientY, left: view.scrollLeft, top: view.scrollTop, mouse };
    if (mouse) {
      event.preventDefault();
      // Which keeps the browser from letting go of marked text
      const marked = getSelection();
      if (marked && view.contains(marked.anchorNode)) marked.removeAllRanges();
      view.setPointerCapture(event.pointerId);
    }
  }

  function drag(event: PointerEvent) {
    if (!press?.mouse || (event.buttons & 1) === 0) return;
    viewport!.scrollLeft = press.left - (event.clientX - press.x);
    viewport!.scrollTop = press.top - (event.clientY - press.y);
  }

  function up(event: PointerEvent) {
    const from = press;
    press = null;
    if (!from || !mapClick(from.x, from.y, event.clientX, event.clientY)) return;
    const box = mapArea!.getBoundingClientRect();
    const x = event.clientX - box.left;
    const y = event.clientY - box.top;
    const inside = x >= 0 && y >= 0 && x <= world.width && y <= world.height;
    const at = inside ? (world.at(x, y) ?? null) : null;
    const next = Array.from(world.clickPins(mapState.pins, at, event.ctrlKey || event.metaKey));
    if (next.length !== mapState.pins.length || next.some((p, i) => p !== mapState.pins[i])) mapState.pins = next;
  }

  const d = $derived(t().dialogs);
</script>

<!-- svelte-ignore a11y_no_static_element_interactions -->
<div
  class="viewport"
  class:large
  bind:this={viewport}
  style:max-height={large ? undefined : `${MAP_VIEW}px`}
  data-testid="world-map"
  onpointerdown={down}
  onpointermove={drag}
  onpointerup={up}
  onpointercancel={() => (press = null)}
>
  <div class="content" style:width="{world.width + SCROLL_BAR}px" style:height="{world.height + SCROLL_BAR}px">
    <!-- What follows the pointer: the panel or the dot it is on -->
    <div
      class="map"
      bind:this={mapArea}
      style:width="{world.width}px"
      style:height="{world.height}px"
      onpointermove={follow}
      onpointerleave={() => (hovered = null)}
    >
      <!-- The map: the tree, then each box and what is inside it -->
      <svg class="layer" width={world.width} height={world.height} aria-hidden="true">
        {#each lines as { line, path }, i (i)}
          <path
            d={path}
            fill="none"
            style:stroke={line.lock ? 'var(--c-warn)' : 'var(--c-muted)'}
            stroke-opacity={(line.lock ? 1 : TREE_STRENGTH) * (line.blocked ? M.blockedLine : 1)}
            stroke-width={M.treeLine}
            stroke-linejoin="round"
            stroke-dasharray={line.blocked ? '4 4' : undefined}
          />
        {/each}
        {#each order as n (n)}
          {@const node = nodes[n]!}
          {#if node.lock}
            {@const strength = filter !== 'AVAILABLE' ? 1 : 0.35}
            {#if node.box}
              <rect
                x={node.x}
                y={node.y}
                width={node.width}
                height={node.height}
                rx="8"
                style:fill="var(--c-panel)"
                fill-opacity={strength}
                style:stroke="var(--c-muted)"
                stroke-opacity={strength}
                stroke-width="1.2"
                stroke-dasharray="4 4"
              />
              {@render lock(node.headingX, node.headingY + 6, 'var(--c-warn)', strength)}
            {:else}
              <rect
                x={node.x}
                y={node.y}
                width={node.width}
                height={node.height}
                rx="6"
                fill="none"
                style:stroke="var(--c-warn)"
                stroke-opacity={0.8 * strength}
                stroke-width="1.2"
                stroke-dasharray="4 4"
              />
              {@render lock(node.headingX, node.headingY + 3, 'var(--c-warn)', strength)}
            {/if}
          {:else}
            {@const states = Array.from(node.states)}
            {@const inner = !node.box}
            {@const anyShown = filter === 'ALL' || states.some(shown)}
            {@const dim = (anyShown ? 1 : 0.35) * (node.blocked ? 0.6 : 1)}
            {@const edge = node.available
              ? 'var(--c-ok)'
              : node.blocked
                ? 'var(--c-muted)'
                : inner
                  ? null
                  : 'var(--c-border)'}
            <rect
              x={node.x}
              y={node.y}
              width={node.width}
              height={node.height}
              rx={inner ? 6 : 8}
              style:fill={inner
                ? `color-mix(in srgb, var(--c-text) var(--inner-tint), var(--c-panel))`
                : 'var(--c-panel)'}
              fill-opacity={dim}
              style:stroke={edge ?? 'none'}
              stroke-opacity={(node.available && inner ? 0.7 : 1) * dim}
              stroke-width={inner ? 1 : 1.2}
              stroke-dasharray={node.blocked ? '4 4' : undefined}
            />
            {#if node.blocked}
              {@render lock(node.headingX, node.headingY + (inner ? 3 : 6), 'var(--c-muted)', anyShown ? 0.9 : 0.35)}
            {/if}
            {#each states as s, i (i)}
              {@const cx = node.dotsX + (i % M.dotsPerRow) * M.dotStep + M.dot / 2}
              {@const cy = node.dotsY + Math.floor(i / M.dotsPerRow) * M.dotStep + M.dot / 2}
              {#if s === 'OPEN'}
                <circle
                  {cx}
                  {cy}
                  r={M.dot / 2 - 0.7}
                  fill="none"
                  style:stroke={BASE[s]}
                  stroke-opacity={shown(s) ? 1 : 0.15}
                  stroke-width="1.4"
                />
              {:else}
                <circle {cx} {cy} r={M.dot / 2} style:fill={BASE[s]} fill-opacity={shown(s) ? 1 : 0.15} />
              {/if}
            {/each}
          {/if}
        {/each}
      </svg>
      <!-- The headings' texts: a name (a lock panel's items) and at its end the count and the mark of connections -->
      {#each order as n (n)}
        {@const node = nodes[n]!}
        {@const inner = !node.box}
        {@const strength = filter !== 'AVAILABLE' ? 1 : 0.35}
        {@const anyShown = node.lock || filter === 'ALL' || Array.from(node.states).some(shown)}
        {@const dim = node.lock ? strength : (anyShown ? 1 : 0.35) * (node.blocked ? 0.6 : 1)}
        {@const lockRoom = node.lock && !node.box ? M.lockIcon : node.lock || node.blocked ? NAME_LOCK : 0}
        {#if node.lock && node.box}
          {#each node.opens as item, i (i)}
            <div
              class="heading box-name"
              style:left="{node.headingX + NAME_LOCK}px"
              style:top="{node.headingY + 3 + i * M.lockLine}px"
              style:width="{node.headingWidth - NAME_LOCK}px"
              style:opacity={strength}
            >
              <span class="name">{item}</span>
              {#if i === 0}{@render nodeEnd(node)}{/if}
            </div>
          {/each}
        {:else}
          <div
            class="heading"
            class:box-name={!inner}
            class:inner-name={inner}
            class:lock-name={node.lock}
            style:left="{node.headingX + lockRoom}px"
            style:top="{node.headingY + (node.lock ? 2 : inner ? 1.5 : 3)}px"
            style:width="{node.headingWidth - lockRoom}px"
            style:opacity={node.lock ? strength : inner ? 0.85 * dim : dim}
            data-testid="world-node"
            data-name={node.name}
          >
            <span class="name" style:--lines={node.lock ? node.headingLines : 1}>{node.name}</span>
            {@render nodeEnd(node)}
          </div>
        {/if}
      {/each}
      <!-- Over it, the hovered and pinned panels' tree lines, then the connections besides the tree -->
      <svg class="layer" width={world.width} height={world.height} aria-hidden="true">
        {#each hotLines as i (i)}
          {@const line = world.lines[i]!}
          <path
            d={lines[i]!.path}
            fill="none"
            style:stroke={line.lock ? 'var(--c-warn)' : 'var(--c-text)'}
            stroke-width={M.treeLine}
            stroke-linejoin="round"
            stroke-dasharray={line.blocked ? '4 4' : undefined}
          />
        {/each}
        {#if all}
          {#each pairs as [from, to], i (i)}
            <path
              d={curveOf(from, to)}
              fill="none"
              style:stroke="var(--c-accent)"
              stroke-opacity={ALL_STRENGTH}
              stroke-width={M.connectionLine * 0.75}
              stroke-linecap="round"
            />
          {/each}
        {/if}
        {#each hotCurves as [from, to] (`${from}-${to}`)}
          <path
            d={curveOf(from, to)}
            fill="none"
            style:stroke="var(--c-accent)"
            stroke-width={M.connectionLine}
            stroke-linecap="round"
            data-testid="world-curve"
          />
        {/each}
        {#each ends as n (n)}{@render outline(n, 1.5, '4 3')}{/each}
        {#each hot as n (n)}{@render outline(n, 2, undefined)}{/each}
      </svg>
      {#if note}
        <div
          class="note"
          style:left="{noteAt.x}px"
          style:top="{noteAt.y}px"
          bind:offsetHeight={noteHeight}
          data-testid="world-note"
        >
          {#if note.opensWith}
            {#each note.opens as item, i (i)}<span class="title">{item}</span>{/each}
            <span class="detail">{note.opensWith}</span>
          {:else}
            <span class="title">{note.title}</span>
            {#if note.detail}<span class="detail" class:ok={note.available}>{note.detail}</span>{/if}
            {#if note.blocked}<span class="detail warn">{note.blocked}</span>{/if}
          {/if}
          {#if note.connections}<span class="detail accent">{note.connections}</span>{/if}
        </div>
      {/if}
    </div>
  </div>
</div>

{#snippet lock(x: number, y: number, colour: string, alpha: number)}
  <rect x={x} y={y + 4} width="8" height="6" rx="1.5" style:fill={colour} fill-opacity={alpha} />
  <path d={lockShackle(x, y)} fill="none" style:stroke={colour} stroke-opacity={alpha} stroke-width="1.3" />
{/snippet}

{#snippet nodeEnd(node: (typeof nodes)[number])}
  {#if node.count}<span class="count">{node.count}</span>{/if}
  {#if node.mark}<span class="count">{node.mark}</span>{/if}
{/snippet}

{#snippet outline(n: number, width: number, dashes: string | undefined)}
  {@const node = nodes[n]!}
  <rect
    x={node.x - 1.5}
    y={node.y - 1.5}
    width={node.width + 3}
    height={node.height + 3}
    rx={node.box ? 9 : 7}
    fill="none"
    style:stroke="var(--c-accent)"
    stroke-width={width}
    stroke-dasharray={dashes}
  />
{/snippet}

<style>
  .viewport {
    /* An inner panel's ground: a shade off its box's */
    --inner-tint: 4.5%;
    overflow: auto;
    user-select: none;
  }

  :global(:root[data-mode='dark']) .viewport {
    --inner-tint: 6%;
  }

  .viewport.large {
    height: 100%;
  }

  .content {
    position: relative;
  }

  .map {
    position: relative;
  }

  .layer {
    position: absolute;
    top: 0;
    left: 0;
    overflow: visible;
    pointer-events: none;
  }

  .heading {
    position: absolute;
    display: flex;
    align-items: flex-start;
    gap: 6px;
    color: var(--c-text);
    font-weight: 600;
    line-height: 1.3;
    pointer-events: none;
  }

  .box-name {
    font-size: calc(11.5px * var(--font-text-scale));
  }

  .inner-name {
    font-size: calc(10.5px * var(--font-text-scale));
  }

  .lock-name {
    color: var(--c-warn-text);
  }

  .name {
    display: -webkit-box;
    flex: 1;
    min-width: 0;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: var(--lines, 1);
    line-clamp: var(--lines, 1);
    overflow-wrap: anywhere;
    text-overflow: ellipsis;
    cursor: text;
    pointer-events: auto;
    user-select: text;
  }

  .count {
    flex: none;
    padding-top: 1px;
    color: var(--c-muted);
    font-size: calc(10px * var(--font-text-scale));
    font-weight: 400;
    white-space: nowrap;
  }

  .note {
    position: absolute;
    display: flex;
    flex-direction: column;
    width: max-content;
    max-width: 260px;
    padding: 6px 10px;
    border: 1px solid var(--c-border);
    border-radius: var(--r-8);
    background-color: var(--c-panel);
    pointer-events: none;
  }

  .title {
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .detail {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .detail.ok {
    color: var(--c-ok-text);
  }

  .detail.warn {
    color: var(--c-warn-text);
  }

  .detail.accent {
    color: var(--c-accent);
  }
</style>
