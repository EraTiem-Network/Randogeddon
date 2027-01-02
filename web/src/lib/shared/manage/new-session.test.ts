import { describe, expect, it } from 'vitest';
import { adminPickProblem } from '../admin/common.ts';
import type { UserRef } from '../option.ts';
import { texts } from '../texts/index.ts';
import { question } from './common.ts';
import {
  createdLines,
  creationLogPath,
  decodeCreation,
  generationLog,
  generationView,
  type Progress,
  quietSince,
  withGenerationPart,
} from './generation.ts';
import { closedUp, lonelySyncs, offeredSyncs, openBar, openShown } from './locks.ts';
import {
  type NewSessionForm,
  newSessionForm,
  newSessionLimits,
  removeQuestion,
  seedPath,
  yamlsTooLarge,
} from './new-session.ts';
import { newSessionHead, newSessionView } from './new-session-view.ts';
import { decodeAdminOverview } from './overview.ts';
import { idCheckPath, sessionIdChosen, sessionIdProblem, sessionIdTyped } from './session-ids.ts';

const t = texts('en');
const s = t.sessionAdmin;

type Json = Record<string, unknown>;

const overview = (more: Json = {}) =>
  decodeAdminOverview(
    JSON.stringify({
      sessions: [{ id: 'morning-run', seedName: '1', title: 'Morning Run', status: 'live' }],
      apVersions: ['0.6.4', '0.6.3'],
      people: [
        { id: 'u-alice', name: 'Alice' },
        { id: 'u-bob', name: 'Bob' },
        { id: 'u-erin', email: 'erin@example.org' },
      ],
      capacity: 4,
      suggestedId: 'friday-chaos',
      taken: ['hidden-run'],
      inUse: 2,
      left: 2,
      ...more,
    }),
  )!;

const YAMLS = [
  { fileName: 'alice.yaml', content: 'name: Alice' },
  { fileName: 'bob.yaml', content: 'name: Bob' },
];
const WORLDS = [
  { fileName: 'alice.yaml', name: 'Alice', game: 'Hollow Knight' },
  { fileName: 'bob.yaml', name: 'Bob', game: 'Celeste' },
  { fileName: 'bob.yaml', name: 'Bob-2', game: 'Celeste' },
];

const picked = (files = YAMLS, form = newSessionForm(overview())) => form.withPicked(JSON.stringify(files));
const inspected = (answer: Json, form = picked()!) =>
  form.withInspected(JSON.stringify({ worlds: WORLDS, ...answer }))!;

/** Three slots, each played by someone. */
const filled = () =>
  inspected({}).form.withUsers('Alice', ['u-alice']).withUsers('Bob', ['u-bob']).withUsers('Bob-2', ['u-erin']);

const show = (form: NewSessionForm, administrator = false, ready = true, all = overview()) =>
  newSessionView(t, form, all, administrator, ready);

interface Request {
  yamls: { fileName: string }[];
  worlds: Json[];
  options: Json;
  apVersion: string;
  seed?: string;
}
const request = (form: NewSessionForm) => JSON.parse(form.createBody('friday-chaos')) as Request;

describe("a new session's page", () => {
  it('says what the user may create', () => {
    expect(newSessionHead(t, overview())).toEqual({
      subtitle: s.newSessionSubtitle(4),
      full: false,
      atLimit: false,
      mayCreate: s.mayCreate(2),
      suggested: 'friday-chaos',
    });
    expect(newSessionHead(t, null).subtitle).toBe('…');
    expect(newSessionHead(t, overview({ inUse: 4 })).full).toBe(true);
    expect(newSessionHead(t, overview({ inUse: 4, capacity: 0 })).full).toBe(false);
    expect(newSessionHead(t, overview({ left: 0 }))).toMatchObject({ atLimit: true, mayCreate: null });
    expect(newSessionHead(t, overview({ left: null }))).toMatchObject({ atLimit: false, mayCreate: null });
  });

  it('takes an ID as it can be, and says what is wrong with it', () => {
    expect(sessionIdTyped(' Friday Chaos')).toBe('friday-chaos');
    expect(sessionIdTyped('1-a__b!c-')).toBe('a-bc-');
    expect(sessionIdTyped('x'.repeat(50))).toHaveLength(40);
    expect(sessionIdChosen('friday-')).toBe('friday');
    const problem = (id: string) => sessionIdProblem(t, id, overview());
    expect([problem(''), problem('friday-chaos')]).toEqual([null, null]);
    expect([problem('hidden-run'), problem('morning-run')]).toEqual([s.taken, s.taken]);
    expect(problem('ab')).toBe(t.problems.text('ID_TOO_SHORT', { id: 'ab' }));
    expect(problem('admin')).toBe(t.problems.text('ID_RESERVED', { id: 'admin' }));
    expect(idCheckPath('friday-chaos')).toBe('/api/sessions/new/id?id=friday-chaos');
  });
});

describe('the YAMLs', () => {
  it('replace ones of the same name, too many together are refused', () => {
    const again = picked([{ fileName: 'alice.yaml', content: 'again' }], picked()!)!;
    expect(again.yamls).toEqual([YAMLS[1], { fileName: 'alice.yaml', content: 'again' }]);
    expect(again.version).toBe('0.6.4');
    const { yamlBytes, seedBytes } = newSessionLimits();
    expect(picked([{ fileName: 'huge.yaml', content: 'x'.repeat(yamlBytes) }])).toBeNull();
    expect(yamlsTooLarge(t, ['huge.yaml'])).toBe(s.yamlsTooLarge('huge.yaml', t.fileSize(yamlBytes)));
    expect(adminPickProblem(t, 'big.zip', 'too-large', seedBytes)).toBe(
      s.fileTooLarge('big.zip', t.fileSize(seedBytes)),
    );
    expect(JSON.parse(picked()!.withUsesLocks(true).inspectBody())).toEqual({
      yamls: YAMLS,
      apVersion: '0.6.4',
      locks: true,
    });
  });

  it('are left out where they are none, the others checked again', () => {
    const notes = { fileName: 'notes.txt', content: 'hello' };
    const refusal = { message: 'Not a player YAML.', code: 'YAML_NOT_PLAYER', args: { file: 'notes.txt' } };
    const answer = { worlds: [], problems: [refusal], invalid: ['notes.txt'] };
    const first = inspected(answer, picked([...YAMLS, notes])!);
    expect([first.again, first.form.yamls]).toEqual([true, YAMLS]);
    expect(show(first.form).refused).toEqual([s.notAdded(t.problems.text('YAML_NOT_PLAYER', { file: 'notes.txt' }))]);
    const second = inspected({}, first.form);
    expect([second.again, second.form.worlds.length]).toEqual([false, 3]);
    const none = inspected(answer, picked([notes])!);
    expect([none.again, none.form.yamlCount]).toEqual([false, 0]);
    expect(show(first.form.withInspectFailed('Down')).problems).toEqual(['Down']);
  });

  it('wait for an APWorld while the others are slots', () => {
    const { form } = inspected(
      { problems: [{ message: 'No APWorld.', code: 'NO_APWORLD', args: { game: 'Celeste' } }] },
      filled(),
    );
    const missing = s.missingApworlds('bob.yaml (Celeste)', '0.6.4');
    const view = show(form, true);
    expect(view).toMatchObject({
      waiting: true,
      missing: `${missing} ${s.uploadThem}`,
      problems: [],
      canGenerate: true,
    });
    expect(view.slots.map(({ name }) => name)).toEqual(['Alice']);
    expect(show(form).missing).toBe(`${missing} ${s.askAdministrator}`);
    expect(request(form).yamls.map(({ fileName }) => fileName)).toEqual(['alice.yaml']);
  });

  it('of a game whose ROM the server lacks are in the way, and nothing is waited for', () => {
    const args = { game: 'Celeste', file: 'celeste.sfc' };
    const { form } = inspected({ problems: [{ message: 'No ROM.', code: 'GAME_NEEDS_FILE', args }] }, filled());
    const problems = [t.problems.text('GAME_NEEDS_FILE', args)];
    expect(show(form)).toMatchObject({ waiting: false, missing: null, problems, canGenerate: false });
  });

  it('take the slots and their players with them once the last is removed', () => {
    const one = filled().withoutYaml('bob.yaml');
    expect([one.yamlCount, one.worlds.length, one.users.size]).toEqual([1, 3, 3]);
    const none = filled().withoutYaml(null);
    expect([none.yamlCount, none.worlds.length, none.users.size]).toEqual([0, 0, 0]);
    expect(removeQuestion(t, null, 2)).toEqual(question(s.removeAll(2), t.apworlds.yesRemove));
    expect(removeQuestion(t, 'bob.yaml', 2).text).toBe(s.removeFile('bob.yaml'));
  });
});

describe('the slots', () => {
  it('takes an older version of a game while it is kept', () => {
    const older = [
      { hash: 'a'.repeat(64), version: '1.1.0' },
      { hash: 'b'.repeat(64), version: '1.1.0' },
      { hash: 'c'.repeat(64), version: null },
      { hash: 'd'.repeat(64), version: '1.0.0' },
    ];
    const versions = [{ game: 'Celeste', newest: '1.2.0', older }];
    const sent = (form: NewSessionForm) => (JSON.parse(form.createBody('x')) as Json).versions;
    const { form } = inspected({ versions });
    expect(show(form).gameVersions[0]!.options.map(({ label }) => label)).toEqual([
      '1.2.0 (newest)', '1.1.0 (aaaaaaa)', '1.1.0 (bbbbbbb)', '? (ccccccc)', '1.0.0',
    ]);
    expect(sent(form)).toEqual({});
    const picked = form.withGameVersion('Celeste', 'd'.repeat(64));
    expect(show(picked).gameVersions[0]!.picked).toBe('d'.repeat(64));
    expect(sent(picked)).toEqual({ Celeste: 'd'.repeat(64) });
    expect(sent(picked.withGameVersion('Celeste', null))).toEqual({});
    // Deleted meanwhile
    expect(sent(inspected({ versions: [] }, picked).form)).toEqual({});
  });

  it('each need a player', () => {
    const view = show(inspected({}).form.withUsers('Alice', ['u-alice', 'u-erin']));
    expect(view).toMatchObject({
      step: s.stepYamls,
      addYamls: true,
      clearAll: true,
      useSeed: false,
      unplayed: s.slotsWithoutPlayer('Bob, Bob-2'),
      canGenerate: false,
      bar: null,
      hintNumbers: [],
      versions: ['0.6.4', '0.6.3'],
      versionLabel: null,
      generate: s.generateAndStart,
      noRelease: null,
    });
    expect(view.locks).not.toBeNull();
    expect(view.chips.map(({ games }) => games)).toEqual(['Hollow Knight', 'Celeste']);
    expect(view.hintChecks.map(({ key }) => key)).toEqual(['autoHints', 'cheatHints']);
    expect(view.lockChecks).toEqual([]);
    expect(view.plando).toHaveLength(4);
    const alice = view.slots[0]!;
    expect(alice).toMatchObject({
      line: 'Hollow Knight · alice.yaml',
      placeholder: s.addAnother,
      direct: null,
      lock: null,
    });
    expect(alice.chips.map(({ text }) => text)).toEqual(['Alice', s.invitedName('erin@example.org')]);
    expect(alice.choices.map(({ id }) => id)).toEqual(['u-bob']);
    expect(show(filled(), false, true, overview({ apVersions: [] }))).toMatchObject({
      noRelease: t.apworlds.noRelease,
      canGenerate: false,
    });
    expect([show(filled()).canGenerate, show(filled(), false, false).canGenerate]).toEqual([true, false]);
  });

  it('are played by someone invited from here, too', () => {
    const user: UserRef = { id: 'u-new', label: 'new@example.org', invited: true };
    const form = filled().withInvited(user).withInvited(user).withUsers('Bob', ['u-new']);
    expect(form.invited).toEqual([user]);
    expect(show(form).slots[1]!.chips[0]!.text).toBe(s.invitedName('new@example.org'));
  });

  it('hosted are open to all at first, a Minecraft server here is up to Administrators', () => {
    const dig = { fileName: 'dig.yaml', name: 'Digger', game: 'Minecraft Dig' };
    const form = inspected({ worlds: [WORLDS[0], dig] })
      .form.withUsers('Alice', ['u-alice'])
      .withUsers('Digger', ['u-bob'])
      .withHosted('Digger', true)
      .withDirect('Digger', true);
    expect(show(form, true).slots[1]).toMatchObject({
      hosted: true,
      open: true,
      direct: true,
      chips: [],
      notes: [s.hostedLine, s.openHostedLine],
    });
    expect(show(form).slots[1]!.direct).toBeNull();
    expect(request(form).worlds[1]).toMatchObject({ hosted: true, direct: true, open: true, userIds: [] });
    const closed = form.withOpen('Digger', false).withUsers('Digger', ['u-bob']);
    expect(show(closed).slots[1]!.notes).toEqual([s.hostedLine, s.hostedPlayersLine]);
    expect(show(form.withHosted('Digger', false), true).slots[1]).toMatchObject({ open: false, direct: false });
  });
});

describe('the locks', () => {
  it('leave a bar of how many slots start open', () => {
    // Nothing is locked for sure: all open would leave nothing to lock
    expect(openBar(0, 2, 1)).toBeNull();
    expect(openBar(3, 0, 0)).toEqual({ first: 1, last: 2 });
    expect(openBar(3, 1, 0)).toEqual({ first: 1, last: 3 });
    expect(openBar(3, 2, 0)).toEqual({ first: 2, last: 4 });
    expect(openBar(3, 0, 1)).toEqual({ first: 1, last: 3 });
    expect(openBar(3, 2, 2)).toEqual({ first: 2, last: 5 });
    expect(openBar(1, 0, 0)).toEqual({ first: 1, last: 0 });
    const bar = { first: 1, last: 4 };
    expect([null, 9, 0].map((chosen) => openShown(chosen, 5, bar))).toEqual([2, 4, 1]);
    expect(openShown(null, 1, { first: 1, last: 1 })).toBe(1);
  });

  it('open slots together by numbers without gaps', () => {
    const locks = (all: Record<string, number>) => new Map(Object.entries(all));
    expect(offeredSyncs(locks({}), 'A')).toEqual([1]);
    // The next number only once the last has two slots, and not to one of only two
    expect(offeredSyncs(locks({ A: 1 }), 'B')).toEqual([1]);
    expect(offeredSyncs(locks({ A: 1, B: 1 }), 'C')).toEqual([1, 2]);
    expect(offeredSyncs(locks({ A: 1, B: 1 }), 'A')).toEqual([1]);
    expect(offeredSyncs(locks({ A: 1, B: 1, C: 1 }), 'A')).toEqual([1, 2]);
    const two = locks({ A: 1, B: 1, C: 2, D: 2 });
    expect([offeredSyncs(two, 'D'), offeredSyncs(two, 'E')]).toEqual([[2], [1, 2, 3]]);
    expect(closedUp(locks({ A: 1, B: 3, C: 3 }))).toEqual(locks({ A: 1, B: 2, C: 2 }));
    expect([lonelySyncs(two), lonelySyncs(locks({ A: 1, B: 1, D: 2 }))]).toEqual([[], [2]]);
  });

  it('are left to chance, set, or settled by the others', () => {
    const form = filled().withLocks(true);
    const view = show(form);
    expect(view.bar).toEqual({ first: 1, last: 2, value: 1, slider: true, text: s.openOf(1, 3) });
    expect(view.byChance).not.toBeNull();
    expect(view.usesLocks).toBe(true);
    expect(view.hintChecks.map(({ key }) => key)).toEqual(['autoHints', 'cheatHints']);
    expect(view.lockChecks.map(({ key }) => key)).toEqual(['earlyKeys']);
    expect(view.lockNumbers.map(({ key }) => key)).toEqual(['keysMin', 'keysMax', 'locksProgressionBalancing']);
    expect(view.slots[0]!.lock).toEqual({ choice: 'random', lockAllowed: true });
    const sent = request(form.withOpenCount(2));
    expect(sent.options.openSlots).toBe(2);
    expect(sent.worlds.every(({ random, locked }) => random && !locked)).toBe(true);
    // Two open: the third has to be locked
    const settled = form.withChoice('Alice', 'open').withChoice('Bob', 'open');
    expect(show(settled).slots[2]!.lock!.choice).toBe('locked');
    expect(show(settled).slots[2]!.keyChoices).not.toBeNull();
    expect(request(settled.withKeys('Bob-2', '1-3')).worlds[2]).toMatchObject({
      locked: true,
      keys: { min: 1, max: 3 },
    });
    expect(request(settled.withKeys('Bob-2', '3')).worlds[2]!.keys).toEqual({ min: 3, max: 3 });
  });

  it('lock the slots of a SyncLock, which are two at least', () => {
    const form = filled().withLocks(true);
    const synced = form.withSync('Alice', 1).withSync('Bob', 1);
    expect(show(synced).slots[0]).toMatchObject({ lock: null, sync: 1 });
    expect(request(synced).worlds.map(({ syncLock }) => syncLock)).toEqual([1, 1, undefined]);
    const alone = show(form.withSync('Alice', 1));
    expect([alone.lonely, alone.canGenerate]).toEqual([[s.syncLockAlone(1)], false]);
    const moved = synced.withSync('Alice', null).withSync('Bob-2', 2).withSync('Bob', 2);
    expect(moved.sync).toEqual(
      new Map([
        ['Bob', 1],
        ['Bob-2', 1],
      ]),
    );
  });

  it('send no options while every slot is open', () => {
    let form = filled().withLocks(true).withCheck('earlyKeys', true).withCheck('openByChance', true);
    expect(request(form).options).toMatchObject({ earlyKeys: true, openByChance: true });
    for (const { name } of WORLDS) form = form.withChoice(name, 'open');
    expect(show(form).usesLocks).toBe(false);
    expect(request(form).options).toMatchObject({ earlyKeys: false, openByChance: false });
  });

  it('send nothing while they are off', () => {
    const { options, worlds } = request(
      filled().withLocks(true).withCheck('earlyKeys', true).withCheck('openByChance', true).withLocks(false),
    );
    expect(options).toMatchObject({ earlyKeys: false, openByChance: false });
    expect(options.openSlots).toBeUndefined();
    expect(worlds.some(({ random, locked }) => random || locked)).toBe(false);
  });
});

describe('the options', () => {
  it('stay within what they may be', () => {
    const form = filled();
    expect(form.withNumber('keysMin', 40).options.keysMin).toBe(16);
    expect(form.withNumber('keysMin', 3).options.keysMax).toBe(3);
    expect(form.withNumber('keysMin', 3).withNumber('keysMax', 1).options.keysMax).toBe(3);
    expect(form.withNumber('locksProgressionBalancing', 120).options.locksProgressionBalancing).toBe(99);
    expect(form.withNumber('hintCost', 25).options.hintCost).toBe(25);
    expect(form.withSelect('releaseMode', 'goal').options.releaseMode).toBe('goal');
    expect(form.withCheck('plando:texts', false).options.plando).toEqual([
      'bosses',
      'connections',
      'items',
    ]);
    expect(request(form.withVersion('0.6.3')).apVersion).toBe('0.6.3');
  });

  it('give hints for points, by own picks or not at all', () => {
    const form = filled();
    const [points, picks] = [form.withHintMode('points'), form.withHintMode('picks')];
    const shown = (one: NewSessionForm) => {
      const { hintMode, hintNumbers } = show(one);
      return [hintMode.value, hintNumbers.map(({ key }) => key)];
    };
    expect(shown(form)).toEqual(['none', []]);
    expect(shown(points)).toEqual(['points', ['hintCost', 'locationCheckPoints']]);
    expect(shown(picks)).toEqual(['picks', ['hintPicks']]);
    expect(request(picks).options).toMatchObject({ pointHints: false, hintPicks: 2 });
    expect(picks.withNumber('hintPicks', 99).options.hintPicks).toBe(20);
    expect(request(picks.withHintMode('points')).options).toMatchObject({ pointHints: true, hintPicks: 0 });
    // No spoiler log to read them from
    const race = show(picks.withCheck('race', true));
    expect([race.hintProblem, race.canGenerate]).toEqual([s.hintPicksNeedSpoiler, false]);
    expect(show(picks).hintProblem).toBeNull();
  });

  it('say in a line what is set of each group', () => {
    const form = filled();
    expect(show(form).summaries).toEqual({
      slots: '3 slots · no locks',
      hints: 'None',
      release: 'Release auto · Collect auto · Remaining goal',
      generation: 'Archipelago 0.6.4 · Plando: bosses, connections, texts, items',
    });
    const locks = form.withLocks(true);
    expect(show(locks).summaries.slots).toBe('3 slots · locks, at least 1 of 3 slots open at the start');
    expect(show(locks.withCheck('openByChance', true)).summaries.slots).toContain('at least 1–2 open');
    // Every slot's lock set by hand: no bar
    const set = locks.withChoice('Alice', 'open').withChoice('Bob', 'open').withChoice('Bob-2', 'locked');
    expect(show(set).summaries.slots).toBe('3 slots · with locks');
    expect(show(form.withHintMode('points').withCheck('autoHints', true)).summaries.hints).toBe(
      'For points · 10 % a hint, 1 point a check · Automatic hints',
    );
    expect(show(form.withHintMode('picks').withCheck('cheatHints', true)).summaries.hints).toBe(
      'Own picks · 2 at a time · Cheat hints',
    );
    expect(show(form.withSelect('releaseMode', 'goal')).summaries.release).toContain('Release goal');
    const kinds = ['bosses', 'connections', 'texts', 'items'];
    const bare = kinds.reduce((one, m) => one.withCheck(`plando:${m}`, false), form);
    const older = [{ hash: 'a'.repeat(64), version: '1.1.0' }];
    const old = inspected({ versions: [{ game: 'Celeste', newest: '1.2.0', older }] }, bare).form;
    expect(show(old.withGameVersion('Celeste', 'a'.repeat(64)).withCheck('race', true)).summaries.generation).toBe(
      'Archipelago 0.6.4 · 1 older APWorld · no Plando · Race mode',
    );
  });
});

describe('a seed from elsewhere', () => {
  it('has its slots and release, no locks, nothing to generate', () => {
    const slots = [
      { name: 'Alice', game: 'Hollow Knight' },
      { name: 'Bob', game: 'Celeste' },
    ];
    const seed = { token: 'seed-token', seedName: '12345', release: '0.6.3', generatedWith: '0.6.1', slots };
    const form = newSessionForm(overview())
      .withSeed(JSON.stringify(seed), 'AP_12345.zip')!
      .withUsers('Alice', ['u-alice'])
      .withUsers('Bob', ['u-bob'])
      .withLocks(true);
    expect(show(form, true)).toMatchObject({
      step: s.stepSeed,
      addYamls: false,
      useSeed: false,
      clearAll: false,
      seed: { found: s.seedFound('12345', '0.6.1', 2, 0), noSpoiler: s.seedNoSpoiler },
      locks: null,
      versions: null,
      versionLabel: s.archipelagoVersion('0.6.3'),
      plando: [],
      generation: [],
      generate: s.startWithSeed,
      canGenerate: true,
    });
    expect(request(form)).toMatchObject({ seed: 'seed-token', yamls: [], apVersion: '0.6.3' });
    expect(form.withoutSeed().worlds).toEqual([]);
    expect(show(form.withSeedRefused('Bad zip', 'not a seed')).problems).toEqual(['Bad zip: not a seed']);
    expect(show(newSessionForm(overview()), true).useSeed).toBe(true);
    expect(seedPath('seed-token')).toBe('/api/sessions/new/seed/seed-token');
  });
});

describe('the generation', () => {
  const START = 1_000_000;
  const at = (stage: Progress['stage'], percent: number, cpu: number | null = null): Progress => ({
    stage,
    percent,
    cpu,
  });

  it('shows its steps, how long it runs and whether it works', () => {
    const view = generationView(t, at('FILLING', 40, 98), START, null, START + 65_000);
    expect(view.steps.map(({ state }) => state)).toEqual(['done', 'current', 'todo', 'todo']);
    expect(view.steps[0]!.text).toBe(`1. ${s.generationStep('CHECK')}`);
    expect(view).toMatchObject({
      line: `${s.generationStage('FILLING')} 40 %`,
      fraction: 0.4,
      time: s.generationTime('1:05'),
      pill: s.generationWorkingCpu(98),
      pillColor: 'var(--c-ok)',
    });
    expect(generationView(t, at('WAITING', 2), null, null, START)).toMatchObject({
      pill: s.generationWaitingTurn,
      pillColor: 'var(--c-muted)',
      time: null,
    });
    const long = generationView(t, at('PLAYTHROUGH', 90, 1), START, START, START + 3_723_000);
    expect(long).toMatchObject({
      pill: s.generationQuiet(62),
      pillColor: 'var(--c-trap)',
      time: s.generationTime('1:02:03'),
    });
    expect(generationView(t, null, null, null, START).pill).toBe(s.generationWorking);
    expect(quietSince(at('FILLING', 1, 2), null, 5)).toBe(5);
    expect(quietSince(at('FILLING', 1, 2), 3, 5)).toBe(3);
    expect(quietSince(at('FILLING', 1, 50), 3, 5)).toBeNull();
  });

  it('has its log, the notes and what ran standing out', () => {
    const lines = ['[gateway] started', '$ python Generate.py', 'Filling the multiworld'];
    const part = { lines: lines.map((text, i) => ({ n: i + 1, ts: 0, text })), last: 3 };
    const { log, again } = withGenerationPart(generationLog(), JSON.stringify(part));
    expect(again).toBe(false);
    expect(log.newestFirst().map(({ gateway }) => gateway)).toEqual([false, true, true]);
    expect(creationLogPath('friday-chaos', 12)).toBe('/api/sessions/new/creation/friday-chaos/log?since=12');
  });

  it('ends with a session or a reason', () => {
    const failed = { id: 'a', state: 'failed', error: { message: 'No room.', detail: 'Exception' }, startedAt: 5 };
    expect(decodeCreation(t, JSON.stringify(failed))).toMatchObject({
      running: false,
      startedAt: 5,
      createdId: null,
      error: 'No room.',
      detail: 'Exception',
    });
    expect(decodeCreation(t, '')).toBeNull();
    expect(createdLines(t, ['Bob', 'Bob-2'])).toEqual([s.sessionCreated, s.startLocked('Bob, Bob-2')]);
    expect(createdLines(t, [])).toEqual([s.sessionCreated]);
  });
});

describe("a draft's form", () => {
  const drafted = () =>
    newSessionForm(overview()).withDraft(YAMLS, new Map([['Alice', ['u-alice']]]), [
      { id: 'u-alice', label: 'Alice', invited: false },
    ]);
  const inspected = () => drafted().withInspected(JSON.stringify({ worlds: WORLDS, problems: [] }))!.form;

  it('has neither files to add nor players to pick', () => {
    const view = newSessionView(t, inspected(), overview(), false, true);
    expect(view.step).toBeNull();
    expect(view.slots?.map(({ owned }) => owned)).toEqual([true, true, true]);
  });

  it('keeps its settings, and takes them again; nonsense changes nothing', () => {
    const set = inspected().withLocks(true).withHosted('Bob', true);
    expect(inspected().withDraftSettings(JSON.parse(set.draftSettings())).draftSettings()).toBe(set.draftSettings());
    for (const nonsense of [null, 'x', { hosted: 3 }]) {
      expect(set.withDraftSettings(nonsense).draftSettings()).toBe(set.draftSettings());
    }
    expect(JSON.parse(set.draftBody(3))).toMatchObject({ revision: 3, worlds: [{ name: 'Alice' }, {}, {}] });
  });
});
