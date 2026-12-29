// Made-up answers of the Blocked check, for its tests
import { type BlockedAnswer, decodeBlockedReply } from './blocked.ts';

export type Json = Record<string, unknown>;

const SLOTS = ['Alice', 'Bob', 'Carol', 'Dave', 'Erin', 'Fay', 'Gus'];
export const slotOf = (slotName: string) => ({
  slot: SLOTS.indexOf(slotName) + 1,
  slotName,
  game: `Game of ${slotName}`,
});

/** A check, as `"Alice: Door"`. */
export function check(name: string, state: string, rest: Json = {}): Json {
  const [slot, location = null] = name.split(': ');
  return { ...slotOf(slot!), location, state, ...rest };
}
export const reach = (name: string, ref: number | null = null) => check(name, 'REACHABLE', { ref });

/** An item at these checks. */
export const need = (item: string, at: Json[], rest: Json = {}): Json => {
  return { item, flags: 1, playerName: 'Alice', copies: at.length, at, ...rest };
};
export const any = (name: string, needs: Json[], rest: Json = {}) =>
  check(name, 'BLOCKED', { by: 'ANY', needs, ...rest });
export const allOf = (name: string, needs: Json[], rest: Json = {}) =>
  check(name, 'BLOCKED', { by: 'ALL', needs, ...rest });

/** Where the chain comes to a check again. */
export const again = ({ slot, slotName, game, location, state, ref }: Json): Json => {
  return { slot, slotName, game, location, state, ref, again: true };
};

export const answer = (step: Json): BlockedAnswer => decodeBlockedReply(JSON.stringify(step), false)!.answer!;
/** Alice's `need` asked about, `placed` in the seed. */
export const itemAnswer = (need: Json, placed = 4): BlockedAnswer =>
  decodeBlockedReply(JSON.stringify({ ...slotOf('Alice'), need, placed }), true)!.answer!;

/** Alice's door behind Bob's well behind Carol's tree. */
export const CHAIN = any('Alice: Door', [
  need('Glass Key', [any('Bob: Well', [need('Ladder', [reach('Carol: Tree')], { playerName: 'Bob' })])]),
]);

/** Any one of three items, with several copies, not all named; one more item not named. */
export const VAULT = any(
  'Alice: Vault',
  [
    need('Bronze Key', [
      reach('Bob: Shed'),
      any('Carol: Cellar', [need('Lantern', [reach('Dave: Market')], { playerName: 'Carol' })]),
    ]),
    need('Silver Key', [
      allOf('Erin: Tower', [
        need('Boots', [reach('Erin: Cliff')], { playerName: 'Erin' }),
        need('Feather', [reach('Bob: Nest')], { playerName: 'Bob' }),
      ]),
    ]),
    need('Iron Key', [reach('Bob: Mill'), check('Fay: Cave', 'UNKNOWN', { note: 'NO_LOGIC' }), reach('Bob: Barn')], {
      copies: 4,
    }),
  ],
  { more: 1 },
);

/** Three copies of an item: behind one more, reachable now, not known how. */
export const KEY = need('Glass Key', [
  any('Bob: Pier', [need('Hook', [reach('Carol: Dock')], { playerName: 'Bob' })]),
  reach('Dave: Crypt'),
  check('Erin: Lighthouse', 'BLOCKED', { by: 'UNCLEAR' }),
]);

/** Two ways to Carol's crank: in full under the farther, once more under the nearer. */
const CRANK = any('Carol: Crank', [need('Oil', [reach('Dave: Well', 1)], { playerName: 'Carol' })], { ref: 2 });
export const SHARED = any(
  'Alice: Door',
  [
    need('Sword', [any('Bob: Tower', [need('Rope', [CRANK], { playerName: 'Bob' })], { ref: 3 })]),
    need('Lamp', [again(CRANK)]),
  ],
  { ref: 4 },
);

/** `levels` checks, each opened by either of two items that both lie at the next: a tree of them would double. */
export function wide(levels: number): Json {
  let next = reach(`Bob: Check ${levels}`, levels + 1);
  for (let k = levels - 1; k >= 0; k--) {
    next = any(`Bob: Check ${k}`, [need(`Left ${k}`, [next]), need(`Right ${k}`, [again(next)])], { ref: k + 1 });
  }
  return next;
}

/** One chest behind three keys in three columns: its lines run past what stands between. */
const CHEST = reach('Erin: Chest', 1);
const TOWER = any('Carol: Tower', [need('Bow', [again(CHEST), reach('Dave: Field', 2)])], { ref: 3 });
const HALL = any('Bob: Hall', [need('Iron Key', [TOWER, again(CHEST)])], { ref: 4 });
export const MERGE = any('Alice: Door', [need('Copper Key', [HALL, CHEST])], { ref: 5 });

/** Checks in layers, by chance: each item at one of the next layer and often at others up to three further. */
export function large(sizes: number[], seed: number): Json {
  let at = seed;
  const below = (end: number) => {
    at = Math.imul(at ^ (at >>> 15), at | 1) + 0x6d2b79f5;
    return ((at ^ (at >>> 14)) >>> 0) % end;
  };
  const starts = sizes.map((_, i) => sizes.slice(0, i).reduce((sum, size) => sum + size, 0));
  const layerOf = sizes.flatMap((size, layer) => Array.from({ length: size }, () => layer));
  const last = sizes.length - 1;
  const inLayer = (layer: number) => starts[layer]! + below(sizes[layer]!);
  const items = layerOf.map((layer) => Array.from({ length: layer === last ? 0 : 1 + below(3) }, (): number[] => []));
  layerOf.forEach((layer, n) => {
    if (layer === 0) return;
    const from = items[inLayer(layer - 1)]!;
    from[below(from.length)]!.push(n);
  });
  layerOf.forEach((layer, n) => {
    for (const places of items[n]!) {
      for (let more = below(3); more > 0 || places.length === 0; more--) {
        const place = inLayer(Math.min(layer + 1 + below(3), last));
        if (!places.includes(place)) places.push(place);
      }
    }
  });
  const seen = new Set<number>();
  const place = (n: number): Json => {
    const name = `${SLOTS[n % SLOTS.length]}: Check ${n}`;
    const own = items[n]!;
    if (seen.has(n)) return again(check(name, own.length === 0 ? 'REACHABLE' : 'BLOCKED', { ref: n }));
    seen.add(n);
    if (own.length === 0) return reach(name, n);
    const needs = own.map((places, i) => need(`Item ${n}-${i}`, places.map(place)));
    return (below(3) === 0 ? allOf : any)(name, needs, { ref: n });
  };
  return place(0);
}
