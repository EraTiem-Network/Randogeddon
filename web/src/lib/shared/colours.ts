// The palette's colours as CSS, and a name's own hue
import { cssVariable } from './css.ts';
import { DEFAULT_THEME, LOOKS, type ThemeColours } from './themes.ts';

/** A colour of the palette, or the app's accent (app.css). */
export type ColourName = Exclude<keyof ThemeColours, 'hues'> | 'accent';

/** The palette's colour as CSS: `var(--c-ok)`. */
export function colour(name: ColourName): string {
  return `var(${cssVariable(name)})`;
}

const HUES = LOOKS[DEFAULT_THEME].light.hues.length;

/** A name's hue as CSS (an avatar's, a game chip's): the same for the same name, for everyone. */
export function hue(name: string): string {
  let hash = 7;
  for (let i = 0; i < name.length; i++) hash = (Math.imul(hash, 31) + name.charCodeAt(i)) | 0;
  return `var(--c-hue-${(hash & 0x7fffffff) % HUES})`;
}
