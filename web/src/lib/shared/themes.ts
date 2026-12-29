// The themes: their fonts and their light and dark colours. themes.css and fonts.css are made of them (css.ts, written
// into static/shared/ by scripts/styles.ts), so a colour is changed here only.
import { THEMES, THEME_MODES, type Theme, type ThemeGroup, type ThemeMode } from './codes.ts';

/**
 * One palette, as CSS colours (`#rrggbb`, `#rrggbbaa`). `onBrand`: text and icons on the brand gradient and the accent;
 * `liveDot`/`offlineDot`: the top card's state.
 */
export interface ThemeColours {
  background: string;
  panel: string;
  panelAlt: string;
  border: string;
  text: string;
  muted: string;
  brandStart: string;
  brandEnd: string;
  onBrand: string;
  progression: string;
  useful: string;
  trap: string;
  ok: string;
  warn: string;
  key: string;
  locked: string;
  barBackground: string;
  shadow: string;
  liveDot: string;
  offlineDot: string;
  /** Avatar and game chip colours, picked by a stable hash of the name. */
  hues: readonly string[];
}

/**
 * The font a theme brings: its family's name (for the licences' list too), and its files among the app's static files
 * (`fonts/<the theme's code>-regular.ttf`, and `-bold.ttf` if it has a bold of its own; made by `scripts/fonts.py`).
 * All are free to ship (SIL OFL or Apache 2.0).
 */
export interface ThemeFont {
  family: string;
  /** Hard to read small (a pixel font, a wide techno one): for headings only, unless the account says otherwise. */
  display: boolean;
  /** Whether it has a bold of its own (else the browser makes one). */
  bold: boolean;
  /** How large it is drawn against the original at the same size: a font with wide, tall letters is drawn smaller. */
  scale: number;
}

export interface ThemeLook {
  group: ThemeGroup;
  /** `null`: none of its own, the original. */
  font: ThemeFont | null;
  light: ThemeColours;
  dark: ThemeColours;
}

export const DEFAULT_THEME: Theme = 'randogeddon';
export const DEFAULT_MODE: ThemeMode = 'auto';

/**
 * The font the default theme draws with, and every other theme's after its own (Roboto Regular 2.137, the face of the
 * first web app; the browser makes its bold).
 */
export const ORIGINAL_FONT_FAMILY = 'Roboto';

function font(family: string, options: Partial<Omit<ThemeFont, 'family'>> = {}): ThemeFont {
  return { family, display: false, bold: true, scale: 1, ...options };
}

/** Every theme's look, by its code. The fonts of the console themes go with each console's look; none is its own. */
export const LOOKS: Record<Theme, ThemeLook> = {
  // Calm surfaces, vivid accents: the coral → violet brand gradient.
  randogeddon: {
    group: 'own',
    font: null,
    light: {
      background: '#f5f4fa', panel: '#ffffff', panelAlt: '#f7f6fc', border: '#e7e4f0', text: '#1b1a2b',
      muted: '#6c6a80', brandStart: '#ff7a45', brandEnd: '#7c5cff', onBrand: '#ffffff', progression: '#7c5cff',
      useful: '#2e90fa', trap: '#f04438', ok: '#12b76a', warn: '#f79009', key: '#dc9a06', locked: '#8a8aa3',
      barBackground: '#ece9f5', shadow: '#2b22601a', liveDot: '#6cf0a9', offlineDot: '#ffb4a8',
      hues: ['#ff7a45', '#7c5cff', '#12b76a', '#2e90fa', '#e0409a', '#0ba5ec', '#f79009', '#6172f3'],
    },
    dark: {
      background: '#07070c', panel: '#101118', panelAlt: '#171821', border: '#22232f', text: '#e9e8f2',
      muted: '#8d8ba3', brandStart: '#ff7a4d', brandEnd: '#8e72ff', onBrand: '#ffffff', progression: '#a48fff',
      useful: '#53b1fd', trap: '#f97066', ok: '#32d583', warn: '#fdb022', key: '#fac515', locked: '#8e8ca8',
      barBackground: '#22232f', shadow: '#00000066', liveDot: '#6cf0a9', offlineDot: '#ffb4a8',
      hues: ['#ff8a5c', '#9b83ff', '#32d583', '#53b1fd', '#f670c7', '#36bffa', '#fdb022', '#8098f9'],
    },
  },
  // Ocean: teal → blue, cool blue-grey surfaces.
  ocean: {
    group: 'own',
    font: font('Mulish'),
    light: {
      background: '#f2f7fa', panel: '#ffffff', panelAlt: '#f5fafc', border: '#dce8ef', text: '#0f2233',
      muted: '#55697a', brandStart: '#0ea5a4', brandEnd: '#2563eb', onBrand: '#ffffff', progression: '#4f46e5',
      useful: '#0e7490', trap: '#e11d48', ok: '#059669', warn: '#d97706', key: '#ca8a04', locked: '#7c8a99',
      barBackground: '#e3edf3', shadow: '#0f2a441a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#0ea5a4', '#2563eb', '#0891b2', '#4f46e5', '#059669', '#0284c7', '#d97706', '#7c3aed'],
    },
    dark: {
      background: '#04111a', panel: '#0b1b27', panelAlt: '#102331', border: '#1c3343', text: '#e3f1f8',
      muted: '#8ba3b3', brandStart: '#0d9488', brandEnd: '#3b82f6', onBrand: '#ffffff', progression: '#818cf8',
      useful: '#22d3ee', trap: '#fb7185', ok: '#34d399', warn: '#fbbf24', key: '#fde047', locked: '#8fa3b3',
      barBackground: '#1c3343', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#2dd4bf', '#60a5fa', '#22d3ee', '#818cf8', '#34d399', '#38bdf8', '#fbbf24', '#a78bfa'],
    },
  },
  // Forest: lime → green, warm green-grey surfaces.
  forest: {
    group: 'own',
    font: font('Roboto Slab'),
    light: {
      background: '#f4f7f2', panel: '#ffffff', panelAlt: '#f7faf5', border: '#dde7d8', text: '#14231a',
      muted: '#56685c', brandStart: '#65a30d', brandEnd: '#15803d', onBrand: '#ffffff', progression: '#9333ea',
      useful: '#0e7490', trap: '#dc2626', ok: '#166534', warn: '#ca8a04', key: '#a16207', locked: '#7d8b80',
      barBackground: '#e6eee2', shadow: '#14301c1a', liveDot: '#b9f27a', offlineDot: '#ffb4a8',
      hues: ['#15803d', '#65a30d', '#0e7490', '#9333ea', '#ca8a04', '#0d9488', '#b45309', '#4d7c0f'],
    },
    dark: {
      background: '#08110b', panel: '#0f1a13', panelAlt: '#142219', border: '#213326', text: '#e6f2e8',
      muted: '#8fa596', brandStart: '#a3e635', brandEnd: '#22c55e', onBrand: '#08110b', progression: '#c084fc',
      useful: '#22d3ee', trap: '#f87171', ok: '#4ade80', warn: '#facc15', key: '#fde68a', locked: '#94a89a',
      barBackground: '#213326', shadow: '#00000066', liveDot: '#b9f27a', offlineDot: '#ffb4a8',
      hues: ['#4ade80', '#a3e635', '#22d3ee', '#c084fc', '#facc15', '#2dd4bf', '#fb923c', '#86efac'],
    },
  },
  // Ember: red → amber, warm surfaces; dark text on the brand.
  ember: {
    group: 'own',
    font: font('Alegreya Sans'),
    light: {
      background: '#fbf6f2', panel: '#ffffff', panelAlt: '#fdf8f4', border: '#efe1d6', text: '#2a1710',
      muted: '#6e5a50', brandStart: '#dc2626', brandEnd: '#c2570a', onBrand: '#ffffff', progression: '#7c3aed',
      useful: '#2563eb', trap: '#b91c1c', ok: '#15803d', warn: '#c2410c', key: '#b45309', locked: '#8b7b72',
      barBackground: '#f3e6dc', shadow: '#3a1c101a', liveDot: '#ffd27a', offlineDot: '#ffb4a8',
      hues: ['#dc2626', '#f59e0b', '#ea580c', '#b45309', '#e11d48', '#d97706', '#7c3aed', '#2563eb'],
    },
    dark: {
      background: '#120a07', panel: '#1c120d', panelAlt: '#241812', border: '#36251c', text: '#f6e9e1',
      muted: '#a89184', brandStart: '#f87171', brandEnd: '#fbbf24', onBrand: '#1f1206', progression: '#c4b5fd',
      useful: '#93c5fd', trap: '#f87171', ok: '#4ade80', warn: '#fb923c', key: '#fcd34d', locked: '#a8978c',
      barBackground: '#36251c', shadow: '#00000066', liveDot: '#ffd27a', offlineDot: '#ffb4a8',
      hues: ['#f87171', '#fbbf24', '#fb923c', '#fcd34d', '#fda4af', '#f59e0b', '#c4b5fd', '#93c5fd'],
    },
  },
  // High contrast: black and white, strong borders, deep item colours.
  contrast: {
    group: 'own',
    font: font('Atkinson Hyperlegible'),
    light: {
      background: '#ffffff', panel: '#ffffff', panelAlt: '#f2f2f2', border: '#000000', text: '#000000',
      muted: '#3a3a3a', brandStart: '#000000', brandEnd: '#1a1a1a', onBrand: '#ffffff', progression: '#5b21b6',
      useful: '#0b4fd8', trap: '#b00020', ok: '#0a6b2e', warn: '#8a4b00', key: '#6b5000', locked: '#4a4a4a',
      barBackground: '#d9d9d9', shadow: '#00000033', liveDot: '#00c853', offlineDot: '#ff5252',
      hues: ['#000000', '#0b4fd8', '#b00020', '#0a6b2e', '#5b21b6', '#8a4b00', '#006064', '#6b5000'],
    },
    dark: {
      background: '#000000', panel: '#000000', panelAlt: '#121212', border: '#ffffff', text: '#ffffff',
      muted: '#cfcfcf', brandStart: '#ffffff', brandEnd: '#e6e6e6', onBrand: '#000000', progression: '#c9b8ff',
      useful: '#8cc8ff', trap: '#ff8a8a', ok: '#7cffa0', warn: '#ffc870', key: '#ffeb70', locked: '#bdbdbd',
      barBackground: '#333333', shadow: '#00000000', liveDot: '#00e676', offlineDot: '#ff5252',
      hues: ['#ffffff', '#8cc8ff', '#ff8a8a', '#7cffa0', '#c9b8ff', '#ffc870', '#80deea', '#ffeb70'],
    },
  },
  // Midnight: deep indigo and navy, cyan to violet.
  midnight: {
    group: 'own',
    font: font('Space Grotesk'),
    light: {
      background: '#f1f2fa', panel: '#ffffff', panelAlt: '#f5f6fc', border: '#d9dcee', text: '#12143a',
      muted: '#555a85', brandStart: '#0891b2', brandEnd: '#5b3fd9', onBrand: '#ffffff', progression: '#5b3fd9',
      useful: '#0e7490', trap: '#e03131', ok: '#2b8a3e', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e4e6f4', shadow: '#12143a1a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#0891b2', '#5b3fd9', '#5b3fd9', '#0e7490', '#2b8a3e', '#e8590c', '#e03131', '#b8860b'],
    },
    dark: {
      background: '#070818', panel: '#0f1126', panelAlt: '#151833', border: '#252a52', text: '#e8eafb',
      muted: '#9499c7', brandStart: '#22d3ee', brandEnd: '#8b7bff', onBrand: '#070818', progression: '#b3a6ff',
      useful: '#38bdf8', trap: '#ff6b6b', ok: '#51cf66', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#252a52', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#22d3ee', '#8b7bff', '#b3a6ff', '#38bdf8', '#51cf66', '#ff922b', '#ff6b6b', '#fcc419'],
    },
  },
  // Sakura: soft pink and plum, rose.
  sakura: {
    group: 'own',
    font: font('Varela Round', { bold: false }),
    light: {
      background: '#fbf3f6', panel: '#ffffff', panelAlt: '#fdf7f9', border: '#f0dce4', text: '#2e1522',
      muted: '#7a5466', brandStart: '#f06595', brandEnd: '#c2255c', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#1971c2', trap: '#d9480f', ok: '#2b8a3e', warn: '#b45309', key: '#8d6e00', locked: '#868686',
      barBackground: '#f5e6ec', shadow: '#2e15221a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#f06595', '#c2255c', '#6741d9', '#1971c2', '#2b8a3e', '#b45309', '#d9480f', '#8d6e00'],
    },
    dark: {
      background: '#160b11', panel: '#21121a', panelAlt: '#2a1822', border: '#402534', text: '#fbeaf1',
      muted: '#c49bae', brandStart: '#ffa8c5', brandEnd: '#f783ac', onBrand: '#160b11', progression: '#a78bfa',
      useful: '#4dabf7', trap: '#ff8a5c', ok: '#51cf66', warn: '#e8a33d', key: '#ffe066', locked: '#9e9e9e',
      barBackground: '#402534', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#ffa8c5', '#f783ac', '#a78bfa', '#4dabf7', '#51cf66', '#e8a33d', '#ff8a5c', '#ffe066'],
    },
  },
  // Terminal: green phosphor on near-black; in the light, ink on pale green.
  terminal: {
    group: 'own',
    font: font('JetBrains Mono'),
    light: {
      background: '#eef5ec', panel: '#fafdf9', panelAlt: '#f2f8f0', border: '#d3e2cf', text: '#0e2412',
      muted: '#4a6350', brandStart: '#2f9e44', brandEnd: '#1b6e2b', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#1971c2', trap: '#e03131', ok: '#1b6e2b', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e0ecdd', shadow: '#0e24121a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#2f9e44', '#1b6e2b', '#6741d9', '#1971c2', '#1b6e2b', '#e8590c', '#e03131', '#b8860b'],
    },
    dark: {
      background: '#030803', panel: '#091209', panelAlt: '#0e190e', border: '#1c2e1c', text: '#d6f5d0',
      muted: '#7fb07a', brandStart: '#69db7c', brandEnd: '#40c057', onBrand: '#030803', progression: '#a78bfa',
      useful: '#4dabf7', trap: '#ff6b6b', ok: '#8ce99a', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#1c2e1c', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#69db7c', '#40c057', '#a78bfa', '#4dabf7', '#8ce99a', '#ff922b', '#ff6b6b', '#fcc419'],
    },
  },
  // Sepia: warm paper, brown ink, amber.
  sepia: {
    group: 'own',
    font: font('Literata'),
    light: {
      background: '#f6f0e4', panel: '#fcf8ef', panelAlt: '#f8f3e8', border: '#e4d9c3', text: '#2b2014',
      muted: '#6b5b45', brandStart: '#d9822b', brandEnd: '#9a5b13', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#1971c2', trap: '#e03131', ok: '#2b8a3e', warn: '#d9480f', key: '#a67c00', locked: '#8c8273',
      barBackground: '#ece3d1', shadow: '#2b20141a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#d9822b', '#9a5b13', '#6741d9', '#1971c2', '#2b8a3e', '#d9480f', '#e03131', '#a67c00'],
    },
    dark: {
      background: '#14100a', panel: '#1e1810', panelAlt: '#261f15', border: '#3a3022', text: '#f3e9d8',
      muted: '#b5a48a', brandStart: '#f0a04b', brandEnd: '#d9822b', onBrand: '#14100a', progression: '#a78bfa',
      useful: '#4dabf7', trap: '#ff6b6b', ok: '#51cf66', warn: '#ff922b', key: '#fcc419', locked: '#a8997f',
      barBackground: '#3a3022', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#f0a04b', '#d9822b', '#a78bfa', '#4dabf7', '#51cf66', '#ff922b', '#ff6b6b', '#fcc419'],
    },
  },
  // NES: its grey with the red of its letters.
  nes: {
    group: 'nintendo',
    font: font('Press Start 2P', { display: true, bold: false, scale: 0.75 }),
    light: {
      background: '#f1f0ee', panel: '#ffffff', panelAlt: '#f6f5f3', border: '#dddad6', text: '#1e1c1c',
      muted: '#5f5b5b', brandStart: '#e4000f', brandEnd: '#b3000c', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#1971c2', trap: '#c2255c', ok: '#2b8a3e', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e7e5e2', shadow: '#1e1c1c1a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#e4000f', '#b3000c', '#6741d9', '#1971c2', '#2b8a3e', '#e8590c', '#c2255c', '#b8860b'],
    },
    dark: {
      background: '#121111', panel: '#1c1b1b', panelAlt: '#232222', border: '#333131', text: '#f1efef',
      muted: '#a8a3a3', brandStart: '#e4000f', brandEnd: '#ff4d4d', onBrand: '#ffffff', progression: '#a78bfa',
      useful: '#4dabf7', trap: '#f783ac', ok: '#51cf66', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#333131', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#e4000f', '#ff4d4d', '#a78bfa', '#4dabf7', '#51cf66', '#ff922b', '#f783ac', '#fcc419'],
    },
  },
  // SNES: its grey with lavender and purple, the four button colours.
  snes: {
    group: 'nintendo',
    font: font('Pixelify Sans', { display: true }),
    light: {
      background: '#f0eff4', panel: '#ffffff', panelAlt: '#f5f4f9', border: '#dad8e3', text: '#1f1d2b',
      muted: '#5e5b70', brandStart: '#7b6fc4', brandEnd: '#4f43ae', onBrand: '#ffffff', progression: '#7b3fe4',
      useful: '#1f5fd0', trap: '#d62839', ok: '#1e8f4e', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e6e4ee', shadow: '#1f1d2b1a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#7b6fc4', '#4f43ae', '#7b3fe4', '#1f5fd0', '#1e8f4e', '#e8590c', '#d62839', '#b8860b'],
    },
    dark: {
      background: '#100f16', panel: '#1a1924', panelAlt: '#21202d', border: '#302e40', text: '#eeedf6',
      muted: '#a19eb8', brandStart: '#b5abef', brandEnd: '#8c7fe0', onBrand: '#100f16', progression: '#c4a7ff',
      useful: '#5c9dff', trap: '#ff6b7a', ok: '#4fd08a', warn: '#ff922b', key: '#ffd43b', locked: '#9e9e9e',
      barBackground: '#302e40', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#b5abef', '#8c7fe0', '#c4a7ff', '#5c9dff', '#4fd08a', '#ff922b', '#ff6b7a', '#ffd43b'],
    },
  },
  // N64: charcoal, the controller's red, yellow, green and blue.
  n64: {
    group: 'nintendo',
    font: font('Baloo 2'),
    light: {
      background: '#f1f1f3', panel: '#ffffff', panelAlt: '#f6f6f8', border: '#dcdce0', text: '#1e1e24',
      muted: '#5c5c66', brandStart: '#d0202a', brandEnd: '#1e5bb8', onBrand: '#ffffff', progression: '#1e5bb8',
      useful: '#0b8a42', trap: '#c81e28', ok: '#2e7d32', warn: '#b7791f', key: '#8a6d00', locked: '#77777f',
      barBackground: '#e4e4e8', shadow: '#2020301a', liveDot: '#4ce07a', offlineDot: '#ff9a9a',
      hues: ['#d0202a', '#e0a100', '#0b8a42', '#1e5bb8', '#6b3fa0', '#c2410c', '#0e7490', '#5c5c66'],
    },
    dark: {
      background: '#121214', panel: '#1b1b1f', panelAlt: '#232328', border: '#303036', text: '#ececef',
      muted: '#9c9ca6', brandStart: '#f0434b', brandEnd: '#3b82d6', onBrand: '#ffffff', progression: '#6ea8f5',
      useful: '#3cc97a', trap: '#ff6b70', ok: '#8be08f', warn: '#ffc14d', key: '#ffe066', locked: '#a0a0aa',
      barBackground: '#303036', shadow: '#00000066', liveDot: '#4ce07a', offlineDot: '#ff9a9a',
      hues: ['#f0434b', '#ffc14d', '#3cc97a', '#6ea8f5', '#b794f4', '#ff8a4c', '#4fd1c5', '#a0a0aa'],
    },
  },
  // GameCube: indigo with spice orange.
  gamecube: {
    group: 'nintendo',
    font: font('Jost'),
    light: {
      background: '#f4f3fa', panel: '#ffffff', panelAlt: '#f7f6fc', border: '#e1def0', text: '#1c1838',
      muted: '#5f5a80', brandStart: '#e8781a', brandEnd: '#4b3fb8', onBrand: '#ffffff', progression: '#5b4bd6',
      useful: '#1c7ed6', trap: '#d6336c', ok: '#2b9348', warn: '#e8590c', key: '#c27c0e', locked: '#8a86a3',
      barBackground: '#e9e6f5', shadow: '#2b22601a', liveDot: '#7cf0b0', offlineDot: '#ffb4a8',
      hues: ['#4b3fb8', '#e8781a', '#5b4bd6', '#1c7ed6', '#d6336c', '#2b9348', '#c27c0e', '#7048e8'],
    },
    dark: {
      background: '#0c0b1a', panel: '#15132b', panelAlt: '#1c1a36', border: '#2b2849', text: '#eceafb',
      muted: '#9d98c2', brandStart: '#e8701a', brandEnd: '#8576f0', onBrand: '#ffffff', progression: '#a99cff',
      useful: '#66b2ff', trap: '#ff6f9a', ok: '#5cd68c', warn: '#ff9a3d', key: '#ffd166', locked: '#9e99bd',
      barBackground: '#2b2849', shadow: '#00000066', liveDot: '#7cf0b0', offlineDot: '#ffb4a8',
      hues: ['#8576f0', '#ff9a3d', '#a99cff', '#66b2ff', '#ff6f9a', '#5cd68c', '#ffd166', '#c084fc'],
    },
  },
  // Wii: white and silver with its blue.
  wii: {
    group: 'nintendo',
    font: font('Nunito'),
    light: {
      background: '#f4f6f8', panel: '#ffffff', panelAlt: '#f7f9fb', border: '#dde2e8', text: '#1f2730',
      muted: '#5e6873', brandStart: '#1a9fd0', brandEnd: '#0083b5', onBrand: '#ffffff', progression: '#7048e8',
      useful: '#0077b6', trap: '#e03131', ok: '#2f9e44', warn: '#e67700', key: '#b78a00', locked: '#8a939d',
      barBackground: '#e6eaee', shadow: '#1f2a3a1a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#34beed', '#0077b6', '#7048e8', '#2f9e44', '#e67700', '#e03131', '#0ca678', '#b78a00'],
    },
    dark: {
      background: '#0d1114', panel: '#161c21', panelAlt: '#1c232a', border: '#2a333c', text: '#eef3f7',
      muted: '#9aa7b3', brandStart: '#5ed0f5', brandEnd: '#22a8db', onBrand: '#0d1114', progression: '#b197fc',
      useful: '#4dabf7', trap: '#ff8787', ok: '#69db7c', warn: '#ffa94d', key: '#ffd43b', locked: '#a5b0ba',
      barBackground: '#2a333c', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#5ed0f5', '#4dabf7', '#b197fc', '#69db7c', '#ffa94d', '#ff8787', '#38d9a9', '#ffd43b'],
    },
  },
  // Wii U: black and white with its blue.
  wiiu: {
    group: 'nintendo',
    font: font('Fredoka'),
    light: {
      background: '#f5f5f5', panel: '#ffffff', panelAlt: '#f8f8f8', border: '#dedede', text: '#111111',
      muted: '#5a5a5a', brandStart: '#0aa2cf', brandEnd: '#0084ad', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#1971c2', trap: '#e03131', ok: '#2b8a3e', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e8e8e8', shadow: '#0000001a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#0084ad', '#00b5e5', '#6741d9', '#1971c2', '#2b8a3e', '#e8590c', '#e03131', '#b8860b'],
    },
    dark: {
      background: '#0a0a0a', panel: '#141414', panelAlt: '#1c1c1c', border: '#2a2a2a', text: '#f2f2f2',
      muted: '#a3a3a3', brandStart: '#0e9cc8', brandEnd: '#009ac7', onBrand: '#ffffff', progression: '#a78bfa',
      useful: '#4dabf7', trap: '#ff6b6b', ok: '#51cf66', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#2a2a2a', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#33c6f0', '#009ac7', '#a78bfa', '#4dabf7', '#51cf66', '#ff922b', '#ff6b6b', '#fcc419'],
    },
  },
  // Switch: neon red and neon blue.
  switch: {
    group: 'nintendo',
    font: font('Rubik'),
    light: {
      background: '#f3f4f6', panel: '#ffffff', panelAlt: '#f7f8fa', border: '#dfe2e6', text: '#1a1d21',
      muted: '#5b6069', brandStart: '#e8303f', brandEnd: '#0089a8', onBrand: '#ffffff', progression: '#7b3fe4',
      useful: '#0077a0', trap: '#e8303f', ok: '#2b9348', warn: '#e07800', key: '#b98900', locked: '#888e96',
      barBackground: '#e7e9ec', shadow: '#1a1d211a', liveDot: '#4fe0f5', offlineDot: '#ff9aa2',
      hues: ['#e8303f', '#0096b8', '#7b3fe4', '#2b9348', '#e07800', '#00a3c4', '#d6336c', '#b98900'],
    },
    dark: {
      background: '#121316', panel: '#1c1e22', panelAlt: '#23262b', border: '#31353b', text: '#eef0f3',
      muted: '#9ea4ad', brandStart: '#ff4554', brandEnd: '#00c3e3', onBrand: '#121316', progression: '#b59cff',
      useful: '#3fd6f0', trap: '#ff6b76', ok: '#5bd68a', warn: '#ffa54d', key: '#ffd54d', locked: '#a3a8b0',
      barBackground: '#31353b', shadow: '#00000066', liveDot: '#4fe0f5', offlineDot: '#ff9aa2',
      hues: ['#ff4554', '#00c3e3', '#b59cff', '#5bd68a', '#ffa54d', '#3fd6f0', '#ff6b76', '#ffd54d'],
    },
  },
  // Switch 2: graphite with calmer neon red and blue.
  switch2: {
    group: 'nintendo',
    font: font('Figtree'),
    light: {
      background: '#eef0f2', panel: '#fafbfc', panelAlt: '#f2f4f6', border: '#d6dadf', text: '#16191d',
      muted: '#565c64', brandStart: '#d63a4a', brandEnd: '#1f86a8', onBrand: '#ffffff', progression: '#6f42c1',
      useful: '#1c7ea8', trap: '#c92a3a', ok: '#2f855a', warn: '#c05621', key: '#a67c00', locked: '#7f868e',
      barBackground: '#e2e5e9', shadow: '#16191d1a', liveDot: '#5cd6ee', offlineDot: '#ff9aa2',
      hues: ['#d63a4a', '#1f86a8', '#6f42c1', '#2f855a', '#c05621', '#1c7ea8', '#b83280', '#a67c00'],
    },
    dark: {
      background: '#16181b', panel: '#1f2226', panelAlt: '#262a2f', border: '#343940', text: '#e9ecef',
      muted: '#9aa1a9', brandStart: '#e85a68', brandEnd: '#3bb4d8', onBrand: '#16181b', progression: '#a78bfa',
      useful: '#5cc4e4', trap: '#f2707c', ok: '#63c98c', warn: '#f5a25d', key: '#e9c46a', locked: '#9aa1a9',
      barBackground: '#343940', shadow: '#00000066', liveDot: '#5cd6ee', offlineDot: '#ff9aa2',
      hues: ['#e85a68', '#3bb4d8', '#a78bfa', '#63c98c', '#f5a25d', '#5cc4e4', '#f2707c', '#e9c46a'],
    },
  },
  // PlayStation: its grey with the logo's red, yellow, green and blue.
  ps1: {
    group: 'playstation',
    font: font('Chakra Petch'),
    light: {
      background: '#efefef', panel: '#fafafa', panelAlt: '#f3f3f3', border: '#d8d8d8', text: '#1a1a1a',
      muted: '#5a5a5a', brandStart: '#df0024', brandEnd: '#0c4da2', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#0c4da2', trap: '#df0024', ok: '#00897b', warn: '#e8590c', key: '#b58900', locked: '#868686',
      barBackground: '#e4e4e4', shadow: '#1a1a1a1a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#df0024', '#0c4da2', '#6741d9', '#0c4da2', '#00897b', '#e8590c', '#df0024', '#b58900'],
    },
    dark: {
      background: '#111213', panel: '#1b1c1e', panelAlt: '#222426', border: '#323437', text: '#edeeef',
      muted: '#a2a5a9', brandStart: '#f0364f', brandEnd: '#4f8fe6', onBrand: '#ffffff', progression: '#a78bfa',
      useful: '#5c9ded', trap: '#ff6b81', ok: '#2cc9b5', warn: '#ff922b', key: '#f3c623', locked: '#9e9e9e',
      barBackground: '#323437', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#f0364f', '#4f8fe6', '#a78bfa', '#5c9ded', '#2cc9b5', '#ff922b', '#ff6b81', '#f3c623'],
    },
  },
  // PlayStation 2: black with its deep blue.
  ps2: {
    group: 'playstation',
    font: font('Orbitron', { display: true, bold: false }),
    light: {
      background: '#eef1f7', panel: '#ffffff', panelAlt: '#f4f6fb', border: '#d5dbe8', text: '#0e1730',
      muted: '#4f5b78', brandStart: '#3b5bdb', brandEnd: '#00247d', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#0b7285', trap: '#e03131', ok: '#2b8a3e', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e2e7f1', shadow: '#0e17301a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#3b5bdb', '#00247d', '#6741d9', '#0b7285', '#2b8a3e', '#e8590c', '#e03131', '#b8860b'],
    },
    dark: {
      background: '#05070d', panel: '#0d111c', panelAlt: '#131827', border: '#222a40', text: '#e6ebf7',
      muted: '#93a0bf', brandStart: '#3b5bdb', brandEnd: '#5c7cfa', onBrand: '#ffffff', progression: '#a78bfa',
      useful: '#3bc9db', trap: '#ff6b6b', ok: '#51cf66', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#222a40', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#3b5bdb', '#5c7cfa', '#a78bfa', '#3bc9db', '#51cf66', '#ff922b', '#ff6b6b', '#fcc419'],
    },
  },
  // PlayStation 3: black and silver with its red.
  ps3: {
    group: 'playstation',
    font: font('Outfit'),
    light: {
      background: '#f2f2f3', panel: '#ffffff', panelAlt: '#f6f6f7', border: '#dcdcdf', text: '#141416',
      muted: '#58585e', brandStart: '#8e8e96', brandEnd: '#c8102e', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#1971c2', trap: '#c8102e', ok: '#2b8a3e', warn: '#e8590c', key: '#b8860b', locked: '#8a8a93',
      barBackground: '#e8e8ea', shadow: '#1414161a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#8e8e96', '#c8102e', '#6741d9', '#1971c2', '#2b8a3e', '#e8590c', '#c8102e', '#b8860b'],
    },
    dark: {
      background: '#0b0b0c', panel: '#151517', panelAlt: '#1c1c1f', border: '#2c2c30', text: '#f0f0f2',
      muted: '#a4a4ac', brandStart: '#6e6e78', brandEnd: '#f0465c', onBrand: '#ffffff', progression: '#a78bfa',
      useful: '#4dabf7', trap: '#ff6b81', ok: '#51cf66', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#2c2c30', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#6e6e78', '#f0465c', '#a78bfa', '#4dabf7', '#51cf66', '#ff922b', '#ff6b81', '#fcc419'],
    },
  },
  // PlayStation 4: black with its blue.
  ps4: {
    group: 'playstation',
    font: font('Public Sans'),
    light: {
      background: '#eff3f8', panel: '#ffffff', panelAlt: '#f4f7fb', border: '#d6dee8', text: '#0f1b2d',
      muted: '#52607a', brandStart: '#0070d1', brandEnd: '#003791', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#0070d1', trap: '#e03131', ok: '#2b8a3e', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e3e9f1', shadow: '#0f1b2d1a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#0070d1', '#003791', '#6741d9', '#0070d1', '#2b8a3e', '#e8590c', '#e03131', '#b8860b'],
    },
    dark: {
      background: '#0a0e14', panel: '#121821', panelAlt: '#18202b', border: '#263242', text: '#e8eef6',
      muted: '#97a6ba', brandStart: '#0070d1', brandEnd: '#2e8fe8', onBrand: '#ffffff', progression: '#a78bfa',
      useful: '#5cb3ff', trap: '#ff6b6b', ok: '#51cf66', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#263242', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#0070d1', '#2e8fe8', '#a78bfa', '#5cb3ff', '#51cf66', '#ff922b', '#ff6b6b', '#fcc419'],
    },
  },
  // PlayStation 5: white and black with its blue.
  ps5: {
    group: 'playstation',
    font: font('Montserrat'),
    light: {
      background: '#f4f5f7', panel: '#ffffff', panelAlt: '#f7f8fa', border: '#dee1e6', text: '#0b0c0f',
      muted: '#555a63', brandStart: '#101114', brandEnd: '#0064d2', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#0064d2', trap: '#e03131', ok: '#2b8a3e', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e9ebef', shadow: '#0b0c0f1a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#101114', '#0064d2', '#6741d9', '#0064d2', '#2b8a3e', '#e8590c', '#e03131', '#b8860b'],
    },
    dark: {
      background: '#08090b', panel: '#121317', panelAlt: '#191b20', border: '#2a2d34', text: '#f5f6f8',
      muted: '#a3a8b3', brandStart: '#e9ecf2', brandEnd: '#8fc2ff', onBrand: '#08090b', progression: '#a78bfa',
      useful: '#5caeff', trap: '#ff6b6b', ok: '#51cf66', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#2a2d34', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#e9ecf2', '#8fc2ff', '#a78bfa', '#5caeff', '#51cf66', '#ff922b', '#ff6b6b', '#fcc419'],
    },
  },
  // Xbox: black with its acid green.
  xbox: {
    group: 'xbox',
    font: font('Oxanium'),
    light: {
      background: '#f1f4ee', panel: '#ffffff', panelAlt: '#f6f9f3', border: '#dae2d2', text: '#141a10',
      muted: '#566050', brandStart: '#5dc21e', brandEnd: '#2a7f0c', onBrand: '#0e1a05', progression: '#6741d9',
      useful: '#1971c2', trap: '#e03131', ok: '#2e8b0e', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e5ebdf', shadow: '#141a101a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#5dc21e', '#2a7f0c', '#6741d9', '#1971c2', '#2e8b0e', '#e8590c', '#e03131', '#b8860b'],
    },
    dark: {
      background: '#070a05', panel: '#10150c', panelAlt: '#161d11', border: '#263120', text: '#ecf5e4',
      muted: '#9dae90', brandStart: '#c6ff4d', brandEnd: '#9bf00b', onBrand: '#0a1204', progression: '#a78bfa',
      useful: '#4dabf7', trap: '#ff6b6b', ok: '#9bf00b', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#263120', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#c6ff4d', '#9bf00b', '#a78bfa', '#4dabf7', '#9bf00b', '#ff922b', '#ff6b6b', '#fcc419'],
    },
  },
  // Xbox 360: white and silver with its green.
  xbox360: {
    group: 'xbox',
    font: font('Exo 2'),
    light: {
      background: '#f3f5f4', panel: '#ffffff', panelAlt: '#f7f9f8', border: '#dde2df', text: '#181c1a',
      muted: '#59615d', brandStart: '#6db02f', brandEnd: '#107c10', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#1971c2', trap: '#e03131', ok: '#107c10', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e8ecea', shadow: '#181c1a1a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#6db02f', '#107c10', '#6741d9', '#1971c2', '#107c10', '#e8590c', '#e03131', '#b8860b'],
    },
    dark: {
      background: '#0e100f', panel: '#181b19', panelAlt: '#1f2321', border: '#2f3532', text: '#eef2f0',
      muted: '#a1aba6', brandStart: '#9bd45a', brandEnd: '#6cbf2c', onBrand: '#0e100f', progression: '#a78bfa',
      useful: '#4dabf7', trap: '#ff6b6b', ok: '#6cbf2c', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#2f3532', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#9bd45a', '#6cbf2c', '#a78bfa', '#4dabf7', '#6cbf2c', '#ff922b', '#ff6b6b', '#fcc419'],
    },
  },
  // Xbox Series X|S: black with its green.
  'xbox-series': {
    group: 'xbox',
    font: font('Selawik'),
    light: {
      background: '#f2f2f2', panel: '#ffffff', panelAlt: '#f7f7f7', border: '#dcdcdc', text: '#101010',
      muted: '#575757', brandStart: '#107c10', brandEnd: '#0b5a0b', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#1971c2', trap: '#e03131', ok: '#107c10', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e8e8e8', shadow: '#1010101a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#107c10', '#0b5a0b', '#6741d9', '#1971c2', '#107c10', '#e8590c', '#e03131', '#b8860b'],
    },
    dark: {
      background: '#0a0a0a', panel: '#141414', panelAlt: '#1b1b1b', border: '#2b2b2b', text: '#f3f3f3',
      muted: '#a6a6a6', brandStart: '#5be05b', brandEnd: '#2cb32c', onBrand: '#0a0a0a', progression: '#a78bfa',
      useful: '#4dabf7', trap: '#ff6b6b', ok: '#3dd13d', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#2b2b2b', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#5be05b', '#2cb32c', '#a78bfa', '#4dabf7', '#3dd13d', '#ff922b', '#ff6b6b', '#fcc419'],
    },
  },
  // SteamOS: its dark blue-grey with the light blue.
  steamos: {
    group: 'steam',
    font: font('Inter'),
    light: {
      background: '#eef2f6', panel: '#ffffff', panelAlt: '#f4f7fa', border: '#d5dee7', text: '#16202d',
      muted: '#4f6074', brandStart: '#1a9fff', brandEnd: '#1b6fb5', onBrand: '#ffffff', progression: '#6741d9',
      useful: '#1b6fb5', trap: '#e03131', ok: '#2b8a3e', warn: '#e8590c', key: '#b8860b', locked: '#868686',
      barBackground: '#e2e9f0', shadow: '#16202d1a', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#1a9fff', '#1b6fb5', '#6741d9', '#1b6fb5', '#2b8a3e', '#e8590c', '#e03131', '#b8860b'],
    },
    dark: {
      background: '#171a21', panel: '#1b2838', panelAlt: '#223247', border: '#2a475e', text: '#e3edf5',
      muted: '#9db2c4', brandStart: '#1a9fff', brandEnd: '#66c0f4', onBrand: '#0b141e', progression: '#a78bfa',
      useful: '#66c0f4', trap: '#ff6b6b', ok: '#51cf66', warn: '#ff922b', key: '#fcc419', locked: '#9e9e9e',
      barBackground: '#2a475e', shadow: '#00000066', liveDot: '#6cf0c9', offlineDot: '#ffb4a8',
      hues: ['#1a9fff', '#66c0f4', '#a78bfa', '#66c0f4', '#51cf66', '#ff922b', '#ff6b6b', '#fcc419'],
    },
  },
};

export function isTheme(code: string | null | undefined): code is Theme {
  return (THEMES as readonly string[]).includes(code ?? '');
}

/** The mode after `mode` on the top card's button: light, dark, automatic, light, … (unknown: the default's next). */
export function nextMode(mode: string): ThemeMode {
  const at = (THEME_MODES as readonly string[]).indexOf(mode);
  return THEME_MODES[((at < 0 ? THEME_MODES.indexOf(DEFAULT_MODE) : at) + 1) % THEME_MODES.length]!;
}
