// The account's look applied in this browser (theme-head.js keeps and paints it), and what a logout forgets here
// (the old app's Themes.apply, Themes.applyFont and resetLocalSettings).
import { resetDashboardSettings } from '#lib/dashboard/settings.svelte.ts';
import { resetMapSettings } from '#lib/maps/maps.svelte.ts';
import { forgottenSettings, defaultTheme } from '#lib/shared.ts';
import type { FontScope, ThemeMode } from '#lib/theme-head.ts';
import { resetLanguage } from './locale.ts';

const MODES: ThemeMode[] = ['light', 'dark', 'auto'];
const SCOPES: FontScope[] = ['auto', 'all', 'headings'];

/** The theme and mode by their codes; `null`: the default theme, automatic. */
export function applyTheme(theme: string | null, mode: string | null) {
  const shown = MODES.find((m) => m === mode) ?? 'auto';
  window.randogeddonTheme?.set(theme ?? defaultTheme(), shown);
}

/** The font choice (`null`: the theme's) and where it shows. */
export function applyFont(font: string | null, scope: string) {
  window.randogeddonTheme?.setFont(font, SCOPES.find((s) => s === scope) ?? 'auto');
}

/**
 * Without a login (logged out, or the login ended): the settings this browser keeps go back to the defaults, so the
 * next person on it starts fresh; the next login sets the account's theme, font and language again.
 */
export function resetLocalSettings() {
  applyTheme(null, null);
  applyFont(null, 'auto');
  resetLanguage();
  resetDashboardSettings();
  resetMapSettings();
  for (const key of forgottenSettings()) {
    try {
      localStorage.removeItem(key);
    } catch {
      // Storage refused: nothing kept anyway
    }
  }
}
