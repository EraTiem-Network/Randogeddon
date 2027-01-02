// The Blocked check's picture laid out, from the top left (px): each step of the chain is a column of checks, those of
// one slot that stand below each other in that slot's panel; between two columns stand the items the checks on the left
// wait for. A tidy tree: what a box waits for is stacked, each as high as what stands before it allows, the box at its
// middle; so nothing overlaps.
import type { Point, Rect } from '../maps/layout.ts';
import type { Asked } from './chain.ts';
import { type Box, type Draft, draftOf, type Item } from './draft.ts';
import { linePoints, ROOM, roomWidth, type Routes, routesOf, trackAt } from './routes.ts';

export const MEASURES = {
  /** A check's box: its width, a line's height, the room around them. */
  boxWidth: 190,
  boxLine: 16,
  boxPadding: 7,
  /** A panel's heading, and the room at its sides, with a game's icon in it. */
  panelHeader: 22,
  headingSide: 8,
  /** An item's pill, and the room at its ends. */
  itemHeight: 22,
  itemSide: 9,
  /** The lines, as they are and on the way shown. */
  line: 1.3,
  lineShown: 2.2,
  /** How strong what stands on the way shown is, what doesn't, and the far lines where there are many. */
  onWay: 0.7,
  dimmed: 0.32,
  far: 0.3,
  /** The count of copies of the item asked about; the ground under "one of" beyond it. */
  badge: 14,
  badgeSide: 4,
  wordsPad: 2,
};

const INSET = 6;
const PANEL_WIDTH = MEASURES.boxWidth + 2 * INSET;
const HEADING = MEASURES.panelHeader + INSET;
/** Between a panel's boxes, two panels, two items. */
const GAPS = { box: 6, panel: 14, item: 8 };
const ITEM_WIDTH = { least: 70, most: 210 };
/** How wide a character is about: of a name in a pill, and of whose it is. */
const CHARACTER = { item: 6.8, owner: 5.6 };
/** A count of more below a box or a pill. */
const CHIP = 15;
const MARGIN = 10;

/** The room the count of copies takes in its pill. */
export const badgeWidth = (copies: number) => `${copies}`.length * 6 + 11;

function itemWidth({ need: { item, playerName }, own, from, copies }: Item): number {
  const owner = own ? 0 : (playerName.length + 3) * CHARACTER.owner;
  const label = item.length * CHARACTER.item + owner + (from < 0 ? badgeWidth(copies) : 0);
  return Math.min(Math.max(label + 2 * MEASURES.itemSide, ITEM_WIDTH.least), ITEM_WIDTH.most);
}

/** A box has a third line: why it wasn't followed, or why no item listed opens it alone. */
export function thirdLine({ step: { state, enough, note }, by }: Box): boolean {
  if (state === 'UNKNOWN') return note !== null;
  return state === 'BLOCKED' && (by === 'UNCLEAR' || by === 'NEVER' || (by === 'ALL' && !enough));
}

const hasChip = ({ more, others }: Box) => more > 0 || others > 0;
/** A box without the chip below it. */
const frameHeight = (box: Box) => 2 * MEASURES.boxPadding + (thirdLine(box) ? 3 : 2) * MEASURES.boxLine;

/** Where something stands, its chip with it; `middle`: the height its lines leave and enter it at. */
export interface Placed extends Rect {
  middle: number;
}

export interface Panel extends Rect {
  boxes: number[];
}

export interface Line {
  box: number;
  item: number;
  toItem: boolean;
  points: Point[];
}

export interface Layout extends Draft {
  boxAt: Placed[];
  itemAt: Placed[];
  panels: Panel[];
  lines: Line[];
  width: number;
  height: number;
}

/** What is laid out together, and in each layer (a column's items, its boxes) where it starts and ends, and with what. */
interface Block {
  parts: number[];
  layers: Map<number, { top: number; bottom: number; upper: number; lower: number }>;
}

/** Each box's and each item's height (the items after the boxes), and the panels: runs of boxes. */
function heightsOf({ boxes, items }: Draft): { y: Float32Array; runs: number[][] } {
  const isItem = (i: number) => i >= boxes.length;
  const itemOf = (i: number) => items[i - boxes.length]!;
  const layers = [...boxes.map(({ column }) => 2 * column + 1), ...items.map(({ column }) => 2 * column)];
  const middles = [...boxes.map((box) => frameHeight(box) / 2), ...items.map(() => MEASURES.itemHeight / 2)];
  const heights = [
    ...boxes.map((box) => frameHeight(box) + (hasChip(box) ? CHIP : 0)),
    ...items.map(({ left }) => MEASURES.itemHeight + (left > 0 ? CHIP : 0)),
  ];
  const slotOf = (b: number) => boxes[b]!.step.slot;
  /** Boxes that start a panel though the one before them is of their slot: they came apart. */
  const breaks = new Set<number>();

  /** One slot's boxes that follow each other among what a box waits for share a panel. */
  const runsOf = (children: number[]) => {
    const runs: number[][] = [];
    for (const b of children) {
      const last = runs.at(-1);
      if (last && slotOf(last[0]!) === slotOf(b) && !breaks.has(b)) last.push(b);
      else runs.push([b]);
    }
    return runs;
  };

  for (;;) {
    const start = items[0]?.from === -1 ? items[0].under : [0];
    const runs = [start, ...boxes.map((box) => box.items.flatMap((i) => items[i]!.under))].flatMap(runsOf);
    const run = new Map(runs.flatMap((all) => all.map((b) => [b, all] as const)));
    const y = new Float32Array(boxes.length + items.length);

    const topOf = (i: number) => (run.get(i)?.[0] === i ? y[i]! - HEADING : y[i]!);
    const bottomOf = (i: number) => y[i]! + heights[i]! + (run.get(i)?.at(-1) === i ? INSET : 0);
    const gap = (above: number, below: number) => {
      if (isItem(above)) return GAPS.item;
      return run.get(above) === run.get(below) ? GAPS.box : GAPS.panel;
    };
    /** `blocks` below each other, each as high as those before it allow in every layer they share. */
    const stack = (blocks: Block[]): Block => {
      const all: Block = { parts: [], layers: new Map() };
      for (const { parts, layers: own } of blocks) {
        const least = [...own].flatMap(([layer, { top, upper }]) => {
          const above = all.layers.get(layer);
          return above ? [above.bottom + gap(above.lower, upper) - top] : [];
        });
        const by = least.length > 0 ? Math.max(...least) : 0;
        for (const i of parts) y[i]! += by;
        for (const [layer, { top, bottom, upper, lower }] of own) {
          const above = all.layers.get(layer) ?? { top: top + by, upper };
          all.layers.set(layer, { ...above, bottom: bottom + by, lower });
        }
        for (const i of parts) all.parts.push(i);
      }
      return all;
    };
    /** `i` with all it leads to, at the middle of the first and the last of that. */
    const blockOf = (i: number): Block => {
      const next = isItem(i) ? itemOf(i).under : boxes[i]!.items.map((one) => boxes.length + one);
      const block = stack(next.map(blockOf));
      const middleOf = (one: number) => y[one]! + middles[one]!;
      const middle = next.length > 0 ? (middleOf(next[0]!) + middleOf(next.at(-1)!)) / 2 : middles[i]!;
      y[i] = middle - middles[i]!;
      block.parts.push(i);
      block.layers.set(layers[i]!, { top: topOf(i), bottom: bottomOf(i), upper: i, lower: i });
      return block;
    };
    const whole = blockOf(items[0]?.from === -1 ? boxes.length : 0);
    // A panel's boxes that other things pulled apart are two panels from there: laid out again
    const apart = runs.flatMap((all) =>
      all.filter((b, k) => k > 0 && y[b]! - (y[all[k - 1]!]! + heights[all[k - 1]!]!) > GAPS.box + 0.01),
    );
    if (apart.length === 0) {
      const by = MARGIN - Math.min(...[...whole.layers.values()].map(({ top }) => top));
      for (const i of whole.parts) y[i]! += by;
      return { y, runs };
    }
    for (const b of apart) breaks.add(b);
  }
}

/** `asked`'s picture: `all` ways, or the short one; at most `most` boxes. */
export function layoutOf(asked: Asked, all: boolean, most: number): Layout {
  const draft = draftOf(asked, all, most);
  const { boxes, items } = draft;
  const { y, runs } = heightsOf(draft);
  const boxY = y.subarray(0, boxes.length);
  const itemY = y.subarray(boxes.length);
  const boxHeights = boxes.map((box) => frameHeight(box) + (hasChip(box) ? CHIP : 0));
  const boxMiddle = (b: number) => boxY[b]! + frameHeight(boxes[b]!) / 2;
  const itemMiddle = (i: number) => itemY[i]! + MEASURES.itemHeight / 2;
  const itemHeight = ({ left }: Item) => MEASURES.itemHeight + (left > 0 ? CHIP : 0);
  const panelTop = (run: number[]) => boxY[run[0]!]! - HEADING;
  const panelBottom = (run: number[]) => boxY[run.at(-1)!]! + boxHeights[run.at(-1)!]! + INSET;

  const columns = Math.max(-1, ...boxes.map(({ column }) => column)) + 1;
  const steps = Math.max(columns, ...items.map(({ column }) => column + 1));
  const route = (): Routes =>
    routesOf(
      boxes.map(({ column, items: own }, b) => ({ column, middle: boxMiddle(b), items: own })),
      items.map((item, i) => {
        const [top, bottom] = [itemY[i]!, itemY[i]! + itemHeight(item)];
        return { column: item.column, middle: itemMiddle(i), top, bottom, to: item.to };
      }),
      runs.map((run) => ({ column: boxes[run[0]!]!.column, top: panelTop(run), bottom: panelBottom(run) })),
      steps,
    );
  let routes = route();
  // A lane above the margin: everything moves down together
  const above = routes.top === null ? 0 : MARGIN - routes.top;
  if (above > 0.01) {
    y.forEach((at, i) => (y[i] = at + above));
    routes = route();
  }

  // Across: the items before a column as wide as the widest of them, its panels, each room as wide as its tracks need
  const itemWidths = new Float32Array(steps);
  for (const item of items) itemWidths[item.column] = Math.max(itemWidths[item.column]!, itemWidth(item));
  const roomLeft = new Float32Array(Math.max(2 * steps - 1, 0));
  const itemLeft = new Float32Array(steps);
  const panelLeft = new Float32Array(steps);
  let x = MARGIN;
  const room = (r: number) => {
    roomLeft[r] = x;
    x += roomWidth(r, routes.tracks[r] ?? 0);
  };
  for (let c = 0; c < steps; c++) {
    const width = itemWidths[c]!;
    if (width > 0) {
      if (c > 0) room(2 * c - 1);
      itemLeft[c] = x;
      x += width;
      if (c < columns) room(2 * c);
    }
    if (c < columns) {
      panelLeft[c] = x;
      x += PANEL_WIDTH;
    }
  }

  const boxAt = boxes.map(({ column }, b): Placed => {
    const place = { x: panelLeft[column]! + INSET, y: boxY[b]!, width: MEASURES.boxWidth, height: boxHeights[b]! };
    return { ...place, middle: boxMiddle(b) };
  });
  const itemAt = items.map((item, i): Placed => {
    const place = { x: itemLeft[item.column]!, y: itemY[i]!, width: itemWidths[item.column]!, height: itemHeight(item) };
    return { ...place, middle: itemMiddle(i) };
  });
  const lines = routes.routes.map((one): Line => {
    const { box, item, toItem } = one;
    const [from, to] = toItem ? [boxAt[box]!, itemAt[item]!] : [itemAt[item]!, boxAt[box]!];
    const start = { x: from.x + from.width, y: from.middle };
    const end = { x: to.x, y: to.middle };
    const points = linePoints(one, start, end, (r, track) => roomLeft[r]! + trackAt(r, track));
    return { box, item, toItem, points };
  });
  const bottom = Math.max(routes.bottom ?? 0, ...[...boxAt, ...itemAt].map((place) => place.y + place.height));
  return {
    ...draft,
    boxAt,
    itemAt,
    panels: runs.map((run) => {
      const top = panelTop(run);
      const left = panelLeft[boxes[run[0]!]!.column]!;
      return { x: left, y: top, width: PANEL_WIDTH, height: panelBottom(run) - top, boxes: run };
    }),
    lines,
    width: x + MARGIN,
    height: bottom + MARGIN,
  };
}

/** How wide the count below a pill may be: into half the room beside it. */
export const chipWidth = ({ width }: Placed) => width + ROOM / 2;
