// An item's kind by Archipelago's flags, and its colour
import type { ColourName } from './colours.ts';

const PROGRESSION = 0b001;
const USEFUL = 0b010;
const TRAP = 0b100;

export const isProgression = (flags: number) => (flags & PROGRESSION) !== 0;

/** An item's colour: progression wins over trap and useful, as in Archipelago's own clients. */
export function itemColour(flags: number): ColourName {
  if (isProgression(flags)) return 'progression';
  if (flags & TRAP) return 'trap';
  return flags & USEFUL ? 'useful' : 'muted';
}
