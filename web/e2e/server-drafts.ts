// The made-up server's routes of a session being put together, for FakeServer's `use`: the draft as its people
// change it (people added and changed, slots added, changed and removed, its settings), generated as a new session is.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { Answer, Extra } from './server.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`./fixtures/${name}.json`, import.meta.url)), 'utf8');
const json = (value: unknown, status = 200): Answer => ({ status, body: JSON.stringify(value) });
const DONE: Answer = { status: 204 };

interface Slot {
  id: string;
  name: string;
  game: string;
  yaml?: string;
  form?: { name: string; game: string; options: Record<string, unknown> };
}
interface Person {
  id: string;
  name: string;
  role: string;
  plays: boolean;
  ready: boolean;
  invited: boolean;
  confirmed: boolean;
  addedBy?: string;
  slots?: Slot[];
}
interface Draft {
  id: string;
  you: string;
  slotsEach: number;
  visibility: string;
  settings?: unknown;
  state: string;
  people: Person[];
}

export class DraftsFake {
  /** `null`: there is none (any more). */
  draft: Draft | null;
  /** The next slot saved refused. */
  slotRefused: Answer | null = null;
  private changes = 0;

  constructor(name: 'draft' | 'draft-player' | null) {
    this.draft = name && JSON.parse(fixture(name));
  }

  /** Someone changed it. */
  touch() {
    this.changes++;
    if (this.draft) this.draft.state = `changed-${this.changes}`;
  }

  readonly routes: Extra = (method, path, body, query): Answer | null => {
    if (path === '/api/drafts') return this.all(method, body as Record<string, never>);
    const [, id, part, one] = /^\/api\/drafts\/([^/]+)(?:\/([^/]+))?(?:\/([^/]+))?$/.exec(path) ?? [];
    if (!id) return null;
    const draft = this.draft;
    if (!draft || draft.id !== id) return json({ message: 'None.', code: 'NO_DRAFT' }, 404);
    if (method === 'GET' && !part) return query.get('seen') === draft.state ? DONE : json(draft);
    if (method === 'GET') return json(JSON.parse(fixture('people-choices')));
    const answer = this.change(draft, method, part, one, body as Record<string, never>);
    this.touch();
    return answer;
  };

  private all(method: string, body: Record<string, never>): Answer {
    if (method === 'GET') return json(this.draft ? JSON.parse(fixture('drafts')) : []);
    const draft: Draft = { ...JSON.parse(fixture('draft')), ...(body as object) };
    draft.people = draft.people.slice(0, 1).map((one) => ({ ...one, plays: body.plays, ready: false, slots: [] }));
    this.draft = draft;
    return json(draft, 201);
  }

  private change(
    draft: Draft,
    method: string,
    part: string | undefined,
    one: string | undefined,
    body: Record<string, never>,
  ): Answer {
    if (!part) {
      if (method === 'DELETE') this.draft = null;
      else draft.slotsEach = body.slotsEach;
      return DONE;
    }
    if (part === 'settings') draft.settings = body;
    if (part === 'people') this.people(draft, method, one, body);
    if (part === 'slots') return this.slots(draft, method, one, body);
    if (part === 'generate') {
      this.draft = null;
      return json({ id: draft.id, state: 'running', startedAt: 1765800000000 }, 202);
    }
    return DONE;
  }

  private people(draft: Draft, method: string, one: string | undefined, body: Record<string, never>) {
    if (method === 'POST') {
      const invited = body.userId === undefined;
      const [id, name] = invited ? ['u-9f8e', 'Invited-9f8e'] : [body.userId, body.userId === 'u-eve' ? 'Eve' : 'Erin'];
      const asked = { confirmed: false, addedBy: 'Alice' };
      draft.people.push({ id, name, role: 'player', plays: true, ready: false, invited, ...asked, slots: [] });
    } else if (method === 'DELETE') {
      draft.people = draft.people.filter(({ id }) => id !== one);
    } else {
      const person = draft.people.find(({ id }) => id === one)!;
      Object.assign(person, body);
      if (!person.plays) person.slots = [];
    }
  }

  private slots(draft: Draft, method: string, one: string | undefined, body: Record<string, never>): Answer {
    if (method !== 'DELETE' && this.slotRefused) return this.slotRefused;
    const { form, yaml, owner } = (body ?? {}) as unknown as { form?: Slot['form']; yaml?: string; owner?: string };
    const read = (key: string) => new RegExp(`^${key}: *"?(.+?)"?$`, 'm').exec(yaml ?? '')?.[1] ?? '?';
    const made = (id: string): Slot => ({
      id,
      name: form?.name ?? read('name'),
      game: form?.game ?? read('game'),
      yaml: yaml ?? `name: ${form?.name}\n`,
      ...(form && { form }),
    });
    if (method === 'POST') {
      const person = draft.people.find(({ id }) => id === (owner ?? draft.you))!;
      const slot = made(`s-${this.changes}`);
      person.slots = [...(person.slots ?? []), slot];
      person.plays = true;
      return json({ id: slot.id }, 201);
    }
    for (const person of draft.people) {
      person.slots = person.slots?.flatMap((slot) =>
        slot.id !== one ? [slot]
        : method === 'DELETE' ? []
        : [made(slot.id)],
      );
    }
    return DONE;
  }
}
