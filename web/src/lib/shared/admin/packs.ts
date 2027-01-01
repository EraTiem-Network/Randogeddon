// The game icons' and the tracker packs' sections: what an upload said, a pack's card (its game and variant as choices,
// what its maps place, its item grid, its notes, its use) and what each choice sends
import { colour, type ColourName, hue } from '../colours.ts';
import { initials } from '../game-chips.ts';
import { body, boolean, decode, type Decoded, integer, list, nullable, object, or, string } from '../json.ts';
import type { Option } from '../option.ts';
import type { Texts } from '../texts/index.ts';
import { type AdminOutcome, PATHS } from './common.ts';

const gameIcon = object({
  game: string,
  file: string,
  type: string,
  width: integer,
  height: integer,
  size: integer,
  hash: string,
});

/** A game's icon, or a game without one (`sized` `null`): its name, its chip's initials and hue, its size's words. */
export interface GameIconRow {
  game: string;
  sized: string | null;
  initials: string;
  hue: string;
}

const iconRow = (game: string, sized: string | null): GameIconRow => ({
  game, sized, initials: initials(game), hue: hue(game),
});

/** `GET /api/admin/gameicons`. */
export interface GameIconList {
  icons: GameIconRow[];
  /** The sessions' games that have none. */
  missing: GameIconRow[];
}

const gameIconList = object({
  icons: or(list(gameIcon), []),
  missing: or(list(string), []),
});

export function decodeGameIconList(t: Texts, json: string): GameIconList | null {
  const answer = decode(gameIconList, json);
  return (
    answer && {
      icons: answer.icons.map(({ game, width, height, size }) =>
        iconRow(game, t.gameIcons.sized(width, height, t.fileSize(size))),
      ),
      missing: answer.missing.map((game) => iconRow(game, null)),
    }
  );
}

/** What an upload of `game`'s icon answered; `null`: not its answer. */
export function gameIconOutcome(t: Texts, game: string, json: string): AdminOutcome | null {
  const result = decode(object({ icons: or(list(gameIcon), []), error: nullable(string) }), json);
  if (!result) return null;
  return result.error === null
    ? { ok: true, text: t.gameIcons.added(game) }
    : { ok: false, text: t.gameIcons.notAdded(game, result.error) };
}

/** A removal's answer is the icons that are left. */
export function gameIconRemoved(json: string): boolean {
  return decode(object({ icons: or(list(gameIcon), []) }), json) !== null;
}

export const gameIconUploadBody = (game: string, base64: string) => body({ game, base64 });
export const gameIconRemovalBody = (game: string) => body({ game });

const packInfo = object({
  id: string,
  name: string,
  /** The game it names itself for. */
  gameName: nullable(string),
  version: nullable(string),
  variants: or(list(object({ key: string, name: string, flags: or(list(string), []) })), []),
  game: nullable(string),
  variant: or(string, ''),
  inUse: or(boolean, false),
  /** The installed game named like its own; `null`: none. */
  suggestion: nullable(string),
  matchedWith: nullable(string),
  maps: or(integer, 0),
  images: or(integer, 0),
  /** The game's locations (`null`: not known), how many a place stands for, how many of the pack's found none. */
  locations: nullable(integer),
  placed: or(integer, 0),
  unmatched: or(integer, 0),
  notes: or(list(string), []),
  size: or(integer, 0),
  /** The cells of its item grid's two layouts; 0: none. */
  itemsCompact: or(integer, 0),
  itemsAll: or(integer, 0),
});
type PackInfo = Decoded<typeof packInfo>;

/** A line of a pack's card with an "i" after it (`tip`). */
export interface PackLine {
  text: string;
  color: string;
  strong: boolean;
  tip: string | null;
}

/** One pack as its card shows it. */
export interface PackCard {
  name: string;
  size: string;
  /** The one set, else the suggested one; empty: none. */
  game: string;
  /** The games it can be for (first: none chosen), its variants where it has several. */
  games: Option[];
  gameTip: string | null;
  /** The game is only suggested, with why. */
  suggestedTip: string | null;
  variants: Option[];
  /** Its use can be switched: it has a game. */
  inUseEnabled: boolean;
  /** What is wrong with its game. */
  warning: string | null;
  /** Its maps, its item grid, what it places, its notes. */
  lines: PackLine[];
  deleteQuestion: string;
}

/** A tracker pack of the list; its card, and what each of its choices sends (`null`: nothing changes). */
export interface TrackerPack {
  id: string;
  inUse: boolean;
  variant: string;
  /** Its name and version. */
  name(t: Texts): string;
  card(t: Texts, games: string[], release: string | null): PackCard;
  /** Its game set to `chosen` (empty: none). */
  gameBody(chosen: string): string | null;
  variantBody(chosen: string): string | null;
  /** Switching it on confirms the game shown (a suggested one too). */
  useBody(on: boolean): string;
}

function trackerPack(pack: PackInfo): TrackerPack {
  const shownGame = pack.game ?? pack.suggestion;
  const setting = (game: string | null, variant: string, inUse: boolean) => body({ game, variant, inUse });
  return {
    id: pack.id,
    inUse: pack.inUse,
    variant: pack.variant,
    name: (t) => t.trackerPacks.named(pack.name, pack.version),
    card: (t, games, release) => packCard(t, pack, games, release),
    gameBody(chosen) {
      const game = chosen || null;
      return game === shownGame ? null : setting(game, pack.variant, pack.inUse && game !== null);
    },
    variantBody: (chosen) => (chosen === pack.variant ? null : setting(pack.game, chosen, pack.inUse)),
    useBody: (on) => setting(shownGame, pack.variant, on),
  };
}

function packCard(t: Texts, pack: PackInfo, games: string[], release: string | null): PackCard {
  const p = t.trackerPacks;
  const name = p.named(pack.name, pack.version);
  const game = pack.game ?? pack.suggestion;

  const lines: PackLine[] = [];
  const line = (text: string, color: ColourName, rest: Partial<PackLine> = {}) =>
    lines.push({ text, color: colour(color), strong: false, tip: null, ...rest });
  line(p.maps(pack.maps, pack.images), 'muted');
  if (pack.itemsCompact > 0 || pack.itemsAll > 0) line(p.itemGrid(pack.itemsCompact, pack.itemsAll), 'muted');
  if (pack.matchedWith !== null) {
    if (pack.locations === null) line(p.notCounted, 'warn');
    else line(p.places(pack.placed, pack.locations), 'text', { strong: true, tip: p.placesTip(pack.unmatched) });
  }
  const chosen = pack.variants.find(({ key }) => key === pack.variant);
  if (!chosen?.flags.some((flag) => flag === 'ap' || flag === 'apmanual')) {
    line(p.noAutotracking, 'warn', { tip: p.noAutotrackingTip });
  }
  if (pack.notes.length > 0) line(p.notes(pack.notes.length), 'muted', { tip: pack.notes.join('\n') });

  let warning: string | null = null;
  if (game === null) warning = pack.gameName === null ? p.namesNoGame : p.notInstalled(pack.gameName);

  return {
    name,
    size: t.fileSize(pack.size),
    game: game ?? '',
    games: [{ value: '', label: p.chooseGame }, ...games.map((one) => ({ value: one, label: one }))],
    gameTip: release === null ? null : p.gamesOf(release),
    suggestedTip: pack.game === null && pack.suggestion !== null ? p.suggestedTip(pack.gameName ?? '') : null,
    variants: pack.variants.length > 1 ? pack.variants.map((one) => ({ value: one.key, label: one.name })) : [],
    inUseEnabled: game !== null,
    warning,
    lines,
    deleteQuestion: p.deleteQuestion(name),
  };
}

/** `GET /api/admin/trackerpacks` (and a change's answer): the packs, the games they can be for, of `release`. */
export interface TrackerPackList {
  packs: TrackerPack[];
  games: string[];
  release: string | null;
  /** The games couldn't be listed. */
  problem: string | null;
}

const trackerPackList = object({
  packs: or(list(packInfo), []),
  games: or(list(string), []),
  release: nullable(string),
  problem: nullable(string),
});

export function decodeTrackerPackList(json: string): TrackerPackList | null {
  const answer = decode(trackerPackList, json);
  return answer && { ...answer, packs: answer.packs.map(trackerPack) };
}

/** What an upload did: `conflict` the pack of its ID that is there (not replaced), else how it `ended`. */
export interface TrackerPackResult {
  file: string;
  conflict: TrackerPack | null;
  ended: AdminOutcome;
}

const trackerPackResult = object({
  file: string,
  pack: nullable(packInfo),
  error: nullable(string),
  conflict: nullable(packInfo),
});

export function decodeTrackerPackResult(t: Texts, json: string): TrackerPackResult | null {
  const result = decode(trackerPackResult, json);
  if (!result) return null;
  const { file, pack, error, conflict } = result;
  return {
    file,
    conflict: conflict && trackerPack(conflict),
    ended: pack
      ? { ok: true, text: t.trackerPacks.added(trackerPack(pack).name(t)) }
      : { ok: false, text: t.trackerPacks.notAdded(file, error ?? '') },
  };
}

/** A pack's zip; `replace`: one of the same pack and version goes. */
export const trackerPackUploadBody = (fileName: string, base64: string, replace: boolean) =>
  body({ fileName, base64, replace });

/** Pack `id` (`PUT` a setting, `DELETE` it). Its ID has only letters, digits, `.`, `_` and `-`. */
export const trackerPackPath = (id: string) => `${PATHS.trackerPacks}/${id}`;
