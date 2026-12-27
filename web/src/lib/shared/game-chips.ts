// A game's chip: its initials, and its icon's size before an upload

/** The first letters of a game's first two words ("HK"), else its first two. */
export function initials(game: string): string {
  const words = game.split(/[ \-:]/).filter((word) => word.trim() !== '');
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
