// The picture's lines, routed: level and upright pieces only. Across, the picture is a row of strips with rooms
// between them: for each step the items (strip 2c), then the column's panels (2c + 1); room r lies after strip r.
// Upright pieces run in the rooms, each on a track; level ones pass a strip on a lane, where nothing stands. A box's
// lines to its items are one fork, and so are an item's to the boxes of its own column; the lines to a box in a later
// column share one trunk, its lanes chosen once, and the lines to one box that meet in a room merge there. So lines
// only lie on each other where they share an end, and else cross at right angles.
import { groupsOf } from '../groups.ts';
import type { Point } from '../maps/layout.ts';

/** Heights closer than this are the same (the layout's sums may differ in the last bit). */
const EPS = 0.01;
/** What a change of height costs besides its length: of two ways about as long, the one with fewer bends. */
const BEND = 12;
/** Between two tracks; between two lanes, or a lane and a line's end beside it; a lane and what it passes. */
const TRACK = 6;
const LANE = 6;
const CLEAR = 4;
/** After the panels: kept free for "one of" or "all of", and after the last track (a rounded corner fits). */
const WORDS = 56;
const END = 10;
/** After the items: where the first track stands, and the room's width with one or none. */
const START = 8;
export const ROOM = 44;

const more = (tracks: number) => Math.max(tracks - 1, 0) * TRACK;
export const roomWidth = (room: number, tracks: number) => (room % 2 === 1 ? WORDS + END : ROOM) + more(tracks);
export const trackAt = (room: number, track: number) => (room % 2 === 1 ? WORDS : START) + Math.max(track, 0) * TRACK;

/** What the lines see: the heights they leave and enter a thing at (`middle`), and what it takes up. */
export interface LineBox {
  column: number;
  middle: number;
  items: number[];
}

export interface LineItem {
  column: number;
  middle: number;
  top: number;
  bottom: number;
  to: number[];
}

export interface LinePanel {
  column: number;
  top: number;
  bottom: number;
}

/** An upright line in a room: the heights its lines come in and leave at, its track (-1: they are all the same). */
interface Upright {
  lefts: number[];
  rights: number[];
  top: number;
  bottom: number;
  track: number;
}

/** A line between a box and an item (`toItem`: from the box) and its way through the rooms, left to right. */
export interface Route {
  box: number;
  item: number;
  toItem: boolean;
  passes: { room: number; upright: Upright; from: number; to: number }[];
}

export interface Routes {
  routes: Route[];
  /** How many tracks a room needs. */
  tracks: number[];
  /** The highest and the lowest lane, perhaps beyond all that stands there; `null`: none. */
  top: number | null;
  bottom: number | null;
}

/** Where no lane may run: open spans, sorted and apart from each other. */
interface Spans {
  lows: Float32Array;
  highs: Float32Array;
}

/** The first of the sorted `all` that `is`, else its length. */
function firstWhere(all: ArrayLike<number>, is: (one: number) => boolean): number {
  let [from, to] = [0, all.length];
  while (from < to) {
    const middle = (from + to) >>> 1;
    if (is(all[middle]!)) to = middle;
    else from = middle + 1;
  }
  return from;
}

/** The span `h` lies inside; -1: none. */
function spanAt({ lows, highs }: Spans, h: number): number {
  const at = firstWhere(lows, (low) => low >= h - EPS) - 1;
  return at >= 0 && h < highs[at]! - EPS ? at : -1;
}

/** Of each strip, what stands there and the heights lines are fastened at beside it. */
function spansOf(boxes: LineBox[], items: LineItem[], panels: LinePanel[], strips: number): Spans[] {
  const raw = Array.from({ length: strips }, (): [number, number][] => []);
  const block = (strip: number, low: number, high: number) => raw[strip]?.push([low, high]);
  for (const { column, top, bottom } of panels) block(2 * column + 1, top - CLEAR, bottom + CLEAR);
  for (const { column, middle, top, bottom } of items) {
    block(2 * column, top - CLEAR, bottom + CLEAR);
    block(2 * column - 1, middle - LANE, middle + LANE);
    block(2 * column + 1, middle - LANE, middle + LANE);
  }
  for (const { column, middle } of boxes) {
    block(2 * column, middle - LANE, middle + LANE);
    block(2 * column + 2, middle - LANE, middle + LANE);
  }
  return raw.map((all) => {
    const lows: number[] = [];
    const highs: number[] = [];
    for (const [low, high] of all.sort((a, b) => a[0] - b[0])) {
      const last = highs.length - 1;
      if (last >= 0 && low <= highs[last]! + EPS) highs[last] = Math.max(highs[last]!, high);
      else {
        lows.push(low);
        highs.push(high);
      }
    }
    return { lows: new Float32Array(lows), highs: new Float32Array(highs) };
  });
}

/** The strips' lanes: what is free, and what is taken. */
function lanesOf(blocked: Spans[]) {
  /** The lanes taken in each strip and in those beside it, sorted. */
  const taken = blocked.map((): number[] => []);
  /** Those too close to `h`: the first and the last. */
  const close = (strip: number, h: number): [number, number] | null => {
    const lanes = taken[strip]!;
    const from = firstWhere(lanes, (lane) => lane > h - LANE + EPS);
    let to = from;
    while (to < lanes.length && lanes[to]! < h + LANE - EPS) to++;
    return to > from ? [lanes[from]!, lanes[to - 1]!] : null;
  };
  const free = (strip: number, h: number) => spanAt(blocked[strip]!, h) < 0 && !close(strip, h);
  /** The nearest free height from `h` on, `up` or down. */
  const nearest = (strip: number, h: number, up: boolean): number => {
    const { lows, highs } = blocked[strip]!;
    for (;;) {
      const span = spanAt(blocked[strip]!, h);
      const lanes = span < 0 ? close(strip, h) : null;
      if (span >= 0) h = (up ? lows : highs)[span]!;
      else if (lanes) h = up ? lanes[0] - LANE : lanes[1] + LANE;
      else return h;
    }
  };
  return {
    free,
    /** `h` where it is free, else the nearest above and below. */
    project: (strip: number, h: number) =>
      free(strip, h) ? [h] : [nearest(strip, h, true), nearest(strip, h, false)],
    /** The nearest height free in every strip from `first` to `last`. */
    through(first: number, last: number, from: number, up: boolean): number {
      for (let h = from; ; ) {
        const before = h;
        for (let strip = first; strip <= last; strip++) h = nearest(strip, h, up);
        if (h === before) return h;
      }
    },
    take(strip: number, h: number) {
      for (const lanes of [taken[strip - 1], taken[strip], taken[strip + 1]]) {
        lanes?.splice(
          firstWhere(lanes, (lane) => lane >= h),
          0,
          h,
        );
      }
    },
  };
}

/** The lines to a box from earlier columns: a lane a strip, from strip `first` to the one of the box's own items. */
interface Trunk {
  first: number;
  lanes: Float32Array;
}

const step = (a: number, b: number) => (Math.abs(a - b) < EPS ? 0 : Math.abs(a - b) + BEND);

/**
 * The trunk of `box` from the items `sources`: of a few heights a strip (the box's and the items' own, or the nearest
 * free ones), the lanes its lines travel least up and down on.
 */
function trunkOf(box: LineBox, sources: LineItem[], lanes: ReturnType<typeof lanesOf>): Trunk {
  const first = 2 * Math.min(...sources.map(({ column }) => column)) + 1;
  const last = 2 * box.column;
  const strips = Array.from({ length: last - first + 1 }, (_, k) => first + k);
  const bases = [box.middle, ...sources.map(({ middle }) => middle)];
  const own = strips.map((strip) => bases.flatMap((base) => lanes.project(strip, base)));
  const straight = bases.flatMap((base) => [true, false].map((up) => lanes.through(first, last, base, up)));
  const candidates = strips.map((strip, k) => {
    const beside = [...(own[k - 1] ?? []), ...(own[k + 1] ?? [])].filter((h) => lanes.free(strip, h));
    const kept: number[] = [];
    for (const h of [...own[k]!, ...straight, ...beside].sort((a, b) => a - b)) {
      if (kept.length === 0 || h - kept.at(-1)! >= EPS) kept.push(h);
    }
    return kept;
  });
  /** The items that join the trunk at `h`, right after the panels of `strip`. */
  const joins = (strip: number, h: number) =>
    sources.reduce((cost, { column, middle }) => (2 * column + 1 === strip ? cost + step(middle, h) : cost), 0);
  /** The cheapest of the heights `before` to go on from to `h`. */
  const cheapest = (costs: Float32Array, before: number[], h: number) => {
    let [at, best] = [0, Infinity];
    before.forEach((from, i) => {
      const cost = costs[i]! + step(from, h);
      if (cost < best) [at, best] = [i, cost];
    });
    return { at, best };
  };
  const back: number[][] = [];
  let costs = new Float32Array(candidates[0]!.map((h) => joins(first, h)));
  for (let k = 1; k < strips.length; k++) {
    const ways = candidates[k]!.map((h) => cheapest(costs, candidates[k - 1]!, h));
    back.push(ways.map(({ at }) => at));
    costs = new Float32Array(ways.map(({ best }, i) => best + joins(strips[k]!, candidates[k]![i]!)));
  }
  let { at } = cheapest(costs, candidates.at(-1)!, box.middle);
  const chosen = new Float32Array(strips.length);
  for (let k = strips.length - 1; k >= 0; k--) {
    chosen[k] = candidates[k]![at]!;
    if (k > 0) at = back[k - 1]![at]!;
  }
  strips.forEach((strip, k) => lanes.take(strip, chosen[k]!));
  return { first, lanes: chosen };
}

/**
 * A room's upright lines on their tracks; how many it needs. Where one leaves at a height another comes in at, that
 * other stands left of it, so their level pieces never lie on each other.
 */
function placeTracks(all: Upright[]): number {
  const uprights = all.filter(({ top, bottom }) => bottom - top >= EPS);
  const leftOf = uprights.map(({ rights }, g) => {
    const comesIn = ({ lefts }: Upright) => rights.some((y) => lefts.some((left) => Math.abs(left - y) < EPS));
    return uprights.filter((other, h) => h !== g && comesIn(other));
  });
  const waiting = new Set(uprights.keys());
  const placed = new Set<Upright>();
  const tracks: Upright[][] = [];
  while (waiting.size > 0) {
    // The highest whose others all stand already (a circle, not in a sound picture: the highest of all)
    const ready = [...waiting].filter((g) => leftOf[g]!.every((other) => placed.has(other)));
    const highest = (a: number, b: number) => (uprights[b]!.top < uprights[a]!.top ? b : a);
    const next = (ready.length > 0 ? ready : [...waiting]).reduce(highest);
    waiting.delete(next);
    const upright = uprights[next]!;
    placed.add(upright);
    const touches = ({ top, bottom }: Upright) =>
      top < upright.bottom + LANE - EPS && upright.top < bottom + LANE - EPS;
    let track = Math.max(-1, ...leftOf[next]!.map((other) => other.track)) + 1;
    while (tracks[track]?.some(touches)) track++;
    (tracks[track] ??= []).push(upright);
    upright.track = track;
  }
  return tracks.length;
}

/** Every line's way: each box's to its items, then each item's to its boxes; `steps` pairs of strips. */
export function routesOf(boxes: LineBox[], items: LineItem[], panels: LinePanel[], steps: number): Routes {
  const parents = boxes.map((): number[] => []);
  items.forEach(({ to }, i) => {
    for (const b of to) parents[b]!.push(i);
  });
  const lanes = lanesOf(spansOf(boxes, items, panels, 2 * steps));
  // The trunks that reach furthest take their lanes first
  const trunks = new Map<number, Trunk>();
  boxes
    .flatMap((box, b) => {
      const sources = parents[b]!.map((i) => items[i]!).filter(({ column }) => column < box.column);
      const reach = box.column - Math.min(...sources.map(({ column }) => column));
      return sources.length > 0 ? [{ b, box, sources, reach }] : [];
    })
    .sort((x, y) => y.reach - x.reach)
    .forEach(({ b, box, sources }) => trunks.set(b, trunkOf(box, sources, lanes)));

  /** Each room's upright lines by what they are: a box's fork, an item's, or where the lines to a box merge. */
  const rooms = Array.from({ length: Math.max(2 * steps - 1, 0) }, () => new Map<string, Upright>());
  const pass = (room: number, key: string, from: number, to: number) => {
    const upright = rooms[room]!.get(key) ?? { lefts: [], rights: [], top: Infinity, bottom: -Infinity, track: -1 };
    rooms[room]!.set(key, upright);
    upright.lefts.push(from);
    upright.rights.push(to);
    upright.top = Math.min(upright.top, from, to);
    upright.bottom = Math.max(upright.bottom, from, to);
    return { room, upright, from, to };
  };
  const routes: Route[] = boxes.flatMap(({ column, middle, items: own }, box) =>
    own.map((item) => {
      const passes = [pass(2 * column + 1, `from box ${box}`, middle, items[item]!.middle)];
      return { box, item, toItem: true, passes };
    }),
  );
  items.forEach(({ column: c, middle, to }, item) => {
    const byColumn = (b: number) => groupsOf(parents[b]!, (i) => items[i]!.column).get(c)!.length;
    for (const box of to) {
      const target = boxes[box]!;
      const trunk = trunks.get(box);
      const last = 2 * target.column;
      const merged = `to box ${box}`;
      // The box's other items here, and its trunk that arrives here or comes by
      const joined = trunk && (target.column === c || trunk.first < 2 * c + 1);
      const key = byColumn(box) + (joined ? 1 : 0) >= 2 ? merged : `from item ${item}`;
      const lane = (strip: number) => trunk!.lanes[strip - trunk!.first]!;
      const passes = [pass(2 * c, key, middle, target.column === c ? target.middle : lane(2 * c + 1))];
      for (let room = 2 * c + 1; room <= last; room++) {
        passes.push(pass(room, merged, lane(room), room === last ? target.middle : lane(room + 1)));
      }
      routes.push({ box, item, toItem: false, passes });
    }
  });
  const tracks = rooms.map((room) => placeTracks([...room.values()]));
  const every = [...trunks.values()].flatMap((trunk) => [...trunk.lanes]);
  const has = every.length > 0;
  return { routes, tracks, top: has ? Math.min(...every) : null, bottom: has ? Math.max(...every) : null };
}

const same = (a: number, b: number) => Math.abs(a - b) < EPS;

/** A line's points from `start` to `end`, the pieces that run on in one line joined; `x`: where a track stands. */
export function linePoints(
  { passes }: Route,
  start: Point,
  end: Point,
  x: (room: number, track: number) => number,
): Point[] {
  const ways = passes.flatMap(({ room, upright, from, to }) => {
    const at = x(room, upright.track);
    return [{ x: at, y: from }, { x: at, y: to }];
  });
  const points: Point[] = [];
  for (const point of [start, ...ways, end]) {
    const last = points.at(-1);
    if (last && same(last.x, point.x) && same(last.y, point.y)) continue;
    const runsOn = (a: Point, b: Point) =>
      (same(a.x, b.x) && same(b.x, point.x)) || (same(a.y, b.y) && same(b.y, point.y));
    while (points.length >= 2 && runsOn(points.at(-2)!, points.at(-1)!)) points.pop();
    points.push(point);
  }
  return points;
}
