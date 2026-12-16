import type { Lang } from './shared.ts';

/** The language last used in this browser (the old app's key: its login page and the app share it). */
export const LANGUAGE_KEY = 'ap-language';

/**
 * A language Randogeddon speaks for a code or a browser's tag (`de-AT`: its first part), `null` for none or one it
 * doesn't speak (Language.of in :shared).
 */
export function languageOf(code: string | null | undefined): Lang | null {
  const main = code?.trim().split('-')[0]?.split('_')[0]?.toLowerCase();
  return main === 'en' || main === 'de' ? main : null;
}

/**
 * The language the app is in, as the old app picks it before a login (its app/Texts.kt): the one last used in this
 * browser, else the browser's first, else English. The account's choice comes with the login (later pages).
 */
export function pickLanguage(): Lang {
  let stored: string | null = null;
  try {
    stored = localStorage.getItem(LANGUAGE_KEY);
  } catch {
    // Storage refused: the browser's
  }
  return languageOf(stored) ?? browserLanguage() ?? 'en';
}

/** The browser's first language, if Randogeddon speaks it. */
export function browserLanguage(): Lang | null {
  return languageOf(navigator.languages?.length ? navigator.languages[0] : navigator.language);
}
