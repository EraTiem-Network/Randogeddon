// A tracker pack's items: its layout of them, and how each looks now. PopTracker says which image an item shows and
// what is done to it (its `Icon`); here that becomes images over each other with a colour matrix each, and the places
// they lie at, all in the pack's pixels.
import { fromOrigin } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import { clamp } from './frame.ts';
import type { ItemData, ItemNodeData, ItemsData, ItemStateData, Sprite } from './models.ts';

const GROUP = { header: 24, padding: 4, spacing: 4 };
const TAB_STRIP = 28;
const TEXT = { character: 7, height: 16 };
/** A text over an item: its colour, and a count's at its most. */
const COLOURS = { text: 0xffdcdcdc, full: 0xff1fff1f };

const MEASURES = {
  /** Around the items, and beside them for a scroll bar. */
  surfacePad: 8,
  scrollRoom: 10,
  /** Below the large map: their share of its height at most. */
  belowShare: 0.4,
  /** How large they are drawn at most: in the panel, and with the large map. */
  mostPanel: 1.5,
  mostBeside: 1.25,
};
/** Beside the large map: how wide at least, their share at most, and how small they are drawn there at least. */
const BESIDE = { least: 260, share: 0.4, scale: 0.75 };

export function itemGridMeasures(): typeof MEASURES {
  return MEASURES;
}

/** PopTracker's items, live or as last known. */
export interface ItemStates {
  count: number;
  states: ReadonlyMap<string, ItemStateData>;
}

/** 4 rows (red, green, blue, alpha) of the shares of r, g, b, a and an offset. */
type Matrix = number[];

/** An image of a cell: its sprite, its colours (`null`: as they are), whether it lies over the first one. */
export interface Layer {
  key: string;
  matrix: Matrix | null;
  overlay: boolean;
}

/** What a cell shows now: its images, and its text at the bottom (`textAlign` -1 left, 0 centred, 1 right). */
export interface Cell {
  layers: Layer[];
  text: string;
  textColour: string;
  textAlign: number;
  textSize: number;
  textBackground: string | null;
  name: string;
  /** What its image's shape is taken from (0: the image itself). */
  imageWidth: number;
  imageHeight: number;
}

/** A sprite's key: its path as a pack writes it, made the same however it does. */
function keyOf(path: string): string {
  const key = path.trim().replaceAll('\\', '/');
  return key.replace(/^(?:\.\/|\/)+/, '').toLowerCase();
}

/** `keep` of a colour itself, and what each of red, green and blue adds to all three. */
function matrixOf(r: number, g: number, b: number, keep = 0): Matrix {
  return [r + keep, g, b, 0, 0, r, g + keep, b, 0, 0, r, g, b + keep, 0, 0, 0, 0, 0, 1, 0];
}

function numberOr(text: string | undefined, other: number): number {
  const value = Number(text);
  return text && Number.isFinite(value) ? value : other;
}

/** What PopTracker's filter `name` does to the colours; `null`: nothing. */
function matrixFor(name: string, given: string[] = []): Matrix | null {
  const weights = (kind: string | undefined) =>
    /^bt\.?601$/i.test(kind ?? '') ? [0.21, 0.72, 0.07] : [1 / 3, 1 / 3, 1 / 3];
  const grey = (kind: string | undefined, by: number, keep = 0) => {
    const [r, g, b] = weights(kind);
    return matrixOf(r! * by, g! * by, b! * by, keep);
  };
  switch (name) {
    case 'grey':
    case 'gray':
    case 'disable':
      return grey('bt601', 2 / 3);
    case 'greyscale':
    case 'grayscale':
      return grey(given[0], 1);
    case 'saturation': {
      const kept = numberOr(given[0], 0.5);
      return grey(given[1], 1 - kept, kept);
    }
    case 'brightness':
      return matrixOf(0, 0, 0, numberOr(given[0], 0.5));
    case 'dim':
      return matrixOf(0, 0, 0, 0.5);
    default:
      return null;
  }
}

/** `first`, then `next`. */
function composed(first: Matrix | null, next: Matrix | null): Matrix | null {
  if (!first || !next) return first ?? next;
  return next.map((_, i) => {
    const [row, column] = [i - (i % 5), i % 5];
    let sum = column === 4 ? next[row + 4]! : 0;
    for (let k = 0; k < 4; k++) sum += next[row + k]! * first[k * 5 + column]!;
    return sum;
  });
}

const partsOf = (mod: string) => mod.split('|').map((part) => part.trim());
const isDisabled = (name: string) => name === '@disabled' || name === '@disable';

/** An `Icon`: its image's file and what is done to it, in order. */
function iconOf(icon: string): { file: string; mods: string[] } {
  const cut = icon.indexOf(':');
  if (cut < 0) return { file: icon.trim(), mods: [] };
  const mods = icon.slice(cut + 1).split(',').map((mod) => mod.trim());
  return { file: icon.slice(0, cut).trim(), mods: mods.filter((mod) => mod !== '') };
}

/** Its images: the item's, then each `overlay|path|filters`; what follows one applies to all before it. */
function layersOf({ file, mods }: ReturnType<typeof iconOf>, disabled: string[]): Layer[] {
  if (file === '') return [];
  const layers: Layer[] = [{ key: keyOf(file), matrix: null, overlay: false }];
  const own = disabled.flatMap((mod) => mod.split(','));
  const ofPack = own.reduce<Matrix | null>((matrix, mod) => {
    const [name, ...given] = partsOf(mod);
    return composed(matrix, matrixFor(name!, given));
  }, null);
  const apply = (mod: string, inside: boolean) => {
    const [name, ...given] = partsOf(mod);
    if (isDisabled(name!)) {
      // In the pack's own list its name does nothing: it would never end
      if (!inside) for (const one of own) apply(one, true);
    } else if (name === 'overlay') {
      const [path, ...filters] = given;
      if (!path) return;
      const matrix = filters.reduce<Matrix | null>(
        (before, filter) => composed(before, isDisabled(filter) ? ofPack : matrixFor(filter)),
        null,
      );
      layers.push({ key: keyOf(path), matrix, overlay: true });
    } else {
      const matrix = matrixFor(name!, given);
      if (matrix) for (const layer of layers) layer.matrix = composed(layer.matrix, matrix);
    }
  };
  for (const mod of mods) apply(mod, false);
  return layers;
}

/** A colour as packs write it (`#rgb`, `#rrggbb`, `#argb`, `#aarrggbb`), as `0xAARRGGBB`; `null`: none. */
function colourOf(text: string): number | null {
  const hex = /^#((?:[\da-f]{3}){1,2}|(?:[\da-f]{4}){1,2})$/i.exec(text.trim())?.[1];
  if (!hex) return null;
  const full = hex.length < 6 ? hex.replace(/./g, '$&$&') : hex;
  return parseInt(full.padStart(8, 'f'), 16);
}

function cssOf(argb: number): string {
  const [a, r, g, b] = [24, 16, 8, 0].map((bits) => (argb >>> bits) & 0xff);
  if (a === 0xff) return `#${argb.toString(16).slice(2)}`;
  return `rgba(${r}, ${g}, ${b}, ${Math.round((a! / 255) * 1000) / 1000})`;
}

/** An item's name now: its stage's, if that has one. */
function nameOf({ stages, allowDisabled, name, code }: ItemData, state: ItemStateData | undefined): string {
  const stage = state && stages[Math.max(allowDisabled ? state.stage - 1 : state.stage, 0)];
  return stage || name || code;
}

/** What a badged item takes from the item under it, and any other from itself: its text and its image's shape. */
function faceOf(item: ItemData, state: ItemStateData | undefined) {
  const count = state?.count ?? 0;
  const full = count !== 0 && item.max >= 0 && count === item.max;
  const background = colourOf(item.overlayBackground);
  return {
    text: count !== 0 ? `${count}` : (state?.badge ?? ''),
    textColour: cssOf(colourOf(state?.badgeColor ?? '') ?? (full ? COLOURS.full : COLOURS.text)),
    textAlign: item.overlayAlign,
    textSize: item.overlaySize,
    textBackground: background === null ? null : cssOf(background),
    imageWidth: item.imageWidth,
    imageHeight: item.imageHeight,
  };
}

function cellOf({ items, disabled }: ItemsData, index: number, states: ItemStates | null | undefined): Cell | null {
  const item = items[index];
  const state = item && states?.states.get(item.code);
  if (!item || !state) return null;
  const base = items[item.base];
  if (!base) {
    return { ...faceOf(item, state), layers: layersOf(iconOf(state.icon), disabled), name: nameOf(item, state) };
  }
  // A badged item: its base as that is now, and over it, while it is active, its own image
  const under = states?.states.get(base.code);
  const layers = under ? layersOf(iconOf(under.icon), disabled) : [];
  if (state.active && layers.length > 0) {
    const { file, mods } = iconOf(state.icon);
    const own = { file, mods: mods.filter((mod) => !isDisabled(partsOf(mod)[0]!)) };
    layers.push(...layersOf(own, disabled).map((layer) => ({ ...layer, overlay: true })));
  }
  const face = faceOf(base, under);
  const sized = base.imageWidth > 0 && base.imageHeight > 0;
  return {
    ...face,
    ...(sized ? {} : { imageWidth: item.imageWidth, imageHeight: item.imageHeight }),
    layers,
    name: item.name || nameOf(base, under),
  };
}

/** A place in the pack's pixels, and which part of the image it shows (its shares, from its top left). */
export interface ItemRect {
  x: number;
  y: number;
  width: number;
  height: number;
  shownWidth: number;
  shownHeight: number;
}

const fullSize = ({ width, height, fullWidth, fullHeight }: Sprite) => ({
  width: fullWidth > 0 ? fullWidth : width,
  height: fullHeight > 0 ? fullHeight : height,
});

const aligned = (free: number, align: number) => (align < 0 ? 0 : align === 0 ? free / 2 : free);

/** An image in its cell: as tall as it, or as wide where that is less. */
function imageRect(width: number, height: number, image: { width: number; height: number }, h: number, v: number) {
  const whole = { shownWidth: 1, shownHeight: 1 };
  if (image.width <= 0 || image.height <= 0) return { x: 0, y: 0, width, height, ...whole };
  const across = (height * image.width) / image.height;
  const [w, tall] = across > width ? [width, (width * image.height) / image.width] : [across, height];
  return { x: aligned(width - w, h), y: aligned(height - tall, v), width: w, height: tall, ...whole };
}

interface Size {
  width: number;
  height: number;
}

/** A node's margin: left, top, right, bottom. */
function marginOf({ margin: [left = 0, top = left, right = left, bottom = top], margin }: ItemNodeData) {
  return margin.length === 3 ? [left, top, left, top] : [left, top, right, bottom];
}

const textWidth = (text: string | null) => (text?.length ?? 0) * TEXT.character;
const pitch = ({ width, height, gapX, gapY }: ItemNodeData) => [width + 2 * gapX, height + 2 * gapY] as const;
const columnsOf = ({ rows }: ItemNodeData) => Math.max(0, ...rows.map((row) => row.length));

/** A node's size inside its margin. */
function innerSize(node: ItemNodeData): Size {
  const { kind, rows, title } = node;
  if (kind === 'GRID') {
    const [across, down] = pitch(node);
    return { width: Math.max(0, columnsOf(node) * across), height: Math.max(0, rows.length * down) };
  }
  if (kind === 'ITEM') return { width: Math.max(0, node.width), height: Math.max(0, node.height) };
  if (kind === 'TEXT') return { width: textWidth(title), height: TEXT.height };
  const sizes = node.children.map(sizeOf);
  const most = (side: keyof Size) => Math.max(0, ...sizes.map((size) => size[side]));
  const all = (side: keyof Size) => sizes.reduce((sum, size) => sum + size[side], 0);
  switch (kind) {
    case 'ROW':
      return { width: all('width'), height: most('height') };
    case 'COLUMN':
      return { width: most('width'), height: all('height') };
    case 'TABS':
      return { width: most('width'), height: TAB_STRIP + most('height') };
    case 'GROUP': {
      const content = all('height') + GROUP.spacing * Math.max(0, sizes.length - 1);
      return {
        width: Math.max(most('width'), textWidth(title)) + 2 * GROUP.padding,
        height: GROUP.header + content + 2 * GROUP.padding,
      };
    }
  }
}

function sizeOf(node: ItemNodeData): Size {
  const { width, height } = innerSize(node);
  const [left, top, right, bottom] = marginOf(node);
  return { width: Math.max(0, width + left! + right!), height: Math.max(0, height + top! + bottom!) };
}

/** A cell with an item, in its node. */
export interface GridCell extends Size {
  item: number;
  x: number;
  y: number;
}

function cellsOf(node: ItemNodeData): GridCell[] {
  const { kind, item, rows, width, height, gapX, gapY, align } = node;
  const [left, top] = marginOf(node);
  if (kind === 'ITEM') return item < 0 ? [] : [{ item, x: left!, y: top!, width, height }];
  if (kind !== 'GRID') return [];
  const [across, down] = pitch(node);
  const columns = columnsOf(node);
  return rows.flatMap((row, r) => {
    const x = left! + aligned((columns - row.length) * across, align) + gapX;
    const y = top! + r * down + gapY;
    return row.flatMap((one, c) => (one < 0 ? [] : [{ item: one, x: x + c * across, y, width, height }]));
  });
}

/** A node of the layout: its size with its margin, its own box in it, its cells and its children. */
export interface ItemNode extends Size {
  kind: ItemNodeData['kind'];
  boxX: number;
  boxY: number;
  boxWidth: number;
  boxHeight: number;
  title: string;
  imageH: number;
  imageV: number;
  /** Its tabs' titles (a number where one has none). */
  tabs: string[];
  cells: GridCell[];
  /** Its children where they lie; of tabs the one at `tab`. */
  children(tab: number): PlacedNode[];
}

export interface PlacedNode {
  x: number;
  y: number;
  node: ItemNode;
}

function nodeOf(data: ItemNodeData): ItemNode {
  const { kind, title, imageH, imageV } = data;
  const [left, top] = marginOf(data) as [number, number, number, number];
  const inner = innerSize(data);
  return {
    kind,
    ...sizeOf(data),
    boxX: left,
    boxY: top,
    boxWidth: inner.width,
    boxHeight: inner.height,
    title: title ?? '',
    imageH,
    imageV,
    tabs: kind === 'TABS' ? data.children.map((tab, i) => (tab.title?.trim() ? tab.title : `${i + 1}`)) : [],
    cells: cellsOf(data),
    children(tab) {
      if (kind === 'TABS') {
        const shown = data.children[clamp(tab, 0, Math.max(0, data.children.length - 1))];
        return shown ? [{ x: left, y: top + TAB_STRIP, node: nodeOf(shown) }] : [];
      }
      if (kind !== 'ROW' && kind !== 'COLUMN' && kind !== 'GROUP') return [];
      const group = kind === 'GROUP';
      let x = left + (group ? GROUP.padding : 0);
      let y = top + (group ? GROUP.header + GROUP.padding : 0);
      return data.children.map((child) => {
        const placed = { x, y, node: nodeOf(child) };
        if (kind === 'ROW') x += placed.node.width;
        else y += placed.node.height + (group ? GROUP.spacing : 0);
        return placed;
      });
    },
  };
}

/** An item's note: its name, and how many where it counts. */
export interface ItemNote {
  name: string;
  count: string | null;
}

export interface PackItems {
  hasCompact: boolean;
  hasAll: boolean;
  /** Its images' sheets. */
  sheets: string[];
  /** The layout shown: the small one or all, whichever there is. */
  root(compact: boolean): ItemNode;
  /** How wide it is beside a large map in `width`, and whether it goes there (else below). */
  columnWidth(compact: boolean, width: number): number;
  besideMap(compact: boolean, width: number, height: number): boolean;
  sprite(key: string): Sprite | null;
  /** `null`: nothing known of the item. */
  cell(item: number, states: ItemStates | null | undefined): Cell | null;
  imageRect(cell: Cell, width: number, height: number, alignH: number, alignV: number): ItemRect;
  /** Where the image `overlay` lies over `base`, drawn into `rect`; cut to it. */
  overlayRect(rect: ItemRect, base: string, overlay: string): ItemRect | null;
  note(item: number, states: ItemStates | null | undefined, t: Texts): ItemNote | null;
}

/** How large a node `width` wide is drawn in `available` px, at `most`. */
export function itemFitScale(width: number, available: number, most: number): number {
  return Math.min(width <= 0 || available <= 0 ? 1 : available / width, most);
}

export function packItems(data: ItemsData | null): PackItems | null {
  const any = data?.compact ?? data?.all;
  if (!data || !any) return null;
  const { compact, all, items, sprites } = data;
  const layout = (small: boolean) => (small ? compact : all) ?? any;
  const around = 2 * MEASURES.surfacePad + MEASURES.scrollRoom;
  const columnWidth = (small: boolean, width: number) => {
    const wanted = sizeOf(layout(small)).width * MEASURES.mostBeside + around;
    return Math.min(Math.max(wanted, BESIDE.least), width * BESIDE.share);
  };
  return {
    hasCompact: compact !== null,
    hasAll: all !== null,
    sheets: data.sheets.map(({ file }) => fromOrigin(file)),
    root: (small) => nodeOf(layout(small)),
    columnWidth,
    besideMap(small, width, height) {
      if (width <= height) return false;
      const room = columnWidth(small, width) - around;
      return itemFitScale(sizeOf(layout(small)).width, room, MEASURES.mostBeside) >= BESIDE.scale;
    },
    sprite: (key) => sprites.get(key) ?? null,
    cell: (item, states) => cellOf(data, item, states),
    imageRect({ imageWidth, imageHeight, layers }, width, height, alignH, alignV) {
      const own = sprites.get(layers[0]?.key ?? '');
      const sized = imageWidth > 0 && imageHeight > 0;
      const image = sized ? { width: imageWidth, height: imageHeight } : own ? fullSize(own) : { width: 0, height: 0 };
      return imageRect(width, height, image, alignH, alignV);
    },
    overlayRect(rect, base, overlay) {
      const [under, over] = [sprites.get(base), sprites.get(overlay)];
      if (!under || !over) return null;
      const own = fullSize(under).width;
      const scale = own > 0 ? rect.width / own : 0;
      const [width, height] = [fullSize(over).width * scale, fullSize(over).height * scale];
      const [shownW, shownH] = [Math.min(width, rect.width), Math.min(height, rect.height)];
      return {
        x: rect.x,
        y: rect.y,
        width: shownW,
        height: shownH,
        shownWidth: width > 0 ? shownW / width : 1,
        shownHeight: height > 0 ? shownH / height : 1,
      };
    },
    note(index, states, { dialogs }) {
      const item = items[index];
      if (!item) return null;
      const name = cellOf(data, index, states)?.name ?? item.name;
      if (name === '') return null;
      // A badged item counts as the one under it
      const counted = items[item.base] ?? item;
      const state = states?.states.get(counted.code);
      const counts = state && (state.count !== 0 || counted.type === 'consumable');
      return { name, count: counts ? dialogs.itemCount(state.count, counted.max) : null };
    },
  };
}
