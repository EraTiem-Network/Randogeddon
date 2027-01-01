// The dashboard's hints: which are shown under the filters, and how each is written
import { colour, type ColourName } from '../colours.ts';
import { itemColour } from '../items.ts';
import { isKey } from '../key-names.ts';
import type { Option } from '../option.ts';
import type { DashboardTexts } from '../texts/dashboard.ts';
import type { Texts } from '../texts/index.ts';
import type { HintData, SummaryData } from './models.ts';
import { fillTemplate, type Part, part, type Pill, pill, templateParts } from './parts.ts';
import type { Summary } from './summary.ts';

/** A hint system is in play. */
export function hintsEnabled({ hintSettings }: SummaryData): boolean {
  return hintSettings.pointHints || hintSettings.autoHints || hintSettings.picks > 0;
}

/** Hints show when a hint system is in play, or when the host handed some out anyway. */
export function showHints(summary: SummaryData): boolean {
  return hintsEnabled(summary) || summary.hints.length > 0;
}

interface HintState {
  value: string;
  label: (d: DashboardTexts) => string;
  matches: (hint: HintData) => boolean;
}
const open = (status: number) => (hint: HintData) => !hint.found && hint.status === status;

/** The states to filter by: Archipelago's, and "not found" for all open ones (the first). */
const STATES: HintState[] = [
  { value: 'OPEN', label: (d) => d.hintNotFound, matches: (hint) => !hint.found },
  { value: 'ALL', label: (d) => d.hintAllStates, matches: () => true },
  { value: 'FOUND', label: (d) => d.hintFound, matches: (hint) => hint.found },
  { value: 'PRIORITY', label: (d) => d.hintPriority, matches: open(30) },
  { value: 'AVOID', label: (d) => d.hintAvoid, matches: open(20) },
  { value: 'NO_PRIORITY', label: (d) => d.hintNoPriority, matches: open(10) },
  { value: 'UNSPECIFIED', label: (d) => d.hintUnmarked, matches: open(0) },
];

export function hintStates(t: Texts): Option[] {
  return STATES.map(({ value, label }) => ({ value, label: label(t.dashboard) }));
}

/** The slots the hints' slot filter offers: `person`'s (`null`: everyone's), by name. */
export function hintWorlds({ data }: Summary, person: string | null): string[] {
  const slots = data.people.find(({ name }) => name === person)?.slots ?? [];
  return data.players.filter(({ slot }) => person === null || slots.includes(slot)).map(({ name }) => name);
}

function statusPill({ found, status }: HintData, d: DashboardTexts): Pill {
  if (found || status === 40) return pill(d.pillFound, 'ok');
  if (status === 30) return pill(d.pillPriority, 'brandStart');
  if (status === 20) return pill(d.pillAvoid, 'trap');
  return status === 10 ? pill(d.pillNoPriority, 'muted') : pill(d.pillOpen, 'warn');
}

/** A key (with the key's icon) in the key's colour, else the item in its kind's. */
const hintColour = (hint: HintData): ColourName => (isKey(hint.itemName) ? 'key' : itemColour(hint.itemFlags));

/** A hint as the dashboard lists it. */
export interface HintRow {
  receiver: string;
  item: string;
  key: boolean;
  itemColor: string;
  /** Only the slot is named, no location: `somewhere` stands in its place. */
  slotOnly: boolean;
  location: string;
  somewhere: string;
  /** The location's entrance (shown below it); empty: none. */
  entrance: string;
  finder: string;
  status: Pill;
  /** In one line (a narrow page): whose item, then where it is. */
  line: Part[];
  where: string;
}

function hintRow(hint: HintData, t: Texts): HintRow {
  const { receiverName: receiver, finderName: finder, itemName: item, locationName: location, slotOnly } = hint;
  const d = t.dashboard;
  const somewhere = fillTemplate(d.hintSomewhere, { finder });
  return {
    receiver, item, location, somewhere, finder, slotOnly,
    key: isKey(item),
    itemColor: colour(hintColour(hint)),
    entrance: slotOnly ? '' : hint.entrance,
    status: statusPill(hint, d),
    line: templateParts(d.hintItem, {
      receiver: part(receiver, { weight: 600 }),
      item: part(item, { weight: 600, color: itemColour(hint.itemFlags) }),
    }),
    where: slotOnly ? somewhere : fillTemplate(d.hintWhere, { location, finder }),
  };
}

/**
 * The hints under the filters: of `person`'s slots or of the slot `world` (`null`: all) in `state`. A hint concerns a
 * slot if the item is for it or in it.
 */
export function hintRows(
  summary: Summary,
  t: Texts,
  person: string | null,
  world: string | null,
  state: string,
): HintRow[] {
  const { matches } = STATES.find(({ value }) => value === state) ?? STATES[0]!;
  const worlds = new Set(world === null ? hintWorlds(summary, person) : [world]);
  const everyone = person === null && world === null;
  return summary.data.hints
    .filter((hint) => everyone || worlds.has(hint.receiverName) || worlds.has(hint.finderName))
    .filter(matches)
    .map((hint) => hintRow(hint, t));
}

/** An open hint in a person's panel. */
export interface OpenHint {
  item: string;
  key: boolean;
  itemColor: string;
  status: Pill;
  where: string;
}

/** The open hints for the slots `names`. */
export function openHints(summary: SummaryData, names: string[], t: Texts): OpenHint[] {
  return summary.hints
    .filter((hint) => !hint.found && names.includes(hint.receiverName))
    .map((hint) => {
      const { receiverName: receiver, finderName: finder, locationName: location } = hint;
      return {
        item: hint.itemName,
        key: isKey(hint.itemName),
        itemColor: colour(hintColour(hint)),
        status: statusPill(hint, t.dashboard),
        where: hint.slotOnly
          ? fillTemplate(t.dashboard.hintSomewhereFor, { finder, receiver })
          : fillTemplate(t.dialogs.hintWhereFor, { location, finder, receiver }),
      };
    });
}
