// The themes as CSS: themes.css (every theme's colours and font) and fonts.css (their @font-face), written into
// static/shared/ by scripts/styles.ts.
import { THEMES, type Theme } from './codes.ts';
import { LOOKS, ORIGINAL_FONT_FAMILY, type ThemeColours } from './themes.ts';

/** `panelAlt` -> `--c-panel-alt`. */
export function cssVariable(property: string): string {
  return '--c-' + property.replace(/([a-z0-9])([A-Z])/g, '$1-$2').toLowerCase();
}

/** Every colour of `palette` by its CSS variable; the hues as `--c-hue-0` … `--c-hue-7`. */
export function cssColours(palette: ThemeColours): [string, string][] {
  const { hues, ...colours } = palette;
  return [
    ...Object.entries(colours).map(([name, colour]): [string, string] => [cssVariable(name), colour]),
    ...hues.map((colour, i): [string, string] => [`--c-hue-${i}`, colour]),
  ];
}

/** `theme`'s font with what stands in while it loads: the original, then the browser's own. */
export function cssFontStack(theme: Theme): string {
  const family = LOOKS[theme].font?.family;
  return [...(family ? [`"${family}"`] : []), `"${ORIGINAL_FONT_FAMILY}"`, 'sans-serif'].join(', ');
}

/** Its files under `fonts/`: the regular one, and the bold one if it has a bold of its own. */
export function fontFiles(theme: Theme): { file: string; weight: number }[] {
  const font = LOOKS[theme].font;
  if (!font) return [];
  const regular = { file: `fonts/${theme}-regular.ttf`, weight: 400 };
  return font.bold ? [regular, { file: `fonts/${theme}-bold.ttf`, weight: 700 }] : [regular];
}

/**
 * `themes.css`: per theme its font (`--font-theme`, and `--font-theme-scale`: how large it is drawn against the
 * original), and per theme and mode its colours, on `:root[data-theme][data-mode]`.
 */
export function themesCss(): string {
  const blocks = THEMES.map((theme) => {
    const look = LOOKS[theme];
    const modes = (['light', 'dark'] as const).map((mode) => {
      const colours = cssColours(look[mode]).map(([name, colour]) => `  ${name}: ${colour};\n`);
      return `:root[data-theme="${theme}"][data-mode="${mode}"] {\n  color-scheme: ${mode};\n${colours.join('')}}\n`;
    });
    return (
      `\n:root[data-theme="${theme}"] {\n  --font-theme: ${cssFontStack(theme)};\n` +
      `  --font-theme-scale: ${look.font?.scale ?? 1};\n}\n${modes.join('')}`
    );
  });
  return `/* Every theme's colours and font: src/lib/shared/themes.ts by scripts/styles.ts. */\n${blocks.join('')}`;
}

/** `fonts.css`: the `@font-face` of every theme that brings a font. The default theme's is the app's own. */
export function fontsCss(): string {
  const faces = THEMES.flatMap((theme) =>
    fontFiles(theme).map(
      ({ file, weight }) =>
        `\n@font-face {\n  font-family: "${LOOKS[theme].font!.family}";\n  src: url("${file}") format("truetype");\n` +
        `  font-weight: ${weight};\n  font-style: normal;\n  font-display: swap;\n}\n`,
    ),
  );
  return `/* The themes' fonts, made of src/lib/shared/themes.ts by scripts/styles.ts. */\n${faces.join('')}`;
}
