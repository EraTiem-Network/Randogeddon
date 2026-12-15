// The theme, the mode and the fonts as the app's components see them: theme-head.js' state (it keeps them in this
// browser and paints `<html>`), followed here so the pickers show what applies, also after a change in another tab.
import type { FontScope, ShownMode, ThemeMode, ThemeState } from './theme-head.ts';
import type { ThemeInfo } from './shared.ts';

export const appearance = $state({
  theme: 'randogeddon',
  mode: 'auto' as ThemeMode,
  resolved: 'light' as ShownMode,
  font: null as string | null,
  fontScope: 'auto' as FontScope,
});

let themeList: ThemeInfo[] = [];

function take(state: ThemeState) {
  appearance.theme = state.theme;
  appearance.mode = state.mode;
  appearance.resolved = state.resolved;
  appearance.font = state.font;
  appearance.fontScope = state.fontScope;
  applyFonts();
}

/** Follows the head script from now on; [themes]: every theme there is (an unknown stored one shows the default). */
export function startAppearance(themes: ThemeInfo[]): () => void {
  themeList = themes;
  const head = window.randogeddonTheme;
  if (!head) return () => {};
  head.known(themes.map((theme) => theme.id));
  take(head.get());
  return head.subscribe(take);
}

/** Picks the theme (by its code: its id in themes.css) and keeps the mode. */
export function chooseTheme(id: string) {
  window.randogeddonTheme?.set(id, appearance.mode);
}

export function chooseMode(mode: ThemeMode) {
  window.randogeddonTheme?.set(appearance.theme, mode);
}

const ORIGINAL = 'var(--font-original)';

function family(name: string): string {
  return `'${name.replace(/'/g, '')}', ${ORIGINAL}`;
}

/**
 * The fonts that show (Themes.fonts in the old app): the chosen one, or the theme's; a display font only in the
 * headings unless the choice says all text; drawn at its scale. Without a choice and without the library's font facts
 * themes.css' `--font-theme` stays as it is.
 */
function applyFonts() {
  // The library names no font: themes.css' own (--font-theme) for all text
  if (!themeList.some((theme) => theme.family)) return;
  const root = document.documentElement.style;
  const themeOwn = themeList.find((theme) => theme.id === appearance.theme);
  const choice = appearance.font;
  const chosen =
    choice === 'original'
      ? null
      : choice
        ? (themeList.find((theme) => theme.id === choice && theme.family) ?? themeOwn)
        : themeOwn;
  // The default theme's font is the original
  const font = chosen && chosen.family && chosen.id !== 'randogeddon' ? chosen : null;
  if (!font) {
    root.setProperty('--font-text', ORIGINAL);
    root.setProperty('--font-heading', ORIGINAL);
    root.setProperty('--font-text-scale', '1');
    root.setProperty('--font-heading-scale', '1');
    return;
  }
  const headingsOnly =
    appearance.fontScope === 'headings' || (appearance.fontScope === 'auto' && font.display);
  const own = family(font.family ?? '');
  root.setProperty('--font-heading', own);
  root.setProperty('--font-heading-scale', String(font.scale));
  root.setProperty('--font-text', headingsOnly ? ORIGINAL : own);
  root.setProperty('--font-text-scale', headingsOnly ? '1' : String(font.scale));
}
