// A slot's maps from its game's tracker pack (`…/player/{slot}/pack`) and the pack's own logic (`…/pack/logic`,
// PopTracker's), as the server sends them. Sizes are the pack's pixels; an index of -1 is none.
import { PACK_LOGIC_STATUSES } from '../codes.ts';
import { boolean, type Decoded, type Decoder, integer, list, nullable, object, oneOf, or, record, string } from '../json.ts';

/** A place on a map: a square for one of the pack's locations, `x` and `y` its centre, `area` what it lies in. */
const place = object({ name: string, area: or(string, ''), x: integer, y: integer, size: integer, checks: list(string) });
export type PlaceData = Decoded<typeof place>;

const map = object({
  name: string,
  /** `null`: none to show; its size then too. */
  image: nullable(string),
  width: nullable(integer),
  height: nullable(integer),
  /** The edge of the squares that have none of their own, and how far their border reaches out. */
  size: integer,
  border: or(integer, 0),
  places: or(list(place), []),
});
export type MapData = Decoded<typeof map>;

export interface ItemNodeData {
  kind: 'ROW' | 'COLUMN' | 'GROUP' | 'TABS' | 'GRID' | 'ITEM' | 'TEXT';
  children: ItemNodeData[];
  title: string | null;
  /** A grid's items by index, row after row. */
  rows: number[][];
  item: number;
  width: number;
  height: number;
  gapX: number;
  gapY: number;
  /** Left, top, right, bottom; fewer: across and down, or all four. */
  margin: number[];
  /** Where a short row lies, and an image in its cell: -1 at the start, 0 in the middle, 1 at the end. */
  align: number;
  imageH: number;
  imageV: number;
}

const node: Decoder<ItemNodeData> = object({
  kind: oneOf(['ROW', 'COLUMN', 'GROUP', 'TABS', 'GRID', 'ITEM', 'TEXT']),
  children: or(list((value) => node(value)), []),
  title: nullable(string),
  rows: or(list(list(integer)), []),
  item: or(integer, -1),
  width: or(integer, 32),
  height: or(integer, 32),
  gapX: or(integer, 5),
  gapY: or(integer, 5),
  margin: or(list(integer), []),
  align: or(integer, 0),
  imageH: or(integer, -1),
  imageV: or(integer, -1),
});

const item = object({
  code: string,
  name: or(string, ''),
  type: or(string, ''),
  /** The item a badged one is drawn over. */
  base: or(integer, -1),
  stages: or(list(string), []),
  /** Its stage 0 is off, 1 the first of `stages`; else 0 is. */
  allowDisabled: or(boolean, true),
  max: or(integer, -1),
  overlayAlign: or(integer, 1),
  overlaySize: or(integer, 11),
  overlayBackground: or(string, ''),
  imageWidth: or(integer, 0),
  imageHeight: or(integer, 0),
});
export type ItemData = Decoded<typeof item>;

/** An image on a sheet, and how large it is in the pack (smaller on the sheet where it was large). */
const sprite = object({
  sheet: integer,
  x: integer,
  y: integer,
  width: integer,
  height: integer,
  fullWidth: integer,
  fullHeight: integer,
});
export type Sprite = Decoded<typeof sprite>;

/** Values by names the pack made up. */
const named =
  <T>(decoder: Decoder<T>): Decoder<Map<string, T>> =>
  (value) =>
    new Map(Object.entries(record(decoder)(value)));

const items = object({
  /** The pack's small layout, and all of its main one. */
  compact: nullable(node),
  all: nullable(node),
  items: or(list(item), []),
  sheets: or(
    list(
      object({
        file: string,
        type: or(string, ''),
        hash: or(string, ''),
        width: or(integer, 0),
        height: or(integer, 0),
      }),
    ),
    [],
  ),
  sprites: or(named(sprite), new Map<string, Sprite>()),
  /** What `@disabled` does to an image in this pack. */
  disabled: or(list(string), ['grey']),
});
export type ItemsData = Decoded<typeof items>;

export const pack = object({
  pack: string,
  version: nullable(string),
  maps: or(list(map), []),
  /** The slot's checks on none of its maps. */
  unplaced: or(list(string), []),
  items: nullable(items),
});
export type PackData = Decoded<typeof pack>;

/** An item as PopTracker has it: `icon` is its image with what is done to it (`FILE:mod,mod`). */
const itemState = object({
  icon: or(string, ''),
  type: or(string, ''),
  active: or(boolean, false),
  stage: or(integer, 0),
  count: or(integer, 0),
  badge: or(string, ''),
  badgeColor: or(string, ''),
});
export type ItemStateData = Decoded<typeof itemState>;

const LEVELS = ['NOT_REACHABLE', 'INSPECT', 'SEQUENCE_BREAK', 'REACHABLE'] as const;

export const logic = object({
  /** Anything but `RUNNING`: why it says nothing now. */
  status: oneOf(PACK_LOGIC_STATUSES),
  levels: or(named(oneOf(LEVELS)), new Map<string, (typeof LEVELS)[number]>()),
  /** The checks the pack hides now. */
  hidden: or(list(string), []),
  /** The map it shows. */
  map: nullable(string),
  reportedAt: nullable(integer),
  /** Its items by their codes, live or as last known, and from when. */
  items: nullable(named(itemState)),
  itemsAt: nullable(integer),
});
export type LogicData = Decoded<typeof logic>;
