// The made-up server's routes of the Administrators' sections (0.25.9), for FakeServer's `use`: the accounts (an
// address invited as a new invited account; its link, address, own limit, time-out, suspension, letting in, avatar
// and deletion kept), the settings for everyone (kept as saved), the versions; the APWorlds of two releases (an
// upload's file of a name already in the release asks first unless it may replace, a file named `broken…` doesn't load,
// the others bring a game named after them; a try copies another release's file; a removal takes them out); the game
// icons (an upload kept with its size, a removal); the tracker packs (an upload of a pack already there asks first
// unless it may replace; a pack's setting and deletion answered with the new list). Its own fixture reader: server.ts
// reads this file, so only its types are taken from there. Made-up people and files only.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { Answer, Extra } from './server.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`./fixtures/${name}`, import.meta.url)), 'utf8');

type Json = Record<string, unknown>;

interface Release {
  version: string;
  games: { game: string; source: string; apworld?: string }[];
  failed?: unknown[];
}

interface Apworld {
  file: string;
  release: string;
  source: string;
  size?: number;
  game?: string;
  version?: string;
}

interface Pack extends Json {
  id: string;
  name: string;
  game?: string | null;
  variant: string;
  inUse: boolean;
}

/** `testgame.apworld` → `Testgame`. */
const gameOf = (file: string) => {
  const name = file.replace(/\.[^.]*$/, '').replace(/[-_]+/g, ' ');
  return name.charAt(0).toUpperCase() + name.slice(1);
};

/** The made-up Administrator's routes; each server its own lists, kept as they are changed. */
export function adminSections(): Extra {
  let users = JSON.parse(fixture('admin-users.json')) as Json[];
  let settings = JSON.parse(fixture('admin-settings.json')) as Json;
  const archipelago = JSON.parse(fixture('admin-apworlds.json')) as {
    releases: Release[];
    apworlds: Apworld[];
    versions: { hash: string }[];
  };
  const icons = JSON.parse(fixture('admin-gameicons.json')) as { icons: Json[]; missing: string[] };
  const packs = JSON.parse(fixture('admin-trackerpacks.json')) as { packs: Pack[]; games: string[]; release: string };
  let invited = 0;

  const json = (value: unknown): Answer => ({ status: 200, body: JSON.stringify(value) });
  const done: Answer = { status: 204 };
  const notFound: Answer = { status: 404, body: JSON.stringify({ message: 'Not found.' }) };

  function account(method: string, id: string, rest: string, body: Json | null): Answer | null {
    const user = users.find((one) => one.id === id);
    if (!user) return notFound;
    switch (`${method} ${rest}`) {
      case 'POST invite':
        return done;
      case 'PUT email':
        user.email = body?.email;
        return done;
      case 'PUT session-limit':
        if (body?.limit == null) delete user.sessionLimit;
        else user.sessionLimit = body.limit;
        return done;
      case 'POST block': {
        const hours = { '1h': 1, '1d': 24, '7d': 168 }[String(body?.timeOut)] ?? 24;
        user.block = {
          since: Date.now(),
          ...(body?.timeOut ? { until: Date.now() + hours * 3_600_000 } : {}),
          ...(body?.reason ? { reason: body.reason } : {}),
          by: 'Alice',
        };
        return done;
      }
      case 'DELETE block':
        delete user.block;
        return done;
      case 'DELETE avatar':
        delete user.avatar;
        return done;
      case 'POST avatar-block':
        delete user.avatar;
        user.avatarBlock = { since: Date.now(), by: 'Alice' };
        return done;
      case 'DELETE avatar-block':
        delete user.avatarBlock;
        return done;
      case 'POST delete':
        users = users.filter((one) => one !== user);
        return done;
    }
    return null;
  }

  function upload(body: { release: string; files: { fileName: string }[]; replace?: boolean }): Answer {
    const release = archipelago.releases.find((one) => one.version === body.release);
    if (!release) return notFound;
    const results = body.files.map(({ fileName }) => {
      const there = archipelago.apworlds.find((one) => one.release === release.version && one.file === fileName);
      if (there && !body.replace) return { file: fileName, conflict: { sameFile: true } };
      if (fileName.startsWith('broken')) return { file: fileName, error: 'Not an APWorld' };
      const game = gameOf(fileName);
      if (!there) {
        archipelago.apworlds.push({ file: fileName, release: release.version, source: 'uploaded', size: 4096, game });
        release.games.push({ game, source: 'uploaded', apworld: fileName });
      }
      return { file: fileName, games: [game] };
    });
    return json({ results });
  }

  function packUpload(body: { fileName: string; replace?: boolean }): Answer {
    const id = body.fileName.replace(/\.zip$/, '');
    const there = packs.packs.find((one) => one.id === id);
    if (there && !body.replace) return json({ file: body.fileName, conflict: there });
    const pack: Pack = { id, name: gameOf(id), version: '1.0', variant: '', inUse: false, size: 2048, maps: 1 };
    packs.packs = [...packs.packs.filter((one) => one.id !== id), pack];
    return json({ file: body.fileName, pack });
  }

  return (method, path, raw): Answer | null => {
    if (!path.startsWith('/api/admin/')) return null;
    const body = (raw ?? null) as Json | null;
    const user = /^\/api\/admin\/users\/([^/]+)\/([a-z-]+)$/.exec(path);
    if (user) return account(method, decodeURIComponent(user[1]!), user[2]!, body);
    const pack = /^\/api\/admin\/trackerpacks\/([^/]+)$/.exec(path);
    if (pack) {
      const found = packs.packs.find((one) => one.id === pack[1]);
      if (!found) return notFound;
      if (method === 'PUT') Object.assign(found, body);
      else if (method === 'DELETE') packs.packs = packs.packs.filter((one) => one !== found);
      else return null;
      return json(packs);
    }
    switch (`${method} ${path}`) {
      case 'GET /api/admin/users':
        return json(users);
      case 'POST /api/admin/users': {
        const invitation = { id: `u-new-${++invited}`, email: body?.email, state: 'invited', createdAt: Date.now() };
        users = [...users, invitation];
        return json(invitation);
      }
      case 'GET /api/admin/settings':
        return json(settings);
      case 'PUT /api/admin/settings':
        settings = body ?? settings;
        return done;
      case 'GET /api/admin/backup':
        return json({ state: 'ok', at: Date.now() });
      case 'GET /api/admin/versions':
        return { status: 200, body: fixture('admin-versions.json') };
      case 'GET /api/admin/apworlds':
        return json(archipelago);
      case 'POST /api/admin/apworlds':
        return upload(body as unknown as Parameters<typeof upload>[0]);
      case 'POST /api/admin/apworlds/try': {
        const { release, from, file } = body as { release: string; from: string; file: string };
        const other = archipelago.apworlds.find((one) => one.release === from && one.file === file);
        if (!other) return notFound;
        const game = other.game ?? gameOf(file);
        archipelago.apworlds.push({ ...other, release });
        const into = archipelago.releases.find((one) => one.version === release);
        into?.games.push({ game, source: 'uploaded', apworld: file });
        return json({ file, games: [game] });
      }
      case 'POST /api/admin/apworlds/remove': {
        const { release, files, versions } = body as { release: string; files: string[]; versions: string[] };
        archipelago.versions = archipelago.versions.filter((one) => !versions.includes(one.hash));
        archipelago.apworlds = archipelago.apworlds.filter(
          (one) => one.release !== release || !files.includes(one.file),
        );
        const shown = archipelago.releases.find((one) => one.version === release);
        if (shown) shown.games = shown.games.filter((one) => !one.apworld || !files.includes(one.apworld));
        return done;
      }
      case 'GET /api/admin/gameicons':
        return json(icons);
      case 'POST /api/admin/gameicons': {
        const game = String(body?.game);
        const icon = { game, file: `${game}.png`, type: 'image/png', width: 128, height: 64, size: 2048, hash: 'f00d' };
        icons.icons = [...icons.icons.filter((one) => one.game !== game), icon];
        icons.missing = icons.missing.filter((one) => one !== game);
        return json({ icons: icons.icons });
      }
      case 'POST /api/admin/gameicons/remove':
        icons.icons = icons.icons.filter((one) => one.game !== body?.game);
        return json({ icons: icons.icons });
      case 'GET /api/admin/trackerpacks':
        return json(packs);
      case 'POST /api/admin/trackerpacks':
        return packUpload(body as unknown as Parameters<typeof packUpload>[0]);
    }
    return null;
  };
}
