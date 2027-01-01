import { describe, expect, it } from 'vitest';
import { decodeSlotFiles } from '../dashboard/connection.ts';
import { decodeWatcherChoices, personAdded } from '../dashboard/watchers.ts';
import type { UserRef } from '../option.ts';
import { texts } from '../texts/index.ts';
import { managePath, question } from './common.ts';
import { emptyLog, logMarks, MinecraftLogs } from './logs.ts';
import { decodeAdminOverview, managePage, newPage, overviewServer } from './overview.ts';
import { decodeManagePeople, givenRoles, managePeopleSubtitle, personAdd, personPath, roleBody } from './people.ts';
import { decodeLogicState, decodeMinecraft, decodeSpoilerRun, patchFiles, patchFilesSubtitle } from './sections.ts';
import { commandBody, decodeGameServerState, serverControls, serverQuestion, serverView } from './game-server.ts';
import { adminSessionDetails, decodeAdminSession, keepBody, keepRunningBody, keepRunningPath } from './session.ts';
import { inviteBody, playerPicker, slotBody, slotLosesQuestion, slotPath } from './slots.ts';

const t = texts('en');
const s = t.sessionAdmin;
const text = JSON.stringify;
const NOW = 1_795_000_000_000;
const DAY = 86_400_000;

type Json = Record<string, unknown>;

const entry = (id: string, more: Json = {}): Json => ({
  id,
  seedName: '123',
  title: id,
  status: 'live',
  myRole: 'manager',
  percent: 42.5,
  slots: 3,
  ...more,
});
const SESSIONS = [
  entry('Testrun'),
  entry('Nightrun', { status: 'finishing' }),
  entry('Fridayrun', { status: 'ended' }),
];
const overview = (sessions = SESSIONS) => decodeAdminOverview(text({ sessions, capacity: 4, inUse: 1 }))!;
const server = (state: Json) => decodeGameServerState(text(state))!;
const session = (more: Json, people: Json[] = []) =>
  decodeAdminSession(text({ session: { id: 'T', seedName: '1', ...more }, people }))!;

describe("the panel's sessions", () => {
  it('shows the session picked while it runs, else the newest running one', () => {
    const all = overview();
    expect(managePage(null, null)).toBeNull();
    expect(managePage(newPage(), null)).toBe(newPage());
    expect(managePage(null, all)).toBe('Testrun');
    expect(managePage('Nightrun', all)).toBe('Nightrun');
    expect(managePage('Fridayrun', all)).toBe('Testrun');
    expect(managePage('Gone', all)).toBe('Testrun');
    expect(managePage(null, overview([SESSIONS[2]!]))).toBeNull();
    expect(overview([SESSIONS[2]!]).noneRunning).toBe(true);
  });

  it('leaves out of the finished ones what the user only supports', () => {
    const mixed = overview([...SESSIONS, entry('Helped', { status: 'paused', myRole: 'support' })]);
    const past = (administrator: boolean) => mixed.past(t, administrator).map(({ id }) => id);
    expect(past(false)).toEqual(['Fridayrun']);
    expect(past(true)).toEqual(['Fridayrun', 'Helped']);
    expect(mixed.running).toEqual(['Testrun', 'Nightrun']);
    expect(mixed.entry(t, 'Helped', false)?.supportOnly).toBe(true);
    expect(mixed.entry(t, 'Helped', true)?.supportOnly).toBe(false);
    expect(mixed.entry(t, 'Gone', true)).toBeNull();
  });

  it("says how a session and its game server stand, the stream's state as well", () => {
    const running = server({ status: 'running' });
    const one = entry('Testrun', { online: 2, server: running });
    const all = overview([one, SESSIONS[1]!]);
    expect(all.options(t)[0]!.detail).toBe('live · 42.5% · server running · 2 online');
    const [state, servers] = all.stateLines(t, 'Testrun');
    expect(state).toBe('Live · 42.5% · server running · 2 online');
    expect(servers).toMatch(/^2 sessions running · 1 of 4 game servers in use/);
    expect(all.stateLines(t, null)).toEqual([servers]);
    const unreadable = overview([entry('A', { server: { status: 'failed', lastExitCode: 3 } })]);
    expect(unreadable.options(t)[0]!.detail).toContain("save can't be read");
    expect(overviewServer(all.withServer('Nightrun', running), 'Nightrun')).toEqual(running);
    expect(overviewServer(all, 'Nightrun')).toBeNull();
    expect(all.withServer('Nightrun', null)).toBe(all);
  });

  it('shows a finished one', () => {
    const ended = { status: 'ended', finishedAt: NOW, finishedBy: 'Alice' };
    const [kept] = overview([entry('F', { ...ended, keep: true })]).past(t, true);
    expect(kept!.line).toBe(`${s.finishedOn(t.date(NOW), 'Alice')} · 42.5% · ${s.autoDeletionDisabled}`);
    expect(kept!.statusColor).toBe('var(--c-muted)');
    expect(kept!.supportLine).toBe('F · 42.5% · 3 slots');
    expect(kept!.rows(t, NOW)).toEqual([
      { label: s.finishedLabel, value: s.finishedValue(t.date(NOW), 'Alice') },
      { label: s.reopenLabel, value: s.reopenNotPossible },
      { label: s.deletionLabel, value: s.autoDeletionDisabled },
    ]);
    const [paused] = overview([entry('P', { ...ended, createdAt: 1, reopenUntil: NOW + DAY })]).past(t, true);
    const reopen = (now: number) => paused!.rows(t, now)[2]!.value;
    expect(paused!.rows(t, NOW)[0]!.label).toBe(s.createdLabel);
    expect(reopen(NOW)).toBe(s.reopenPossibleUntil(t.date(NOW + DAY)));
    expect(reopen(NOW + DAY)).toBe(s.reopenNoLonger);
    expect(paused!.rows(t, NOW)[3]!.value).toBe(s.notAutomatic);
    expect([paused!.reopenable(NOW + DAY - 1), paused!.reopenable(NOW + DAY), kept!.reopenable(0)]).toEqual([
      true,
      false,
      false,
    ]);
    expect(managePath('T', 'manage/stream')).toBe('/api/sessions/T/manage/stream');
  });
});

describe('a session', () => {
  it('says how it was made and how it stands', () => {
    const made = { apVersion: '0.6.4', createdAt: NOW, options: {} };
    expect(adminSessionDetails(t, null)).toBe('…');
    expect(session(made).details(t)).toMatch(new RegExp(`^Archipelago 0.6.4 · created ${t.date(NOW)} · `));
    expect(session({}).details(t)).toBe('deployed with the CLI');
    expect(session(made).sentence(t, 0)).toBeNull();
    expect(session({ finishesAt: NOW }).sentence(t, 0)).toBe(s.endsByItselfAt(t.clock(NOW)));
    const deleted = `Once a newer session exists: deleted automatically on ${t.date(NOW + DAY)}.`;
    expect(session({ finishedAt: NOW, checked: 5, total: 5, deletesAt: NOW + DAY }).sentence(t, NOW)).toBe(
      `Ended ${t.date(NOW)}. It was completed, so it can't be reopened. ${deleted}`,
    );
    const paused = session({ finishedAt: NOW, checked: 4, total: 5, reopenUntil: NOW + DAY, keep: true });
    expect(paused.sentence(t, NOW)).toBe(
      `Paused ${t.date(NOW)}. It can be reopened until ${t.date(NOW + DAY)}. ` +
        'Once a newer session exists: auto-deletion disabled.',
    );
    expect(paused.sentence(t, NOW + DAY)).toContain('can no longer be reopened');
    const gone = decodeAdminSession('{}')!;
    expect([gone.known, gone.controls(t, 0, true), gone.slots(t)]).toEqual([false, null, []]);
  });

  it('is paused while it runs, or ended once complete; an Administrator keeps its game server running', () => {
    const running = { checked: 999, total: 1000, keepRunning: true };
    const controls = session(running).controls(t, 0, true)!;
    expect(controls).toMatchObject({
      reopen: false,
      ending: false,
      finish: s.pauseSession,
      finishTip: t.tips.pause,
      finishQuestion: question(s.confirmPause, s.yesPause),
      deleteQuestion: question(s.confirmDeleteRunning, s.yesDelete),
      keep: null,
      keepRunning: true,
    });
    expect(session(running).controls(t, 0, false)!.keepRunning).toBeNull();
    expect(controls.hintPicks).toBeNull();
    const picks = session({ ...running, options: { pointHints: false, autoHints: false, hintPicks: 3 } });
    expect(picks.controls(t, 0, false)!.hintPicks).toBe(3);
    expect(picks.details(t)).toContain(s.ownHints(3));
    const complete = session({ ...running, checked: 1000 }).controls(t, 0, false)!;
    expect([complete.finish, complete.finishTip]).toEqual([s.endSession, t.tips.end]);
    expect(complete.finishQuestion.text).toBe(s.confirmEnd);
  });

  it('is ended now while it would end by itself, reopened while it can be', () => {
    expect(session({ finishesAt: 9 }).controls(t, 0, true)).toMatchObject({
      ending: true,
      finish: null,
      keepRunning: false,
    });
    const finished = session({ finishedAt: 5, reopenUntil: 100 });
    expect(finished.controls(t, 50, true)).toMatchObject({
      reopen: true,
      ending: false,
      finish: null,
      keepRunning: null,
      deleteQuestion: question(s.confirmDeleteFinished, s.yesDelete),
      keep: { label: s.disableAutoDeletion, question: question(s.confirmDisable, s.yesDisable, false) },
    });
    expect(finished.controls(t, 100, true)!.reopen).toBe(false);
    const kept = session({ finishedAt: 5, keep: true }).controls(t, 0, true)!;
    expect(kept.keep!.label).toBe(s.enableAutoDeletion);
    expect(kept.deleteQuestion.text).toBe(s.confirmDeleteKept);
  });

  it('sends what was chosen', () => {
    expect(keepBody(true)).toBe('{"keep":true}');
    expect(keepRunningBody(false)).toBe('{"keepRunning":false}');
    expect(keepRunningPath('T')).toBe('/api/admin/sessions/T/keep-running');
    expect(inviteBody(' bob@example.org ')).toBe('{"email":"bob@example.org"}');
    expect(slotBody(['u1'], false, null)).toBe('{"userIds":["u1"],"open":false}');
    expect(slotBody(['u1'], true, true)).toBe('{"userIds":[],"open":true,"hosted":true}');
    expect(slotPath('T', 'Alice-2?')).toBe('/api/sessions/T/manage/slots/Alice-2%3F');
  });
});

describe('the slots', () => {
  const PEOPLE = [
    { id: 'u2', name: 'Bob' },
    { id: 'u3', name: 'Carol' },
    { id: 'u9', email: 'erin@example.org' },
  ];
  const world = (more: Json) => session({ worlds: [{ name: 'Bob', ...more }] }, PEOPLE);
  const edit = (more: Json, ids: string[], open = false) => world(more).editor(t, 'Bob', ids, open, [])!;

  it('show their players by name, an invited one so marked, or that they are open', () => {
    const [slot] = world({ userIds: ['u2', 'u9', 'u7'] }).slots(t);
    expect(slot!.players.map((player) => player.text)).toEqual(['Bob', 'erin@example.org (invited)', 'u7']);
    expect(slot!.line).toBeNull();
    const [open] = world({ userIds: ['u2'], open: true, hosted: true }).slots(t);
    expect([open!.players, open!.line]).toEqual([[], s.openHostedLine]);
    expect(slot!.key).not.toBe(open!.key);
  });

  it('say in their editor what changed and who loses them', () => {
    const played = { userIds: ['u2', 'u9'] };
    expect(edit(played, ['u9', 'u2'])).toMatchObject({
      changed: false,
      loses: false,
      line: null,
      placeholder: s.addAnother,
      pathSafe: true,
    });
    const chips = edit(played, ['u2', 'u9']).chips;
    expect(chips.map((chip) => chip.text)).toEqual(['Bob', s.invitedName('erin@example.org')]);
    expect(chips[0]!.remove).toBe(s.removeItem('Bob'));
    expect(edit(played, ['u2', 'u9']).choices.map(({ id }) => id)).toEqual(['u3']);
    expect(edit(played, ['u2', 'u9', 'u3'])).toMatchObject({ changed: true, loses: false });
    expect(edit(played, ['u2'])).toMatchObject({ changed: true, loses: true });
    // Opened, nobody loses it; no longer open, everyone but the ones named
    expect(edit(played, ['u2'], true)).toMatchObject({ loses: false, line: s.openLine });
    expect(edit({ open: true, hosted: true }, [])).toMatchObject({
      loses: true,
      line: s.hostedPlayersLine,
      placeholder: s.addPlayer,
    });
    // An account not known here is an invited one
    expect(edit(played, ['u7']).chips[0]!.text).toBe(s.invitedName('u7'));
    const invited: UserRef = { id: 'u7', label: 'new@example.org', invited: true };
    expect(world(played).editor(t, 'Bob', ['u7'], false, [invited])!.chips[0]!.text).toBe(
      s.invitedName('new@example.org'),
    );
    expect(session({ worlds: [{ name: '..' }] }).editor(t, '..', [], false, [])!.pathSafe).toBe(false);
    expect(world(played).editor(t, 'Gone', [], false, [])).toBeNull();
  });

  it('are asked about before they change hands', () => {
    const questions = world({ hosted: true, direct: true }).hostedQuestions(t, 'Bob');
    expect(questions.map((one) => one.text)).toEqual([s.hostedOnQuestion, s.hostedOffQuestion(true), s.hostedOffSure]);
    expect(questions.every(({ danger }) => danger)).toBe(true);
    expect(slotLosesQuestion(t)).toEqual(question(s.slotLosesQuestion, s.slotLosesYes));
  });

  it('get players by name, or by an address invited', () => {
    const choices: UserRef[] = [
      { id: 'u2', label: 'Bob', invited: false },
      { id: 'u3', label: 'Carol', invited: false },
      { id: 'u9', label: 'erin@example.org', invited: true },
    ];
    expect(playerPicker(choices, ' ')).toEqual({ rows: choices, invite: null });
    expect(playerPicker(choices, ' CAR ')).toEqual({ rows: [choices[1]], invite: null });
    expect(playerPicker(choices, 'erin@example.org')).toEqual({ rows: [choices[2]], invite: null });
    expect(playerPicker(choices, ' New@Example.org')).toEqual({ rows: [], invite: 'New@example.org' });
    expect(playerPicker(choices, 'nobody')).toEqual({ rows: [], invite: null });
    const many = Array.from({ length: 300 }, (_, i) => ({ id: `u${i}`, label: `Player ${i}`, invited: false }));
    expect(playerPicker(many, '').rows).toHaveLength(200);
  });
});

describe('the game server', () => {
  const log = (...lines: string[]) =>
    emptyLog().withStream(
      text({ lines: lines.map((line, i) => ({ n: i + 1, ts: 0, text: line })), last: lines.length }),
    );

  it('says its state, how long it runs and why it failed', () => {
    const none = emptyLog();
    expect(serverView(t, null, null, 0, none)).toMatchObject({
      pill: '…',
      pillColor: 'var(--c-muted)',
      details: 'MultiServer, run by the gateway',
    });
    expect(serverView(t, null, 'down', 0, none)).toMatchObject({
      pill: 'gateway unreachable',
      pillColor: 'var(--c-trap)',
    });
    const running = server({ status: 'running', seed: 'AP_1.zip', since: 0, restarts: 2 });
    expect(serverView(t, running, null, 120_000, none)).toMatchObject({
      pill: 'running',
      pillColor: 'var(--c-ok)',
      uptime: 'up 2m',
      details: 'seed file AP_1.zip · 2 restarts after crashes',
      failedBecause: null,
    });
    const failed = server({ status: 'failed', lastExitCode: 1 });
    const view = serverView(t, failed, null, 0, log('Traceback', '[gateway] gave up'));
    expect(view.pillColor).toBe('var(--c-trap)');
    expect(view.failedBecause).toMatch(/: Traceback$/);
    expect(view.details).toContain('last exit code 1');
  });

  it("starts while it doesn't run, stops and restarts while it does, asked first", () => {
    const [start, stop] = [
      { start: true, stop: false },
      { start: false, stop: true },
    ];
    expect(serverControls(null)).toEqual(start);
    expect(serverControls(server({ status: 'idle' }))).toEqual(start);
    expect(serverControls(server({ status: 'starting' }))).toEqual(stop);
    expect(serverControls(server({ status: 'running' }))).toEqual(stop);
    expect(serverQuestion(t, false)).toEqual(question(t.panel.confirm(false), t.panel.yes(false)));
    expect(commandBody('/send Alice Moon Pearl')).toBe('{"line":"/send Alice Moon Pearl"}');
  });
});

describe('the logs', () => {
  const part = (last: number, ...lines: [number, string][]) =>
    text({ lines: lines.map(([n, line]) => ({ n, ts: 0, text: line })), last });
  const numbers = (log: { newestFirst(): { n: number }[] } | null) => log?.newestFirst().map(({ n }) => n);

  it("start a stream's over after a restart of the gateway, the oldest dropped", () => {
    const log = emptyLog().withStream(part(2, [1, 'a'], [2, 'b']));
    expect(numbers(log.withStream(part(3, [3, 'c'])))).toEqual([3, 2, 1]);
    expect(numbers(log.withStream(part(1, [1, 'again'])))).toEqual([1]);
    expect(log.withStream('no')).toBe(log);
    const many = Array.from({ length: 10_000 }, (_, i): [number, string] => [i + 3, 'x']);
    expect(
      log
        .withStream(part(10_002, ...many))
        .newestFirst()
        .at(-1)!.n,
    ).toBe(3);
  });

  it('go on where they were asked from, start over with a new run, ask again when behind', () => {
    const log = emptyLog().withPolled(part(1, [1, 'a']));
    expect(numbers(log.withPolled(part(2, [2, 'b'])))).toEqual([2, 1]);
    expect(log.withPolled(part(1, [1, 'new'])).newestFirst()[0]!.text).toBe('new');
    const behind = emptyLog()
      .withPolled(part(5, [5, 'a']))
      .withPart(part(2));
    expect([behind.log.size, behind.log.last, behind.again]).toEqual([0, 0, true]);
  });

  it("keep each Minecraft server's own numbers", () => {
    const logs = new MinecraftLogs().with(`{"logs":{"A":${part(3, [3, 'a'])},"B":${part(9)}}}`);
    expect([logs.since(['A', 'B']), logs.since(['B']), logs.since(['A', 'C']), logs.since([])]).toEqual([3, 9, 0, 0]);
    const more = logs.with(`{"logs":{"A":${part(4, [3, 'a'], [4, 'b'])},"B":${part(3)}}}`);
    expect(numbers(more.log('A'))).toEqual([4, 3]);
    expect(more.log('B')).toBeNull();
  });

  it('are searched newest first, every place marked', () => {
    const log = emptyLog().withStream(part(3, [1, 'Alice joined'], [2, 'Bob joined'], [3, 'alice left']));
    expect(log.findings(' ALICE ')).toEqual([0, 2]);
    expect(log.findings('a')).toEqual([]);
    expect(logMarks('join a join', 'JOIN')).toEqual([0, 7]);
  });
});

describe('the people', () => {
  const people = (more: Json, ...all: [string, string, string, string[]?][]) =>
    decodeManagePeople(text({ people: all.map(([id, name, role, slots]) => ({ id, name, role, slots })), ...more }))!;

  it('are counted by their parts, each with a pill and a panel', () => {
    const all = people(
      {},
      ['u1', 'Alice', 'manager'],
      ['u2', 'Bob', 'player', ['Bob']],
      ['u3', 'Testplayer', 'player', ['Testplayer']],
    );
    expect(managePeopleSubtitle(t, null)).toBe('…');
    expect(managePeopleSubtitle(t, all)).toBe('2 players · 1 Session-Manager');
    expect(all.pills(t)[0]).toMatchObject({
      role: 'Session-Manager',
      roleColor: 'var(--c-accent)',
      tint: 'color-mix(in srgb, var(--c-accent) 14%, transparent)',
    });
    expect(all.panel(t, 'u1', null, 0)).toMatchObject({ lastManager: t.people.lastManager, percent: null, slots: [] });
    expect(all.panel(t, 'u2', null, 0)!.slots[0]).toMatchObject({ name: 'Bob', line: null });
    expect(all.panel(t, 'gone', null, 0)).toBeNull();
  });

  it("are offered other parts where theirs may change, never their last Session-Manager's", () => {
    const codes = (all: ReturnType<typeof people>, id: string) => all.choices(t, id)!.roles.map(({ code }) => code);
    const alone = people(
      { you: 'u1' },
      ['u1', 'Alice', 'manager', ['Alice']],
      ['u2', 'Bob', 'player', ['Bob']],
      ['u3', 'Carol', 'support'],
    );
    expect(alone.choices(t, 'u1')).toEqual({ roles: [], remove: null, takeAway: t.people.takeAway('manager') });
    expect(codes(alone, 'u2')).toEqual(['manager', 'support']);
    expect(alone.choices(t, 'u2')!.remove).toBeNull();
    expect(codes(alone, 'u3')).toEqual(['manager', 'watcher']);
    expect(alone.choices(t, 'u3')!.remove).toBe(t.people.remove);
    // Of two, the other one's part can be changed, one's own only by an Administrator
    const two = (more: Json) =>
      people(more, ['u1', 'Alice', 'manager', ['Alice']], ['u4', 'Dave', 'manager'], ['u5', 'Eve', 'watcher', ['Eve']]);
    expect(codes(two({ you: 'u1' }), 'u4')).toEqual(['support', 'watcher']);
    expect(codes(two({ you: 'u1' }), 'u1')).toEqual([]);
    expect(codes(two({ you: 'u1', mayLeave: true }), 'u1')).toEqual(['support']);
    expect(two({ you: 'u1', mayLeave: true }).choices(t, 'u1')!.remove).toBe(t.people.onlyPlayer);
  });

  it('are given a part by name or by address', () => {
    expect(personAdd(t, 'manager', 'u4', '', false)).toMatchObject({
      ready: true,
      byAddress: false,
      body: '{"role":"manager","userId":"u4"}',
    });
    expect(personAdd(t, 'watcher', 'u4', 'Erin@Example.org', false)).toMatchObject({
      byAddress: true,
      body: '{"role":"watcher","email":"Erin@example.org"}',
    });
    expect(personAdd(t, 'watcher', null, 'not an address', false).ready).toBe(false);
    expect(personAdd(t, 'watcher', 'u4', '', true).ready).toBe(false);
    const choices = decodeWatcherChoices('[{"id":"u4","name":"Erin"}]');
    expect(personAdded(t, choices, 'support', 'u4', '')).toBe(t.people.isNow('Erin', 'support'));
    expect(personAdded(t, choices, 'watcher', null, 'new@example.org')).toBe(
      t.people.invited('new@example.org', 'watcher'),
    );
    expect(givenRoles(t).map(({ code }) => code)).toEqual(['watcher', 'support', 'manager']);
    expect(roleBody('support')).toBe('{"role":"support"}');
    expect(personPath('T', 'u-1')).toBe('/api/sessions/T/people/u-1');
  });
});

describe('the sections', () => {
  const run = (progress: Json | null) => decodeSpoilerRun(text({ progress }))!;
  const logic = (progress: Json | null) => decodeLogicState(text({ progress }))!;
  const minecraft = (more: Json = {}, hosting = true) =>
    decodeMinecraft(text({ servers: [{ slot: 'Testplayer', status: 'running', direct: true, ...more }], hosting }))!;
  const buttons = (of: ReturnType<typeof minecraft>, administrator: boolean, slot = 'Testplayer') =>
    of.buttons(t, 'T', slot, administrator);

  it("say how the spoiler log's run stands, a stopped one tried again", () => {
    const stopped = run({ level: 2, stopped: 'no room' });
    expect(stopped.line(t)).toMatchObject({ text: 'Stays at level 2: no room', color: 'var(--c-trap)' });
    expect([stopped.retry('manage'), stopped.retry('support')]).toEqual([true, false]);
    const working = run({ level: 2, running: 3, cpu: 80 });
    expect(working.line(t)).toMatchObject({ working: true, pill: 'working · 80 % CPU' });
    expect(working.retry('manage')).toBe(false);
    expect(run({ level: 2 }).line(t)!.text).toBe(s.spoilerWaiting);
    expect(run({ level: 2, paused: true }).line(t)!.text).toBe(s.spoilerPaused);
    expect([run(null).known, run(null).line(t), run(null).retry('manage')]).toEqual([false, null, false]);
  });

  it('say how the logic stands, built again once it is there', () => {
    expect(logic({ status: 'starting' }).line(t)!.working).toBe(true);
    expect(logic({ status: 'failed', problem: 'x' }).line(t)!.color).toBe('var(--c-trap)');
    expect([logic({ status: 'failed' }).failed, logic({ status: 'running' }).failed]).toEqual([true, false]);
    expect(logic({ status: 'stopped' }).line(t)!.dot).toBe('var(--c-muted)');
    expect([logic({ status: 'failed' }), logic({ status: 'starting' }), logic(null)].map((it) => it.rebuild)).toEqual([
      true,
      false,
      false,
    ]);
  });

  it('have the Minecraft servers with their buttons', () => {
    expect(minecraft({ status: 'crashed' }).rows(t)[0]!.lineColor).toBe('var(--c-trap)');
    expect(minecraft({ direct: false }).rows(t)[0]!.line).toBe(s.minecraftNotDirect);
    expect([minecraft().logSlots(true), minecraft().logSlots(false)]).toEqual([['Testplayer'], []]);
    expect(buttons(minecraft(), false)).toMatchObject([
      { action: 'dont_host', clears: true, body: '{"direct":false}' },
      { action: 'stop', clears: false, path: '/api/sessions/T/manage/minecraft/Testplayer/stop', body: null },
    ]);
    expect(buttons(minecraft({ status: 'crashed' }), false)[1]!.action).toBe('start');
    expect(buttons(minecraft({ status: 'crashed' }, false), false)).toHaveLength(1);
    expect(buttons(minecraft({ direct: false }), false)).toEqual([]);
    expect(buttons(minecraft({ direct: false }), true)).toMatchObject([
      { action: 'host_here', body: '{"direct":true}' },
    ]);
    expect(buttons(minecraft({ slot: '..' }), true, '..')).toEqual([]);
  });

  it("have the seed's files", () => {
    const files = decodeSlotFiles(
      text({
        files: [
          { name: 'AP_1_P1_Alice.apsm', slot: 1, size: 2048, slotName: 'Alice' },
          { name: '..', slot: 2, size: 0 },
        ],
      }),
    )!;
    expect(patchFiles(t, 'Test run', files)).toMatchObject([
      { slot: 'Alice', path: '/api/sessions/Test%20run/files/AP_1_P1_Alice%2Eapsm' },
      { slot: 'slot 2', path: null },
    ]);
    expect(patchFilesSubtitle(t, null)).toBe('…');
  });
});
