// A new session's page with a made-up server that records every request with its body, and a clock that moves only
// when told: the release picked and the user's own creation asked for at the start; the YAMLs checked as picked (too
// many together refused unsent), files that aren't player YAMLs left out and the others checked again, one removed
// checked again, all removed not; the ID asked about a moment after the last change; a seed taken and refused; an
// address invited; the generation sent, followed with its log and done (the creation forgotten, the session handed
// on), failed (its log kept, then forgotten), cancelled, lost after a restart, and after a reload come back.
import { beforeAll, describe, expect, it } from 'vitest';
import { i18n } from '#lib/i18n.svelte.ts';
import { decodeAdminOverview, newSessionView, texts, type AdminOverviewJs, type CreationJs } from '#lib/shared.ts';
import { FakeDeps, fakeServer, ok, settled, type FakeAnswer } from '../cheats/fakes.ts';
import { IdCheck, NewSession } from './newsession.svelte.ts';

const CREATION = '/api/sessions/new/creation';
const INSPECT = 'POST /api/sessions/new/inspect';

beforeAll(() => {
  i18n.lang = 'en';
  i18n.t = texts('en');
});

const overview = decodeAdminOverview(
  JSON.stringify({
    sessions: [{ id: 'Testrun', seedName: '1', title: 'Thursday Testrun', status: 'live' }],
    apVersions: ['0.6.4', '0.6.3'],
    people: [
      { id: 'u-alice', name: 'Alice' },
      { id: 'u-bob', name: 'Bob' },
    ],
    capacity: 4,
    suggestedId: 'friday-chaos',
    taken: ['hidden-run'],
    inUse: 1,
    left: 1,
  }),
) as AdminOverviewJs;

const YAMLS = [
  { fileName: 'alice.yaml', content: 'name: Alice\ngame: Hollow Knight' },
  { fileName: 'bob.yaml', content: 'name: Bob\ngame: Celeste' },
];

const WORLDS = JSON.stringify({
  worlds: [
    { fileName: 'alice.yaml', name: 'Alice', game: 'Hollow Knight' },
    { fileName: 'bob.yaml', name: 'Bob', game: 'Celeste' },
  ],
});

const refused = (message: string, detail?: string) => ({
  status: 409,
  body: JSON.stringify(detail ? { message, detail } : { message }),
});

const creation = (state: string, extra: Record<string, unknown> = {}) =>
  ok(JSON.stringify({ id: 'friday-chaos', state, ...extra }));

const noLog = ok(JSON.stringify({ lines: [], last: 0 }));

/** A page's state with [answers] (no creation of the user's own unless given), begun with the overview. */
function started(answers: Record<string, FakeAnswer | ((body: string | null) => FakeAnswer)> = {}) {
  const server = fakeServer({ [`GET ${CREATION}`]: ok(''), [INSPECT]: ok(WORLDS), ...answers });
  const deps = new FakeDeps();
  const created: CreationJs[] = [];
  const session = new NewSession(server.requester, deps, (c) => created.push(c));
  session.begin(overview);
  return { server, deps, session, created };
}

const bodies = (server: ReturnType<typeof fakeServer>, key: string) =>
  server.asked.filter((a) => a.key === key).map((a) => JSON.parse(a.body ?? 'null') as Record<string, unknown>);

/** Both slots played by someone. */
async function filled(page: ReturnType<typeof started>) {
  page.session.picked(YAMLS);
  await settled();
  page.session.form = page.session.form.withUsers('Alice', ['u-alice']).withUsers('Bob', ['u-bob']);
}

describe('a new session', () => {
  it("starts with the newest release and asks for the user's own creation once", async () => {
    const { server, session } = started();
    session.begin(overview);
    await settled();
    expect(server.count(`GET ${CREATION}`)).toBe(1);
    expect(session.suggested).toBe('friday-chaos');
    expect(session.form.version).toBe('0.6.4');
    expect(session.busy).toBe(false);
  });

  it('checks the YAMLs as they are picked, and refuses too many together without sending them', async () => {
    const { server, session } = started();
    session.picked(YAMLS);
    await settled();
    expect(bodies(server, INSPECT)).toEqual([{ yamls: YAMLS, apVersion: '0.6.4', locks: false }]);
    const view = newSessionView(i18n.t!, session.form, overview, false, true);
    expect(Array.from(view.slots, (row) => row.name)).toEqual(['Alice', 'Bob']);
    // Together more than a session's request may bring
    session.picked([{ fileName: 'huge.yaml', content: 'x'.repeat(8 * 1024 * 1024) }]);
    await settled();
    expect(server.count(INSPECT)).toBe(1);
    expect(session.pickProblems).toHaveLength(1);
    expect(session.pickProblems[0]).toContain('huge.yaml');
    session.picking();
    expect(session.pickProblems).toEqual([]);
    session.pickFailed('big.yaml', 'too-large', 8 * 1024 * 1024);
    expect(session.pickProblems[0]).toContain('big.yaml');
  });

  it("leaves out files that aren't player YAMLs and checks the others again", async () => {
    const notYaml = { message: 'Not a player YAML.', code: 'YAML_NOT_PLAYER', args: { file: 'notes.txt' } };
    let round = 0;
    const { server, session } = started({
      [INSPECT]: () =>
        round++ === 0 ? ok(JSON.stringify({ worlds: [], problems: [notYaml], invalid: ['notes.txt'] })) : ok(WORLDS),
    });
    session.picked([...YAMLS, { fileName: 'notes.txt', content: 'hello' }]);
    await settled();
    const sent = bodies(server, INSPECT);
    expect(sent).toHaveLength(2);
    expect((sent[1]!.yamls as { fileName: string }[]).map((y) => y.fileName)).toEqual(['alice.yaml', 'bob.yaml']);
    const view = newSessionView(i18n.t!, session.form, overview, false, true);
    expect(view.refused).toHaveLength(1);
    expect(view.slots).toHaveLength(2);
  });

  it('checks again after a YAML is removed, not after all of them are', async () => {
    const { server, session } = started();
    session.picked(YAMLS);
    await settled();
    session.removing = 'bob.yaml';
    session.remove('bob.yaml');
    await settled();
    expect(session.removing).toBeNull();
    expect(bodies(server, INSPECT).at(-1)!.yamls).toEqual([YAMLS[0]]);
    session.remove('');
    await settled();
    expect(server.count(INSPECT)).toBe(2);
    expect(session.form.yamlCount).toBe(0);
  });

  it('asks the server about the ID a moment after the last change, only while it looks fine', async () => {
    const server = fakeServer({ 'GET /api/sessions/new/id?id=nasty-word': refused('Not that word.') });
    const deps = new FakeDeps();
    const check = new IdCheck(server.requester, deps);
    check.follow('nasty', null);
    deps.advance(200);
    check.follow('nasty-word', null);
    deps.advance(399);
    expect(server.asked).toEqual([]);
    deps.advance(1);
    await settled();
    expect(server.asked.map((a) => a.key)).toEqual(['GET /api/sessions/new/id?id=nasty-word']);
    expect(check.refused).toBe('Not that word.');
    // Its form is wrong already: not asked
    check.follow('ab', 'Too short.');
    deps.advance(1000);
    await settled();
    expect(server.asked).toHaveLength(1);
    expect(check.refused).toBeNull();
  });

  it("takes a seed from elsewhere, says why one was refused, and forgets it with the gateway", async () => {
    const seed = { token: 'seed-token', seedName: '12345', release: '0.6.3', generatedWith: '0.6.1', slots: [] };
    const { server, session } = started({ 'POST /api/sessions/new/seed': refused('Not a seed.', 'no zip') });
    await session.seedPicked([{ fileName: 'AP_12345.zip', content: 'UEsDBA==' }]);
    expect(bodies(server, 'POST /api/sessions/new/seed')).toEqual([
      { fileName: 'AP_12345.zip', base64: 'UEsDBA==', apVersion: '0.6.4' },
    ]);
    const view = newSessionView(i18n.t!, session.form, overview, true, true);
    expect(Array.from(view.problems)).toEqual(['Not a seed.: no zip']);
    server.answers['POST /api/sessions/new/seed'] = ok(JSON.stringify(seed));
    await session.seedPicked([{ fileName: 'AP_12345.zip', content: 'UEsDBA==' }]);
    expect(session.form.seedToken).toBe('seed-token');
    expect(session.form.version).toBe('0.6.3');
    expect(session.seedChecking).toBe(false);
    session.removeSeed();
    await settled();
    expect(server.count('DELETE /api/sessions/new/seed/seed-token')).toBe(1);
    expect(session.form.seedToken == null).toBe(true);
  });

  it('invites an address from a slot, or says below it why not', async () => {
    const { server, session } = started({
      'POST /api/sessions/new/invite': refused('No mail server.'),
    });
    expect(await session.invite('Alice', ' erin@example.org ')).toBeNull();
    expect(bodies(server, 'POST /api/sessions/new/invite')).toEqual([{ email: 'erin@example.org' }]);
    expect(session.inviteProblems).toEqual({ Alice: 'No mail server.' });
    server.answers['POST /api/sessions/new/invite'] = ok(JSON.stringify({ id: 'u-erin', email: 'erin@example.org' }));
    const user = await session.invite('Alice', 'erin@example.org');
    expect(user?.id).toBe('u-erin');
    expect(session.inviteProblems).toEqual({});
  });
});

describe("a new session's generation", () => {
  it('sends the form, follows it twice a second with its log, and hands the session on once done', async () => {
    let asked = 0;
    const page = started({
      'POST /api/sessions': creation('running', { progress: { stage: 'CHECKING', percent: 0 } }),
      [`GET ${CREATION}/friday-chaos`]: () =>
        asked++ === 0
          ? creation('running', { progress: { stage: 'FILLING', percent: 40, cpu: 2 }, startedAt: 5 })
          : creation('done', { created: { id: 'friday-chaos', seedName: '1', locked: ['Bob'] } }),
      [`GET ${CREATION}/friday-chaos/log?since=0`]: ok(
        JSON.stringify({ lines: [{ n: 1, ts: 0, text: '$ python Generate.py' }], last: 1 }),
      ),
      [`GET ${CREATION}/friday-chaos/log?since=1`]: ok(JSON.stringify({ lines: [], last: 1 })),
    });
    const { server, deps, session, created } = page;
    await filled(page);
    const generating = session.generate('friday-chaos');
    expect(session.busy).toBe(true);
    await generating;
    const sent = bodies(server, 'POST /api/sessions')[0]!;
    expect(sent.id).toBe('friday-chaos');
    expect((sent.worlds as { name: string; userIds: string[] }[]).map((w) => [w.name, w.userIds])).toEqual([
      ['Alice', ['u-alice']],
      ['Bob', ['u-bob']],
    ]);
    expect(sent.apVersion).toBe('0.6.4');
    // Twice a second: how far, then its log
    deps.advance(499);
    await settled();
    expect(server.count(`GET ${CREATION}/friday-chaos`)).toBe(0);
    deps.advance(1);
    await settled();
    expect(session.progress).not.toBeNull();
    expect(session.startedAt).toBe(5);
    expect(session.quietSince).toBe(deps.now());
    expect(session.log.size).toBe(1);
    expect(session.log.newestFirst()[0]!.gateway).toBe(true);
    deps.advance(500);
    await settled();
    expect(session.busy).toBe(false);
    expect(server.count(`DELETE ${CREATION}/friday-chaos`)).toBe(1);
    expect(created.map((c) => [c.createdId, Array.from(c.locked)])).toEqual([['friday-chaos', ['Bob']]]);
  });

  it('a refused form stops at once and says why with what another program said', async () => {
    const page = started({ 'POST /api/sessions': refused('Generation refused.', 'Traceback') });
    await filled(page);
    await page.session.generate('friday-chaos');
    expect(page.session.busy).toBe(false);
    expect(page.session.error).toEqual({ message: 'Generation refused.', detail: 'Traceback' });
  });

  it('a failed one keeps its log until back to the form, which forgets it', async () => {
    const page = started({
      'POST /api/sessions': creation('running'),
      [`GET ${CREATION}/friday-chaos`]: creation('failed', {
        error: { message: 'Generation failed.', detail: 'Exception: boom' },
      }),
      [`GET ${CREATION}/friday-chaos/log?since=0`]: ok(
        JSON.stringify({ lines: [{ n: 1, ts: 0, text: 'Exception: boom' }], last: 1 }),
      ),
    });
    const { server, deps, session } = page;
    await filled(page);
    await session.generate('friday-chaos');
    deps.advance(500);
    await settled();
    expect(session.busy).toBe(false);
    expect(session.failedId).toBe('friday-chaos');
    expect(session.error).toEqual({ message: 'Generation failed.', detail: 'Exception: boom' });
    expect(session.log.size).toBe(1);
    session.backToForm();
    await settled();
    expect(session.failedId).toBeNull();
    expect(session.log.size).toBe(0);
    expect(server.count(`DELETE ${CREATION}/friday-chaos`)).toBe(1);
  });

  it('cancels, says so once it ended, and says why a cancel was refused', async () => {
    let cancelled = false;
    const page = started({
      'POST /api/sessions': creation('running'),
      [`DELETE ${CREATION}/friday-chaos`]: refused('Too late.'),
      [`GET ${CREATION}/friday-chaos`]: () => creation(cancelled ? 'cancelled' : 'running'),
      [`GET ${CREATION}/friday-chaos/log?since=0`]: noLog,
    });
    const { server, deps, session } = page;
    await filled(page);
    await session.generate('friday-chaos');
    await session.cancel();
    expect(session.error?.message).toBe('Too late.');
    expect(session.cancelling).toBe(false);
    server.answers[`DELETE ${CREATION}/friday-chaos`] = { status: 204, body: '' };
    await session.cancel();
    expect(session.cancelling).toBe(true);
    cancelled = true;
    deps.advance(500);
    await settled();
    expect(session.busy).toBe(false);
    expect(session.cancelledNote).toBe(true);
    expect(server.count(`DELETE ${CREATION}/friday-chaos`)).toBe(3);
  });

  it('is lost once the tracker no longer knows it three times in a row', async () => {
    const page = started({
      'POST /api/sessions': creation('running'),
      [`GET ${CREATION}/friday-chaos`]: { status: 204, body: '' },
      [`GET ${CREATION}/friday-chaos/log?since=0`]: noLog,
    });
    const { deps, session } = page;
    await filled(page);
    await session.generate('friday-chaos');
    for (let i = 0; i < 2; i++) {
      deps.advance(500);
      await settled();
    }
    expect(session.busy).toBe(true);
    deps.advance(500);
    await settled();
    expect(session.busy).toBe(false);
    expect(session.lostNote).toBe(true);
  });

  it("comes back after a reload while it runs, with its log", async () => {
    const { server, session } = started({
      [`GET ${CREATION}`]: creation('running', { progress: { stage: 'ITEMS', percent: 20 }, startedAt: 7 }),
      [`GET ${CREATION}/friday-chaos/log?since=0`]: ok(
        JSON.stringify({ lines: [{ n: 1, ts: 0, text: '[gateway] started' }], last: 1 }),
      ),
    });
    await settled();
    expect(session.busy).toBe(true);
    expect(session.sentId).toBe('friday-chaos');
    expect(session.startedAt).toBe(7);
    expect(session.log.size).toBe(1);
    expect(server.count(`GET ${CREATION}/friday-chaos/log?since=0`)).toBe(1);
  });
});
