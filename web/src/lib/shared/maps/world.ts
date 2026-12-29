// A slot's generated map as it is shown: its layout with how its locations stand, its notes, what is pinned on it
import type { PlayerDetail } from '../dashboard/player.ts';
import type { Texts } from '../texts/index.ts';
import { HEADER, layoutMap, type MapLayout, type MapNode, type Point, type Rect, within, worldMeasures } from './layout.ts';
import { blockedPaint, type LegendItem, worldPaint } from './states.ts';

type State = 'CHECKED' | 'OPEN' | 'AVAILABLE';

/** Something the map draws. */
export interface WorldNode extends Rect {
  /** A box of the tree, not a panel inside one. */
  box: boolean;
  lock: boolean;
  blocked: boolean;
  name: string;
  /** What opens a lock. */
  opens: string[];
  headingX: number;
  headingY: number;
  headingWidth: number;
  headingHeight: number;
  headingLines: number;
  dotsX: number;
  dotsY: number;
  states: State[];
  locations: string[];
  /** How many of its locations are checked; `null`: it has none. */
  count: string | null;
  /** How many connections besides the tree it has. */
  mark: string | null;
  available: boolean;
}

/** The note of what the pointer is on. */
export interface WorldNote {
  /** A lock's items, and what stands under them. */
  opens: string[];
  opensWith: string | null;
  title: string;
  detail: string | null;
  available: boolean;
  blocked: string | null;
  connections: string | null;
}

export interface WorldMap {
  width: number;
  height: number;
  nodes: WorldNode[];
  /** Each box, then what is inside it: the order to draw them in. */
  order: number[];
  /** The tree's lines, their points as `x, y, x, y, …`. */
  lines: { points: number[]; blocked: boolean; lock: boolean }[];
  /** The ends of each connection besides the tree, one after the other. */
  connections: number[];
  /** What each node is pinned by: it stays with its region when the map is laid out anew. */
  keys: string[];
  legend: LegendItem[];
  /** The innermost panel at a point; `null`: none. */
  at(x: number, y: number): number | null;
  /** The location of a node whose dot is there. */
  dotAt(node: number, x: number, y: number): number | null;
  /** The tree's lines into a node's box and out of it. */
  treeLinesOf(node: number): number[];
  connectionsOf(node: number): number[];
  /** A connection's curve: its start, two control points, its end (`x, y` each). */
  curve(from: number, to: number): number[];
  pinned(pins: string[]): number[];
  keptPins(pins: string[]): string[];
  clickPins(pins: string[], clicked: number | null, add: boolean): string[];
  note(node: number, location: number | null): WorldNote;
}

function keysOf(nodes: MapNode[]): string[] {
  const before = new Map(nodes.flatMap(({ children, name }) => children.map((child) => [child, name] as const)));
  return nodes.map(({ kind, name, opens, inside }, i) => {
    if (kind === 'lock') return `lock:${before.get(i) ?? ''}:${opens.join('/')}`;
    return kind === 'group' ? `group:${nodes[inside]!.name}:${name}` : `region:${name}`;
  });
}

/** The pins after a click on `clicked` (`null`: beside everything), `add`ed to the others or taken from them. */
export function clickPins(pins: string[], clicked: string | null, add: boolean): string[] {
  const all = [...new Set(pins)];
  if (clicked === null) return add ? all : [];
  if (!add) return [clicked];
  return all.includes(clicked) ? all.filter((pin) => pin !== clicked) : [...all, clicked];
}

/** From one panel to another: between the sides that face each other. */
function curveOf(from: Rect, to: Rect): Point[] {
  const [right, bottom] = [from.x + from.width, from.y + from.height];
  if (to.x >= right || to.x + to.width <= from.x) {
    const ahead = to.x >= right;
    const heading = ({ y, height }: Rect) => y + Math.min(HEADER, height) / 2;
    const start = { x: ahead ? right : from.x, y: heading(from) };
    const end = { x: ahead ? to.x : to.x + to.width, y: heading(to) };
    const bend = Math.max(30, Math.abs(end.x - start.x) * 0.4) * (ahead ? 1 : -1);
    return [start, { x: start.x + bend, y: start.y }, { x: end.x - bend, y: end.y }, end];
  }
  const below = to.y + to.height / 2 >= from.y + from.height / 2;
  const start = { x: from.x + from.width / 2, y: below ? bottom : from.y };
  const end = { x: to.x + to.width / 2, y: below ? to.y : to.y + to.height };
  const bend = Math.max(20, Math.abs(end.y - start.y) * 0.4) * (below ? 1 : -1);
  return [start, { x: start.x, y: start.y + bend }, { x: end.x, y: end.y - bend }, end];
}

const flat = (points: Point[]) => points.flatMap(({ x, y }) => [x, y]);

/** A box, then what is in it. */
function orderOf({ nodes }: MapLayout): number[] {
  const withInner = (i: number): number[] => [i, ...nodes[i]!.inner.flatMap(withInner)];
  return nodes.flatMap(({ inside }, i) => (inside < 0 ? withInner(i) : []));
}

/** `detail`'s generated map; `null`: none is known. */
export function worldMap({ data }: PlayerDetail, t: Texts): WorldMap | null {
  const { map } = data;
  if (!map || map.regions.length === 0) return null;
  const d = t.dialogs;
  const layout = layoutMap(map);
  const { nodes, lines, connections } = layout;
  const keys = keysOf(nodes);
  const missing = new Set(data.missing);
  const available = new Set(data.availableLocations);
  const held = new Map(data.sentItems.map((sent) => [sent.location, sent]));
  const stateOf = (location: string): State => {
    if (!missing.has(location)) return 'CHECKED';
    return available.has(location) ? 'AVAILABLE' : 'OPEN';
  };
  const names = { CHECKED: d.mapChecked, OPEN: d.mapOpen, AVAILABLE: d.mapAvailable };
  const all = map.regions.flatMap(({ locations }) => locations).map(stateOf);
  const legend = (name: string, count: number, paint: LegendItem['paint'], lock = false): LegendItem => {
    return { name, count, countText: t.number(count), paint, lock };
  };
  const states = (['CHECKED', 'OPEN', 'AVAILABLE'] as const).map((state) =>
    legend(names[state], all.filter((one) => one === state).length, worldPaint(state)),
  );
  const locks = map.blocked.length;
  const connected = (count: number, location: number | null) =>
    location === null && count > 0 ? d.mapConnections(count) : null;

  return {
    width: layout.width,
    height: layout.height,
    nodes: nodes.map((node): WorldNode => {
      const { x, y, width, height, kind, inside, blocked, name, opens, heading, headingLines, dots, locations } = node;
      const own = locations.map(stateOf);
      const checked = own.filter((state) => state === 'CHECKED').length;
      return {
        ...{ x, y, width, height, box: inside < 0, lock: kind === 'lock', blocked, name, opens },
        ...{ headingX: heading.x, headingY: heading.y, headingWidth: heading.width, headingHeight: heading.height },
        ...{ headingLines, dotsX: dots.x, dotsY: dots.y, states: own, locations },
        count: locations.length === 0 ? null : `${checked}/${locations.length}`,
        mark: node.connections === 0 ? null : `⇄${node.connections}`,
        available: own.includes('AVAILABLE'),
      };
    }),
    order: orderOf(layout),
    lines: lines.map(({ points, blocked, lock }) => ({ points: flat(points), blocked, lock })),
    connections: connections.flat(),
    keys,
    legend: locks === 0 ? states : [...states, legend(d.mapBlocked, locks, blockedPaint(), true)],
    at(x, y) {
      const there = (i: number) => within(nodes[i]!, x, y);
      let found = nodes.findIndex((node, i) => node.inside < 0 && there(i));
      if (found < 0) return null;
      for (let next: number | undefined = found; next !== undefined; next = nodes[found]!.inner.find(there)) found = next;
      return found;
    },
    dotAt(i, x, y) {
      const node = nodes[i];
      const { dotsPerRow, dotStep } = worldMeasures();
      if (!node || x < node.dots.x || y < node.dots.y) return null;
      const across = Math.floor((x - node.dots.x) / dotStep);
      const at = Math.floor((y - node.dots.y) / dotStep) * dotsPerRow + across;
      return across < dotsPerRow && at < node.locations.length ? at : null;
    },
    treeLinesOf(i) {
      let box = i;
      for (let around = i; around >= 0; around = nodes[around]?.inside ?? -1) box = around;
      const into = lines.find(({ branch, to }) => branch && to === box);
      return lines.flatMap((line, k) => {
        const own = line === into || line.from === box || (!line.branch && line.from === into?.from);
        return own ? [k] : [];
      });
    },
    connectionsOf: (i) => connections.flatMap(([from, to]) => (from === i ? [to] : to === i ? [from] : [])),
    curve: (from, to) => flat(curveOf(nodes[from]!, nodes[to]!)),
    pinned: (pins) => keys.flatMap((key, i) => (pins.includes(key) ? [i] : [])),
    keptPins: (pins) => [...new Set(pins)].filter((pin) => keys.includes(pin)),
    clickPins: (pins, clicked, add) => clickPins(pins, clicked === null ? null : (keys[clicked] ?? null), add),
    note(i, location) {
      const { kind, opens, locations, name, blocked, connections: count } = nodes[i]!;
      const note = { opens: [], opensWith: null, title: '', detail: null, available: false, blocked: null };
      if (kind === 'lock') {
        return { ...note, opens, opensWith: d.mapOpensWith(opens.length > 1), connections: connected(count, location) };
      }
      const at = location === null ? undefined : locations[location];
      const state = at === undefined ? null : stateOf(at);
      const sent = state === 'CHECKED' ? held.get(at!) : undefined;
      const checked = locations.filter((one) => !missing.has(one)).length;
      return {
        ...note,
        title: at ?? name,
        detail: sent ? d.mapFound(sent.item, sent.to) : state ? names[state] : d.mapRegion(checked, locations.length),
        available: state === 'AVAILABLE',
        blocked: blocked ? d.mapBlocked : null,
        connections: connected(count, location),
      };
    },
  };
}
