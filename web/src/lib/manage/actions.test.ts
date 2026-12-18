// The Session-Management panel's actions with a made-up server that records every request with its body: a running
// session's (finish, its cancel, reopen, its auto-deletion, keep running, delete), its game server's and its
// console's, the finished sessions', a slot's save and invitation, a person given or taken a part, the sections'
// buttons (the spoiler log's run tried again, the logic built again, a Minecraft server's); one at a time, why one
// went wrong, what is asked for again after it. The console's history walks up and down.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { beforeAll, describe, expect, it } from 'vitest';
import type { Requester } from '#lib/app/call.ts';
import { i18n } from '#lib/i18n.svelte.ts';
import { decodeMinecraft, personAdd, texts } from '#lib/shared.ts';
import { ConsoleHistory, PastActions, SessionActions, SlotSaving } from './actions.svelte.ts';
import { LogicState, MinecraftState, PeopleState, SpoilerRunState } from './manage.svelte.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const BASE = '/api/sessions/Testrun';
const en = texts('en');

beforeAll(() => {
  i18n.lang = 'en';
  i18n.t = texts('en');
});

type Reply = { status: number; body: string } | null;

/**
 * Answers by method and path (`null`: none; not given: a 204 for a change, a 404 for a question); what was asked, with
 * its body. [hold]: the next request waits until it is let go (`release`).
 */
function server(answers: Record<string, Reply> = {}) {
  const asked: string[] = [];
  let held: (() => void) | null = null;
  let holding = false;
  const requester: Requester = {
    request: async (method, path, body) => {
      asked.push(body ? `${method} ${path} ${body}` : `${method} ${path}`);
      if (holding) {
        holding = false;
        await new Promise<void>((resolve) => (held = resolve));
      }
      const answer = answers[`${method} ${path}`];
      if (answer !== undefined) return answer;
      return method === 'GET' ? { status: 404, body: '' } : { status: 204, body: '' };
    },
  };
  return {
    requester,
    asked,
    answers,
    hold: () => (holding = true),
    release: () => held?.(),
  };
}

const ok = (body: string) => ({ status: 200, body });
const refused = { status: 409, body: JSON.stringify({ message: 'Not now.' }) };

const settled = async () => {
  for (let i = 0; i < 5; i++) await new Promise((resolve) => setTimeout(resolve, 0));
};

describe("a running session's actions", () => {
  it('send what the old panel sends, then ask for its view and the list again', async () => {
    const s = server();
    let reloaded = 0;
    let changed = 0;
    const actions = new SessionActions(
      s.requester,
      'Testrun',
      async () => reloaded++,
      () => changed++,
    );
    await actions.finish();
    await actions.cancelFinish();
    await actions.reopen();
    await actions.keep(true);
    expect(s.asked).toEqual([
      `POST ${BASE}/manage/finish`,
      `POST ${BASE}/manage/finish/cancel`,
      `POST ${BASE}/manage/reopen`,
      `POST ${BASE}/manage/keep {"keep":true}`,
    ]);
    expect(reloaded).toBe(4);
    expect(changed).toBe(4);
    // Keep running: an Administrator's route, its view only
    await actions.keepRunning(false);
    expect(s.asked.at(-1)).toBe('PUT /api/admin/sessions/Testrun/keep-running {"keepRunning":false}');
    expect(reloaded).toBe(5);
    expect(changed).toBe(4);
  });

  it('one at a time, and why one went wrong until the next one', async () => {
    const s = server({ [`POST ${BASE}/manage/finish`]: refused });
    const actions = new SessionActions(
      s.requester,
      'Testrun',
      async () => {},
      () => {},
    );
    s.hold();
    const first = actions.finish();
    await settled();
    expect(actions.action.busy).toBe(true);
    await actions.reopen();
    expect(s.asked).toEqual([`POST ${BASE}/manage/finish`]);
    s.release();
    await first;
    expect(actions.action.busy).toBe(false);
    expect(actions.action.problem).toBe('Not now.');
    await actions.reopen();
    expect(actions.action.problem).toBeNull();
  });

  it("deleted: gone once the tracker took it, the game server's problem with it", async () => {
    const s = server({ [`DELETE ${BASE}/manage`]: refused });
    let changed = 0;
    const actions = new SessionActions(
      s.requester,
      'Testrun',
      async () => {},
      () => changed++,
    );
    await actions.remove();
    expect(actions.gone).toBe(false);
    expect(actions.action.problem).toBe('Not now.');
    expect(changed).toBe(0);
    s.answers[`DELETE ${BASE}/manage`] = { status: 204, body: '' };
    actions.control.problem = 'Old problem';
    await actions.remove();
    expect(actions.gone).toBe(true);
    expect(actions.control.problem).toBeNull();
    expect(changed).toBe(1);
  });

  it("its game server's buttons and console lines, each one at a time", async () => {
    const s = server({ [`POST ${BASE}/manage/server/stop`]: null });
    let changed = 0;
    const actions = new SessionActions(
      s.requester,
      'Testrun',
      async () => {},
      () => changed++,
    );
    await actions.server('start');
    await actions.server('restart');
    await actions.server('stop');
    expect(actions.control.problem).toBe(en.common.serverUnreachable);
    await actions.command('/players');
    expect(s.asked).toEqual([
      `POST ${BASE}/manage/server/start`,
      `POST ${BASE}/manage/server/restart`,
      `POST ${BASE}/manage/server/stop`,
      `POST ${BASE}/manage/command {"line":"/players"}`,
    ]);
    expect(changed).toBe(4);
    expect(actions.console.problem).toBeNull();
  });
});

describe("the console's history", () => {
  it('walks up and down through the commands sent, newest first; one sent again moves to the newest', () => {
    const history = new ConsoleHistory();
    history.input = '   ';
    expect(history.take()).toBeNull();
    for (const line of ['/players', ' /status ', '/players']) {
      history.input = line;
      history.take();
    }
    expect(history.input).toBe('');
    history.up();
    expect(history.input).toBe('/players');
    history.up();
    expect(history.input).toBe('/status');
    history.up();
    expect(history.input).toBe('/status');
    history.down();
    expect(history.input).toBe('/players');
    history.down();
    expect(history.input).toBe('');
    history.down();
    expect(history.input).toBe('');
  });
});

describe('the finished sessions', () => {
  it('are reopened, kept and deleted by their own paths, the list asked for again', async () => {
    const s = server({ ['DELETE /api/sessions/Fridayrun/manage']: refused });
    let changed = 0;
    const past = new PastActions(s.requester, () => changed++);
    await past.reopen('Lastweekrun');
    await past.keep('Lastweekrun', false);
    await past.remove('Fridayrun');
    expect(s.asked).toEqual([
      'POST /api/sessions/Lastweekrun/manage/reopen',
      'POST /api/sessions/Lastweekrun/manage/keep {"keep":false}',
      'DELETE /api/sessions/Fridayrun/manage',
    ]);
    expect(changed).toBe(3);
    expect(past.action.problem).toBe('Not now.');
  });
});

describe("a slot's editor", () => {
  it('saves who plays it, not a slot that cannot be named in a path', async () => {
    const s = server();
    let saved = 0;
    const saving = new SlotSaving(s.requester, 'Testrun', () => saved++);
    await saving.save('Alice 2', true, '{"userIds":["u-alice"],"open":false}');
    await saving.save('..', false, '{"userIds":[],"open":true}');
    expect(s.asked).toEqual([`POST ${BASE}/manage/slots/Alice%202 {"userIds":["u-alice"],"open":false}`]);
    expect(saved).toBe(1);
  });

  it("invites an address: the new account, or why not as the save's problem", async () => {
    const s = server({ [`POST ${BASE}/manage/invite`]: ok('{"id": "u-new", "email": "new@example.org"}') });
    const saving = new SlotSaving(s.requester, 'Testrun', () => {});
    const user = await saving.invite(' new@example.org ');
    expect(s.asked).toEqual([`POST ${BASE}/manage/invite {"email":"new@example.org"}`]);
    expect(user?.id).toBe('u-new');
    expect(user?.invited).toBe(true);
    s.answers[`POST ${BASE}/manage/invite`] = refused;
    expect(await saving.invite('new@example.org')).toBeNull();
    expect(saving.saving.problem).toBe('Not now.');
    s.answers[`POST ${BASE}/manage/invite`] = ok('[]');
    expect(await saving.invite('new@example.org')).toBeNull();
    expect(saving.saving.problem).toBe(en.common.unexpectedAnswer);
  });
});

describe("the session's people", () => {
  it('come with the accounts to give a part; a part given, changed, taken; the list asked for again', async () => {
    const s = server({
      [`GET ${BASE}/people`]: ok(fixture('manage-people.json')),
      [`GET ${BASE}/people/choices`]: ok(fixture('people-choices.json')),
      [`DELETE ${BASE}/people/u-carol`]: refused,
    });
    const people = new PeopleState(s.requester, 'Testrun');
    await people.load();
    expect(Array.from(people.choices?.options ?? []).map((o) => o.label)).toContain('Eve');
    const body = personAdd(en, 'support', 'u-eve', '', false).body;
    expect(await people.add(body)).toBeNull();
    expect(await people.change('u-bob', 'manager')).toBeNull();
    expect(await people.change('u-carol', null)).toBe('Not now.');
    expect(s.asked.filter((a) => !a.startsWith('GET'))).toEqual([
      `POST ${BASE}/people {"role":"support","userId":"u-eve"}`,
      `PUT ${BASE}/people/u-bob {"role":"manager"}`,
      `DELETE ${BASE}/people/u-carol`,
    ]);
    expect(s.asked.filter((a) => a === `GET ${BASE}/people`)).toHaveLength(4);
  });
});

describe("the sections' buttons", () => {
  const deps = {
    now: () => 0,
    setTimeout: () => 0,
    clearTimeout: () => {},
    hidden: () => false,
    onVisibility: () => () => {},
    stream: () => {
      throw new Error('no stream');
    },
  };

  it('a stopped run tried again, the logic built again: their state asked for again either way', async () => {
    const s = server({
      [`GET ${BASE}/manage/spoiler-run`]: ok('{"progress": {"level": 2, "stopped": "out of memory"}}'),
      [`GET ${BASE}/manage/logic`]: ok(fixture('logic.json')),
      [`POST ${BASE}/manage/logic/rebuild`]: refused,
    });
    const run = new SpoilerRunState(s.requester, 'Testrun', 'manage', deps);
    await run.retry();
    const logic = new LogicState(s.requester, 'Testrun', false, deps);
    await logic.rebuild();
    expect(s.asked).toEqual([
      `POST ${BASE}/manage/spoiler-run/retry`,
      `GET ${BASE}/manage/spoiler-run`,
      `POST ${BASE}/manage/logic/rebuild`,
      `GET ${BASE}/manage/logic`,
    ]);
    expect(run.run?.retry('manage')).toBe(true);
    expect(run.retrying.problem).toBeNull();
    expect(logic.rebuilding.problem).toBe('Not now.');
  });

  it("a Minecraft server's: its problem kept for its slot, a stop's success doesn't take it away", async () => {
    const s = server({
      [`GET ${BASE}/manage/minecraft`]: ok(fixture('minecraft.json')),
      [`POST ${BASE}/manage/minecraft/Testplayer/direct`]: refused,
    });
    const minecraft = new MinecraftState(s.requester, 'Testrun', false, deps);
    const servers = decodeMinecraft(fixture('minecraft.json'))!;
    const [dontHost, stop] = Array.from(servers.buttons(en, 'Testrun', 'Testplayer', false));
    await minecraft.press('Testplayer', dontHost!);
    expect(minecraft.problems.get('Testplayer')).toBe('Not now.');
    await minecraft.press('Testplayer', stop!);
    expect(minecraft.problems.get('Testplayer')).toBe('Not now.');
    s.answers[`POST ${BASE}/manage/minecraft/Testplayer/direct`] = { status: 204, body: '' };
    await minecraft.press('Testplayer', dontHost!);
    expect(minecraft.problems.has('Testplayer')).toBe(false);
    expect(s.asked.filter((a) => a.startsWith('POST'))).toEqual([
      `POST ${BASE}/manage/minecraft/Testplayer/direct {"direct":false}`,
      `POST ${BASE}/manage/minecraft/Testplayer/stop`,
      `POST ${BASE}/manage/minecraft/Testplayer/direct {"direct":false}`,
    ]);
    expect(minecraft.servers?.slots).toContain('Testplayer');
  });
});
