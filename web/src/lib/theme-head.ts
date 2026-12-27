// The types of static/theme-head.js (a plain script in the page's head, before the app: no module, no types there).

import type { ThemeMode } from './shared/codes.ts';

/** A theme's mode as chosen: light, dark, or automatic (the device's setting, followed). */
export type { ThemeMode };

/** The mode that shows. */
export type ShownMode = 'light' | 'dark';

/** Where the font choice shows (FontScope in :shared's Fonts.kt). */
export type FontScope = 'auto' | 'all' | 'headings';

/** What the head script knows now. */
export interface ThemeState {
  /** The theme by its code (`xbox-series`): its id in themes.css and in `ap-theme`. */
  theme: string;
  mode: ThemeMode;
  /** The mode that shows: automatic resolved. */
  resolved: ShownMode;
  /** The font choice: `null` the theme's own, `original`, or a theme's code. */
  font: string | null;
  fontScope: FontScope;
}

/** `window.randogeddonTheme`. */
export interface ThemeHead {
  parseTheme(stored: string | null): { theme: string; mode: ThemeMode };
  parseFont(stored: string | null): { choice: string | null; scope: FontScope };
  resolveMode(mode: string, systemDark: boolean): ShownMode;
  get(): ThemeState;
  set(theme: string, mode: ThemeMode): void;
  setFont(choice: string | null, scope: FontScope): void;
  known(ids: string[]): void;
  subscribe(listener: (state: ThemeState) => void): () => void;
}
