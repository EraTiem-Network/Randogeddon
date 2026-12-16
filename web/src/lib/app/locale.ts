// The language the app shows, as the old app sets it (app/Texts.kt's Languages, page.js' randogeddonTexts): its texts,
// `<html lang>`, the `ap-language` cookie the server words its answers in (the forms' messages, the mails' language
// before a login), and the language kept in this browser for the next visit.
import { i18n } from '#lib/i18n.svelte.ts';
import { browserLanguage, LANGUAGE_KEY, languageOf } from '#lib/language.ts';
import { texts, type Lang } from '#lib/shared.ts';

/** Shows the app in [lang]: its texts, the page's language and the server's cookie (page.js' apply). */
export function showLanguage(lang: Lang) {
  i18n.lang = lang;
  i18n.t = texts(lang);
  document.documentElement.lang = lang;
  const secure = location.protocol === 'https:' ? '; Secure' : '';
  document.cookie = `ap-language=${lang}; path=/; max-age=31536000; SameSite=Lax${secure}`;
}

function keep(lang: Lang | null) {
  try {
    if (lang) localStorage.setItem(LANGUAGE_KEY, lang);
    else localStorage.removeItem(LANGUAGE_KEY);
  } catch {
    // Storage refused: for this page only
  }
}

/** The account's language (`null`: the browser's, which the account follows), kept here (Languages.apply). */
export function applyLanguage(code: string | null) {
  const lang = languageOf(code) ?? browserLanguage() ?? 'en';
  keep(lang);
  showLanguage(lang);
}

/** Chosen on the login page: kept for the next visit (page.js' choose). */
export function chooseLanguage(lang: Lang) {
  keep(lang);
  showLanguage(lang);
}

/** Without a login: the browser's language, nothing kept (Languages.reset). */
export function resetLanguage() {
  keep(null);
  showLanguage(browserLanguage() ?? 'en');
}
