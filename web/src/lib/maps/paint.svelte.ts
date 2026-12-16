// The theme's colours for what the maps draw on a canvas (the item grid's accent line): a canvas takes no `var()`, so
// a palette's colour is read from the page (themes.css gives it), again whenever the theme or the mode changes. And
// the theme's colour for a check to inspect (blue: its useful items' colour, its progression's where that is a green).
import { mapInspectColour } from '#lib/shared.ts';

const browser = typeof document !== 'undefined';

/** The page's theme and mode as it shows them now (`data-theme`, `data-mode`), followed from the start. */
class PageLook {
  theme = $state(browser ? (document.documentElement.getAttribute('data-theme') ?? 'randogeddon') : 'randogeddon');
  mode = $state(browser ? (document.documentElement.getAttribute('data-mode') ?? 'light') : 'light');

  constructor() {
    if (!browser) return;
    const root = document.documentElement;
    new MutationObserver(() => {
      this.theme = root.getAttribute('data-theme') ?? 'randogeddon';
      this.mode = root.getAttribute('data-mode') ?? 'light';
    }).observe(root, { attributes: true, attributeFilter: ['data-theme', 'data-mode'] });
  }
}

export const pageLook = new PageLook();

/** The palette's colour of a check to inspect (`useful` or `progression`) in the theme shown. */
export function inspectColour(): string {
  return mapInspectColour(pageLook.theme, pageLook.mode);
}

/** A CSS variable's colour as the page has it now ([variable] `--c-accent`); read again with [pageLook]'s changes. */
export function cssColour(variable: string): string {
  // Read so a change of the look draws anew
  void pageLook.theme;
  void pageLook.mode;
  if (!browser) return '#000';
  return getComputedStyle(document.documentElement).getPropertyValue(variable).trim() || '#000';
}
