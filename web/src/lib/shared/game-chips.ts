// A game's chip: its initials, its uploaded icon, and that icon's size before an upload
import { decode, list, object, string } from './json.ts';

/** The first letters of a game's first two words ("HK"), else its first two. */
export function initials(game: string): string {
  const words = game.split(/[ \-:()]/).filter((word) => word.trim() !== '');
  return (words.length >= 2 ? words[0]![0]! + words[1]![0]! : game.trim().slice(0, 2)).toUpperCase();
}

/**
 * The edge an icon is compacted to before it is uploaded (its longer side): the largest chip on a screen of three
 * device pixels per CSS pixel, so every view draws it scaled down, never up.
 */
export const GAME_ICON_EDGE = 128;

/** The size a picture of `width` by `height` is compacted to: `[width, height]`; one no larger stays as it is. */
export function compactSize(width: number, height: number, edge = GAME_ICON_EDGE): [number, number] {
  const longer = Math.max(width, height);
  if (longer <= edge) return [width, height];
  const scale = edge / longer;
  const scaled = (side: number) => Math.max(1, Math.round(side * scale));
  return [scaled(width), scaled(height)];
}

/** `GET /api/gameicons`: which games have an uploaded icon, and where (for those logged in). */
export interface GameIcons {
  /** How many games have one. */
  count: number;
  /** `game`'s icon; `null`: it has none. */
  path(game: string): string | null;
}

export function decodeGameIcons(json: string): GameIcons | null {
  const icons = decode(list(object({ game: string, image: string })), json);
  if (!icons) return null;
  const images = new Map(icons.map(({ game, image }) => [game, image]));
  return {
    count: images.size,
    path(game) {
      const image = images.get(game);
      if (image === undefined) return null;
      // The server gives them relative to the page
      return image.startsWith('/') || image.includes('://') ? image : `/${image}`;
    },
  };
}
