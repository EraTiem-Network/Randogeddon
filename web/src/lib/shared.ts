// What the app takes from `@randogeddon/shared` (:shared compiled to JavaScript by the Gradle module shared-js): the
// one place for texts, themes and their logic. Read here, in one place, into the shapes the app uses, so a change of
// the library's shape is a change of this file only.
import * as shared from '@randogeddon/shared';
import type { ThemeMode } from './theme-head.ts';

/** A language Randogeddon speaks (Language.kt). */
export type Lang = 'en' | 'de';

/** A theme as the pickers show it. */
export interface ThemeInfo {
  /** Its code: its id in themes.css and in `ap-theme`. */
  id: string;
  /** Its name in English and in German. */
  name: Record<Lang, string>;
  /** Its font's family (`null`: the original's). */
  family: string | null;
  /** A display font (a pixel font): headings only, unless the account says otherwise. */
  display: boolean;
  /** How large its font is drawn against the original at the same size. */
  scale: number;
}

// The library as this file reads it: loosely, every field checked where it is used
type Loose = Record<string, unknown>;
const lib = shared as unknown as Loose;

function call(name: string, ...args: unknown[]): unknown {
  const fn = lib[name];
  if (typeof fn !== 'function') throw new Error(`@randogeddon/shared has no ${name}()`);
  return (fn as (...a: unknown[]) => unknown)(...args);
}

function text(value: unknown): string | null {
  return typeof value === 'string' ? value : null;
}

/** Shared's version: the app's (Kotlin exports a top-level property of an ES module as an object with `get()`). */
export const version: string = (() => {
  const v = lib.version as unknown;
  if (typeof v === 'string') return v;
  const get = (v as { get?: unknown } | undefined)?.get;
  return typeof get === 'function' ? (text(get.call(v)) ?? '') : '';
})();

/** Every theme, in the order they are offered in (Theme.kt's). */
export function themes(): ThemeInfo[] {
  const list = call('themes');
  return Array.from(list as ArrayLike<Loose>, (theme) => {
    const names = (theme.name ?? theme.names ?? {}) as Loose;
    const id = text(theme.id) ?? text(theme.code) ?? '';
    return {
      id,
      name: {
        en: text(theme.nameEn) ?? text(names.en) ?? id,
        de: text(theme.nameDe) ?? text(names.de) ?? id,
      },
      family: text(theme.fontFamily) ?? text(theme.family) ?? null,
      display: theme.fontDisplay === true || theme.display === true,
      scale: typeof theme.fontScale === 'number' ? theme.fontScale : typeof theme.scale === 'number' ? theme.scale : 1,
    };
  });
}

/** The next mode for the mode button: light, dark, automatic, light, … */
export function nextMode(mode: ThemeMode): ThemeMode {
  const next = call('nextMode', mode);
  return next === 'light' || next === 'dark' || next === 'auto' ? next : 'auto';
}

/**
 * The texts the app shows, in [lang]: Texts.kt's groups and members by their names (`t.account.modeLabel`,
 * `t.account.mode('dark')`). What the library doesn't have (yet) reads as its own path, so a gap shows on the page.
 */
export interface Texts {
  common: { search: string; nothingFound: string };
  account: {
    appearanceTitle: string;
    /** A theme's name, by its code. */
    theme(code: string): string;
    modeLabel: string;
    mode(mode: ThemeMode): string;
  };
  dialogs: { close: string };
  /** The new app's own words while it is built. */
  next: { building: string };
}

export function texts(lang: Lang): Texts {
  const all = call('texts', lang) as Loose;
  const group = (name: string): Loose => (all[name] as Loose | undefined) ?? {};
  const word = (name: string, member: string): string => text(group(name)[member]) ?? `${name}.${member}`;
  const fn =
    (name: string, member: string) =>
    (...args: unknown[]): string => {
      const owner = group(name);
      const f = owner[member];
      // Called on its group: a Kotlin object's member may need it as `this`
      if (typeof f !== 'function') return `${name}.${member}`;
      return String((f as (...a: unknown[]) => unknown).apply(owner, args));
    };
  return {
    common: { search: word('common', 'search'), nothingFound: word('common', 'nothingFound') },
    account: {
      appearanceTitle: word('account', 'appearanceTitle'),
      theme: fn('account', 'theme'),
      modeLabel: word('account', 'modeLabel'),
      mode: fn('account', 'mode'),
    },
    dialogs: { close: word('dialogs', 'close') },
    next: { building: word('next', 'building') },
  };
}
