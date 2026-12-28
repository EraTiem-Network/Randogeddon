// The spoiler log's page on its own (ported from Kotlin's tests)
import { describe, expect, it } from 'vitest';
import {
  decodeSpoiler,
  firstFindingFrom,
  panelSpoilerHash,
  spoilerBack,
  spoilerFindings,
  spoilerLinesPath,
  spoilerListPath,
  spoilerOpen,
  spoilerPath,
  spoilerSearchCount,
  spoilerSearchPath,
  spoilerSettingsPath,
  spoilerSlotFilters,
  spoilerSubtitleLine,
  stepFinding,
} from './spoiler.ts';
import { texts } from './texts/index.ts';

const t = texts('en');
const log = (rest: object) => decodeSpoiler(JSON.stringify({ seedName: '123', ...rest }))!;

describe('the spoiler log', () => {
  it('has the tabs its log has, and its subtitle', () => {
    const tabs = (rest: object) =>
      log(rest)
        .tabs(t)
        .map(({ value }) => value);
    expect(tabs({})).toEqual(['everything', 'text']);
    const spheres = [{ number: 0, entries: ['Sword (Alice)'] }];
    expect(tabs({ spheres, pathsFrom: 40 })).toEqual(['everything', 'playthrough', 'paths', 'text']);
    expect(spoilerSubtitleLine(t, 'Testrun', null)).toBe('Testrun');
    const two = log({ spheres: [0, 1].map((number) => ({ number, entries: [] })) });
    expect(spoilerSubtitleLine(t, 'Testrun', two)).toBe('Testrun · Seed 123 · 2 spheres');
  });

  it('waits for its warning while the session runs, and for the list while that is not known', () => {
    expect(spoilerOpen(false, false)).toBe(true);
    expect(spoilerOpen(true, false)).toBe(false);
    expect(spoilerOpen(true, true)).toBe(true);
    expect(spoilerOpen(null, false)).toBe(false);
  });

  it('is asked for with every part encoded', () => {
    expect(spoilerPath('Test-run')).toBe('/api/sessions/Test-run/spoiler');
    expect(spoilerSettingsPath('T')).toBe('/api/sessions/T/spoiler/settings');
    expect(spoilerLinesPath('T', 300, 300)).toBe('/api/sessions/T/spoiler/log?from=300&count=300');
    expect(spoilerSearchPath('T', ' Moon Pearl ')).toBe('/api/sessions/T/spoiler/search?q=Moon%20Pearl');
    expect(spoilerListPath('T', 'placements', 0, 100, 'Alice 2', ' sw&ord ')).toBe(
      '/api/sessions/T/spoiler/placements?from=0&count=100&slot=Alice%202&q=sw%26ord',
    );
    expect(spoilerListPath('T', 'paths', 50, 50, null, ' ')).toBe('/api/sessions/T/spoiler/paths?from=50&count=50');
    expect(spoilerBack('T', true)).toBe('#/manage/T');
    expect(spoilerBack('T', false)).toBe('#/T');
    expect(panelSpoilerHash('T')).toBe('#/manage/T/spoiler');
  });

  it('is searched in any case, from two characters on', () => {
    expect(spoilerFindings('Moon Pearl Moon', 'moon')).toEqual([0, 11]);
    expect(spoilerFindings('Moon Pearl moon', 'MOON')).toEqual([0, 11]);
    expect(spoilerFindings('Moon', 'm')).toEqual([]);
    // A letter whose other case is longer doesn't move the places after it
    expect(spoilerFindings('Straße İ Moon', 'moon')).toEqual([9]);
    expect(firstFindingFrom([3, 40, 90], 10)).toBe(1);
    expect(firstFindingFrom([3, 40, 90], 100)).toBe(0);
    expect([stepFinding(2, 1, 3), stepFinding(0, -1, 3), stepFinding(0, 1, 0)]).toEqual([0, 2, 0]);
  });

  it('counts what a search finds, or says why not', () => {
    const count = (q: string, lines: number[] | null, searching = false, problem: string | null = null) =>
      spoilerSearchCount(t, q, lines && { lines, more: lines.length > 2 }, 1, searching, problem);
    expect(count('m', null)).toBeNull();
    expect(count('moon', null, true)).toEqual({ text: '…', failed: false });
    expect(count('moon', null, false, 'Too many')).toEqual({ text: 'Too many', failed: true });
    expect(count('moon', [])).toEqual({ text: 'none', failed: true });
    expect(count('moon', [1, 5, 9])).toEqual({ text: '2 / 3+', failed: false });
  });

  it('has every slot first in its filter', () => {
    expect(spoilerSlotFilters(t, ['Alice'])).toEqual([
      { value: '', label: 'All slots' },
      { value: 'Alice', label: 'Alice' },
    ]);
  });
});

describe('the playthrough', () => {
  const playthrough = log({
    spheres: [
      { number: 0, entries: ['Sword (Alice)', 'Shield (Bob)', 'Plain'] },
      {
        number: 1,
        entries: ['Cave (Upper): Chest (Alice): Moon Pearl (Bob)', 'Tower: Top (Bob): Hookshot (Alice)'],
        checked: [true, false],
      },
      { number: 2, entries: ['Lake: Shore (Bob): Flippers (Bob)'], checked: [true] },
    ],
  }).playthrough();
  const numbers = (slot: string | null, q: string) => playthrough.shown(t, slot, q).map(({ number }) => number);

  it('reads a step from its line, a slot in its last parenthesis', () => {
    const [start, first] = playthrough.shown(t, null, '');
    expect(start!.steps[0]).toMatchObject({ item: 'Sword', itemSlot: 'Alice', location: null, locationSlot: null });
    expect(start!.steps[2]).toMatchObject({ item: 'Plain', itemSlot: null });
    expect(first!.steps[0]).toMatchObject({
      item: 'Moon Pearl',
      itemSlot: 'Bob',
      location: 'Cave (Upper): Chest',
      locationSlot: 'Alice',
      checked: true,
    });
  });

  it('counts what is checked', () => {
    const [start, first, second] = playthrough.shown(t, null, '');
    expect(start!.title).toBe('Sphere 0 · what everyone starts with');
    expect(start!.pills).toEqual([{ text: '3 steps', color: 'var(--c-muted)' }]);
    expect(first!.pills[0]).toEqual({ text: '1 / 2 checked', color: 'var(--c-useful)' });
    expect(second!.pills[0]).toEqual({ text: '1 / 1 checked', color: 'var(--c-ok)' });
  });

  it('narrows to a slot and a search', () => {
    expect(playthrough.slots).toEqual(['Alice', 'Bob']);
    expect(numbers(null, '')).toEqual([0, 1, 2]);
    // A slot: its items and what lies in its world
    expect(numbers('Alice', '')).toEqual([0, 1]);
    expect(numbers(null, ' PEARL ')).toEqual([1]);
    expect(numbers('Alice', 'flippers')).toEqual([]);
    expect(playthrough.nothing(t, 'Alice', ' flippers')).toBe('No step matches “flippers”.');
    expect(playthrough.nothing(t, 'Carol', '')).toBe('Nothing for Carol.');
  });
});
