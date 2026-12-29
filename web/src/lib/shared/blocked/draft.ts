// The picture's checks and items from a chain, before they have their places: one box a check, however many items lie
// at it, one column after the deepest of the boxes that wait for it, so that every line runs left to right
import type { BlockedBy } from '../codes.ts';
import { groupsOf } from '../groups.ts';
import { type Asked, chainFrom } from './chain.ts';
import type { Need, Step } from './models.ts';

/** A check. Boxes and items know each other by their index. */
export interface Box {
  step: Step;
  /** It is the one asked about. */
  start: boolean;
  /** What it is kept by, the same in both forms. */
  key: string;
  by: BlockedBy | null;
  /** Its items the answer doesn't name, and those the short form leaves out. */
  more: number;
  others: number;
  /** What it waits for. */
  items: number[];
  column: number;
  /** The item it is laid out under (-1: none), and every item whose line ends at it. */
  parent: number;
  parents: number[];
}

/** An item a box (`from`; -1: none, it is asked about) waits for. */
export interface Item {
  need: Need;
  key: string;
  from: number;
  /** It is the waiting check's own slot's. */
  own: boolean;
  /** Still to come in all, and those not drawn. */
  copies: number;
  left: number;
  /** The boxes its copies lie at, those laid out under it (`under`) first. */
  to: number[];
  under: number[];
  /** It stands before this column. */
  column: number;
}

export interface Draft {
  boxes: Box[];
  items: Item[];
  /** The chain is longer than the picture. */
  cut: boolean;
}

/** `asked`'s chain, `all` ways or the short one, in at most `most` boxes. */
export function draftOf(asked: Asked, all: boolean, most: number): Draft {
  const chain = chainFrom(asked);
  const boxes: Box[] = [];
  const items: Item[] = [];
  let cut = false;
  const byRef = new Map<number, number>();
  /** The boxes whose items are being drawn: a check leading back to one gets a box of its own, without items. */
  const open = new Set<number>();
  /** Each box after all it waits for. */
  const done: number[] = [];

  const drawn = (place: Step): number | null => {
    const at = byRef.get(chain.resolve(place).ref ?? NaN);
    return at === undefined || open.has(at) ? null : at;
  };

  /** A check's box; `null`: there is no room left. */
  const addBox = (place: Step, start: boolean, key: string): number | null => {
    if (cut) return null;
    const had = drawn(place);
    if (had !== null) return had;
    if (boxes.length >= most) {
      cut = true;
      return null;
    }
    const step = chain.resolve(place);
    const { ref } = step;
    const first = ref !== null && !byRef.has(ref);
    const by = ref === null || first ? chain.byOf(step) : null;
    const followed = by === 'ANY' || by === 'ALL' ? chain.needsOf(step, all) : { needs: [], more: 0, others: 0 };
    const at = boxes.length;
    const box: Box = {
      ...{ step, start, key: first ? `r${ref}` : key, by, more: followed.more, others: followed.others },
      ...{ items: [], column: 0, parent: -1, parents: [] },
    };
    boxes.push(box);
    if (first) byRef.set(ref, at);
    open.add(at);
    for (const [n, need] of followed.needs) {
      const item = addItem(need, at, `${box.key}/${n}`, step.slotName);
      if (item === null) break;
      box.items.push(item);
    }
    open.delete(at);
    done.push(at);
    return at;
  };

  /** An item with its places, one slot's together; `null`: there is no room left for the first. */
  const addItem = (need: Need, from: number, key: string, waiting: string | null): number | null => {
    const followed = chain.placesOf(need, all);
    const places = [...groupsOf(followed.places, ([, place]) => place.slot).values()].flat();
    if (cut || (places[0] && boxes.length >= most && drawn(places[0][1]) === null)) {
      cut = true;
      return null;
    }
    const at = items.length;
    const { copies } = followed;
    const own = waiting === null || need.playerName === waiting;
    const item: Item = { need, key, from, own, copies, left: 0, to: [], under: [], column: 0 };
    items.push(item);
    for (const [n, place] of places) {
      const box = addBox(place, false, `${key}@${n}`);
      if (box === null) break;
      if (!item.to.includes(box)) item.to.push(box);
    }
    item.left = copies - item.to.length;
    return at;
  };

  if (asked.step) addBox(asked.step, true, 'c');
  else addItem(asked.item.need, -1, 'i', null);

  // Each box's column by the longest way to it, and the first item it can be laid out under
  for (const b of done.reverse()) {
    const { items: own, column } = boxes[b]!;
    for (const i of own) for (const t of items[i]!.to) boxes[t]!.column = Math.max(boxes[t]!.column, column + 1);
  }
  items.forEach((item, i) => {
    item.column = item.from < 0 ? 0 : boxes[item.from]!.column + 1;
    for (const t of item.to) {
      const box = boxes[t]!;
      if (box.parent < 0 && !box.start && box.column === item.column) box.parent = i;
    }
  });
  return { ...inOrder(boxes, items), cut };
}

/** Everything numbered anew as the tree is laid out: each box before its items, each item before the boxes under it. */
function inOrder(boxes: Box[], items: Item[]): Omit<Draft, 'cut'> {
  const boxAt = new Map<number, number>();
  const itemAt = new Map<number, number>();
  const walkBox = (b: number) => {
    boxAt.set(b, boxAt.size);
    boxes[b]!.items.forEach(walkItem);
  };
  const walkItem = (i: number) => {
    itemAt.set(i, itemAt.size);
    for (const t of items[i]!.to) if (boxes[t]!.parent === i) walkBox(t);
  };
  if (items[0]?.from === -1) walkItem(0);
  else walkBox(0);
  const ordered = {
    boxes: [...boxAt.keys()].map((b) => boxes[b]!),
    items: [...itemAt.keys()].map((i) => items[i]!),
  };
  for (const box of ordered.boxes) {
    box.items = box.items.map((i) => itemAt.get(i)!);
    if (box.parent >= 0) box.parent = itemAt.get(box.parent)!;
  }
  ordered.items.forEach((item, i) => {
    if (item.from >= 0) item.from = boxAt.get(item.from)!;
    const to = item.to.map((t) => boxAt.get(t)!);
    const isUnder = (t: number) => ordered.boxes[t]!.parent === i;
    item.under = to.filter(isUnder);
    item.to = [...item.under, ...to.filter((t) => !isUnder(t))];
    for (const t of item.to) ordered.boxes[t]!.parents.push(i);
  });
  return ordered;
}
