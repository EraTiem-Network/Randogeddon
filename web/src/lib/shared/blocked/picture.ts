// The Blocked check's picture as the page draws it: its texts and colours, its lines, the way shown, its frame
import { colour, type ColourName } from '../colours.ts';
import { itemColour } from '../items.ts';
import { clamp, FrameView, keepInFrame, zoomAt } from '../maps/frame.ts';
import { type Rect, within } from '../maps/layout.ts';
import { clickPins } from '../maps/world.ts';
import type { Texts } from '../texts/index.ts';
import type { Asked } from './chain.ts';
import { badgeWidth, chipWidth, layoutOf, MEASURES, thirdLine } from './layout.ts';
import { stateColour } from './lines.ts';
import { arrowPath, linePath, radiiOf, WORDS, wordsRoom } from './view.ts';

/** The most boxes, and of a chain resolved fully. */
const BOXES = 150;
const BOXES_FULL = 1000;
/** With more lines than this to checks of later columns (shared ones), those are faint until they are on the way. */
const FAR_LINES = 6;
/** Kept free for a checked box's mark. */
const MARK_ROOM = 16;
/** The frame's height in the card; shown first no smaller than at this scale. */
const FRAME = { least: 120, most: 520, startScale: 0.7 };

export function pictureMeasures(): typeof MEASURES {
  return MEASURES;
}

/** Words at most `width` wide. */
export interface PictureText {
  text: string;
  color: string;
  size: number;
  weight: number;
  width: number;
}

export interface PicturePanel extends Rect {
  slotName: string;
  game: string;
  boxes: number[];
}

/** A check: `height` without the chip below it. */
export interface PictureBox extends Rect {
  middle: number;
  /** Reachable now. */
  reach: boolean;
  edge: string;
  edgeWidth: number;
  /** It wasn't worked out. */
  dashed: boolean;
  checked: boolean;
  lines: PictureText[];
  chip: PictureText | null;
}

/** An item: `owner` where it isn't the waiting check's own slot's; asked about (`start`), its copies still to come. */
export interface PictureItem {
  x: number;
  y: number;
  width: number;
  color: string;
  start: boolean;
  name: PictureText;
  owner: PictureText | null;
  copies: string | null;
  chip: PictureText | null;
}

/** "one of" or "all of" beside a box, from `x` on, its ground ending at `bottom`. */
export interface PictureWords {
  box: number;
  x: number;
  bottom: number;
  text: PictureText;
}

/** A box or an item, by its index. */
export interface PictureSpot {
  item: boolean;
  index: number;
}

/** What stands out; `any`: something does, the rest is dimmed. */
export interface PictureWay {
  any: boolean;
  boxes: number[];
  items: number[];
  lines: ReadonlySet<number>;
  /** What is hovered or kept. */
  hotBoxes: number[];
  hotItems: number[];
}

/** The lines and their arrow heads: the way's, and the others; `far`: of those the faint ones. */
export interface PicturePaths {
  quiet: string;
  far: string;
  shown: string;
  quietHeads: string;
  shownHeads: string;
}

/** A check to release. */
export interface PictureCheck {
  slot: number;
  slotName: string;
  check: string;
}

export interface BlockedPicture {
  width: number;
  height: number;
  /** The chain is longer than what is drawn. */
  cut: boolean;
  panels: PicturePanel[];
  boxes: PictureBox[];
  items: PictureItem[];
  words: PictureWords[];
  at(x: number, y: number): PictureSpot | null;
  /** What is kept after a click there: `add`ed to it, or alone (nothing beside everything). */
  clickPins(pins: string[], x: number, y: number, add: boolean): string[];
  /** The ways through what is kept and what is `hovered`: from the start to it, and all it waits for. */
  way(pins: string[], hovered: PictureSpot | null): PictureWay;
  paths(way: PictureWay | null): PicturePaths;
  /** The kept checks that can be released, each once. */
  toRelease(pins: string[]): PictureCheck[];
  /** How it is shown first, and the frame's height (`given`: it has one). */
  start(frameWidth: number, given: number | null): { view: FrameView; height: number };
  /** `centred`: a smaller picture lies in the frame's middle, else at its start. */
  keep(view: FrameView, frameWidth: number, frameHeight: number, centred: boolean): FrameView;
  zoomed(
    view: FrameView,
    scale: number,
    atX: number,
    atY: number,
    frameWidth: number,
    frameHeight: number,
    centred: boolean,
  ): FrameView;
  /** The scale that shows it whole, no larger than it is. */
  fit(frameWidth: number, frameHeight: number): number;
}

const words = (text: string, name: ColourName, size: number, width: number, weight = 400): PictureText => {
  return { text, color: colour(name), size, weight, width };
};

export function pictureOf(asked: Asked, { sessionAdmin: t }: Texts, all: boolean, fully: boolean): BlockedPicture {
  const layout = layoutOf(asked, all, fully ? BOXES_FULL : BOXES);
  const { boxes, items, boxAt, itemAt, lines, width, height } = layout;
  const inBox = MEASURES.boxWidth - 2 * MEASURES.boxPadding;

  const pictureBoxes = boxes.map((box, b): PictureBox => {
    const { step, by, more, others, start } = box;
    const { state, location, note } = step;
    const { x, y, middle } = boxAt[b]!;
    const checked = state === 'CHECKED';
    const reach = state === 'REACHABLE';
    const name = words(
      location ?? t.blockedSomeCheck,
      location === null || checked ? 'muted' : 'text',
      11.5,
      inBox - (checked ? MARK_ROOM : 0),
      600,
    );
    const why = () => {
      if (note) return t.blockedBoxNote(note);
      if (by === 'UNCLEAR') return t.blockedBoxUnclear;
      return by === 'NEVER' ? t.blockedBoxNever : t.blockedBoxMoreBesides;
    };
    const third = thirdLine(box) ? [words(why(), by === 'NEVER' && !note ? 'trap' : 'muted', 11, inBox)] : [];
    const edge = (): [ColourName, number] => {
      if (start) return ['accent', 2];
      if (reach) return ['ok', 1.4];
      return [state === 'BLOCKED' ? 'border' : 'muted', 1.2];
    };
    const [edgeColour, edgeWidth] = edge();
    const chip = more > 0 ? t.blockedMore(more) : others > 0 ? t.blockedOtherItems(others) : null;
    return {
      ...{ x, y, width: MEASURES.boxWidth, height: 2 * (middle - y), middle, reach, checked },
      ...{ edge: colour(edgeColour), edgeWidth, dashed: state === 'UNKNOWN' },
      lines: [name, words(t.blockedState(state), stateColour(state), 11, inBox), ...third],
      chip: chip === null ? null : words(chip, 'muted', 10, MEASURES.boxWidth),
    };
  });

  const pictureItems = items.map(({ need, own, copies, left, from }, i): PictureItem => {
    const at = itemAt[i]!;
    const start = from < 0;
    const name = itemColour(need.flags);
    const room = at.width - 2 * MEASURES.itemSide - (start ? badgeWidth(copies) : 0);
    return {
      ...{ x: at.x, y: at.y, width: at.width, color: colour(name), start },
      name: words(need.item, name, 11, room, 600),
      owner: own ? null : words(` · ${need.playerName}`, 'muted', 10.5, room / 2),
      copies: start ? `${copies}` : null,
      chip: left > 0 ? words(t.blockedMorePlaces(left), 'muted', 10, chipWidth(at)) : null,
    };
  });

  const pictureWords = boxes.flatMap(({ by, items: own }, box): PictureWords[] => {
    if ((by !== 'ANY' && by !== 'ALL') || own.length < 2) return [];
    const room = wordsRoom(layout, box);
    if (room <= 0) return [];
    const { x, width: wide, middle } = boxAt[box]!;
    const text = words(by === 'ANY' ? t.blockedOneOf : t.blockedAllOf, 'muted', 9.5, room, 500);
    return [{ box, x: x + wide + WORDS.at, bottom: middle - WORDS.above, text }];
  });

  const radii = radiiOf(lines);
  const drawn = lines.map(({ points }, i) => linePath(points, radii[i]!));
  const isFar = lines.map(({ box, item, toItem }) => !toItem && boxes[box]!.column > items[item]!.column);
  const faint = isFar.filter(Boolean).length > FAR_LINES;
  /** The lines into each box and each item, and out of them. */
  const lineAt = new Map(lines.map(({ box, item, toItem }, i) => [`${toItem} ${box} ${item}`, i]));

  /** All that `spot` leads to, `up` to the start or down, with the lines there. */
  const follow = (spot: PictureSpot, up: boolean, way: { boxes: Set<number>; items: Set<number>; lines: Set<number> }) => {
    const seen = new Set<string>();
    const open = [spot];
    for (let at = open.pop(); at; at = open.pop()) {
      const { item, index } = at;
      const thing = item ? items[index] : boxes[index];
      if (!thing || seen.has(`${item} ${index}`)) continue;
      seen.add(`${item} ${index}`);
      (item ? way.items : way.boxes).add(index);
      let next: number[];
      if ('need' in thing) next = up ? [thing.from] : thing.to;
      else next = up ? thing.parents : thing.items;
      for (const to of next) {
        const line = lineAt.get(item ? `${up} ${to} ${index}` : `${!up} ${index} ${to}`);
        if (line !== undefined) way.lines.add(line);
        open.push({ item: !item, index: to });
      }
    }
  };

  const at = (x: number, y: number): PictureSpot | null => {
    const there = (place: Rect) => within(place, x, y);
    const box = boxAt.findIndex(there);
    if (box >= 0) return { item: false, index: box };
    const item = itemAt.findIndex(there);
    return item >= 0 ? { item: true, index: item } : null;
  };
  const fit = (frameWidth: number, frameHeight: number) =>
    Math.min(1, frameWidth / Math.max(width, 1), frameHeight / Math.max(height, 1));
  const keep = (view: FrameView, frameWidth: number, frameHeight: number, centred: boolean) =>
    keepInFrame(view, frameWidth, frameHeight, width, height, centred);

  return {
    ...{ width, height, cut: layout.cut, boxes: pictureBoxes, items: pictureItems, words: pictureWords },
    panels: layout.panels.map((panel) => {
      const { slotName, game } = boxes[panel.boxes[0]!]!.step;
      return { ...panel, slotName, game };
    }),
    at,
    clickPins(pins, x, y, add) {
      const spot = at(x, y);
      return clickPins(pins, spot && (spot.item ? items : boxes)[spot.index]!.key, add);
    },
    way(pins, hovered) {
      const kept = new Set(pins);
      const keptOf = (all: { key: string }[]) => all.flatMap(({ key }, i) => (kept.has(key) ? [i] : []));
      const hot = { boxes: new Set(keptOf(boxes)), items: new Set(keptOf(items)) };
      if (hovered) (hovered.item ? hot.items : hot.boxes).add(hovered.index);
      const way = { boxes: new Set<number>(), items: new Set<number>(), lines: new Set<number>() };
      const spots = [
        ...[...hot.boxes].map((index) => ({ item: false, index })),
        ...[...hot.items].map((index) => ({ item: true, index })),
      ];
      for (const spot of spots) for (const up of [true, false]) follow(spot, up, way);
      return {
        any: spots.length > 0,
        boxes: [...way.boxes],
        items: [...way.items],
        lines: way.lines,
        hotBoxes: [...hot.boxes],
        hotItems: [...hot.items],
      };
    },
    paths(way) {
      const paths = { quiet: '', far: '', shown: '', quietHeads: '', shownHeads: '' };
      /** Each end once: all lines to one box or item end at one point. */
      const heads = new Map<string, boolean>();
      lines.forEach(({ points }, i) => {
        const on = way?.lines.has(i) ?? false;
        paths[on ? 'shown' : faint && isFar[i] ? 'far' : 'quiet'] += drawn[i];
        const head = arrowPath(points.at(-1)!);
        heads.set(head, on || heads.get(head) === true);
      });
      for (const [head, on] of heads) paths[on ? 'shownHeads' : 'quietHeads'] += head;
      return paths;
    },
    toRelease(pins) {
      const checks = new Map<string, PictureCheck>();
      for (const { key, step } of boxes) {
        const { slot, slotName, location: check, state } = step;
        if (check === null || state === 'CHECKED' || !pins.includes(key)) continue;
        const one = JSON.stringify([slot, slotName, check]);
        if (!checks.has(one)) checks.set(one, { slot, slotName, check });
      }
      return [...checks.values()];
    },
    start(frameWidth, given) {
      const scale = Math.max(fit(frameWidth, given ?? FRAME.most), FRAME.startScale);
      const frame = given ?? clamp(height * scale, FRAME.least, FRAME.most);
      const { middle } = asked.step ? boxAt[0]! : itemAt[0]!;
      const view = new FrameView(scale, 0, frame / 2 - middle * scale);
      return { view: keep(view, frameWidth, frame, given !== null), height: frame };
    },
    keep,
    zoomed: (view, scale, atX, atY, frameWidth, frameHeight, centred) =>
      zoomAt(view, scale, atX, atY, frameWidth, frameHeight, width, height, centred),
    fit,
  };
}
