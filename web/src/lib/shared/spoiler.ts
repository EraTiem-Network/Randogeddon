// A session's spoiler log page (`#/<id>/spoiler`, `#/manage/<id>/spoiler`): its tabs, its views' requests, the log's
// search, the playthrough's steps with their filters
import { places } from './any-case.ts';
import { colour, type ColourName, hue } from './colours.ts';
import type { RangeOf } from './dashboard/feed.ts';
import { boolean, decode, integer, list, nullable, object, or, string } from './json.ts';
import type { Option } from './option.ts';
import { pathSegment } from './requests.ts';
import { dashboardHash, panelHash } from './routes.ts';
import type { Texts } from './texts/index.ts';

/** How much the page asks for at once, how long its searches wait (milliseconds), what they look for. */
const LIMITS = { logPage: 300, placements: 100, paths: 50, searchDelay: 500, minQuery: 2, maxQuery: 100 };
export type SpoilerLimits = typeof LIMITS;

export function spoilerLimits(): SpoilerLimits {
  return LIMITS;
}

/** One step: whose item, the item, the slot and check it lies at (none in sphere 0), checked; slots' hues as CSS. */
export interface SpoilerStep {
  item: string;
  itemSlot: string | null;
  itemHue: string | null;
  location: string | null;
  locationSlot: string | null;
  locationHue: string | null;
  checked: boolean;
  /** The slots a World Key opens, in their hues. */
  opens: { slot: string; hue: string }[];
}

function stepOf(
  [item, itemSlot]: Named,
  [location, locationSlot]: [string | null, string | null],
  checked: boolean,
  opens: string[] = [],
): SpoilerStep {
  return {
    item, itemSlot, location, locationSlot, checked,
    itemHue: itemSlot === null ? null : hue(itemSlot),
    locationHue: locationSlot === null ? null : hue(locationSlot),
    opens: opens.map((slot) => ({ slot, hue: hue(slot) })),
  };
}

type Named = [name: string, slot: string | null];

/** "Name (Slot)" in its parts; the slot is the last parenthesis, since names can have their own. */
function named(text: string): Named {
  const trimmed = text.trim();
  const open = trimmed.lastIndexOf(' (');
  if (!trimmed.endsWith(')') || open < 0) return [trimmed, null];
  return [trimmed.slice(0, open), trimmed.slice(open + 2, -1)];
}

/** "Location (Slot): Item (Slot)", or just "Item (Slot)" in sphere 0. Locations may contain "): " themselves. */
function entryStep(entry: string, checked: boolean): SpoilerStep {
  const split = entry.lastIndexOf('): ');
  if (split < 0) return stepOf(named(entry), [null, null], checked);
  return stepOf(named(entry.slice(split + 3)), named(entry.slice(0, split + 1)), checked);
}

/** A pill of a sphere's heading: its text in its colour (CSS). */
export interface SpherePill {
  text: string;
  color: string;
}

/** A sphere as the slot and the search leave it. */
export interface ShownSphere {
  number: number;
  title: string;
  /** How many of its checks are done (once one is; sphere 0 has none), and how many steps it shows. */
  pills: SpherePill[];
  steps: SpoilerStep[];
}

/** The playthrough: its slots, and the spheres a slot (`null`: any) and a search leave. */
export interface Playthrough {
  slots: string[];
  shown(t: Texts, slot: string | null, query: string): ShownSphere[];
  /** What it says where they leave nothing. */
  nothing(t: Texts, slot: string | null, query: string): string;
}

const sphere = object({ number: integer, entries: list(string), checked: or(list(boolean), []) });

function playthroughOf(spheres: { number: number; entries: string[]; checked: boolean[] }[]): Playthrough {
  // Its steps worked out once, each with what the search looks through
  const all = spheres.map(({ number, entries, checked }) => ({
    number,
    steps: entries.map((entry, i) => {
      const step = entryStep(entry, checked[i] === true);
      const said = [step.item, step.location, step.itemSlot, step.locationSlot].filter((one) => one !== null);
      return { step, text: said.join('\n').toLowerCase() };
    }),
  }));
  const slots = all.flatMap(({ steps }) => steps.flatMap(({ step }) => [step.itemSlot, step.locationSlot]));
  const key = (name: string) => name.toLowerCase();
  return {
    slots: [...new Set(slots.filter((slot) => slot !== null))].sort((a, b) =>
      key(a) < key(b) ? -1 : key(a) > key(b) ? 1 : 0,
    ),
    shown(t, slot, query) {
      const needle = query.trim().toLowerCase();
      return all.flatMap(({ number, steps }) => {
        const left = steps
          .filter(({ step }) => slot === null || step.itemSlot === slot || step.locationSlot === slot)
          .filter(({ text }) => text.includes(needle))
          .map(({ step }) => step);
        return left.length > 0 ? [shownSphere(t, number, left)] : [];
      });
    },
    nothing: (t, slot, query) =>
      query.trim() === '' ? t.spoiler.nothingFor(slot ?? '') : t.spoiler.nothingMatches(query.trim()),
  };
}

function shownSphere({ spoiler: s }: Texts, number: number, steps: SpoilerStep[]): ShownSphere {
  const checks = steps.filter(({ location }) => location !== null).length;
  const done = steps.filter(({ checked }) => checked).length;
  const pill = (text: string, color: ColourName): SpherePill => ({ text, color: colour(color) });
  const pills = [pill(s.steps(steps.length), 'muted')];
  if (checks > 0 && done > 0) pills.unshift(pill(s.checked(done, checks), done === checks ? 'ok' : 'useful'));
  return { number, title: number === 0 ? s.sphereZero : s.sphere(number), pills, steps };
}

/** A tab of the page: its code (`everything`, `playthrough`, `paths`, `text`) and its name. */
export type SpoilerTab = Option;

/** `GET /api/sessions/{id}/spoiler`: what the page has of the log at once. */
export interface Spoiler {
  seedName: string;
  /** The log's lines in all (its text's tab). */
  lines: number;
  /** The playthrough couldn't be made the shortest (a warning above it). */
  unreduced: boolean;
  /** The slots, for the lists' filters. */
  slots: string[];
  /** How many placements: none, no list. */
  placements: number;
  /** How many spheres the playthrough has. */
  spheres: number;
  /** The whole log, and what its later levels bring once they are worked out. */
  tabs(t: Texts): SpoilerTab[];
  playthrough(): Playthrough;
}

export function decodeSpoiler(json: string): Spoiler | null {
  const log = decode(
    object({
      seedName: string,
      spheres: or(list(sphere), []),
      lines: or(integer, 0),
      unreduced: or(boolean, false),
      /** The line its paths start at; `null`: it has none. */
      pathsFrom: nullable(integer),
      slots: or(list(string), []),
      placements: or(integer, 0),
    }),
    json,
  );
  if (!log) return null;
  const { seedName, spheres, lines, unreduced, pathsFrom, slots, placements } = log;
  return {
    seedName, lines, unreduced, slots, placements,
    spheres: spheres.length,
    tabs: ({ spoiler: s }) => [
      { value: 'everything', label: s.tabEverything },
      ...(spheres.length > 0 ? [{ value: 'playthrough', label: s.playthrough }] : []),
      ...(pathsFrom === null ? [] : [{ value: 'paths', label: s.paths }]),
      { value: 'text', label: s.tabText },
    ],
    playthrough: () => playthroughOf(spheres),
  };
}

/** The page's line under its title: the session, and once had the seed and how many spheres. */
export function spoilerSubtitleLine(t: Texts, id: string, spoiler: Spoiler | null | undefined): string {
  const parts = [id];
  if (spoiler) parts.push(t.frame.seed(spoiler.seedName));
  if (spoiler && spoiler.spheres > 0) parts.push(t.spoiler.spheres(spoiler.spheres));
  return parts.join(' · ');
}

/** An option: its name and what it is set to (`–` for nothing). */
export interface SpoilerOption {
  name: string;
  value: string;
}

/** A slot's options, folded under its name and game. */
export interface SpoilerSlot {
  number: number;
  name: string;
  game: string;
  hue: string;
  options: SpoilerOption[];
}

/** What a world wrote into the log besides, as it wrote it; `more`: the text tab has more of it. */
export interface SpoilerSection {
  title: string;
  text: string;
  more: boolean;
}

/** `GET …/spoiler/settings`: what the seed was made with. */
export interface SpoilerSettings {
  general: SpoilerOption[];
  slots: SpoilerSlot[];
  sections: SpoilerSection[];
  empty: boolean;
}

const options = or(list(object({ name: string, value: string })), []);
const spoilerSettings = object({
  general: options,
  slots: or(list(object({ number: integer, name: string, game: nullable(string), options })), []),
  sections: or(list(object({ title: string, lines: list(string), more: or(boolean, false) })), []),
});

export function decodeSpoilerSettings(json: string): SpoilerSettings | null {
  const settings = decode(spoilerSettings, json);
  if (!settings) return null;
  const { general, slots, sections } = settings;
  const shown = (all: SpoilerOption[]) => all.map(({ name, value }) => ({ name, value: value || '–' }));
  return {
    general: shown(general),
    slots: slots.map(({ number, name, game, options: own }) => ({
      number, name, game: game ?? '', hue: hue(name), options: shown(own),
    })),
    sections: sections.map(({ title, lines, more }) => ({ title, text: lines.join('\n'), more })),
    empty: general.length === 0 && slots.length === 0 && sections.length === 0,
  };
}

/** A range of the log's lines. */
export function decodeSpoilerLines(json: string): RangeOf<string> | null {
  const range = decode(object({ total: integer, from: integer, lines: list(string) }), json);
  return range && { total: range.total, from: range.from, rows: range.lines };
}

/** The log's search: the lines found (their numbers from 0), `more` beyond them. */
export interface SpoilerFindings {
  lines: number[];
  more: boolean;
}

export function decodeSpoilerFindings(json: string): SpoilerFindings | null {
  return decode(object({ lines: list(integer), more: or(boolean, false) }), json);
}

const placement = object({
  location: string,
  finder: string,
  item: string,
  receiver: string,
  checked: or(boolean, false),
  opens: or(list(string), []),
});

/** A range of the placements: each one as a step. */
export function decodeSpoilerPlacements(json: string): RangeOf<SpoilerStep> | null {
  const range = decode(object({ total: integer, from: integer, placements: list(placement) }), json);
  return range && {
    total: range.total,
    from: range.from,
    rows: range.placements.map(({ location, finder, item, receiver, checked, opens }) =>
      stepOf([item, receiver], [location, finder], checked, opens),
    ),
  };
}

/** The way to a check: its slot (in its hue), the check, the regions from the start to it. */
export interface SpoilerPath {
  location: string;
  slot: string;
  regions: string[];
  hue: string;
}

export function decodeSpoilerPaths(json: string): RangeOf<SpoilerPath> | null {
  const path = object({ location: string, slot: string, regions: list(string) });
  const range = decode(object({ total: integer, from: integer, paths: list(path) }), json);
  return range && {
    total: range.total,
    from: range.from,
    rows: range.paths.map((one) => ({ ...one, hue: hue(one.slot) })),
  };
}

/** The page's requests under session `id`: the log's outline, its settings, `count` of its lines from `from`. */
export function spoilerPath(id: string): string {
  return `/api/sessions/${pathSegment(id)}/spoiler`;
}

export function spoilerSettingsPath(id: string): string {
  return `${spoilerPath(id)}/settings`;
}

export function spoilerLinesPath(id: string, from: number, count: number): string {
  return `${spoilerPath(id)}/log?from=${from}&count=${count}`;
}

export function spoilerSearchPath(id: string, query: string): string {
  return `${spoilerPath(id)}/search?q=${pathSegment(query.trim().slice(0, LIMITS.maxQuery))}`;
}

/** A list's range (`placements` or `paths`), narrowed to `slot` (`null`: every one) and `query`. */
export function spoilerListPath(
  id: string,
  which: string,
  from: number,
  count: number,
  slot: string | null,
  query: string,
): string {
  const q = query.trim();
  let path = `${spoilerPath(id)}/${which}?from=${from}&count=${count}`;
  if (slot !== null) path += `&slot=${pathSegment(slot)}`;
  return q === '' ? path : `${path}&q=${pathSegment(q)}`;
}

/** Session `id`'s spoiler log, from its dashboard or from the panel (back goes there). */
export function spoilerHash(id: string): string {
  return `${dashboardHash(id)}/spoiler`;
}

export function panelSpoilerHash(id: string): string {
  return `${panelHash(id)}/spoiler`;
}

/** Where the page's back goes: the panel (`fromAdmin`) or the session's dashboard. */
export function spoilerBack(id: string, fromAdmin: boolean): string {
  return fromAdmin ? panelHash(id) : dashboardHash(id);
}

/**
 * The log is asked for: the session is finished (`running` `false`; `null`: not known yet), or its warning was
 * answered (`confirmed`).
 */
export function spoilerOpen(running: boolean | null | undefined, confirmed: boolean): boolean {
  return running === false || confirmed;
}

/** Where `query` is in `text`, any case; nothing below two characters. */
export function spoilerFindings(text: string, query: string): number[] {
  return query.length < LIMITS.minQuery ? [] : places(text, query);
}

/** The search's count beside its field, in the failure's colour where `failed`. */
export interface SearchCount {
  text: string;
  failed: boolean;
}

/** `null`: the query is too short to search. */
export function spoilerSearchCount(
  t: Texts,
  query: string,
  findings: SpoilerFindings | null | undefined,
  current: number,
  searching: boolean,
  problem: string | null | undefined,
): SearchCount | null {
  if (query.trim().length < LIMITS.minQuery) return null;
  if (problem != null) return { text: problem, failed: true };
  if (!findings) return { text: searching ? '…' : '', failed: false };
  const { lines, more } = findings;
  if (lines.length === 0) return { text: t.spoiler.none, failed: true };
  return { text: `${current + 1} / ${lines.length}${more ? '+' : ''}`, failed: false };
}

/** The finding shown first: the first one from the line shown on, so a search doesn't jump back to the top. */
export function firstFindingFrom(lines: number[], firstShown: number): number {
  return Math.max(0, lines.findIndex((line) => line >= firstShown));
}

/** The finding `by` away from `current` of `count`, round at the ends. */
export function stepFinding(current: number, by: number, count: number): number {
  return count <= 0 ? 0 : (((current + by) % count) + count) % count;
}

/** A slot filter's choices: every slot (empty), then each one. */
export function spoilerSlotFilters(t: Texts, slots: string[]): Option[] {
  return [{ value: '', label: t.spoiler.everySlot }, ...slots.map((slot) => ({ value: slot, label: slot }))];
}
