// The chain of an answer walked: each check once, however often it comes, and the way the short form follows
import type { BlockedBy } from '../codes.ts';
import type { ItemStep, Need, Step } from './models.ts';

/** The most items a way counts. */
const MOST = 2 ** 31 - 1;

/** How many items something is away from what a slot can do now; not `exact`: about that many. */
export interface Way {
  items: number;
  exact: boolean;
}

/** Where the nearest of `ways` is: the fewest items, an exact count first; -1: none leads anywhere. */
function nearestOf(ways: (Way | null)[]): number {
  let best = -1;
  ways.forEach((way, i) => {
    const before = ways[best];
    if (!way) return;
    if (!before || way.items < before.items || (way.items === before.items && way.exact && !before.exact)) best = i;
  });
  return best;
}

/** What a form follows: each with its place in the answer; and how many more there are. */
export interface FollowedNeeds {
  needs: [number, Need][];
  /** Not named by the answer; or, in the short form, the others that would do as well. */
  more: number;
  others: number;
}

export interface FollowedPlaces {
  places: [number, Step][];
  left: number;
  copies: number;
}

export interface Chain {
  /** A check that comes again as the one that has what it waits for. */
  resolve(place: Step): Step;
  /** What `step`'s items are to it; `null`: it isn't blocked, or nothing more is known of it. */
  byOf(step: Step): BlockedBy | null;
  /** What is followed of its items, and of an item's places: `all`, or only the nearest. */
  needsOf(step: Step, all: boolean): FollowedNeeds;
  placesOf(need: Need, all: boolean): FollowedPlaces;
  wayOf(place: Step): Way | null;
  nearestCopy(need: Need): Way | null;
  /** The slots that can do something now at the ends of the short form's way. */
  nextOf(from: Step | Need): string[];
}

const isNeed = (one: Step | Need): one is Need => 'at' in one;

export function chainOf(tops: Step[]): Chain {
  const steps = new Map<number, Step>();
  const index = (step: Step) => {
    if (step.ref !== null && !step.again && !steps.has(step.ref)) steps.set(step.ref, step);
    for (const { at } of step.needs) at.forEach(index);
  };
  tops.forEach(index);
  const resolve = (place: Step) => (place.again && steps.get(place.ref ?? NaN)) || place;
  const byOf = ({ state, again, by, needs }: Step) => {
    if (state !== 'BLOCKED' || again) return null;
    return by ?? (needs.length > 0 ? 'ANY' : 'UNCLEAR');
  };

  /** Each check's way by its number, once worked out; `null` while it is, so that a circle leads nowhere. */
  const ways = new Map<number, Way | null>();
  const wayOf = (place: Step): Way | null => {
    const step = resolve(place);
    if (step.ref === null) return stepWay(step);
    if (!ways.has(step.ref)) {
      ways.set(step.ref, null);
      ways.set(step.ref, stepWay(step));
    }
    return ways.get(step.ref)!;
  };
  const stepWay = (step: Step): Way | null => {
    const { state, needs, more, enough } = step;
    if (state === 'CHECKED' || state === 'REACHABLE') return { items: 0, exact: true };
    const by = byOf(step);
    if (by !== 'ANY' && by !== 'ALL') return null;
    const each = needs.map(needWay);
    if (by === 'ANY') {
      const way = each[nearestOf(each)];
      return way ? { items: way.items, exact: way.exact && more === 0 } : null;
    }
    const known = each.filter((way) => way !== null);
    if (known.length < each.length) return null;
    const items = known.reduce((sum, way) => sum + way.items, more);
    return { items: Math.min(items, MOST), exact: known.every(({ exact }) => exact) && more === 0 && enough };
  };
  /** The nearest of an item's places; one not named might be nearer. */
  const nearestCopy = ({ at, copies }: Need): Way | null => {
    const each = at.map(wayOf);
    const way = each[nearestOf(each)];
    return way ? { items: way.items, exact: way.exact && copies <= at.length } : null;
  };
  const needWay = (need: Need): Way | null => {
    const way = nearestCopy(need);
    return way && { items: Math.min(way.items + 1, MOST), exact: way.exact };
  };

  const needsOf = (step: Step, all: boolean): FollowedNeeds => {
    const { needs, more } = step;
    if (all || byOf(step) !== 'ANY' || needs.length === 0) return { needs: [...needs.entries()], more, others: 0 };
    const i = Math.max(nearestOf(needs.map(needWay)), 0);
    return { needs: [[i, needs[i]!]], more: 0, others: needs.length - 1 + more };
  };
  const placesOf = (need: Need, all: boolean): FollowedPlaces => {
    const { at } = need;
    const copies = Math.max(need.copies, at.length);
    const i = Math.max(nearestOf(at.map(wayOf)), 0);
    const places: [number, Step][] = all || at.length === 0 ? [...at.entries()] : [[i, at[i]!]];
    return { places, left: copies - places.length, copies };
  };

  const nextOf = (from: Step | Need): string[] => {
    const next = new Set<string>();
    const seen = new Set<number>();
    const walk = (one: Step | Need) => {
      if (isNeed(one)) {
        for (const [, place] of placesOf(one, false).places) walk(place);
        return;
      }
      const step = resolve(one);
      if (step.ref !== null) {
        if (seen.has(step.ref)) return;
        seen.add(step.ref);
      }
      if (step.state === 'REACHABLE') next.add(step.slotName);
      const by = byOf(step);
      if (by === 'ANY' || by === 'ALL') for (const [, need] of needsOf(step, false).needs) walk(need);
    };
    walk(from);
    return [...next];
  };
  return { resolve, byOf, needsOf, placesOf, wayOf, nearestCopy, nextOf };
}

/** What was asked about: a check or an item. */
export type Asked = { step: Step; item: null } | { step: null; item: ItemStep };

export const chainFrom = ({ step, item }: Asked): Chain => chainOf(step ? [step] : item!.need.at);
