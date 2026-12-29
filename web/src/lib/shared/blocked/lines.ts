// The Blocked check's chain as text: a line a step, each a level deeper, and the sentence under it
import type { BlockedState } from '../codes.ts';
import { colour, type ColourName } from '../colours.ts';
import { itemColour } from '../items.ts';
import type { Texts } from '../texts/index.ts';
import { type Asked, chainFrom, type FollowedPlaces } from './chain.ts';
import type { ItemStep, Need, Step } from './models.ts';

/** The most lines, and of a chain resolved fully. */
const LINES = 300;
const LINES_FULL = 2000;
/** How far a level is moved in (px). */
const INDENT = 18;

/** A piece of a line: words, a slot (its game's icon and its name), an icon alone, an arrow, a check mark. */
export interface BlockedPart {
  kind: 'text' | 'slot' | 'icon' | 'arrow' | 'mark';
  text: string;
  color: string;
  weight: number;
  game: string | null;
}

export interface BlockedLine {
  depth: number;
  /** An elbow stands before it. */
  elbow: boolean;
  indent: number;
  parts: BlockedPart[];
}

const STATE_COLOURS = { REACHABLE: 'ok', BLOCKED: 'trap', CHECKED: 'muted', UNKNOWN: 'muted' } as const;

export const stateColour = (state: BlockedState): ColourName => STATE_COLOURS[state];

const part = (kind: BlockedPart['kind'], text: string, name: ColourName, weight = 400, game: string | null = null) => ({
  ...{ kind, text, color: colour(name), weight, game },
});
const words = (text: string, name: ColourName = 'muted') => part('text', text, name);
const slotPart = ({ slotName, game }: { slotName: string; game: string }) => part('slot', slotName, 'text', 600, game);

export function linesOf(asked: Asked, { sessionAdmin: t }: Texts, all: boolean, fully: boolean): BlockedLine[] {
  const chain = chainFrom(asked);
  const most = fully ? LINES_FULL : LINES;
  const lines: BlockedLine[] = [];
  let cut = false;
  /** The checks written out with what they wait for. */
  const written = new Set<number>();
  const add = (depth: number, ...parts: BlockedPart[]) => {
    if (lines.length >= most) cut = true;
    else lines.push({ depth, elbow: depth > 0, indent: INDENT * Math.max(depth - 1, 0), parts });
  };
  const where = (place: Step) => [
    words(t.blockedLiesIn),
    slotPart(place),
    ...(place.location === null ? [] : [words(`· ${place.location}`)]),
  ];

  /** What `place` waits for, or how its branch ends; `further`: it isn't the check asked about. */
  const below = (place: Step, depth: number, further: boolean) => {
    if (lines.length >= most) {
      cut = true;
      return;
    }
    const step = chain.resolve(place);
    if (step.state === 'CHECKED') return add(depth, words(t.blockedState('CHECKED')));
    if (step.state === 'REACHABLE') {
      const { slotName, game } = step;
      return add(depth, part('icon', '', 'ok', 400, game), words(t.blockedReachable(slotName), 'ok'), part('mark', '', 'ok'));
    }
    if (step.state === 'UNKNOWN') {
      return add(depth, words(step.note ? t.blockedNotFollowed(step.note) : t.blockedState('UNKNOWN')));
    }
    const by = chain.byOf(step);
    if (!by) return;
    const heading = (enough: boolean) =>
      add(depth, words(t.blockedHeading(by, enough, further), by === 'NEVER' ? 'trap' : 'muted'));
    if (by === 'UNCLEAR' || by === 'NEVER') return heading(true);
    if (step.ref !== null) {
      if (written.has(step.ref)) return add(depth, words(t.blockedAgain));
      written.add(step.ref);
    }
    const enough = by === 'ANY' || step.enough;
    const { needs, more, others } = chain.needsOf(step, all);
    if (needs.length === 1 && more === 0 && enough) {
      waitsFor(needs[0]![1], depth, further, false);
      if (others > 0) add(depth, words(t.blockedOtherItems(others)));
      return;
    }
    heading(enough);
    for (const [, need] of needs) waitsFor(need, depth + 1, further, true);
    if (more > 0) add(depth + 1, words(t.blockedMore(more)));
  };

  /** An item, `listed` under a heading: with its one place on its own line, else its places below it. */
  const waitsFor = (need: Need, depth: number, further: boolean, listed: boolean) => {
    const followed = chain.placesOf(need, all);
    const [first] = followed.places;
    const item = [
      ...(listed ? [] : [words(t.blockedNeeds(further))]),
      part('text', need.item, itemColour(need.flags), 600),
    ];
    if (!first || (all && followed.copies > 1)) {
      add(depth, ...item, words(t.blockedCopies(followed.copies)));
      return placesOf(followed, depth + 1);
    }
    add(depth, ...item, part('arrow', '', 'muted'), ...where(first[1]));
    below(first[1], depth + 1, true);
    if (followed.left > 0) add(depth + 1, words(t.blockedMorePlaces(followed.left)));
  };
  const placesOf = ({ places, left }: FollowedPlaces, depth: number) => {
    for (const [, place] of places) {
      add(depth, ...where(place));
      below(place, depth + 1, true);
    }
    if (left > 0) add(depth, words(!all && places.length > 0 ? t.blockedMorePlaces(left) : t.blockedMore(left)));
  };

  const head = (name: string, of: { slotName: string; game: string }, last: BlockedPart, named: ColourName = 'text') =>
    add(0, part('text', name, named, 700), words('·'), slotPart(of), words('·'), last);
  const { step, item } = asked;
  if (step) {
    head(step.location ?? '', step, words(t.blockedState(step.state), stateColour(step.state)));
    if (step.state === 'BLOCKED' || step.state === 'UNKNOWN') below(step, 1, false);
  } else {
    const followed = chain.placesOf(item.need, all);
    const { copies } = followed;
    let stands = words(t.blockedItemAllFound, 'ok');
    if (copies > 0) stands = words(t.blockedItemCopies(copies), 'text');
    else if (item.placed === 0) stands = words(t.blockedItemNotInSeed);
    head(item.need.item, item, stands, itemColour(item.need.flags));
    placesOf(followed, 1);
  }
  if (cut) lines.push({ depth: 0, elbow: false, indent: 0, parts: [words(t.blockedCut)] });
  return lines;
}

/** The sentence under the chain: how far away it is, and who can do something now. */
export function summaryOf(asked: Asked, { sessionAdmin: t }: Texts): string {
  const chain = chainFrom(asked);
  const next = (from: Step | Need) => {
    const slots = chain.nextOf(from);
    if (slots.length === 0) return t.blockedNothingNow;
    const last = slots.at(-1)!;
    const names = slots.length === 1 ? last : `${slots.slice(0, -1).join(', ')} ${t.blockedAnd} ${last}`;
    return t.blockedNext(names, slots.length > 1);
  };
  const { step, item } = asked;
  if (!step) return itemSummary(item, chain, t, next(item.need));
  const check = step.location ?? step.slotName;
  if (step.state === 'CHECKED') return t.blockedCheckedAlready(check);
  if (step.state === 'REACHABLE') return t.blockedReachableNow(check, step.slotName);
  const way = chain.wayOf(step);
  return `${way ? t.blockedAway(check, way.items, way.exact) : t.blockedNoWay(check)} ${next(step)}`;
}

function itemSummary(
  { need, placed, slotName }: ItemStep,
  chain: ReturnType<typeof chainFrom>,
  t: Texts['sessionAdmin'],
  next: string,
): string {
  if (Math.max(need.copies, need.at.length) === 0) {
    return placed === 0 ? t.blockedItemNotPlaced(need.item, slotName) : t.blockedItemFoundAll(need.item, slotName);
  }
  const way = chain.nearestCopy(need);
  return `${way ? t.blockedItemAway(need.item, way.items, way.exact) : t.blockedNoWay(need.item)} ${next}`;
}
