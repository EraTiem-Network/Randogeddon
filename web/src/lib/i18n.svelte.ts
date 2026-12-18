// The language the app is in and its texts (from `@randogeddon/shared`), for every component: the layout sets them
// once the page starts.
import type { Lang, Texts } from './shared.ts';

export const i18n = $state({
  lang: 'en' as Lang,
  t: null as Texts | null,
});

/** The texts now; only read after the layout has set them (it shows nothing before). */
export function t(): Texts {
  if (!i18n.t) throw new Error('texts read before the layout set them');
  return i18n.t;
}
