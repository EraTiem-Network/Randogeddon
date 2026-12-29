<!--
  A grid's (or an item's) cells on one canvas (dashboard/PackItemGrid.kt's ItemCells; a layout can have hundreds):
  each cell's layers from the sheets (lib/shared's `packCellOf`), its image where `packCellImageRect` puts it and its
  overlays where `packOverlayRect` does, each through its colour matrix; then its text at its bottom (bold, its size, a
  black shadow, its background where it has one). A cell nothing is known of, or whose image isn't there (yet), is a
  faint outline. The pointer on a cell sets the note; a tap does on a touch screen.
-->
<script lang="ts">
  import type { ItemNodeJs } from '#lib/shared.ts';
  import { EMPTY_CELL, throughMatrix, type ItemContext } from './items.ts';

  let { node, path, scale, ctx }: { node: ItemNodeJs; path: string; scale: number; ctx: ItemContext } = $props();

  let canvas: HTMLCanvasElement | undefined = $state();
  const cells = $derived(Array.from(node.cells));
  const width = $derived(node.width * scale);
  const height = $derived(node.height * scale);

  $effect(() => {
    const c = canvas;
    if (!c) return;
    const ratio = window.devicePixelRatio || 1;
    c.width = Math.max(1, Math.round(width * ratio));
    c.height = Math.max(1, Math.round(height * ratio));
    const g = c.getContext('2d');
    if (!g) return;
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.clearRect(0, 0, c.width, c.height);
    g.imageSmoothingQuality = 'medium';
    const k = scale * ratio;
    const stroke = Math.max(1, ratio);
    const items = ctx.items;
    const states = ctx.states;
    const sheets = ctx.sheets;
    const family = getComputedStyle(c).fontFamily;
    for (const at of cells) {
      const left = at.x * k;
      const top = at.y * k;
      const w = at.width * k;
      const h = at.height * k;
      const outline = () => {
        g.strokeStyle = EMPTY_CELL;
        g.lineWidth = stroke;
        g.strokeRect(left + stroke / 2, top + stroke / 2, Math.max(0, w - stroke), Math.max(0, h - stroke));
      };
      const cell = items.cell(at.item, states);
      if (!cell) {
        outline();
        continue;
      }
      const base = items.imageRect(cell, at.width, at.height, node.imageH, node.imageV);
      const baseKey = cell.layers[0]?.key ?? null;
      let drawn = false;
      for (const layer of cell.layers) {
        // A key without a sprite, or its sheet not loaded (yet): nothing of this layer
        const sprite = items.sprite(layer.key);
        if (!sprite) continue;
        const image = sheets[sprite.sheet];
        if (!image) continue;
        const rect = layer.overlay ? (baseKey ? items.overlayRect(base, baseKey, layer.key) : null) : base;
        if (!rect) continue;
        const sw = Math.max(1, Math.round(sprite.width * rect.shownWidth));
        const sh = Math.max(1, Math.round(sprite.height * rect.shownHeight));
        const from = throughMatrix(image, sprite.x, sprite.y, sw, sh, layer.matrix ? Array.from(layer.matrix) : null);
        g.drawImage(
          from.source,
          from.x,
          from.y,
          sw,
          sh,
          Math.round(left + rect.x * k),
          Math.round(top + rect.y * k),
          Math.max(1, Math.round(rect.width * k)),
          Math.max(1, Math.round(rect.height * k)),
        );
        if (!layer.overlay) drawn = true;
      }
      if (!drawn) outline();
      // Its text at its bottom, a pack pixel in from the side it is on
      if (cell.text === '') continue;
      const size = cell.textSize * k;
      g.font = `bold ${size}px ${family}`;
      const textWidth = g.measureText(cell.text).width;
      const textHeight = size * 1.17;
      const x =
        cell.textAlign < 0 ? left + k
        : cell.textAlign === 0 ? left + (w - textWidth) / 2
        : left + w - k - textWidth;
      const y = top + h - textHeight;
      if (cell.textBackground) {
        g.fillStyle = cell.textBackground;
        g.fillRect(x, y, textWidth, textHeight);
      }
      g.save();
      g.shadowColor = '#000';
      g.shadowOffsetX = k;
      g.shadowOffsetY = k;
      g.shadowBlur = k;
      g.fillStyle = cell.textColour;
      g.textBaseline = 'top';
      g.fillText(cell.text, x, y + (textHeight - size) / 2);
      g.restore();
    }
  });

  function point(event: PointerEvent) {
    const box = canvas!.getBoundingClientRect();
    const x = (event.clientX - box.left) / scale;
    const y = (event.clientY - box.top) / scale;
    // Cells can overlap (negative gaps): the one drawn last is on top
    let found = -1;
    for (let i = cells.length - 1; i >= 0; i--) {
      const c = cells[i]!;
      if (x >= c.x && x < c.x + c.width && y >= c.y && y < c.y + c.height) {
        found = i;
        break;
      }
    }
    ctx.hover(found < 0 ? null : { item: cells[found]!.item, source: path, x: event.clientX, y: event.clientY }, path);
  }

  function leave(event: PointerEvent) {
    // A mouse leaving takes its note; a finger lifted leaves the note of the cell it tapped
    if (event.pointerType !== 'touch') ctx.hover(null, path);
  }
</script>

<canvas
  bind:this={canvas}
  class="cells"
  style:width="{width}px"
  style:height="{height}px"
  data-testid="item-cells"
  onpointermove={point}
  onpointerdown={point}
  onpointerleave={leave}
></canvas>

<style>
  .cells {
    position: absolute;
    top: 0;
    left: 0;
    display: block;
  }
</style>
