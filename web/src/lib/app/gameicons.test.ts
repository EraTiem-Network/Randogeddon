// The games' uploaded icons with a made-up server: asked for once (not while asked already), again only after an
// asking that failed, a game's path from the origin, the feed's room for them, forgotten at a logout (an answer to
// the asking before it dropped). The answer is the e2e tests' fixture, decoded by the library.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import type { Answer } from './http.ts';
import { GameIcons } from './gameicons.svelte.ts';

const ICONS = readFileSync(fileURLToPath(new URL('../../../e2e/fixtures/gameicons.json', import.meta.url)), 'utf8');

/** A server whose answers wait until [answer] gives them; what was asked. */
function server() {
  const asked: string[] = [];
  const waiting: ((answer: Answer | null) => void)[] = [];
  const request = (method: string, path: string) => {
    asked.push(`${method} ${path}`);
    return new Promise<Answer | null>((done) => waiting.push(done));
  };
  const answer = async (a: Answer | null) => {
    waiting.shift()?.(a);
    await Promise.resolve();
    await Promise.resolve();
  };
  return { asked, request, answer };
}

describe('the games\' icons', () => {
  it('are asked for once, and found by game', async () => {
    const s = server();
    const icons = new GameIcons(s.request);
    expect(icons.path('Hollow Knight')).toBeNull();
    icons.ensure();
    icons.ensure();
    expect(s.asked).toEqual(['GET /api/gameicons']);
    await s.answer({ status: 200, body: ICONS });
    expect(icons.path('Hollow Knight')).toBe('/api/gameicons/1a2b3c4d');
    expect(icons.path('Super Metroid')).toBeNull();
    expect(icons.path(null)).toBeNull();
    expect(icons.any(['Super Metroid', 'Hollow Knight'])).toBe(true);
    expect(icons.any(['Super Metroid'])).toBe(false);
    icons.ensure();
    expect(s.asked).toHaveLength(1);
  });

  it('are asked for again only after an asking that failed', async () => {
    const s = server();
    const icons = new GameIcons(s.request);
    icons.ensure();
    await s.answer(null);
    expect(icons.icons).toBeNull();
    icons.ensure();
    await s.answer({ status: 500, body: '' });
    icons.ensure();
    expect(s.asked).toHaveLength(3);
    await s.answer({ status: 200, body: ICONS });
    expect(icons.path('Hollow Knight')).not.toBeNull();
  });

  it('are forgotten at a logout, an answer to the asking before dropped', async () => {
    const s = server();
    const icons = new GameIcons(s.request);
    icons.ensure();
    icons.forget();
    await s.answer({ status: 200, body: ICONS });
    expect(icons.icons).toBeNull();
    icons.ensure();
    expect(s.asked).toHaveLength(2);
    await s.answer({ status: 200, body: ICONS });
    expect(icons.path('Hollow Knight')).not.toBeNull();
    icons.forget();
    expect(icons.path('Hollow Knight')).toBeNull();
  });
});
