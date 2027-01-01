// The made-up server's routes of a new session, for FakeServer's `use`: the ID's check (a word nobody wants refused),
// the YAMLs' check (each made-up YAML's `name:` and `game:` read from its text: one without a name isn't a player YAML,
// the game "Missing Game" has no APWorld), a seed's upload and its forgetting, an address invited, the creation (sent;
// asked about, it goes on a stage at a time and then ends as [NewSessionFake.ending] says; its log; cancelled;
// forgotten), the user's own creation after a reload; once one is done, the panel's sessions (`GET /api/manage`) have
// it. Its state is kept by server ([newSessionFake]), so a second `use` of the same server's routes changes nothing.
// Its own fixture reader: server.ts may read this file, so only its types are taken from there.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { Answer, Extra } from './server.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`./fixtures/${name}`, import.meta.url)), 'utf8');

const json = (text: string): Answer => ({ status: 200, body: text });
const refusal = (status: number, message: string, detail?: string): Answer => ({
  status,
  body: JSON.stringify(detail ? { message, detail } : { message }),
});

/** What the routes answer, by server; a test changes it before or while the page runs. */
export interface NewSessionFake {
  /** IDs the server refuses (a word nobody wants in one). */
  unwanted: string[];
  /** The seed's upload refused (with what the gateway said); `null`: taken (new-seed.json). */
  seedRefused: Answer | null;
  /** The invitation refused; `null`: a new account with only its address. */
  inviteRefused: Answer | null;
  /** `POST /api/sessions` refused; `null`: it generates. */
  createRefused: Answer | null;
  /** How a creation ends after its running stages: `done`, `failed`, or `running` (it never ends by itself). */
  ending: 'done' | 'failed' | 'running';
  /** The user's own creation after a reload (`GET …/creation`): `null` none. */
  own: string | null;
  /** The creation as it stands (`null`: none), and how often it was asked about. */
  creation: Record<string, unknown> | null;
  asked: number;
  /** A cancel asked for: it ends cancelled at the next asking. */
  cancelled: boolean;
}

const fakes = new WeakMap<object, NewSessionFake>();

/** The routes' state of [server]. */
export function newSessionFake(server: object): NewSessionFake {
  let fake = fakes.get(server);
  if (!fake) {
    fake = {
      unwanted: ['nasty-word'],
      seedRefused: null,
      inviteRefused: null,
      createRefused: null,
      ending: 'done',
      own: null,
      creation: null,
      asked: 0,
      cancelled: false,
    };
    fakes.set(server, fake);
  }
  return fake;
}

/** A made-up YAML's slot: its `name:` and `game:` lines (no name: not a player YAML). */
function slotOf(text: string): { name: string; game: string } | null {
  const name = /^name:\s*(.+)$/m.exec(text)?.[1]?.trim();
  const game = /^game:\s*(.+)$/m.exec(text)?.[1]?.trim() ?? 'Hollow Knight';
  return name ? { name, game } : null;
}

/** The YAMLs' check: their slots, a file without a name refused, a game without an APWorld said. */
/** The older APWorld of Celeste still kept. */
export const OLDER_CELESTE = '5f'.repeat(32);

function inspect(body: unknown): Answer {
  const yamls = (body as { yamls?: { fileName: string; content: string }[] }).yamls ?? [];
  const worlds: { fileName: string; name: string; game: string }[] = [];
  const problems: Record<string, unknown>[] = [];
  const invalid: string[] = [];
  for (const yaml of yamls) {
    const slot = slotOf(yaml.content);
    if (!slot) {
      invalid.push(yaml.fileName);
      problems.push({
        message: `${yaml.fileName} isn't a player YAML.`,
        code: 'YAML_NOT_PLAYER',
        args: { file: yaml.fileName },
      });
      continue;
    }
    worlds.push({ fileName: yaml.fileName, ...slot });
    if (slot.game === 'Missing Game') {
      problems.push({ message: 'No APWorld.', code: 'NO_APWORLD', args: { game: slot.game, file: yaml.fileName } });
    }
  }
  const celeste = { game: 'Celeste', newest: '1.2.0', older: [{ hash: OLDER_CELESTE, version: '1.1.0' }] };
  const versions = worlds.some(({ game }) => game === 'Celeste') ? [celeste] : [];
  return json(JSON.stringify(invalid.length > 0 ? { worlds: [], problems, invalid } : { worlds, problems, versions }));
}

/** The creation at its next asking: a running stage, then its end. */
function next(fake: NewSessionFake): Record<string, unknown> | null {
  if (!fake.creation) return null;
  fake.asked++;
  if (fake.cancelled) {
    fake.creation = { ...fake.creation, state: 'cancelled' };
  } else if (fake.asked >= 2 && fake.ending !== 'running') {
    fake.creation = JSON.parse(fixture(fake.ending === 'done' ? 'new-created.json' : 'new-failed.json'));
  } else {
    fake.creation = JSON.parse(fixture('new-creation.json'));
  }
  return fake.creation;
}

/** The routes; [server]'s `manage` (the panel's sessions) gets the session once it is created. */
export function newSessionRoutes(server: { manage: string }): Extra {
  const fake = newSessionFake(server);
  return (method, path, body, query): Answer | null => {
    const key = `${method} ${path}`;
    switch (key) {
      case 'GET /api/sessions/new/id': {
        const id = query.get('id') ?? '';
        return fake.unwanted.includes(id)
          ? refusal(409, 'Nobody wants that word in an ID.')
          : { status: 204 };
      }
      case 'POST /api/sessions/new/inspect':
        return inspect(body);
      case 'POST /api/sessions/new/seed':
        return fake.seedRefused ?? json(fixture('new-seed.json'));
      case 'POST /api/sessions/new/invite': {
        if (fake.inviteRefused) return fake.inviteRefused;
        const email = (body as { email?: string }).email ?? '';
        return json(JSON.stringify({ id: `u-invited-${email}`, email }));
      }
      case 'POST /api/sessions': {
        if (fake.createRefused) return fake.createRefused;
        fake.asked = 0;
        fake.cancelled = false;
        fake.creation = { id: (body as { id: string }).id, state: 'running', startedAt: 1765800000000 };
        return json(JSON.stringify(fake.creation));
      }
      case 'GET /api/sessions/new/creation':
        if (fake.own) {
          fake.creation = JSON.parse(fake.own) as Record<string, unknown>;
          fake.own = null;
          return json(JSON.stringify(fake.creation));
        }
        return { status: 204 };
    }
    if (path.startsWith('/api/sessions/new/seed/') && method === 'DELETE') return { status: 204 };
    const creation = /^\/api\/sessions\/new\/creation\/([^/]+)(\/log(?:\.txt)?)?$/.exec(path);
    if (!creation) return null;
    if (creation[2] === '/log') {
      const since = Number(query.get('since') ?? '0');
      const log = JSON.parse(fixture('new-log.json')) as { lines: { n: number }[]; last: number };
      return json(JSON.stringify({ ...log, lines: log.lines.filter((line) => line.n > since) }));
    }
    if (creation[2] === '/log.txt') return { status: 200, body: 'Generating for 2 players\n' };
    if (method === 'GET') {
      const now = next(fake);
      return now ? json(JSON.stringify(now)) : { status: 204 };
    }
    if (method === 'DELETE') {
      const state = fake.creation?.state;
      if (state === 'running') {
        fake.cancelled = true;
      } else if (state === 'done') {
        // Done and seen: the panel's sessions have it now
        const created = (fake.creation?.created ?? {}) as { id?: string; seedName?: string };
        const list = JSON.parse(server.manage) as { sessions: Record<string, unknown>[] } & Record<string, unknown>;
        const entry = {
          id: created.id,
          seedName: created.seedName,
          title: created.id,
          status: 'live',
          createdAt: 1765800000000,
          players: ['Alice', 'Bob'],
          myRole: 'manager',
          slots: 2,
          server: { status: 'starting', seed: `AP_${created.seedName}.zip` },
        };
        server.manage = JSON.stringify({ ...list, sessions: [entry, ...list.sessions] });
        fake.creation = null;
      } else {
        fake.creation = null;
      }
      return { status: 204 };
    }
    return null;
  };
}
