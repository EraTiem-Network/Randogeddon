// The made-up server's routes of the cheats and the Blocked check (0.25.8), for FakeServer's `use`: the cheats' view
// and a slot's names on the Session-Managers' and support's paths, a cheat taken, the Blocked check's lookups (one
// resolved fully answers `202` once while it is worked out, then the chain), a slot's items. Its own fixture reader:
// server.ts reads this file, so only its types are taken from there.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { Answer, Extra } from './server.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`./fixtures/${name}`, import.meta.url)), 'utf8');

/** The routes, each server its own (a full lookup counts its askings). */
export function cheatsAndBlocked(): Extra {
  /** How often each full lookup was asked (by its query). */
  const fully = new Map<string, number>();
  return (method, path, _body, query): Answer | null => {
    const session = /^\/api\/sessions\/[^/]+(\/.*)$/.exec(path);
    if (!session) return null;
    const rest = session[1]!;
    const json = (name: string): Answer => ({ status: 200, body: fixture(name) });
    if (method === 'POST' && (rest === '/manage/cheat' || rest === '/support')) return { status: 204 };
    if (method !== 'GET') return null;
    switch (rest) {
      case '/manage/cheat':
      case '/support':
        return json('cheat-view.json');
      case '/manage/cheat/names':
      case '/support/names':
        return json('cheat-names.json');
      case '/manage/blocked/items':
        return json('blocked-items.json');
      case '/manage/blocked':
      case '/manage/blocked/item': {
        const chain = rest === '/manage/blocked' ? 'blocked-step.json' : 'blocked-item.json';
        if (query.get('full') !== 'true') return json(chain);
        const key = `${rest}?${query.toString()}`;
        const asked = (fully.get(key) ?? 0) + 1;
        fully.set(key, asked);
        return asked === 1 ? { status: 202, body: fixture('blocked-working.json') } : json(chain);
      }
    }
    return null;
  };
}
