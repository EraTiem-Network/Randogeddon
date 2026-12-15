import { describe, expect, it } from 'vitest';
import { languageOf } from './language.ts';

describe('the language', () => {
  it('is one Randogeddon speaks, by its code or a browser tag', () => {
    expect(languageOf('de')).toBe('de');
    expect(languageOf('de-AT')).toBe('de');
    expect(languageOf('en_GB')).toBe('en');
    expect(languageOf(' DE ')).toBe('de');
  });

  it('is none for others and for nothing', () => {
    expect(languageOf('fr-FR')).toBeNull();
    expect(languageOf('')).toBeNull();
    expect(languageOf(null)).toBeNull();
    expect(languageOf(undefined)).toBeNull();
  });
});
