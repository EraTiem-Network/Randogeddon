// The languages Randogeddon speaks

/** By its code (stored with the account, in the API and in the browser). */
export const LANGUAGES = ['en', 'de'] as const;
export type Lang = (typeof LANGUAGES)[number];

export interface LanguageInfo {
  /** For formatting dates. */
  tag: string;
  /** Its dates name the month in digits: `14.11.2026, 08:17`, not `14 Nov 2026, 08:17`. */
  numericDates: boolean;
  /** Its name in itself, for the choice. */
  label: string;
}

export const LANGUAGE: Record<Lang, LanguageInfo> = {
  en: { tag: 'en-GB', numericDates: false, label: 'English' },
  de: { tag: 'de-DE', numericDates: true, label: 'Deutsch' },
};

/** By a code or a browser's tag (`de-AT`: its first part); `null` for none or one Randogeddon doesn't speak. */
export function languageOf(code: string | null | undefined): Lang | null {
  const main = code?.trim().split(/[-_]/)[0]?.toLowerCase();
  return LANGUAGES.find((lang) => lang === main) ?? null;
}
