// *Your account*: what it shows, its choices, its requests, and what this browser keeps of the person
import {
  AUTO_DELETES,
  type AutoDelete,
  FONT_SCOPES,
  THEME_GROUPS,
  THEME_MODES,
  type Theme,
  THEMES,
} from './codes.ts';
import { body, boolean, decode, type Decoded, integer, list, nullable, object, oneOf, or, string } from './json.ts';
import { LANGUAGE, LANGUAGES, languageOf } from './language.ts';
import { userNameProblem } from './names.ts';
import type { Option } from './option.ts';
import type { Texts } from './texts/index.ts';
import { DEFAULT_THEME, isTheme, LOOKS } from './themes.ts';

/** The user's own account (`GET /api/account`). */
const account = object({
  id: string,
  name: string,
  email: nullable(string),
  /** A new address waiting for its confirmation. */
  pendingEmail: nullable(string),
  autoDelete: or(oneOf(AUTO_DELETES), 'never'),
  /** When it deletes itself, as of now; `null`: not planned. */
  deletesAt: nullable(integer),
  administrator: or(boolean, false),
  twoFactor: or(boolean, false),
  recoveryCodesLeft: or(integer, 0),
  /** The provider they log in through, and its page where they change their account. */
  singleSignOn: nullable(string),
  singleSignOnAccount: nullable(string),
  language: nullable(oneOf(LANGUAGES)),
  /** Its avatar's hash; `null`: none. */
  avatar: nullable(string),
  /** Whether it can upload one: not on this server (`off`), or an Administrator keeps it from that (`blocked`). */
  avatarUpload: or(oneOf(['on', 'off', 'blocked']), 'off'),
});
export type Account = Decoded<typeof account>;

export function decodeAccount(json: string): Account | null {
  return decode(account, json);
}

/** By its code; an unknown one: never. */
export function autoDeleteOf(code: string): AutoDelete {
  return AUTO_DELETES.find((one) => one === code) ?? 'never';
}

/** The line under the deletion's choice: never, not while a session runs, or when. */
export function deletionLine(t: Texts, { autoDelete, deletesAt }: Account): string {
  if (autoDelete === 'never') return t.account.staysUntilChanged;
  return deletesAt === null ? t.account.notWhileRunning : t.account.deletesOn(t.date(deletesAt));
}

export function autoDeleteChoices(t: Texts): Option[] {
  return AUTO_DELETES.map((code) => ({ value: code, label: t.account.autoDelete(code) }));
}

/** Every language by its code and its name in itself. */
export function languages(): Option[] {
  return LANGUAGES.map((code) => ({ value: code, label: LANGUAGE[code].label }));
}

/** The language's choices: automatic (empty value; the browser speaks `browser` now), then each language. */
export function languageChoices(t: Texts, browser: string): Option[] {
  return [{ value: '', label: t.account.automatic(languageOf(browser) ?? 'en') }, ...languages()];
}

const ORIGINAL_FONT = 'original';
const themeOf = (code: string): Theme => (isTheme(code) ? code : DEFAULT_THEME);

/** The font's choices with `theme`: the theme's own (empty value), the original, and each theme's that brings one. */
export function fontChoices(t: Texts, theme: string): Option[] {
  return [
    { value: '', label: t.account.fontOfTheme(LOOKS[themeOf(theme)].font?.family ?? null) },
    { value: ORIGINAL_FONT, label: t.account.fontOriginal },
    ...THEMES.flatMap((code) => {
      const font = LOOKS[code].font;
      return font ? [{ value: code, label: t.account.fontOf(t.account.theme(code), font.family) }] : [];
    }),
  ];
}

/** Where the font shows is offered: a font shows with `theme` for `font` (`null`: the theme's). */
export function fontScopeOffered(theme: string, font: string | null): boolean {
  if (font === ORIGINAL_FONT) return false;
  // An unknown choice counts as none
  return (isTheme(font) && LOOKS[font].font !== null) || LOOKS[themeOf(theme)].font !== null;
}

/** The theme cards by group, in their order. */
export interface ThemeCards {
  title: string;
  themes: Theme[];
}

export function themeGroups(t: Texts): ThemeCards[] {
  return THEME_GROUPS.map((group) => ({
    title: t.account.themeGroup(group),
    themes: THEMES.filter((theme) => LOOKS[theme].group === group),
  }));
}

/** A theme's colours for its card (`#rrggbb`): its page, panel, text and the six item colours. */
export interface Swatch {
  background: string;
  panel: string;
  border: string;
  text: string;
  muted: string;
  brandStart: string;
  brandEnd: string;
  /** Progression, useful, trap, ok, warn, key. */
  colors: string[];
}

export function themeSwatch(theme: string, dark: boolean): Swatch {
  const c = LOOKS[themeOf(theme)][dark ? 'dark' : 'light'];
  const { background, panel, border, text, muted, brandStart, brandEnd } = c;
  return {
    background, panel, border, text, muted, brandStart, brandEnd,
    colors: [c.progression, c.useful, c.trap, c.ok, c.warn, c.key],
  };
}

/** What's wrong with the `name` typed (the account's is `current`); `null`: nothing, or unchanged. */
export function nameProblem(t: Texts, name: string, current: string): string | null {
  const problem = name === current ? null : userNameProblem(name.trim());
  return problem && t.problems.text(problem, {});
}

/** The name typed can be saved: changed, and nothing wrong with it. */
export function nameReady(name: string, current: string): boolean {
  return name.trim() !== current && userNameProblem(name.trim()) === null;
}

/** A Randogeddon Bridge key (`GET /api/account/bridge-keys`). */
const bridgeKey = object({ id: string, createdAt: integer, lastUsedAt: nullable(integer), expiresAt: integer });

export interface BridgeKey {
  id: string;
  /** When it was made, last used and until when it works. */
  line(t: Texts): string;
}

export function decodeBridgeKeys(json: string): BridgeKey[] | null {
  return (
    decode(list(bridgeKey), json)?.map(({ id, createdAt, lastUsedAt, expiresAt }) => ({
      id,
      line: (t) =>
        t.account.bridgeKey(t.date(createdAt), lastUsedAt === null ? null : t.date(lastUsedAt), t.date(expiresAt)),
    })) ?? null
  );
}

const TIME_ZONE_MAX = 64;

/** The browser's time zone to tell the account, which has `account`; `null`: nothing to tell. */
export function timeZoneToTell(browser: string | null | undefined, account: string | null): string | null {
  const name = browser ?? '';
  return name.trim() !== '' && name.length <= TIME_ZONE_MAX && name !== account ? name : null;
}

/**
 * What this browser keeps of the person using it that goes without a login, besides the theme, the font and the
 * language (the account's, set again by the next login). The next person on the browser starts fresh.
 */
const FORGOTTEN_SETTINGS = [
  'ap-feed-visible', 'ap-feed-position', 'ap-feed-pinned', 'ap-feed-folded', 'ap-feed-at', 'ap-people-sort',
  'ap-people-me-first', 'ap-moment-sound',
  'ap-bridge',
  'ap-map-links', 'ap-map-items', 'ap-items-layout', 'ap-map-autofit', 'ap-map-view', 'ap-map-source', 'ap-map-logic',
  'ap-map-follow',
  'ap-hint-pick',
];

export function forgottenSettings(): string[] {
  return FORGOTTEN_SETTINGS;
}

/** The hash of the avatar just uploaded (`POST /api/account/avatar`). */
export function decodeAvatar(json: string): string | null {
  return decode(object({ avatar: string }), json)?.avatar ?? null;
}

export const avatarBody = (base64: string) => body({ base64 });
export const nameBody = (name: string) => body({ name });
export const emailBody = (email: string) => body({ email });
export const passwordChangeBody = (current: string, password: string) => body({ current, password });
export const autoDeleteBody = (autoDelete: string) => body({ autoDelete: autoDeleteOf(autoDelete) });
export const timeZoneBody = (zone: string) => body({ zone });

/** `code` if it is one of `codes`, else none. */
const known = (codes: readonly string[], code: string | null) => (code !== null && codes.includes(code) ? code : null);

/** The account's language; `null`: the browser's. */
export const languageBody = (language: string | null) => body({ language: known(LANGUAGES, language) });
/** The account's theme and mode; `null`: the default theme, automatic. */
export const themeBody = (theme: string | null, mode: string | null) =>
  body({ theme: known(THEMES, theme), mode: known(THEME_MODES, mode) });
/** The account's font (`null`: the theme's) and where it shows. */
export const fontBody = (font: string | null, scope: string) =>
  body({ font, scope: known(FONT_SCOPES, scope) ?? 'auto' });
