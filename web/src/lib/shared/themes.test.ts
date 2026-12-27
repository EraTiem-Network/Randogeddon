// Every theme stays readable: at least as the default one (which meets WCAG for text, and keeps the coral and amber
// accents a little below it where they are dots and pills). And its files are there.
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { THEME_GROUPS, THEMES } from './codes.ts';
import { cssColours, cssVariable, fontFiles, themesCss } from './css.ts';
import { DEFAULT_THEME, isTheme, LOOKS, nextMode, type ThemeColours } from './themes.ts';

const shared = (path: string) => fileURLToPath(new URL(`../../../static/shared/${path}`, import.meta.url));
const channels = (colour: string) => [1, 3, 5].map((at) => parseInt(colour.slice(at, at + 2), 16));

function luminance(colour: string): number {
  const [r, g, b] = channels(colour).map((c) => {
    const v = c / 255;
    return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
  }) as [number, number, number];
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

function contrast(a: string, b: string): number {
  const [lo, hi] = [luminance(a), luminance(b)].sort((x, y) => x - y) as [number, number];
  return (hi + 0.05) / (lo + 0.05);
}

function distance(a: string, b: string): number {
  const other = channels(b);
  return Math.hypot(...channels(a).map((c, i) => c - other[i]!));
}

const palettes = THEMES.flatMap((theme): [string, ThemeColours][] => [
  [`${theme} light`, LOOKS[theme].light],
  [`${theme} dark`, LOOKS[theme].dark],
]);

describe.each(palettes)('the palette of %s', (_, p) => {
  it('is whole, in hex', () => {
    expect(p.hues.length).toBeGreaterThanOrEqual(6);
    for (const [name, colour] of cssColours(p)) {
      expect(name).toMatch(/^--c(-[a-z0-9]+)+$/);
      expect(colour, name).toMatch(/^#[0-9a-f]{6}([0-9a-f]{2})?$/);
    }
  });

  it('has readable text', () => {
    for (const surface of [p.background, p.panel]) {
      expect(contrast(p.text, surface)).toBeGreaterThanOrEqual(7);
      expect(contrast(p.muted, surface)).toBeGreaterThanOrEqual(4.5);
    }
    expect(contrast(p.onBrand, p.brandEnd)).toBeGreaterThanOrEqual(3);
    // The top card's text spans the whole gradient (the default's coral start: 2.6)
    expect(contrast(p.onBrand, p.brandStart)).toBeGreaterThanOrEqual(2.5);
    // The accent is small text on the panel too (the small buttons; the default's: 4.3)
    expect(contrast(p.brandEnd, p.panel)).toBeGreaterThanOrEqual(4);
  });

  it('shows items and states on the panel, told apart at a glance', () => {
    const items = [p.progression, p.useful, p.trap];
    const states = [p.ok, p.warn, p.key, p.locked];
    for (const colour of items) expect(contrast(colour, p.panel)).toBeGreaterThanOrEqual(3);
    for (const colour of states) expect(contrast(colour, p.panel)).toBeGreaterThanOrEqual(2.2);
    // The default's closest: warn and key, 25 in the dark
    const all = [...items, ...states];
    all.forEach((a, i) => all.slice(i + 1).forEach((b) => expect(distance(a, b)).toBeGreaterThanOrEqual(20)));
  });
});

describe('the themes', () => {
  it("have a code that fits its column, a group's together, Randogeddon's own first", () => {
    for (const theme of THEMES) expect(theme).toMatch(/^[a-z0-9-]{1,16}$/);
    const runs = THEMES.map((theme) => LOOKS[theme].group).filter((group, i, all) => group !== all[i - 1]);
    expect(runs).toEqual(THEME_GROUPS);
    expect(LOOKS[DEFAULT_THEME].group).toBe('own');
  });

  it('bring a font with its files and its licence, all but the default', () => {
    expect(LOOKS[DEFAULT_THEME].font).toBeNull();
    const files = THEMES.flatMap(fontFiles).map(({ file }) => file);
    for (const file of files) expect(statSync(shared(file)).size, file).toBeGreaterThan(10_000);
    // No file lying around that nobody loads
    const there = readdirSync(shared('fonts')).filter((name) => name.endsWith('.ttf'));
    expect(there.map((name) => `fonts/${name}`).sort()).toEqual([...files].sort());
    for (const theme of THEMES.filter((one) => one !== DEFAULT_THEME)) {
      const licence = shared(`fonts/licences/${LOOKS[theme].font!.family}.txt`);
      expect(existsSync(licence) && statSync(licence).size > 1000, licence).toBe(true);
    }
    // The pixel fonts and the wide one are for headings
    expect(THEMES.filter((theme) => LOOKS[theme].font?.display)).toEqual(['nes', 'snes', 'ps2']);
  });

  it('are CSS by their code and mode', () => {
    expect(cssVariable('panelAlt')).toBe('--c-panel-alt');
    const css = themesCss();
    expect(css).toContain(
      ':root[data-theme="randogeddon"][data-mode="light"] {\n  color-scheme: light;\n  --c-background: #f5f4fa;',
    );
    expect(css).toContain(
      ':root[data-theme="nes"] {\n  --font-theme: "Press Start 2P", "Roboto", sans-serif;\n  --font-theme-scale: 0.75;',
    );
    expect(css.match(/\[data-mode="(light|dark)"\]/g)).toHaveLength(THEMES.length * 2);
  });

  it('are known by their code, and the mode button goes round', () => {
    expect([isTheme('ocean'), isTheme('nope'), isTheme(null)]).toEqual([true, false, false]);
    expect(['light', 'dark', 'auto', 'sideways'].map(nextMode)).toEqual(['dark', 'auto', 'light', 'light']);
  });

  it("look in the bridge as here (GET /bridge/info, the tracker's bridge-looks.json)", () => {
    const file = fileURLToPath(new URL('../../../../elixir/apps/tracker/priv/bridge-looks.json', import.meta.url));
    type Look = Record<'light' | 'dark', Record<string, string>> & { font: Record<string, unknown> | null };
    const looks = JSON.parse(readFileSync(file, 'utf8')) as Record<string, Look>;
    expect(Object.keys(looks).sort()).toEqual([...THEMES].sort());
    for (const theme of THEMES) {
      const { light, dark, font } = LOOKS[theme];
      expect(light, theme).toMatchObject(looks[theme]!.light);
      expect(dark, theme).toMatchObject(looks[theme]!.dark);
      if (font) expect(font, theme).toMatchObject(looks[theme]!.font!);
      else expect(looks[theme]!.font, theme).toBeNull();
    }
  });
});
