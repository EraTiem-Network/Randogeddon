// static/theme-head.js as the page runs it, in a made-up window: what it reads from the storage, what it paints.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import type { ThemeHead } from './theme-head.ts';

const source = readFileSync(fileURLToPath(new URL('../../static/theme-head.js', import.meta.url)), 'utf8');

/**
 * A window with [stored] in its storage and the device [dark] or not; `media.change(dark)` switches the device. With
 * [transitions] the document has view transitions (each one's update and end run by `transitions.run()`), [still]:
 * the device asks for reduced motion.
 */
function page(stored: Record<string, string>, dark = false, options: { transitions?: boolean; still?: boolean } = {}) {
  const storage = new Map(Object.entries(stored));
  const attributes = new Map<string, string>();
  const style: Record<string, string> = {};
  const metas = [{ content: '', setAttribute: (_: string, value: string) => (metas[0]!.content = value) }];
  const mediaListeners: (() => void)[] = [];
  const media = {
    matches: dark,
    addEventListener: (_: string, listener: () => void) => mediaListeners.push(listener),
  };
  const motion = { matches: options.still ?? false, addEventListener: () => {} };
  const classes = new Set<string>();
  // The view transitions asked for and not run yet: their update, and the end their `finished` waits for
  const transitions: { update: () => void; end: () => void }[] = [];
  const startViewTransition = (update: () => void) => {
    let end = () => {};
    const finished = new Promise<void>((resolve) => (end = resolve));
    transitions.push({ update, end });
    return { finished };
  };
  const window = {
    localStorage: {
      getItem: (key: string) => storage.get(key) ?? null,
      setItem: (key: string, value: string) => storage.set(key, value),
    },
    matchMedia: (query: string) => (query.includes('reduced-motion') ? motion : media),
    addEventListener: () => {},
    getComputedStyle: () => ({ getPropertyValue: () => ' #07070c ' }),
    document: {
      documentElement: {
        setAttribute: (name: string, value: string) => attributes.set(name, value),
        style,
        classList: { add: (name: string) => classes.add(name), remove: (name: string) => classes.delete(name) },
      },
      querySelectorAll: () => metas,
      ...(options.transitions ? { startViewTransition } : {}),
    },
    randogeddonTheme: undefined as ThemeHead | undefined,
  };
  new Function('window', source)(window);
  return {
    head: window.randogeddonTheme!,
    attributes,
    storage,
    style,
    metas,
    classes,
    transitions: {
      get waiting() {
        return transitions.length;
      },
      /** Runs the first waiting transition's update; answers it to end later. */
      take() {
        const first = transitions.shift()!;
        first.update();
        return first;
      },
      /** Runs every waiting transition's update, then lets them end. */
      async run() {
        const now = transitions.splice(0);
        now.forEach((transition) => transition.update());
        now.forEach((transition) => transition.end());
        await Promise.resolve();
        await Promise.resolve();
      },
    },
    change(toDark: boolean) {
      media.matches = toDark;
      mediaListeners.forEach((listener) => listener());
    },
  };
}

describe('the stored theme', () => {
  const parse = page({}).head.parseTheme;

  it('reads <theme>:<mode>', () => {
    expect(parse('ocean:dark')).toEqual({ theme: 'ocean', mode: 'dark' });
    expect(parse('xbox-series:light')).toEqual({ theme: 'xbox-series', mode: 'light' });
  });

  it('reads the older bare mode as the default theme in it', () => {
    expect(parse('light')).toEqual({ theme: 'randogeddon', mode: 'light' });
    expect(parse('dark')).toEqual({ theme: 'randogeddon', mode: 'dark' });
  });

  it('takes the default theme, automatic, for nothing or anything unreadable', () => {
    expect(parse(null)).toEqual({ theme: 'randogeddon', mode: 'auto' });
    expect(parse('')).toEqual({ theme: 'randogeddon', mode: 'auto' });
    expect(parse('ocean')).toEqual({ theme: 'ocean', mode: 'auto' });
    expect(parse('ocean:dusk')).toEqual({ theme: 'ocean', mode: 'auto' });
    expect(parse('<script>:dark')).toEqual({ theme: 'randogeddon', mode: 'dark' });
  });

  it('reads the font choice and where it shows', () => {
    const font = page({}).head.parseFont;
    expect(font(':auto')).toEqual({ choice: null, scope: 'auto' });
    expect(font('original:all')).toEqual({ choice: 'original', scope: 'all' });
    expect(font('nes:headings')).toEqual({ choice: 'nes', scope: 'headings' });
    expect(font('nes:true')).toEqual({ choice: 'nes', scope: 'auto' });
    expect(font(null)).toEqual({ choice: null, scope: 'auto' });
  });
});

describe('the mode', () => {
  it('resolves automatic by the device', () => {
    const resolve = page({}).head.resolveMode;
    expect(resolve('auto', true)).toBe('dark');
    expect(resolve('auto', false)).toBe('light');
    expect(resolve('light', true)).toBe('light');
    expect(resolve('dark', false)).toBe('dark');
  });

  it('paints the page before the app is there', () => {
    const { attributes, style, metas } = page({ 'ap-theme': 'ocean:auto', 'ap-font': 'nes:all' }, true);
    expect(attributes.get('data-theme')).toBe('ocean');
    expect(attributes.get('data-mode')).toBe('dark');
    expect(attributes.get('data-font')).toBe('nes');
    expect(attributes.get('data-font-scope')).toBe('all');
    expect(style.colorScheme).toBe('dark');
    expect(metas[0]!.content).toBe('#07070c');
  });

  it('follows the device while automatic, and not otherwise', () => {
    const auto = page({ 'ap-theme': 'forest:auto' }, false);
    expect(auto.attributes.get('data-mode')).toBe('light');
    auto.change(true);
    expect(auto.attributes.get('data-mode')).toBe('dark');

    const light = page({ 'ap-theme': 'forest:light' }, false);
    light.change(true);
    expect(light.attributes.get('data-mode')).toBe('light');
  });

  it('keeps a choice as the old app does, and tells who listens', () => {
    const { head, storage, attributes } = page({});
    const seen: string[] = [];
    head.subscribe((state) => seen.push(`${state.theme}:${state.mode}:${state.resolved}`));
    head.set('xbox-series', 'dark');
    expect(storage.get('ap-theme')).toBe('xbox-series:dark');
    expect(attributes.get('data-theme')).toBe('xbox-series');
    expect(seen).toEqual(['xbox-series:dark:dark']);
    head.setFont(null, 'headings');
    expect(storage.get('ap-font')).toBe(':headings');
  });

  it('shows the default theme for one the app doesn\'t know, without storing it', () => {
    const { head, storage, attributes } = page({ 'ap-theme': 'future:dark' });
    head.known(['randogeddon', 'ocean']);
    expect(attributes.get('data-theme')).toBe('randogeddon');
    expect(head.get().mode).toBe('dark');
    expect(storage.get('ap-theme')).toBe('future:dark');
  });
});

describe('a change shown', () => {
  it('fades the whole page as one picture, the elements\' own fades held off meanwhile', async () => {
    const shown = page({ 'ap-theme': 'ocean:light' }, false, { transitions: true });
    const { head, attributes, classes, transitions } = shown;
    // The first paint, before the app: at once
    expect(attributes.get('data-mode')).toBe('light');
    expect(transitions.waiting).toBe(0);
    head.set('ocean', 'dark');
    expect(transitions.waiting).toBe(1);
    expect(classes.has('theme-change')).toBe(true);
    // Painted inside the transition, so its new picture has the new colours
    expect(attributes.get('data-mode')).toBe('light');
    await transitions.run();
    expect(attributes.get('data-mode')).toBe('dark');
    expect(classes.has('theme-change')).toBe(false);
  });

  it('joins a change to the one waiting for its picture (a login\'s theme, then its font)', async () => {
    const { head, attributes, classes, transitions } = page({}, false, { transitions: true });
    head.set('randogeddon', 'dark');
    head.setFont('nes', 'all');
    expect(transitions.waiting).toBe(1);
    await transitions.run();
    expect(attributes.get('data-mode')).toBe('dark');
    expect(attributes.get('data-font')).toBe('nes');
    expect(classes.has('theme-change')).toBe(false);
  });

  it('keeps the fades off until the last of two changes is through', async () => {
    const { head, classes, transitions } = page({}, false, { transitions: true });
    head.set('randogeddon', 'dark');
    const first = transitions.take();
    head.set('randogeddon', 'light');
    first.end();
    await Promise.resolve();
    expect(classes.has('theme-change')).toBe(true);
    await transitions.run();
    expect(classes.has('theme-change')).toBe(false);
  });

  it('fades the device\'s switch while automatic', async () => {
    const auto = page({ 'ap-theme': 'forest:auto' }, false, { transitions: true });
    auto.change(true);
    expect(auto.transitions.waiting).toBe(1);
    await auto.transitions.run();
    expect(auto.attributes.get('data-mode')).toBe('dark');
  });

  it('paints at once with reduced motion or without view transitions', () => {
    const still = page({}, false, { transitions: true, still: true });
    still.head.set('randogeddon', 'dark');
    expect(still.transitions.waiting).toBe(0);
    expect(still.attributes.get('data-mode')).toBe('dark');
    expect(still.classes.has('theme-change')).toBe(false);

    const old = page({});
    old.head.set('randogeddon', 'dark');
    expect(old.attributes.get('data-mode')).toBe('dark');
    expect(old.classes.has('theme-change')).toBe(false);
  });

  it('paints at once a theme the app doesn\'t know', () => {
    const { head, attributes, transitions } = page({ 'ap-theme': 'future:dark' }, false, { transitions: true });
    head.known(['randogeddon']);
    expect(transitions.waiting).toBe(0);
    expect(attributes.get('data-theme')).toBe('randogeddon');
  });
});
