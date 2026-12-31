// The motion's numbers are app.css' alone: every property motion.ts reads is set there, and reduced motion leaves
// no time and no distance. What it reads them as.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { cssNumber, MOTION_PROPERTIES, readMotion } from './motion.ts';

const css = readFileSync(fileURLToPath(new URL('../../../static/app.css', import.meta.url)), 'utf8');

/** The custom properties a block of app.css sets. */
function properties(block: string): Map<string, string> {
  return new Map(Array.from(block.matchAll(/(--[a-z-]+):\s*([^;]+);/g), (match) => [match[1]!, match[2]!.trim()]));
}

const root = properties(/:root \{([^}]*)\}/.exec(css)![1]!);
const reduced = properties(/@media \(prefers-reduced-motion: reduce\) \{\s*:root \{([^}]*)\}/.exec(css)![1]!);

describe('the motion', () => {
  it('reads times, seconds and distances', () => {
    expect(cssNumber('220ms')).toBe(220);
    expect(cssNumber(' 0.2s ')).toBe(200);
    expect(cssNumber('12px')).toBe(12);
    expect(cssNumber('0')).toBe(0);
    expect(cssNumber('')).toBe(0);
    expect(cssNumber('calc(1px)')).toBe(0);
  });

  it('has every number in app.css', () => {
    for (const name of Object.values(MOTION_PROPERTIES)) expect(root.has(name), name).toBe(true);
    const motion = readMotion((name) => root.get(name) ?? '');
    for (const key of ['press', 'quick', 'move', 'slow', 'wave', 'moment', 'shift'] as const) {
      expect(motion[key], key).toBeGreaterThan(0);
    }
    expect(motion.press).toBeLessThan(motion.quick);
    expect(motion.quick).toBeLessThan(motion.move);
    expect(motion.move).toBeLessThan(motion.slow);
    for (const key of ['easeOut', 'easeIn', 'easeMove'] as const) expect(motion[key]).toMatch(/^cubic-bezier\(/);
  });

  it('is nothing with reduced motion: no time, no distance', () => {
    const motion = readMotion((name) => reduced.get(name) ?? root.get(name) ?? '');
    for (const key of ['press', 'quick', 'move', 'slow', 'wave', 'moment', 'shift'] as const) expect(motion[key], key).toBe(0);
    // Every time app.css has is among them: none is left running
    for (const name of root.keys()) if (name.startsWith('--t-')) expect(reduced.get(name), name).toBe('0ms');
    expect(reduced.get('--fade')).toBe('0ms');
    expect(reduced.get('--pressed')).toBe('1');
  });

  it('reads a missing curve as linear', () => {
    expect(readMotion(() => '').easeOut).toBe('linear');
  });
});
