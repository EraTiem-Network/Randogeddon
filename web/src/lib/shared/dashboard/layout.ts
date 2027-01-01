// Where the dashboard's parts stand by the page's width (pixels), and the feed: beside the players, below, or pinned as
// a window over the page
import type { Option } from '../option.ts';
import type { Route } from '../routes.ts';
import type { Texts } from '../texts/index.ts';

/** From this page width on, the tiles may stand beside *Your connection* and the feed beside the players. */
const WIDE = 1100;
const GAP = 16;
/** *Your connection* beside the tiles: with the bridge open beside the rest, or one column. */
const CONNECTION_WIDE = 720;
const CONNECTION_NARROW = 420;
/** From this width on it puts the bridge beside the server and the slot. */
const CONNECTION_TWO_COLUMNS = 640;
/** The tiles' room beside it: three of them (at least 160 each) in a row; with less, it goes above. */
const STATS_BESIDE = 160 * 3 + 12 * 2;
/** Narrower than this, a hint takes two lines. */
const HINTS_COMPACT = 700;

const between = (value: number, min: number, max: number) => Math.min(Math.max(value, min), max);

/** The feed's places by their codes and names. */
export function feedPositions({ feed }: Texts): Option[] {
  return [
    { value: 'RIGHT', label: feed.placeRight },
    { value: 'LEFT', label: feed.placeLeft },
    { value: 'BELOW', label: feed.placeBelow },
  ];
}

/** The feed's place of `code` (what this browser keeps in `ap-feed-position`); unknown: on the right. */
export function feedPosition(code: string | null | undefined): string {
  return code === 'LEFT' || code === 'BELOW' ? code : 'RIGHT';
}

export interface DashboardLayout {
  /** The tiles and *Your connection* share a row, the connection so wide (`null`: the whole width). */
  statsBeside: boolean;
  connectionWidth: number | null;
  connectionTwoColumns: boolean;
  /** The feed is beside the players and hints (`feedFirst`: on their left), so wide. */
  feedSide: boolean;
  feedFirst: boolean;
  feedWidth: number;
  /** Else it is right after the players, or at the very end, at most so high. */
  feedAfterPeople: boolean;
  feedAtEnd: boolean;
  feedMaxHeight: number;
  /** Its place can be picked: only where it can stand beside them. */
  feedPlaceable: boolean;
  /** A hint in two lines. */
  hintsCompact: boolean;
  /** The side feed is never shorter than this, even next to a single small person card. */
  minSideHeight: number;
}

/**
 * The layout in a page `pageWidth` wide whose column is `contentWidth`: `mine`, the user plays in the session; the feed
 * `feedVisible` at `position`.
 */
export function dashboardLayout(
  pageWidth: number,
  contentWidth: number,
  mine: boolean,
  bridgeOpen: boolean,
  feedVisible: boolean,
  position: string,
): DashboardLayout {
  const below = feedPosition(position) === 'BELOW';
  const wide = pageWidth >= WIDE;
  const beside = mine && bridgeOpen ? CONNECTION_WIDE : CONNECTION_NARROW;
  const statsBeside = wide && contentWidth - beside - GAP >= STATS_BESIDE;
  const side = wide && feedVisible && !below;
  return {
    statsBeside,
    connectionWidth: statsBeside ? beside : null,
    connectionTwoColumns: (statsBeside ? beside : contentWidth) >= CONNECTION_TWO_COLUMNS,
    feedSide: side,
    feedFirst: side && feedPosition(position) === 'LEFT',
    feedWidth: between(contentWidth * 0.25, 440, 640),
    // Narrow screens: left or right means right after the players
    feedAfterPeople: !side && feedVisible && !below,
    feedAtEnd: !side && feedVisible && below,
    feedMaxHeight: below ? 520 : 640,
    feedPlaceable: wide,
    hintsCompact: !side && contentWidth < HINTS_COMPACT,
    minSideHeight: 420,
  };
}

/** The feed shows in the dashboard's layout: shown, and not pinned as a window over the page. */
export function feedDocked(visible: boolean, pinned: boolean): boolean {
  return visible && !pinned;
}

/** The pinned feed floats over the page at `route` (the dashboard: unless the feed is hidden there). */
export function floatingFeedOn({ kind }: Route, visible: boolean, pinned: boolean): boolean {
  return pinned && (['manage', 'spoiler', 'games', 'settings'].includes(kind) || (kind === 'dashboard' && visible));
}

/** The floating feed is at most this large, and kept this far inside the window. */
const FLOAT = { width: 440, height: 560, edge: 8 };

/** The floating feed's top left corner and size. */
export interface FloatingPlace {
  x: number;
  y: number;
  width: number;
  height: number;
}

/**
 * Where the floating feed is in a window, `folded` to its head (`headHeight` high), moved to `at` (`x,y` as kept in
 * `ap-feed-at`; `null`: not moved, the bottom right).
 */
export function floatingPlace(
  windowWidth: number,
  windowHeight: number,
  folded: boolean,
  headHeight: number,
  at: string | null | undefined,
): FloatingPlace {
  const { edge } = FLOAT;
  const width = Math.min(FLOAT.width, windowWidth - edge * 2);
  const height = folded ? headHeight : Math.min(FLOAT.height, windowHeight - edge * 2);
  const farX = windowWidth - width - edge;
  const farY = windowHeight - height - edge;
  const moved = (at ?? '').split(',').filter((one) => one.trim() !== '').map(Number).filter((one) => !isNaN(one));
  const [x, y] = moved.length === 2 ? (moved as [number, number]) : [farX, farY];
  return { x: between(x, edge, Math.max(edge, farX)), y: between(y, edge, Math.max(edge, farY)), width, height };
}

/** Where the floating feed was moved to, as `ap-feed-at` keeps it: whole pixels. */
export function feedAtSetting(x: number, y: number): string {
  return `${Math.trunc(x)},${Math.trunc(y)}`;
}
