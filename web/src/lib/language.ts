import { languageOf, type Lang } from './shared/language.ts';

export { languageOf };

/** The language last used in this browser (the old app's key: its login page and the app share it). */
export const LANGUAGE_KEY = 'ap-language';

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
