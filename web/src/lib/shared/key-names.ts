// The keys of the World Locks slot, by their names ("Key to Alice", "Boat 2 to Bob", "Keys to Alice and Bob")

/** The words for a key: the usual one, and a game's own. */
const WORD = '(?:Boat|Boats|Key|Keys)(?: \\d+)?';
const KEY = new RegExp(`^${WORD}(?:(?:, | and )${WORD})* (?:to|for) .`);

/** The item is a key (shown as one). */
export function isKey(itemName: string): boolean {
  return KEY.test(itemName);
}
