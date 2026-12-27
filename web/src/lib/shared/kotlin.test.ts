// While shared moves to TypeScript: its answers against the Kotlin library's own, which `:shared-js:assembleWeb` writes
// (shared-js/build/web/compare/, by WriteCompare.kt). Goes with the Kotlin modules.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { fontsCss, themesCss } from './css.ts';
import { LANGUAGES } from './language.ts';
import { texts } from './texts/index.ts';

const folder = new URL('../../../../shared-js/build/web/compare/', import.meta.url);

function kotlins(name: string): string {
  return readFileSync(fileURLToPath(new URL(name, folder)), 'utf8');
}

/** A function's calls: its arguments and what it said. */
type Calls = [unknown[], string][];
type Group = Record<string, string | Calls>;

const FORMATTING = 'formatting';
const compared = JSON.parse(kotlins('texts.json')) as Record<string, Record<string, Group>>;

/** `remainingChoices` and the like: pairs of a code and its words, not calls. */
function isCalls(value: unknown): value is Calls {
  return Array.isArray(value) && value.length > 0 && Array.isArray((value[0] as unknown[])[0]);
}

describe.each(LANGUAGES)('the texts in %s', (lang) => {
  const own = texts(lang) as unknown as Record<string, Record<string, unknown>>;
  const kotlin = compared[lang]!;

  it('are the same groups with the same members', () => {
    const groups = Object.keys(kotlin).filter((name) => name !== FORMATTING);
    const ownGroups = Object.keys(own).filter((name) => typeof own[name] === 'object');
    expect(ownGroups.sort()).toEqual(groups.sort());
    for (const name of groups) expect(Object.keys(own[name]!).sort(), name).toEqual(Object.keys(kotlin[name]!).sort());
  });

  it.each(Object.keys(kotlin))('say the same in %s', (name) => {
    const group = name === FORMATTING ? (own as Record<string, unknown>) : own[name]!;
    let calls = 0;
    for (const [member, said] of Object.entries(kotlin[name]!)) {
      const mine = group[member];
      if (!isCalls(said)) {
        expect(mine, `${name}.${member}`).toEqual(said);
        continue;
      }
      expect(typeof mine, `${name}.${member}`).toBe('function');
      for (const [args, words] of said) {
        const answer = (mine as (...a: unknown[]) => string)(...args);
        // Not `expect` for each: there are tens of thousands
        if (answer !== words) expect(answer, `${name}.${member}(${JSON.stringify(args)})`).toBe(words);
        calls++;
      }
    }
    expect(calls + Object.keys(kotlin[name]!).length).toBeGreaterThan(0);
  });
});

describe('the stylesheets', () => {
  const withoutHead = (css: string) => css.replace(/^\/\*.*\*\/\n/, '');

  it('are the same', () => {
    expect(withoutHead(themesCss())).toBe(kotlins('themes.css'));
    expect(withoutHead(fontsCss())).toBe(kotlins('fonts.css'));
  });
});
