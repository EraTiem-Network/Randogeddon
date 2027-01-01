// The game's own maps from its tracker pack, coloured by the session's logic or by the pack's
import type { PackLogicStatus } from '../codes.ts';
import type { ColourName } from '../colours.ts';
import type { PlayerDetail } from '../dashboard/player.ts';
import { decode } from '../json.ts';
import { fromOrigin } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import { squareBorder, squareEdge } from './frame.ts';
import { type PackItems, packItems } from './items.ts';
import { type MapData, pack, type PackData, type PlaceData } from './models.ts';
import {
  checkState,
  type Colouring,
  countStates,
  legendStates,
  type LegendItem,
  type LocationState,
  type Paint,
  shownBy,
  squarePaint,
  squareParts,
  stateName,
  statePaint,
  statesOf,
} from './states.ts';
import { type PackLogic, viewLine } from './views.ts';

/** How many checks a place's note lists at the most. */
const NOTE_CHECKS = 12;

/** The slot's maps and items from the tracker pack of its game. */
export interface PackMap {
  pack: string;
  hasMaps: boolean;
  /** `null`: it has none to show. */
  items: PackItems | null;
  data: PackData;
}

export function decodePackMap(json: string): PackMap | null {
  const data = decode(pack, json);
  return data && { pack: data.pack, hasMaps: data.maps.length > 0, items: packItems(data.items), data };
}

/** A check in a note or a list: the word after it (`null`: none) and, once checked, what it held if that is known. */
export interface CheckLine {
  check: string;
  state: LocationState;
  paint: Paint;
  word: string | null;
  found: string | null;
  checked: boolean;
}

export interface PlaceNote {
  area: string;
  name: string;
  checks: CheckLine[];
  /** How many more it has. */
  more: string | null;
}

/** A place: its square's centre and own edge in the image's pixels (0: the map's), its checks' states. */
export interface Place {
  name: string;
  x: number;
  y: number;
  size: number;
  states: LocationState[];
  shownBy(filter: string): boolean;
}

/** A strip of a square, from its left. */
export interface SquarePart {
  state: LocationState;
  from: number;
  to: number;
  paint: Paint;
}

export interface PackMapView {
  name: string;
  image: string | null;
  width: number | null;
  height: number | null;
  places: Place[];
  legend: LegendItem[];
  /** The edge of a place's square on screen, and how far the squares' borders reach out. */
  edge(place: number, scale: number): number;
  border(scale: number): number;
  /** The place at a point (px from the image's corner), the one on top; `null`: none. */
  placeAt(x: number, y: number, scale: number, filter: string): number | null;
  /** The places that show under `filter`. */
  listed(filter: string): number[];
  parts(place: number, width: number): SquarePart[];
  /** A place's note (`short`), or its row in a list. */
  note(place: number, short: boolean): PlaceNote;
}

/** The maps as one view colours them. */
export interface PackView {
  logic: Colouring['logic'];
  /** The line under the frame. */
  line: string;
  /** The map shown first: the first with a check available now. */
  first: number;
  names: string[];
  /** With how many checks are available on each. */
  labels: string[];
  map(index: number): PackMapView;
  /** The checks on none of the maps, and the line that folds them. */
  unplaced: CheckLine[];
  unplacedLine: string;
}

/** A place without a name is called by the last part of its area. */
function titleOf({ name, area }: PlaceData): { area: string; name: string } {
  if (name !== '' || area === '') return { area, name };
  const cut = area.lastIndexOf('/');
  return { area: area.slice(0, Math.max(cut, 0)), name: area.slice(cut + 1) };
}

function colouringOf({ data }: PlayerDetail, view: string, logic: PackLogic | null): Colouring {
  const missing = new Set(data.missing);
  // A pack that doesn't follow Archipelago has no logic to show: the session's
  if (view !== 'PACK_LOGIC' || logic?.status === 'NO_AUTOTRACKING') {
    return { logic: 'OURS', missing, available: new Set(data.availableLocations), pack: null };
  }
  const available = new Set(data.packAvailableLocations);
  if (logic?.running) {
    const { levels, hidden } = logic.data;
    return { logic: 'PACK', missing, available, pack: { levels, hidden: new Set(hidden) } };
  }
  return { logic: data.packAvailableLocations ? 'PACK_LAST_KNOWN' : 'NONE', missing, available, pack: null };
}

/**
 * The maps of `detail`'s slot in `view` (`MIXED`, `PACK_LOGIC`), by the pack's `logic` kept for them; `status` and
 * `answered` are its last answer's; `null`: the pack has none.
 */
export function packView(
  detail: PlayerDetail,
  { hasMaps, data: { maps, unplaced } }: PackMap,
  view: string,
  logic: PackLogic | null,
  status: string | null,
  answered: boolean,
  t: Texts,
  inspect: string,
): PackView | null {
  if (!hasMaps) return null;
  const d = t.dialogs;
  const blue = inspect as ColourName;
  const colouring = colouringOf(detail, view, logic);
  const held = new Map(detail.data.sentItems.map((sent) => [sent.location, sent]));
  const counts = maps.map(({ places }) => countStates(places.flatMap(({ checks }) => checks), colouring));

  const lineOf = (check: string, short: boolean): CheckLine[] => {
    const state = checkState(check, colouring);
    if (!state) return [];
    const checked = state === 'CHECKED';
    const sent = checked ? held.get(check) : undefined;
    const words = { SEQUENCE_BREAK: d.mapSequenceBreakNote, INSPECT: d.mapInspectNote };
    return [
      {
        check,
        state,
        paint: statePaint(state, colouring.logic, blue),
        word: short && (state === 'SEQUENCE_BREAK' || state === 'INSPECT') ? words[state] : null,
        found: sent ? d.mapFound(sent.item, sent.to) : null,
        checked,
      },
    ];
  };

  const mapOf = (map: MapData, i: number): PackMapView => {
    const states = map.places.map(({ checks }) => countStates(checks, colouring));
    const edge = (place: number, scale: number) => {
      const { size } = map.places[place]!;
      return squareEdge(size > 0 ? size : map.size, scale);
    };
    const border = (scale: number) => squareBorder(map.border, scale);
    return {
      name: map.name,
      image: map.image === null ? null : fromOrigin(map.image),
      width: map.width,
      height: map.height,
      places: map.places.map((place, k) => ({
        name: titleOf(place).name,
        x: place.x,
        y: place.y,
        size: place.size,
        states: statesOf(states[k]!),
        shownBy: (filter) => shownBy(states[k]!, filter),
      })),
      legend: legendStates(counts[i]!, colouring.logic).map((state) => ({
        name: stateName(d, state, colouring.logic),
        count: counts[i]![state],
        countText: t.number(counts[i]![state]),
        paint: statePaint(state, colouring.logic, blue),
        lock: false,
      })),
      edge,
      border,
      placeAt(x, y, scale, filter) {
        const at = map.places.findLastIndex((place, k) => {
          const half = edge(k, scale) / 2 + border(scale);
          const near = Math.abs(x - place.x * scale) <= half && Math.abs(y - place.y * scale) <= half;
          return near && shownBy(states[k]!, filter);
        });
        return at < 0 ? null : at;
      },
      listed: (filter) => states.flatMap((state, k) => (shownBy(state, filter) ? [k] : [])),
      parts: (place, width) =>
        squareParts(states[place]!, width).map((part) => ({
          ...part,
          paint: squarePaint(part.state, colouring.logic, blue),
        })),
      note(place, short) {
        const all = map.places[place]!.checks.flatMap((check) => lineOf(check, short));
        const checks = short ? all.slice(0, NOTE_CHECKS) : all;
        const more = all.length - checks.length;
        return { ...titleOf(map.places[place]!), checks, more: more > 0 ? d.mapMore(more) : null };
      },
    };
  };

  const listed = unplaced.flatMap((check) => lineOf(check, false));
  return {
    logic: colouring.logic,
    line: viewLine(d, view, colouring.logic, status as PackLogicStatus | null, answered),
    first: Math.max(
      counts.findIndex(({ AVAILABLE }) => AVAILABLE > 0),
      0,
    ),
    names: maps.map(({ name }) => name),
    labels: maps.map(({ name }, i) => {
      const now = counts[i]!.AVAILABLE;
      return now > 0 ? `${name} (${t.number(now)})` : name;
    }),
    map(index) {
      const i = Math.min(Math.max(index, 0), maps.length - 1);
      return mapOf(maps[i]!, i);
    },
    unplaced: listed,
    unplacedLine: d.mapUnplaced(listed.length, countStates(unplaced, colouring).AVAILABLE),
  };
}
