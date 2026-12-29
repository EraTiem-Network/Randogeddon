// The Blocked check's answers: the chain from a check (or an item) to what would open it, as the server sends it
import { BLOCKED_NOTES, BLOCKED_STATES, BLOCKED_WAYS, type BlockedBy, type BlockedNote, type BlockedState } from '../codes.ts';
import { boolean, type Decoded, type Decoder, integer, list, nullable, object, oneOf, or, string } from '../json.ts';

/** A check of the chain. */
export interface Step {
  slot: number;
  slotName: string;
  game: string;
  /** Its name, where the names were asked for. */
  location: string | null;
  state: BlockedState;
  /** What the items it waits for are to it, and those items; `more` aren't named. */
  by: BlockedBy | null;
  needs: Need[];
  more: number;
  /** With `ALL`: they open it together; else more is needed besides. */
  enough: boolean;
  /** Why it wasn't followed. */
  note: BlockedNote | null;
  /** Its number in the answer; `again`: only that it comes again, the one with the same number has the rest. */
  ref: number | null;
  again: boolean;
}

/** An item a check waits for: whose it is, and the checks that hold its copies (of `copies` still to come). */
export interface Need {
  item: string;
  flags: number;
  playerName: string;
  at: Step[];
  copies: number;
}

const need: Decoder<Need> = object({
  item: string,
  flags: or(integer, 0),
  playerName: string,
  at: or(list((value) => step(value)), []),
  copies: or(integer, 0),
});

export const step: Decoder<Step> = object({
  slot: integer,
  slotName: string,
  game: string,
  location: nullable(string),
  state: oneOf(BLOCKED_STATES),
  by: nullable(oneOf(BLOCKED_WAYS)),
  needs: or(list(need), []),
  more: or(integer, 0),
  enough: or(boolean, true),
  note: nullable(oneOf(BLOCKED_NOTES)),
  ref: nullable(integer),
  again: or(boolean, false),
});

/** An item asked about: its copies still to come, and how many the seed has for the slot in all. */
export const itemStep = object({ slot: integer, slotName: string, game: string, need, placed: or(integer, 0) });
export type ItemStep = Decoded<typeof itemStep>;

/** A lookup still worked out: for how long (s), of at most how long. */
export const working = object({ seconds: integer, most: integer });

export const itemNames = object({ items: list(string) });
