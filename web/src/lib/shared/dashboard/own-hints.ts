// A player's own hints: how many are open, and what one can name
import { body, boolean, decode, type Decoded, integer, list, object, string } from '../json.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import { fillTemplate } from './parts.ts';

const ownHints = object({
  /** So many at a time. */
  max: integer,
  /** Not found yet: whose item, and the slot that holds it. */
  open: list(object({ slot: string, item: string, finder: string })),
  /** The slots to pick for; of a locked one its key. */
  slots: list(object({ name: string, locked: boolean })),
});
export type OwnHints = Decoded<typeof ownHints>;

const ownHintItems = object({ known: boolean, locked: boolean, items: list(string) });
export type OwnHintItems = Decoded<typeof ownHintItems>;

export const decodeOwnHints = (json: string): OwnHints | null => decode(ownHints, json);
export const decodeOwnHintItems = (json: string): OwnHintItems | null => decode(ownHintItems, json);

export const ownHintsPath = (session: string): string => `/api/sessions/${pathSegment(session)}/hints`;
export const ownHintItemsPath = (session: string, slot: string): string =>
  `${ownHintsPath(session)}/items?slot=${pathSegment(slot)}`;
/** `item`: `null` for a locked slot's key (then left out). */
export const ownHintBody = (slot: string, item: string | null): string => body({ slot, item });

/** How many are open, and each of them in a line. */
export function ownHintsView({ dashboard: d }: Texts, { max, open }: OwnHints) {
  return {
    used: d.ownHintsUsed(open.length, max),
    left: open.length < max,
    open: open.map(({ slot, item, finder }) => `${slot}: ${item} · ${fillTemplate(d.hintSomewhere, { finder })}`),
  };
}
