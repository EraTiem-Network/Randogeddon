// The pack's item grid's drawing (dashboard/PackItemGrid.kt): its fixed colours (dark in every theme: packs draw their
// icons for PopTracker's dark window), what every node of the tree draws from, and an item image through its colour
// matrix (lib/shared's `PackLayer.matrix`, 4 rows of 5 on 0..255), worked out once a sprite and matrix.
import type { ItemStatesJs, PackItemsJs } from '#lib/shared.ts';
import type { SlotMapState } from './maps.svelte.ts';

/** The grid's surface, a group's header, the tab strip and its chosen tab. */
export const SURFACE = '#212121';
export const HEADER = '#2f2f2f';
export const STRIP = '#292929';
export const TAB_ON = '#3a3a3a';
/** Its texts: headers, texts and the chosen tab light, the other tabs dimmer. */
export const LIGHT = '#e8e8e8';
export const DIM = '#a8a8a8';
/** An empty cell's faint outline (nothing known of it, or its image not there). */
export const EMPTY_CELL = 'rgba(255, 255, 255, 0.149)';

/** The cell under the pointer (or tapped): its item's index, the node it is in, where the pointer is in the window. */
export interface ItemHover {
  item: number;
  source: string;
  x: number;
  y: number;
}

/** What every node of the tree draws from. */
export interface ItemContext {
  items: PackItemsJs;
  states: ItemStatesJs | null;
  /** The sheets loaded so far, by index. */
  sheets: Record<number, HTMLImageElement>;
  state: SlotMapState;
  hover: (at: ItemHover | null, source: string) => void;
}

const filtered = new Map<string, HTMLCanvasElement>();

/**
 * The part [sx], [sy], [sw], [sh] of [image] through [matrix] (`null`: as it is: the image itself), as something to
 * draw from with its own origin at 0, 0 where it is filtered.
 */
export function throughMatrix(
  image: HTMLImageElement,
  sx: number,
  sy: number,
  sw: number,
  sh: number,
  matrix: number[] | null,
): { source: CanvasImageSource; x: number; y: number } {
  if (!matrix) return { source: image, x: sx, y: sy };
  const key = `${image.src}|${sx},${sy},${sw},${sh}|${matrix.join(',')}`;
  let canvas = filtered.get(key);
  if (!canvas) {
    canvas = document.createElement('canvas');
    canvas.width = sw;
    canvas.height = sh;
    const g = canvas.getContext('2d', { willReadFrequently: true });
    if (!g) return { source: image, x: sx, y: sy };
    g.drawImage(image, sx, sy, sw, sh, 0, 0, sw, sh);
    const data = g.getImageData(0, 0, sw, sh);
    const px = data.data;
    for (let i = 0; i < px.length; i += 4) {
      const input = [px[i]!, px[i + 1]!, px[i + 2]!, px[i + 3]!];
      for (let row = 0; row < 4; row++) {
        let sum = matrix[row * 5 + 4]!;
        for (let k = 0; k < 4; k++) sum += matrix[row * 5 + k]! * input[k]!;
        px[i + row] = Math.min(255, Math.max(0, Math.round(sum)));
      }
    }
    g.putImageData(data, 0, 0);
    // A few hundred kept at most: the first made goes first
    if (filtered.size > 400) filtered.delete(filtered.keys().next().value!);
    filtered.set(key, canvas);
  }
  return { source: canvas, x: 0, y: 0 };
}
