// The Map tab's three views, what the browser keeps of the tab, and when the pack's own logic is asked for
import type { PackLogicStatus } from '../codes.ts';
import { decode } from '../json.ts';
import type { Option } from '../option.ts';
import type { DialogTexts } from '../texts/dialogs.ts';
import type { Texts } from '../texts/index.ts';
import type { ItemStates } from './items.ts';
import { logic, type LogicData } from './models.ts';
import type { MapLogic } from './states.ts';

/**
 * `GENERATED`: a map made from the session's logic; `MIXED`: the pack's maps coloured by it; `PACK_LOGIC`: the pack's
 * maps coloured by its own.
 */
export interface ViewTab extends Option {
  tip: string;
}

export function mapViews({ dialogs: d }: Texts): ViewTab[] {
  return [
    { value: 'GENERATED', label: d.mapGenerated, tip: d.mapGeneratedTip },
    { value: 'MIXED', label: d.mapMixed, tip: d.mapMixedTip },
    { value: 'PACK_LOGIC', label: d.mapPackView, tip: d.mapPackViewTip },
  ];
}

export function mapFilters({ dialogs: d }: Texts): Option[] {
  return [
    { value: 'ALL', label: d.mapAll },
    { value: 'OPEN', label: d.mapOpen },
    { value: 'AVAILABLE', label: d.mapAvailable },
  ];
}

const SIZES = ['PANEL', 'WINDOW', 'FULL_SCREEN'];

export function mapSizeLarger(size: string): string {
  return SIZES[SIZES.indexOf(size) + 1] ?? size;
}

export function mapSizeSmaller(size: string): string {
  return SIZES[SIZES.indexOf(size) - 1] ?? size;
}

/** What the tab shows, one choice of each for all slots. */
export interface MapChoices {
  view: string;
  /** The map shown is the one the pack shows. */
  follow: boolean;
  /** It is kept whole in its frame. */
  autoFit: boolean;
  /** The pack's items are beside the large map, in their small layout. */
  items: boolean;
  compactItems: boolean;
  /** The generated map draws all its connections besides the tree. */
  links: boolean;
}

/** The choices as the browser keeps them. Before the views, the map and its logic were chosen apart. */
export function mapChoices(setting: (key: string) => string | null | undefined): MapChoices {
  const kept = setting('ap-map-view') ?? null;
  let view = 'PACK_LOGIC';
  if (kept === 'generated' || (kept === null && setting('ap-map-source') === 'generated')) view = 'GENERATED';
  else if (kept === 'mixed' || (kept === null && setting('ap-map-logic') === 'ours')) view = 'MIXED';
  return {
    view,
    follow: setting('ap-map-follow') !== 'off',
    autoFit: setting('ap-map-autofit') !== 'off',
    items: setting('ap-map-items') !== 'off',
    compactItems: setting('ap-items-layout') !== 'all',
    links: setting('ap-map-links') === 'on',
  };
}

/** What the browser is to keep of them; `null`: nothing, the default. */
export function mapChoiceSettings(
  view: string,
  follow: boolean,
  autoFit: boolean,
  items: boolean,
  compactItems: boolean,
  links: boolean,
): { key: string; value: string | null }[] {
  const views: Record<string, string> = { GENERATED: 'generated', MIXED: 'mixed' };
  return [
    { key: 'ap-map-view', value: views[view] ?? null },
    { key: 'ap-map-source', value: null },
    { key: 'ap-map-logic', value: null },
    { key: 'ap-map-follow', value: follow ? null : 'off' },
    { key: 'ap-map-autofit', value: autoFit ? null : 'off' },
    { key: 'ap-map-items', value: items ? null : 'off' },
    { key: 'ap-items-layout', value: compactItems ? null : 'all' },
    { key: 'ap-map-links', value: links ? 'on' : null },
  ];
}

/** The pack's items go with its maps; where it has none, they are with the generated map. */
export function itemGridWith(view: string, packMaps: boolean): boolean {
  return view !== 'GENERATED' || !packMaps;
}

/** Whether they show: in the panel on the Map tab, over the window unless hidden there. */
export function gridShown(
  hasGrid: boolean,
  view: string,
  packMaps: boolean,
  size: string,
  mapTab: boolean,
  itemsChosen: boolean,
): boolean {
  return hasGrid && itemGridWith(view, packMaps) && (size === 'PANEL' ? mapTab : itemsChosen);
}

/** Whether the pack's logic is asked for: where one of its maps, or its items, are shown. */
export function logicAsked(mapShown: boolean, view: string, packMaps: boolean, grid: boolean): boolean {
  return mapShown && ((view !== 'GENERATED' && packMaps) || grid);
}

/** The pack's own logic (PopTracker's) for a slot. */
export interface PackLogic {
  status: PackLogicStatus;
  running: boolean;
  /** It runs or starts. */
  seen: boolean;
  /** The map it shows. */
  map: string | null;
  /** Its items, where it says some, and when it did. */
  items: ItemStates | null;
  itemsAt: number | null;
  data: LogicData;
}

export function decodePackLogic(json: string): PackLogic | null {
  const data = decode(logic, json);
  if (!data) return null;
  const { status, map, items, itemsAt } = data;
  const running = status === 'RUNNING';
  return {
    status,
    running,
    seen: running || status === 'STARTING',
    map,
    items: items && items.size > 0 ? { count: items.size, states: items } : null,
    itemsAt,
    data,
  };
}

/** Nothing comes of these before an Administrator changes something. */
const NEVER = new Set<PackLogicStatus>(['NO_POPTRACKER', 'NO_PACK', 'NO_AUTOTRACKING']);

/** How long until it is asked again (ms): seldom where none can come soon. */
export function logicPollMs(answer: PackLogic | null | undefined): number {
  return !answer || NEVER.has(answer.status) ? 15_000 : 3_000;
}

/** How long its last running answer is shown while those after it aren't running (ms): the map doesn't flicker. */
const KEEP_MS = 10_000;

/** What the map shows `now`: the `latest` answer, or for a while the last `running` one (come at `runningAt`). */
export function keptLogic(
  latest: PackLogic | null,
  running: PackLogic | null,
  runningAt: number,
  now: number,
): PackLogic | null {
  return !latest?.running && running && now - runningAt < KEEP_MS ? running : latest;
}

/** Until when `running` is kept so; `null`: it isn't. */
export function keptUntil(latest: PackLogic | null, running: PackLogic | null, runningAt: number): number | null {
  return running && !latest?.running ? runningAt + KEEP_MS : null;
}

/**
 * The map to `show` while the viewer follows the pack's (`on`), and the one `followed` from now on: only a map the
 * pack turns to takes the place of the one `shown`, perhaps picked by hand.
 */
export function followMap(
  followed: string | null,
  map: string | null,
  on: boolean,
  shown: string | null,
): { show: string | null; followed: string | null } {
  if (!on) return { show: shown, followed: null };
  return map === null || map === followed ? { show: shown, followed } : { show: map, followed: map };
}

/** The line under a view's frame: what it is; on the pack's own also whether it is live, or why not. */
export function viewLine(
  d: DialogTexts,
  view: string,
  coloured: MapLogic,
  status: PackLogicStatus | null,
  answered: boolean,
): string {
  if (view === 'GENERATED') return d.mapLineGenerated;
  if (view === 'MIXED') return d.mapLineMixed;
  if (coloured === 'PACK') return d.mapLinePackLive;
  if (status === 'SLOT_LOCKED') return d.mapSlotLocked;
  if (status === 'NO_AUTOTRACKING') return d.mapNoAutotracking;
  const why = d.mapPackWhy(status, answered);
  return coloured === 'PACK_LAST_KNOWN' ? d.mapLastKnown(why) : d.mapNotKnown(why);
}

export function generatedLine({ dialogs }: Texts): string {
  return dialogs.mapLineGenerated;
}

/** The pack's items' statuses said in the words of the map's line. */
const SAID = new Set<PackLogicStatus>([
  'SLOT_LOCKED', 'BUSY', 'FAILED', 'NO_POPTRACKER', 'GATEWAY_UNAVAILABLE', 'NO_AUTOTRACKING',
]);

/** The line over the pack's items: from when they are, or why none are known; `null`: they are live, or not asked yet. */
export function itemsLine(
  { dialogs: d, ago }: Texts,
  live: boolean,
  known: boolean,
  itemsAt: number | null,
  answered: boolean,
  status: string | null,
  now: number,
): string | null {
  if (live) return null;
  if (known) return d.itemsLastKnown(ago(itemsAt ?? now, now));
  if (!answered) return null;
  if (status === 'STARTING' || status === 'RUNNING') return d.itemsStarting;
  return SAID.has(status as PackLogicStatus) ? d.mapPackLogic(status as PackLogicStatus) : d.itemsNotKnown;
}
