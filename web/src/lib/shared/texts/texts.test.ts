import { describe, expect, it } from 'vitest';
import { PROBLEMS } from '../codes.ts';
import { languageOf } from '../language.ts';
import { texts } from './index.ts';

const en = texts('en');
const de = texts('de');

type Group = Record<string, unknown>;
const GROUPS = Object.keys(en).filter((name) => typeof (en as Group)[name] === 'object') as (keyof typeof en)[];
const group = (t: typeof en, name: string) => (t as unknown as Record<string, Group>)[name]!;

describe('the texts', () => {
  it('have words of their own for every group', () => {
    expect(GROUPS).toContain('account');
    for (const name of GROUPS) expect(group(de, name), name).not.toBe(group(en, name));
  });

  it('take the same values in every language, and none is empty', () => {
    for (const name of GROUPS) {
      for (const [member, words] of Object.entries(group(en, name))) {
        const german = group(de, name)[member];
        expect(typeof german, `${name}.${member}`).toBe(typeof words);
        // A German text that leaves a value out compiles: a function may take fewer
        if (typeof words === 'function') {
          expect((german as () => string).length, `${name}.${member}`).toBe(words.length);
        } else if (typeof words === 'string') {
          expect(words.trim(), `${name}.${member}`).not.toBe('');
          expect((german as string).trim(), `${name}.${member}`).not.toBe('');
        }
      }
    }
  });

  it('have the same marks in every language', () => {
    const marks = (text: string) => (text.match(/\{\w+\}/g) ?? []).sort();
    for (const name of GROUPS) {
      for (const [member, words] of Object.entries(group(en, name))) {
        if (typeof words !== 'string') continue;
        expect(marks(group(de, name)[member] as string), `${name}.${member}`).toEqual(marks(words));
      }
    }
  });

  it('word every refusal in every language, with the same values', () => {
    const keys = [
      'name', 'id', 'address', 'provider', 'roles', 'status', 'reason', 'running', 'limit', 'capacity', 'names', 'ids',
      'version', 'versions', 'slots', 'max', 'sure', 'chance', 'least', 'most', 'suspects', 'slot', 'value', 'days',
      'action', 'file', 'files', 'n', 'game',
    ];
    const args = {
      ...Object.fromEntries(keys.map((key) => [key, `⟦${key}⟧`])), roles: 'manager,support', action: 'RELEASE',
    };
    for (const problem of PROBLEMS) {
      const used = [en, de].map((t) => {
        const text = t.problems.text(problem, args);
        expect(text.trim(), problem).not.toBe('');
        return keys.filter((key) => text.includes(`⟦${key}⟧`));
      });
      expect(used[1], problem).toEqual(used[0]);
    }
  });

  it("leave the logic's words out of a warning without its reason", () => {
    for (const { dashboard } of [en, de]) {
      for (const text of [
        dashboard.availableMismatch(''), dashboard.mismatchBanner(''), dashboard.availableMismatch(' '),
        dashboard.availableMismatchPack(''), dashboard.availableMismatchPack(' '),
      ]) {
        expect(text).not.toMatch(/The logic says|Die Logik sagt|:\s*$|\n$/);
      }
      expect(dashboard.mismatchBanner('Chest B')).toMatch(/Chest B$/);
      expect(dashboard.availableMismatch('Chest B')).toMatch(/Chest B$/);
      expect(dashboard.availableMismatchPack('Chest B')).toMatch(/Chest B$/);
      // The pack's variant says all the plain one says, and more
      expect(dashboard.availableMismatchPack('').startsWith(dashboard.availableMismatch(''))).toBe(true);
      expect(dashboard.availableMismatchPack('').length).toBeGreaterThan(dashboard.availableMismatch('').length);
    }
  });

  it("name only a pack's item grids with cells, and no most without one", () => {
    for (const t of [en, de]) {
      const { itemGrid } = t.trackerPacks;
      const [both, compact, all] = [itemGrid(12, 34), itemGrid(12, 0), itemGrid(0, 34)];
      expect(both).toMatch(/12.*34/);
      expect(compact).toContain('12');
      expect(all).toContain('34');
      expect(compact + all).not.toContain('0');
      expect(Math.max(compact.length, all.length)).toBeLessThan(both.length);
      expect(t.dialogs.itemCount(7, -1)).toBe('7');
      expect(t.dialogs.itemCount(7, 9)).toMatch(/7.*9/);
    }
  });

  it('take a code a newer server may send for the plainest one', () => {
    expect(en.panel.status('new' as never)).toBe(en.panel.status('stopped'));
    expect(en.people.role('new' as never)).toBe(en.people.role('watcher'));
    expect(en.dialogs.mapPackWhy('NEW' as never, true)).toBe(en.dialogs.mapPackWhy(null, true));
  });
});

describe('numbers and times', () => {
  it('are written as the language writes them', () => {
    expect(en.number(12_345)).toBe('12,345');
    expect(de.number(12_345)).toBe('12.345');
    expect(en.number(-1_234_567)).toBe('-1,234,567');
    expect(en.decimal(12.34)).toBe('12.3');
    expect(de.decimal(12.34)).toBe('12,3');
    expect(de.fileSize(90_624)).toBe('88,5 KB');
    const now = 10_000_000_000;
    expect(en.ago(now - 5 * 60_000, now)).toBe('5m ago');
    expect(de.ago(now - 86_400_000, now)).toBe('vor 1 Tag');
    expect(en.ago(null, now)).toBe('never');
    expect(en.duration((4 * 60 + 12) * 60_000)).toBe('4h 12m');
    expect(en.duration(30_000)).toBe('<1m');
  });

  it('name the month as the language does', () => {
    const at = new Date(2026, 10, 14, 8, 17).getTime();
    expect(en.date(at)).toBe('14 Nov 2026, 08:17');
    expect(de.date(at)).toBe('14.11.2026, 08:17');
    expect(en.clock(at)).toBe('08:17');
    expect([en.day(at), de.day(at)]).toEqual(['Sat, 14 Nov 2026', 'Sa., 14.11.2026']);
  });
});

describe('a language', () => {
  it("is found by its code or a browser's tag, else it is English", () => {
    expect([languageOf('de'), languageOf('de-AT'), languageOf('en_US')]).toEqual(['de', 'de', 'en']);
    expect([languageOf('fr'), languageOf(null)]).toEqual([null, null]);
    expect(texts('fr')).toBe(en);
    expect(texts('de-AT')).toBe(de);
  });
});
