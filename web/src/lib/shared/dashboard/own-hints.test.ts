import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { texts } from '../texts/index.ts';
import {
  decodeOwnHintItems,
  decodeOwnHints,
  ownHintBody,
  ownHintItemsPath,
  ownHintsPath,
  ownHintsView,
} from './own-hints.ts';

const sample = (name: string) =>
  readFileSync(new URL(`../../../../../contract/tracker/${name}.json`, import.meta.url), 'utf8');

describe("a player's own hints", () => {
  it('reads what the server sends', () => {
    expect(decodeOwnHints(sample('own_hints'))?.slots.map(({ locked }) => locked)).toEqual([false, true]);
    expect(decodeOwnHintItems(sample('own_hint_items'))?.items).toEqual(['Geo', 'Mantis Claw']);
    expect(decodeOwnHints('{}')).toBeNull();
  });

  it('says how many are open, and only whose world holds an item', () => {
    const hints = decodeOwnHints(sample('own_hints'))!;
    expect(ownHintsView(texts('en'), hints)).toEqual({
      used: '1 of 2 hints open',
      left: true,
      open: ["Ada-HK: Mantis Claw · somewhere in Bob-SM64's world"],
    });
    expect(ownHintsView(texts('en'), { ...hints, max: 1 }).left).toBe(false);
  });

  it('asks for a slot’s items and sends the pick, a key without one', () => {
    expect(ownHintsPath('T')).toBe('/api/sessions/T/hints');
    expect(ownHintItemsPath('T', 'A & B')).toBe('/api/sessions/T/hints/items?slot=A%20%26%20B');
    expect(ownHintBody('Ada', 'Geo')).toBe('{"slot":"Ada","item":"Geo"}');
    expect(ownHintBody('Ada', null)).toBe('{"slot":"Ada"}');
  });
});
