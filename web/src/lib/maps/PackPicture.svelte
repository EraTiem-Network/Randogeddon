<!--
  A pack's map's image at [scale] (px an image pixel) with a square for each place [filter] shows, and the note of the
  one under the pointer (or tapped) beside it, kept inside the image (dashboard/PackMap.kt's PackPicture). Around each
  square a dark line (as far out as the pack's border, 1.5 px at least), inside it a light one: seen on a dark map and
  a light one alike; within, its parts by its checks' states (available, sequence break, inspect, open, checked
  fainter). The image by the browser, the squares by SVG; the pointer moves only the note and the hovered square's
  ring.
-->
<script lang="ts">
  import { notePlace, squareDark, squareLight, type PackMapViewJs } from '#lib/shared.ts';
  import PlaceText from './PlaceText.svelte';

  let {
    map,
    image,
    width,
    height,
    scale,
    filter,
  }: {
    map: PackMapViewJs;
    image: HTMLImageElement | null;
    width: number;
    height: number;
    scale: number;
    filter: string;
  } = $props();

  const DARK = squareDark();
  const LIGHT = squareLight();

  const shownWidth = $derived(width * scale);
  const shownHeight = $derived(height * scale);
  const border = $derived(map.border(scale));
  const outer = $derived(Math.max(border, 1.5));
  const INNER = 1;

  /** Each place drawn: where its square is, its parts. */
  const squares = $derived(
    Array.from(map.places).flatMap((place, i) => {
      if (!place.shownBy(filter)) return [];
      const edge = map.edge(i, scale);
      const left = place.x * scale - edge / 2;
      const top = place.y * scale - edge / 2;
      const inside = edge - 2 * INNER;
      return [{ i, place, edge, left, top, inside, parts: Array.from(map.parts(i, inside)) }];
    }),
  );

  let hovered = $state<number | null>(null);
  let pointer = $state({ x: 0, y: 0 });
  let noteWidth = $state(0);
  let noteHeight = $state(0);
  // A filter or another map: no note of a place it hides (a new answer of the same map's logic keeps it)
  const mapName = $derived(map.name);
  $effect(() => {
    void mapName;
    void filter;
    hovered = null;
  });

  const note = $derived(hovered === null ? null : map.note(hovered, true));
  const ring = $derived.by(() => {
    if (hovered === null) return null;
    const place = map.places[hovered];
    if (!place) return null;
    const reach = map.edge(hovered, scale) / 2 + outer + 2;
    return { x: place.x * scale, y: place.y * scale, reach };
  });
  const noteAt = $derived(
    notePlace(pointer.x, pointer.y, noteWidth, noteHeight, shownWidth, shownHeight, 4),
  );

  function follow(event: PointerEvent) {
    const box = (event.currentTarget as HTMLElement).getBoundingClientRect();
    const x = event.clientX - box.left;
    const y = event.clientY - box.top;
    pointer = { x, y };
    const next = map.placeAt(x, y, scale, filter) ?? null;
    if (next !== hovered) hovered = next;
  }

  function leave(event: PointerEvent) {
    if (event.pointerType !== 'touch') hovered = null;
  }
</script>

<!-- svelte-ignore a11y_no_static_element_interactions -->
<div
  class="picture"
  style:width="{shownWidth}px"
  style:height="{shownHeight}px"
  data-testid="pack-picture"
  onpointermove={follow}
  onpointerdown={follow}
  onpointerleave={leave}
>
  {#if image}
    <img class="image" src={image.src} alt="" draggable="false" width={shownWidth} height={shownHeight} />
  {/if}
  <svg class="squares" width={shownWidth} height={shownHeight} aria-hidden="true">
    {#each squares as square (square.i)}
      <g data-testid="map-place" data-place={square.place.name} data-states={square.place.states.join(' ')}>
        <rect
          x={square.left - outer}
          y={square.top - outer}
          width={square.edge + 2 * outer}
          height={square.edge + 2 * outer}
          fill={DARK.colour}
          fill-opacity={DARK.alpha}
        />
        <rect
          x={square.left}
          y={square.top}
          width={square.edge}
          height={square.edge}
          fill={LIGHT.colour}
          fill-opacity={LIGHT.alpha}
        />
        {#each square.parts as part, j (j)}
          <rect
            x={square.left + INNER + part.from}
            y={square.top + INNER}
            width={part.to - part.from}
            height={square.inside}
            style:fill={part.paint.colour}
            fill-opacity={part.paint.alpha}
          />
        {/each}
      </g>
    {/each}
    {#if ring}
      <rect
        x={ring.x - ring.reach}
        y={ring.y - ring.reach}
        width={2 * ring.reach}
        height={2 * ring.reach}
        fill="none"
        stroke={LIGHT.colour}
        stroke-opacity={LIGHT.alpha}
        stroke-width="2"
      />
      <rect
        x={ring.x - ring.reach - 2}
        y={ring.y - ring.reach - 2}
        width={2 * ring.reach + 4}
        height={2 * ring.reach + 4}
        fill="none"
        stroke={DARK.colour}
        stroke-opacity={DARK.alpha}
        stroke-width="1"
      />
    {/if}
  </svg>
  {#if note}
    <div
      class="note"
      style:left="{noteAt.x}px"
      style:top="{noteAt.y}px"
      bind:offsetWidth={noteWidth}
      bind:offsetHeight={noteHeight}
      data-testid="place-note"
    >
      <PlaceText {note} />
    </div>
  {/if}
</div>

<style>
  .picture {
    position: relative;
  }

  .image {
    position: absolute;
    top: 0;
    left: 0;
    display: block;
    max-width: none;
    pointer-events: none;
  }

  .squares {
    position: absolute;
    top: 0;
    left: 0;
    overflow: visible;
  }

  .note {
    position: absolute;
    display: flex;
    flex-direction: column;
    max-width: 300px;
    padding: 6px 10px;
    border: 1px solid var(--c-border);
    border-radius: var(--r-8);
    background-color: var(--c-panel);
    color: var(--c-text);
    pointer-events: none;
    width: max-content;
  }
</style>
