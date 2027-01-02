// A slot's generated map laid out: its regions as a tree from its start, left to right, a column a step. A region's
// box holds what it leads to that leads nowhere further; a region the logic doesn't reach yet stands behind a lock
// panel that names what opens it. What connects regions besides the tree is listed, not drawn. Everything in px.
import type { DetailData } from '../dashboard/models.ts';
import { sum } from '../dashboard/parts.ts';
import { groupsOf } from '../groups.ts';

export type RegionMap = NonNullable<DetailData['map']>;

const DOTS_PER_ROW = 12;
const DOT = 8;
const DOT_STEP = 11;
const DOTS_WIDTH = DOTS_PER_ROW * DOT_STEP - (DOT_STEP - DOT);
/** A box: its heading, a lock panel's further items, the room below its dots and beside them. */
export const HEADER = 22;
const LOCK_LINE = 15;
const PADDING = 6;
const SIDE = 8;
const NODE_WIDTH = 2 * SIDE + DOTS_WIDTH;
/** An inner panel: its heading, the room beside and below its dots, and below its name where it has none. */
const INNER = { header: 16, side: 6, padding: 4, empty: 2, gap: 4, inset: 5 };
/** A lock panel inside a box: its heading (and that one's second line), the room around the panels in it. */
const FRAME = { header: 18, line: 13, inset: 3 };
const INNER_WIDTH = 2 * INNER.side + DOTS_WIDTH;
const INNER_COLUMN = INNER_WIDTH + 2 * FRAME.inset;
/** Before a lock's heading, and at its end where it has connections besides the tree. */
const LOCK_ICON = 12;
const MARK_ROOM = 22;
/** Between two columns; a trunk runs `TRUNK` before the next one, each further one `LANE` before that. */
const COLUMN_GAP = 20;
const TRUNK = 10;
const LANE = 6;
/** Between level pieces of different trunks: closer, they look like one line. */
const APART = 5;
const ROW_GAP = 5;
/** How tall a part of the map may be before it is closed up, about a screen. */
const COMFORT = 900;
/** A map wider than this, about a window, has its runs of boxes stand below each other, so tall at the most. */
const WIDE = 1600;
const STACKS = [75, 110, 150, 225, 300, 450, 600, 900];
/** Between two such runs, which aren't connected, and two boxes of one; where its line goes down, from their left. */
const RUN_GAP = 20;
const STACK_GAP = 12;
const STACK_LINE = 14;
/** Between parts that aren't reached from each other, and around the map. */
const PART_GAP = 22;
const MARGIN = 8;

const MEASURES = {
  dotsPerRow: DOTS_PER_ROW,
  dot: DOT,
  dotStep: DOT_STEP,
  lockIcon: LOCK_ICON,
  lockLine: LOCK_LINE,
  treeLine: 1.6,
  connectionLine: 1.8,
  /** How strong a line to or from what isn't reached is. */
  blockedLine: 0.7,
  header: HEADER,
};

export function worldMeasures(): typeof MEASURES {
  return MEASURES;
}

/** A region of this many locations is split into groups by their names, so many at the most. */
const SPLIT_FROM = 16;
const MAX_GROUPS = 12;
/** Inner panels taller than this together (a region's name groups, its others) stand in more columns. */
const GROUPS_TALL = 260;
const INNER_TALL = 400;
const INNER_COLUMNS = 3;
/** About how wide a character of an inner heading is. */
const CHARACTER = 5.6;

export interface Point {
  x: number;
  y: number;
}

export interface Rect extends Point {
  width: number;
  height: number;
}

export function within({ x, y, width, height }: Rect, px: number, py: number): boolean {
  return px >= x && px <= x + width && py >= y && py <= y + height;
}

/** What the map draws: a region, a group of its locations by their names, or a lock panel. */
export interface MapNode extends Rect {
  kind: 'region' | 'group' | 'lock';
  name: string;
  locations: string[];
  /** A lock panel's items, of which one is enough. */
  opens: string[];
  /** Not reached now. */
  blocked: boolean;
  column: number;
  /** The panel it is in; -1: a box of the tree. */
  inside: number;
  /** What is in it, and what it leads to in the tree. */
  inner: number[];
  children: number[];
  heading: Rect;
  headingLines: number;
  /** Its first dot's corner. */
  dots: Point;
  /** How many connections besides the tree it has. */
  connections: number;
}

/** A line of the tree: a box's own, up and down beside those it leads to (`branch` false), or off it into one. */
export interface TreeLine {
  branch: boolean;
  from: number;
  to: number;
  blocked: boolean;
  /** Into a lock panel. */
  lock: boolean;
  points: Point[];
}

export interface MapLayout {
  nodes: MapNode[];
  lines: TreeLine[];
  /** The two ends of each connection besides the tree. */
  connections: [number, number][];
  width: number;
  height: number;
}

function nodeOf(kind: MapNode['kind'], name: string, locations: string[], opens: string[] = []): MapNode {
  return {
    ...{ kind, name, locations, opens, blocked: kind === 'lock', column: 0, inside: -1, inner: [], children: [] },
    ...{ x: 0, y: 0, width: NODE_WIDTH, height: 0, heading: { x: 0, y: 0, width: 0, height: 0 }, headingLines: 1 },
    ...{ dots: { x: 0, y: 0 }, connections: 0 },
  };
}

type Group = [name: string, locations: string[]];

const wordsOf = (name: string) => name.split(/[ _]+/);
const SEPARATORS = [': ', ' - ', ' – ', '-'];

/**
 * A big region's locations in groups by their names (`null`: it isn't split): by what stands before a separator, then
 * by a first word, then by a last one they share; `rest` are the others. Too many groups are merged by their first
 * word, then the smallest are let go.
 */
export function nameGroups(locations: string[]): { rest: string[]; groups: Group[] } | null {
  if (locations.length < SPLIT_FROM) return null;
  let groups: Group[] = [];
  let rest = locations;
  const take = (least: number, key: (name: string) => string | undefined) => {
    for (const [name, names] of groupsOf(rest, key)) {
      if (name === undefined || names.length < least) continue;
      groups.push([name, names]);
      const taken = new Set(names);
      rest = rest.filter((one) => !taken.has(one));
    }
  };
  take(2, (name) => {
    const separator = SEPARATORS.find((one) => name.indexOf(one) > 0);
    return separator && name.slice(0, name.indexOf(separator));
  });
  const bySeparator = groups.length;
  take(3, (name) => (wordsOf(name).length > 1 ? wordsOf(name)[0] : undefined));
  take(3, (name) => (wordsOf(name).length > 1 ? wordsOf(name).at(-1) : undefined));
  if (groups.length > MAX_GROUPS) {
    const first = ([name]: Group) => wordsOf(name)[0]!;
    const alike = groupsOf(groups.slice(0, bySeparator), first);
    const nameOf = (group: Group, i: number) =>
      i < bySeparator && alike.get(first(group))!.length > 1 ? first(group) : group[0];
    const named = groups.map((group, i): Group => [nameOf(group, i), group[1]]);
    groups = [...groupsOf(named, ([name]) => name)].map(([name, all]) => [name, all.flatMap(([, names]) => names)]);
    // The smallest go back to the region (of the same size, the later ones first)
    const bySize = groups.map(([, names], i) => ({ i, size: names.length })).sort((a, b) => a.size - b.size || b.i - a.i);
    const back = new Set(bySize.slice(0, Math.max(0, groups.length - MAX_GROUPS)).map(({ i }) => i));
    rest = [...rest, ...groups.flatMap(([, names], i) => (back.has(i) ? names : []))];
    groups = groups.filter((_, i) => !back.has(i));
  }
  return groups.length < 2 ? null : { rest, groups };
}

/**
 * The tree from each region not seen yet, breadth first, the open ways before the blocked ones: no open region stands
 * behind a blocked one while an open way leads to it. Each part's first region.
 */
function growTree(nodes: MapNode[], neighbours: number[][]): { roots: number[]; parent: number[] } {
  const parent = nodes.map(() => -1);
  const seen = nodes.map(() => false);
  const roots: number[] = [];
  const grow = (queue: number[], reached: number[], enter: (from: number, to: number) => boolean) => {
    for (let i = 0; i < queue.length; i++) {
      const at = queue[i]!;
      reached.push(at);
      for (const next of neighbours[at]!) {
        if (seen[next] || !enter(at, next)) continue;
        seen[next] = true;
        parent[next] = at;
        nodes[at]!.children.push(next);
        queue.push(next);
      }
    }
  };
  nodes.forEach((_, root) => {
    if (seen[root]) return;
    seen[root] = true;
    roots.push(root);
    const open: number[] = [];
    grow([root], open, (from, to) => !nodes[from]!.blocked && !nodes[to]!.blocked);
    grow(open, [], () => true);
  });
  return { roots, parent };
}

/** Lock panels before the blocked regions whose keys are known: one for all that the same items open. */
function addLocks(nodes: MapNode[], roots: number[], needs: RegionMap['needs']) {
  const opens = groupsOf(needs, ({ region }) => region);
  /** The panel right before a region, and the region a panel is before. */
  const behind = new Map<number, number>();
  const before = new Map<number, number>();
  const sameItems = (items: string[]) => JSON.stringify([...items].sort());
  const lock = (at: number, above: string) => {
    const node = nodes[at]!;
    const panels = new Map<string, number>();
    const children = node.children;
    node.children = [];
    for (const child of children) {
      const wanted = nodes[child]!.blocked ? (opens.get(child) ?? []) : [];
      const items = [...new Set(wanted.map(({ item }) => item))];
      const key = sameItems(items);
      if (items.length === 0 || key === above) {
        node.children.push(child);
        lock(child, above);
        continue;
      }
      let panel = panels.get(key);
      if (panel === undefined) {
        panel = nodes.length;
        panels.set(key, panel);
        before.set(panel, at);
        node.children.push(panel);
        nodes.push(nodeOf('lock', items.join(' / '), [], items));
      }
      nodes[panel]!.children.push(child);
      behind.set(child, panel);
    }
    for (const [key, panel] of panels) for (const child of nodes[panel]!.children) lock(child, key);
  };
  for (const root of roots) lock(root, sameItems([]));
  return { behind, before };
}

/** What the tree doesn't show, each once; from a region that is reached to one right behind a panel: to the panel. */
function otherConnections(
  nodes: MapNode[],
  neighbours: number[][],
  parent: number[],
  { behind, before }: ReturnType<typeof addLocks>,
): [number, number][] {
  const found = new Map<string, [number, number]>();
  neighbours.forEach((all, a) => {
    for (const b of all) {
      if (a >= b || parent[b] === a || parent[a] === b) continue;
      let [i, j] = [a, b];
      if (!nodes[a]!.blocked && behind.has(b)) j = behind.get(b)!;
      else if (!nodes[b]!.blocked && behind.has(a)) [i, j] = [b, behind.get(a)!];
      if (before.get(j) === i || before.get(i) === j) continue;
      const ends: [number, number] = [Math.min(i, j), Math.max(i, j)];
      if (!found.has(`${ends}`)) found.set(`${ends}`, ends);
    }
  });
  return [...found.values()];
}

/** A region's box takes in what leads nowhere further, a lock panel with all its regions too. */
function fold(nodes: MapNode[], regions: number, split: Set<number>) {
  const leaf = (i: number) => nodes[i]!.children.length === 0 && !split.has(i);
  for (let at = 0; at < regions; at++) {
    for (const child of nodes[at]!.children) {
      const node = nodes[child]!;
      if (node.kind === 'lock' ? !node.children.every(leaf) : !leaf(child)) continue;
      nodes[at]!.inner.push(child);
      node.inside = at;
      if (node.kind !== 'lock') continue;
      for (const region of node.children) {
        node.inner.push(region);
        nodes[region]!.inside = child;
      }
    }
  }
}

const dotRows = ({ locations }: MapNode) => Math.ceil(locations.length / DOTS_PER_ROW);
const frameHeading = ({ headingLines }: MapNode) => FRAME.header + (headingLines - 1) * FRAME.line;

/** Each box's size, and where the panels in it lie from its corner. */
function sizeBoxes(nodes: MapNode[]): Point[] {
  const places = nodes.map(() => ({ x: 0, y: 0 }));
  for (const node of nodes) {
    if (node.inside < 0 || node.kind !== 'lock') continue;
    const room = INNER_COLUMN - 2 * INNER.side - LOCK_ICON - (node.connections > 0 ? MARK_ROOM : 0);
    node.headingLines = node.name.length * CHARACTER > room ? 2 : 1;
  }
  const heightOf = (i: number): number => {
    const node = nodes[i]!;
    if (node.kind === 'lock') return frameHeading(node) + sum(node.inner, (one) => heightOf(one) + FRAME.inset);
    return INNER.header + dotRows(node) * DOT_STEP + (node.locations.length === 0 ? INNER.empty : INNER.padding);
  };
  const put = (i: number, x: number, y: number) => {
    const node = nodes[i]!;
    places[i] = { x, y };
    node.width = nodes[node.inside]!.kind === 'lock' ? INNER_WIDTH : INNER_COLUMN;
    node.height = heightOf(i);
    if (node.kind !== 'lock') return;
    let below = y + frameHeading(node);
    for (const region of node.inner) {
      put(region, x + FRAME.inset, below);
      below += nodes[region]!.height + FRAME.inset;
    }
  };
  /** `panels` from `top` on, in more columns where they are `tall`: each in the shortest so far. */
  const arrange = (panels: number[], tall: number, top: number) => {
    const total = sum(panels, heightOf) + (panels.length - 1) * INNER.gap;
    const wanted = Math.max(2, Math.ceil(total / tall));
    const columns = total <= tall ? 1 : Math.min(INNER_COLUMNS, panels.length, wanted);
    const bottoms = Array.from({ length: columns }, () => top);
    for (const panel of panels) {
      const column = bottoms.indexOf(Math.min(...bottoms));
      put(panel, INNER.inset + column * (INNER_COLUMN + INNER.gap), bottoms[column]!);
      bottoms[column]! += nodes[panel]!.height + INNER.gap;
    }
    return { columns, bottom: Math.max(...bottoms) };
  };
  for (const node of nodes) {
    if (node.inside >= 0) continue;
    if (node.kind === 'lock') {
      node.headingLines = node.opens.length;
      node.height = HEADER + (node.opens.length - 1) * LOCK_LINE;
      continue;
    }
    let bottom = HEADER + dotRows(node) * DOT_STEP + (node.locations.length === 0 ? 0 : PADDING);
    let columns = 0;
    const isGroup = (i: number) => nodes[i]!.kind === 'group';
    for (const [panels, tall] of [
      [node.inner.filter(isGroup), GROUPS_TALL],
      [node.inner.filter((i) => !isGroup(i)), INNER_TALL],
    ] as const) {
      if (panels.length === 0) continue;
      const placed = arrange(panels, tall, bottom);
      columns = Math.max(columns, placed.columns);
      bottom = placed.bottom;
    }
    const inside = columns * INNER_COLUMN + Math.max(0, columns - 1) * INNER.gap;
    node.width = Math.max(NODE_WIDTH, 2 * INNER.inset + inside);
    node.height = node.inner.length === 0 ? bottom : bottom - INNER.gap + INNER.inset;
  }
  return places;
}

/**
 * The boxes that stand below each other, each with the one it alone leads to, `tall` px together at the most: the
 * boxes by the first of their run.
 */
function runsOf(nodes: MapNode[], onward: number[][], roots: number[], tall: number): Map<number, number[]> {
  const runs = new Map<number, number[]>();
  const open = [...roots];
  for (let first = open.pop(); first !== undefined; first = open.pop()) {
    const run = [first];
    let height = nodes[first]!.height;
    for (let next = onward[first]!; next.length === 1; next = onward[next[0]!]!) {
      height += STACK_GAP + nodes[next[0]!]!.height;
      if (height > tall) break;
      run.push(next[0]!);
    }
    runs.set(first, run);
    open.push(...onward[run.at(-1)!]!);
  }
  return runs;
}

/**
 * The runs' heights, a part of the map below the other; the map's bottom. The last box of a run would like to
 * stand level with the first it leads to (`offset` below the run it is reached from). First every column is filled
 * from its top, in the tree's order; then each run moves down towards its wish, as far as the part's height and the run
 * below allow.
 */
function placeBoxes(
  nodes: MapNode[],
  onward: number[][],
  roots: number[],
  runs: Map<number, number[]>,
  gap: number,
): number {
  const offset = nodes.map(() => 0);
  const reachedFrom = nodes.map(() => -1);
  /** By a run's first box: the runs it leads to, its height, how far down its last box is. */
  const leadsTo = nodes.map((): number[] => []);
  const heights = nodes.map(({ height }) => height);
  const lastAt = nodes.map(() => 0);
  for (const [first, run] of runs) {
    leadsTo[first] = onward[run.at(-1)!]!;
    for (const next of leadsTo[first]) reachedFrom[next] = first;
    heights[first] = sum(run, (at) => nodes[at]!.height + STACK_GAP) - STACK_GAP;
    lastAt[first] = heights[first]! - nodes[run.at(-1)!]!.height;
  }
  /** Where a run's subtree starts and ends in each column from its own, from its top. */
  const shape = (at: number): { top: number[]; bottom: number[] } => {
    const room = { top: [0], bottom: [heights[at]!] };
    for (const child of leadsTo[at]!) {
      const own = shape(child);
      let y = room.bottom.length > 1 ? room.bottom[1]! + gap : lastAt[at]!;
      for (let d = 1; d < own.top.length && d + 1 < room.bottom.length; d++) {
        y = Math.max(y, room.bottom[d + 1]! + gap - own.top[d]!);
      }
      offset[child] = y;
      own.top.forEach((top, d) => {
        room.top[d + 1] ??= y + top;
        room.bottom[d + 1] = Math.max(room.bottom[d + 1] ?? 0, y + own.bottom[d]!);
      });
    }
    return room;
  };
  let top = MARGIN;
  for (const root of roots) {
    const wished = Math.max(...shape(root).bottom);
    const free: number[] = [];
    const columns: number[][] = [];
    const rise = (at: number, column: number) => {
      const node = nodes[at]!;
      node.y = free[column] ?? top;
      free[column] = node.y + heights[at]! + gap;
      (columns[column] ??= []).push(at);
      for (const child of leadsTo[at]!) rise(child, column + 1);
    };
    rise(root, 0);
    const height = Math.max(Math.max(...free) - top - gap, Math.min(wished, COMFORT));
    columns.forEach((boxes, column) => {
      let below = top + height + gap;
      for (const at of boxes.reverse()) {
        const node = nodes[at]!;
        const from = nodes[reachedFrom[at]!];
        const wish = from ? from.y + offset[at]! : node.y;
        node.y = Math.max(node.y, Math.min(wish, below - gap - heights[at]!));
        below = node.y;
        let { y } = node;
        for (const box of runs.get(at)!) {
          Object.assign(nodes[box]!, { column, y });
          y += nodes[box]!.height + STACK_GAP;
        }
      }
    });
    top += height + PART_GAP;
  }
  return top - PART_GAP;
}

/** A box's line in the gap after its column: where it leaves the box, from where to where it runs, in which lane. */
interface Trunk {
  at: number;
  out: number;
  high: number;
  low: number;
  lane: number;
}

const HALF = HEADER / 2;

/** The trunks by their column: those whose heights overlap run in lanes beside each other. */
function trunksOf(nodes: MapNode[], onward: number[][]): Map<number, Trunk[]> {
  const boxes = nodes.flatMap((_, i) => (onward[i]!.length > 0 ? [i] : []));
  const gaps = groupsOf(boxes, (i) => nodes[i]!.column);
  return new Map(
    [...gaps].map(([column, gap]) => {
      const branches = gap.flatMap((at) => onward[at]!.map((to) => ({ at, y: nodes[to]!.y + HALF })));
      const trunks = gap.map((at): Trunk => {
        const middle = nodes[at]!.y + HALF;
        // Another one's branch nearly level with it: the box's line leaves as far from that as it must
        const near = branches.find((branch) => branch.at !== at && Math.abs(branch.y - middle) < APART);
        const out = !near ? middle : near.y >= middle ? near.y - APART : near.y + APART;
        const ends = onward[at]!.map((to) => nodes[to]!.y + HALF);
        return { at, out, high: Math.min(out, ...ends), low: Math.max(out, ...ends), lane: 0 };
      });
      const ends: number[] = [];
      for (const trunk of [...trunks].sort((a, b) => a.high - b.high)) {
        const open = ends.findIndex((end) => end + ROW_GAP <= trunk.high);
        trunk.lane = open < 0 ? ends.length : open;
        ends[trunk.lane] = trunk.low;
      }
      return [column, trunks];
    }),
  );
}

/** The columns from the left, each as wide as its widest box, the gap after it as wide as its lanes. */
function placeColumns(nodes: MapNode[], trunks: Map<number, Trunk[]>): { left: number[]; right: number } {
  const boxes = groupsOf(
    nodes.filter(({ inside }) => inside < 0),
    ({ column }) => column,
  );
  const left: number[] = [];
  let x = MARGIN;
  let right = x;
  for (let column = 0; column < boxes.size; column++) {
    left.push(x);
    right = x + Math.max(...boxes.get(column)!.map(({ width }) => width));
    const lanes = Math.max(0, ...(trunks.get(column) ?? []).map(({ lane }) => lane));
    x = right + COLUMN_GAP + lanes * LANE;
  }
  return { left, right };
}

/** The panels in their boxes, and every heading and first dot. */
function placeInside(nodes: MapNode[], left: number[], places: Point[]) {
  for (const node of nodes) if (node.inside < 0) node.x = left[node.column]!;
  nodes.forEach((node, i) => {
    const lock = node.kind === 'lock';
    const box = node.inside < 0;
    if (!box) {
      let around = nodes[node.inside]!;
      while (around.inside >= 0) around = nodes[around.inside]!;
      node.column = around.column;
      node.x = around.x + places[i]!.x;
      node.y = around.y + places[i]!.y;
    }
    const side = box ? SIDE : INNER.side;
    const header = box ? HEADER : INNER.header;
    const height = lock ? (box ? node.height : frameHeading(node)) : header;
    node.heading = { x: node.x + side, y: node.y, width: node.width - 2 * side, height };
    node.dots = { x: node.x + side, y: node.y + header };
  });
}

function treeLines(nodes: MapNode[], onward: number[][], trunks: Trunk[], left: number[]): TreeLine[] {
  return trunks
    .sort((a, b) => a.at - b.at)
    .flatMap(({ at, out, high, low, lane }) => {
      const node = nodes[at]!;
      const x = left[node.column + 1]! - TRUNK - lane * LANE;
      const trunk = (...points: Point[]) => ({ branch: false, from: at, to: at, blocked: node.blocked, lock: false, points });
      const start = [{ x: node.x + node.width, y: out }, { x, y: out }];
      const lines: TreeLine[] = [trunk(...start, { x, y: out <= high ? low : high })];
      // The box stands between those it leads to: down from its corner, too
      if (out > high && out < low) lines.push(trunk({ x, y: out }, { x, y: low }));
      for (const to of onward[at]!) {
        const target = nodes[to]!;
        const y = target.y + HALF;
        const points = [{ x, y }, { x: target.x, y }];
        const blocked = node.blocked || target.blocked;
        lines.push({ branch: true, from: at, to, blocked, lock: target.kind === 'lock', points });
      }
      return lines;
    });
}

export function layoutMap({ regions, links, blocked, needs }: RegionMap): MapLayout {
  // The regions by their numbers, then the big ones' name groups, then the lock panels
  const nodes = regions.map(({ name, locations }) => nodeOf('region', name, locations));
  for (const i of blocked) if (nodes[i]) nodes[i].blocked = true;
  const neighbours = nodes.map((): number[] => []);
  for (const [a, b] of links) {
    if (a === b || !neighbours[a!] || !neighbours[b!]) continue;
    neighbours[a!]!.push(b!);
    neighbours[b!]!.push(a!);
  }
  const { roots, parent } = growTree(nodes, neighbours);
  const split = new Set<number>();
  for (const [i, node] of [...nodes.entries()]) {
    const groups = nameGroups(node.locations);
    if (!groups) continue;
    split.add(i);
    node.locations = groups.rest;
    for (const [name, locations] of groups.groups) {
      node.inner.push(nodes.length);
      nodes.push({ ...nodeOf('group', name, locations), blocked: node.blocked, inside: i });
    }
  }
  const locks = addLocks(nodes, roots, needs);
  const connections = otherConnections(nodes, neighbours, parent, locks);
  for (const ends of connections) for (const end of ends) nodes[end]!.connections++;
  fold(nodes, regions.length, split);

  const places = sizeBoxes(nodes);
  const plain = placed(nodes, places, roots, connections, 0);
  if (plain.width <= WIDE) return plain;
  // The one scrolled through soonest: the fewest windows across and down
  const windows = ({ width, height }: MapLayout) => width / WIDE + height / COMFORT;
  return STACKS.map((tall) => placed(nodes, places, roots, connections, tall)).reduce(
    (best, one) => (windows(one) < windows(best) ? one : best),
    plain,
  );
}

/** The map with its boxes placed, the runs among them `tall` at the most (see [runsOf]). */
function placed(
  sized: MapNode[],
  places: Point[],
  roots: number[],
  connections: [number, number][],
  tall: number,
): MapLayout {
  const nodes = sized.map((node) => ({ ...node }));
  const onward = nodes.map(({ children, inside }) =>
    inside < 0 ? children.filter((child) => nodes[child]!.inside < 0) : [],
  );
  const runs = runsOf(nodes, onward, roots, tall);
  const bottom = placeBoxes(nodes, onward, roots, runs, tall > 0 ? RUN_GAP : ROW_GAP);
  const stacked = [...runs.values()].flatMap((run) => run.slice(1).map((to, i): [number, number] => [run[i]!, to]));
  for (const [from] of stacked) onward[from] = [];
  const trunks = trunksOf(nodes, onward);
  const { left, right } = placeColumns(nodes, trunks);
  placeInside(nodes, left, places);
  const lines = treeLines(nodes, onward, [...trunks.values()].flat(), left);
  for (const [from, to] of stacked) {
    const [above, below] = [nodes[from]!, nodes[to]!];
    const x = above.x + STACK_LINE;
    const points = [{ x, y: above.y + above.height }, { x, y: below.y }];
    const blocked = above.blocked || below.blocked;
    lines.push({ branch: true, from, to, blocked, lock: below.kind === 'lock', points });
  }
  return { nodes, lines, connections, width: right + MARGIN, height: bottom + MARGIN };
}
