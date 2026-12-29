// How a slot's checks stand on its maps, by the session's logic or the pack's own, and the colours that say so
import { colour, type ColourName } from '../colours.ts';
import { cssVariable } from '../css.ts';
import type { DialogTexts } from '../texts/dialogs.ts';
import { isTheme, DEFAULT_THEME, LOOKS } from '../themes.ts';
import type { LogicData } from './models.ts';

/** `SEQUENCE_BREAK` (only out of the game's order) and `INSPECT` (seen, not taken) by the pack's logic alone. */
export type LocationState = 'CHECKED' | 'OPEN' | 'AVAILABLE' | 'SEQUENCE_BREAK' | 'INSPECT';

/**
 * What colours a map: the session's logic, the pack's while PopTracker reports, the pack's as last known, or nothing
 * known of the pack's.
 */
export type MapLogic = 'OURS' | 'PACK' | 'PACK_LAST_KNOWN' | 'NONE';

export interface Colouring {
  logic: MapLogic;
  missing: ReadonlySet<string>;
  available: ReadonlySet<string>;
  /** The pack's levels, live. */
  pack: { levels: LogicData['levels']; hidden: ReadonlySet<string> } | null;
}

const LEVELS = {
  REACHABLE: 'AVAILABLE',
  SEQUENCE_BREAK: 'SEQUENCE_BREAK',
  INSPECT: 'INSPECT',
  NOT_REACHABLE: 'OPEN',
} as const;

/** How `check` stands; `null`: the pack hides it. One the pack has no level for stands as its list has it. */
export function checkState(check: string, { missing, available, pack }: Colouring): LocationState | null {
  if (!missing.has(check)) return 'CHECKED';
  if (pack?.hidden.has(check)) return null;
  const level = pack?.levels.get(check);
  if (level) return LEVELS[level];
  return available.has(check) ? 'AVAILABLE' : 'OPEN';
}

export type StateCounts = Record<LocationState, number>;

/** How many of `checks` (each once) are in each state. */
export function countStates(checks: Iterable<string>, colouring: Colouring): StateCounts {
  const counts = { CHECKED: 0, OPEN: 0, AVAILABLE: 0, SEQUENCE_BREAK: 0, INSPECT: 0 };
  for (const check of new Set(checks)) {
    const state = checkState(check, colouring);
    if (state) counts[state]++;
  }
  return counts;
}

/** Whether a square of these checks shows under `filter` (`ALL`, `OPEN`, `AVAILABLE`). */
export function shownBy(counts: StateCounts, filter: string): boolean {
  if (filter === 'AVAILABLE') return counts.AVAILABLE > 0;
  const open = counts.OPEN + counts.AVAILABLE + counts.SEQUENCE_BREAK + counts.INSPECT;
  return open > 0 || (filter !== 'OPEN' && counts.CHECKED > 0);
}

/** The states a map's legend lists: those only the pack's logic has where there is one of them. */
export function legendStates(counts: StateCounts, logic: MapLogic): LocationState[] {
  if (logic === 'NONE') return ['CHECKED', 'OPEN'];
  if (logic !== 'PACK') return ['CHECKED', 'OPEN', 'AVAILABLE'];
  const between = (['OPEN', 'INSPECT', 'SEQUENCE_BREAK'] as const).filter((state) => counts[state] > 0);
  return ['CHECKED', ...between, 'AVAILABLE'];
}

/** The order of a square's parts, from its left. */
const PARTS = ['AVAILABLE', 'SEQUENCE_BREAK', 'INSPECT', 'OPEN', 'CHECKED'] as const;
/** What a part of a square is wide at least (px). */
const PART_LEAST = 2;

export const statesOf = (counts: StateCounts): LocationState[] => PARTS.filter((state) => counts[state] > 0);

/**
 * A square `width` wide in upright strips, one a state, as wide as its share of the checks, though none too narrow to
 * see (evenly where there is no room for that).
 */
export function squareParts(counts: StateCounts, width: number): { state: LocationState; from: number; to: number }[] {
  const states = statesOf(counts);
  if (width <= 0) return [];
  const narrow = new Set<LocationState>();
  const share = (state: LocationState) => {
    if (narrow.has(state)) return PART_LEAST;
    const rest = states.filter((one) => !narrow.has(one)).reduce((sum, one) => sum + counts[one], 0);
    return ((width - PART_LEAST * narrow.size) * counts[state]) / rest;
  };
  const even = width <= PART_LEAST * states.length;
  while (!even) {
    const more = states.filter((state) => share(state) < PART_LEAST);
    if (more.length === 0) break;
    for (const state of more) narrow.add(state);
  }
  let at = 0;
  return states.map((state, i) => {
    const from = at;
    at = i === states.length - 1 ? width : at + (even ? width / states.length : share(state));
    return { state, from, to: at };
  });
}

/**
 * A colour of the maps: `colour` as CSS (the palette's, or a fixed one: then `variable` is `null`), drawn at `alpha`;
 * `css` both together.
 */
export interface Paint {
  variable: string | null;
  colour: string;
  alpha: number;
  css: string;
}

function paint(of: ColourName | `#${string}`, alpha = 1): Paint {
  const fixed = of.startsWith('#');
  const own = fixed ? of : colour(of as ColourName);
  const css = alpha >= 1 ? own : `color-mix(in srgb, ${own} ${Math.round(alpha * 1000) / 10}%, transparent)`;
  return { variable: fixed ? null : cssVariable(of), colour: own, alpha, css };
}

const DARK = paint('#000000', 0xe6 / 255);
const LIGHT = paint('#ffffff', 0xf2 / 255);

/** A square's outlines, the same on every image: a dark one around, a light one inside. */
export const squareDark = (): Paint => DARK;
export const squareLight = (): Paint => LIGHT;

/** An open check of which nobody says whether it can be reached. */
const NEUTRAL = '#7d8796';

/**
 * The colour of a check to look at in `theme` and `mode`: the blue of its useful items, or of its progression where
 * those are green.
 */
export function mapInspectColour(theme: string, mode: string): ColourName {
  const { useful } = LOOKS[isTheme(theme) ? theme : DEFAULT_THEME][mode === 'dark' ? 'dark' : 'light'];
  return useful.slice(3, 5) > useful.slice(5, 7) ? 'progression' : 'useful';
}

/** A state's colour on the pack's maps; as the pack last knew it, it is fainter. */
export function statePaint(state: LocationState, logic: MapLogic, inspect: ColourName): Paint {
  if (state === 'CHECKED') return paint('muted');
  if (state === 'OPEN' && logic === 'NONE') return paint(NEUTRAL);
  const own = { AVAILABLE: 'ok', OPEN: 'trap', SEQUENCE_BREAK: 'key', INSPECT: inspect } as const;
  return paint(own[state], logic === 'PACK_LAST_KNOWN' ? 0.45 : 1);
}

/** The same in a square, where what is checked is fainter. */
export function squarePaint(state: LocationState, logic: MapLogic, inspect: ColourName): Paint {
  return state === 'CHECKED' ? paint('muted', 0.55) : statePaint(state, logic, inspect);
}

/** A state's name in the legend: by the pack's logic, open is not reachable. */
export function stateName(d: DialogTexts, state: LocationState, logic: MapLogic): string {
  const open = logic === 'PACK' || logic === 'PACK_LAST_KNOWN' ? d.mapBlocked : d.mapOpen;
  return {
    CHECKED: d.mapChecked,
    OPEN: open,
    AVAILABLE: d.mapAvailable,
    SEQUENCE_BREAK: d.mapSequenceBreak,
    INSPECT: d.mapInspect,
  }[state];
}

/** A state of the generated map: its colour. */
export function worldPaint(state: 'CHECKED' | 'OPEN' | 'AVAILABLE'): Paint {
  if (state === 'OPEN') return paint('text', 0.45);
  return paint(state === 'CHECKED' ? 'muted' : 'ok');
}

export const blockedPaint = (): Paint => paint('muted');

/** One of a legend's lines: a state, how many checks are in it, its colour (or a lock). */
export interface LegendItem {
  name: string;
  count: number;
  countText: string;
  paint: Paint;
  lock: boolean;
}
