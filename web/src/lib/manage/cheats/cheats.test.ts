// The cheats' state with a made-up server, a clock and timers that move only when told and a page that can be hidden:
// the view at once and every 10 s until every check is done (not while hidden; again from the start with another game
// server state), kept in the panel's cache; the slot's names when it is picked and when the view changed, every 5 s
// while "available" is on; a cheat for several asked about, sent as one request (one at a time), its outcome, the
// picks gone and the view asked for again; a refusal's words; an item hint's choices kept in the browser. The answers
// are the e2e tests' fixtures.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { beforeAll, describe, expect, it } from 'vitest';
import { i18n } from '#lib/i18n.svelte.ts';
import { texts } from '#lib/shared.ts';
import { CheatState, cheatLimitsShown } from './cheats.svelte.ts';
import { FakeDeps, FakeSettings, fakeServer, ok, settled } from './fakes.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const PATH = '/api/sessions/Testrun/manage/cheat';
const SUPPORT = '/api/sessions/Helprun/support';
const NAMES = `${PATH}/names?slot=Alice`;

beforeAll(() => {
  i18n.lang = 'en';
  i18n.t = texts('en');
});

describe('the cheats\' view', () => {
  it('is asked for at once and every 10 s, not while hidden, until every check is done', async () => {
    const s = fakeServer({ [`GET ${PATH}`]: ok(fixture('cheat-view.json')) });
    const deps = new FakeDeps();
    const cheats = new CheatState(s.requester, 'Testrun', false, null, deps, new FakeSettings());
    cheats.start('RUNNING');
    await settled();
    expect(s.count(`GET ${PATH}`)).toBe(1);
    expect(cheats.view?.available).toBe(true);
    deps.advance(cheatLimitsShown.askMs);
    await settled();
    expect(s.count(`GET ${PATH}`)).toBe(2);
    deps.hide(true);
    deps.advance(5 * cheatLimitsShown.askMs);
    await settled();
    expect(s.count(`GET ${PATH}`)).toBe(2);
    deps.hide(false);
    await settled();
    expect(s.count(`GET ${PATH}`)).toBe(3);
    // Every check done: nothing more to ask
    s.answers[`GET ${PATH}`] = ok(JSON.stringify({ ...JSON.parse(fixture('cheat-view.json')), done: true }));
    deps.advance(cheatLimitsShown.askMs);
    await settled();
    expect(s.count(`GET ${PATH}`)).toBe(4);
    deps.advance(5 * cheatLimitsShown.askMs);
    await settled();
    expect(s.count(`GET ${PATH}`)).toBe(4);
    // The game server again (another seed): from the start
    cheats.start('RUNNING');
    await settled();
    expect(s.count(`GET ${PATH}`)).toBe(4);
    cheats.start('RUNNING\u0000AP_2');
    await settled();
    expect(s.count(`GET ${PATH}`)).toBe(5);
    cheats.stop();
  });

  it('is kept in the panel\'s cache, says why it couldn\'t be loaded, and is support\'s on their path', async () => {
    const cache = {};
    const s = fakeServer({ [`GET ${PATH}`]: ok(fixture('cheat-view.json')) });
    const first = new CheatState(s.requester, 'Testrun', false, cache, new FakeDeps(), new FakeSettings());
    await first.load();
    const again = new CheatState(s.requester, 'Testrun', false, cache, new FakeDeps(), new FakeSettings());
    expect(again.view).not.toBeNull();
    s.answers[`GET ${PATH}`] = null;
    await again.load();
    expect(again.loadProblem).toBe(texts('en').common.serverUnreachable);
    expect(again.view).not.toBeNull();
    const support = fakeServer({ [`GET ${SUPPORT}`]: ok(fixture('cheat-view.json')) });
    const help = new CheatState(support.requester, 'Helprun', true, null, new FakeDeps(), new FakeSettings());
    await help.load();
    expect(support.count(`GET ${SUPPORT}`)).toBe(1);
  });
});

describe('a slot\'s names', () => {
  it('are loaded when it is picked, and every 5 s while "available" is on', async () => {
    const s = fakeServer({
      [`GET ${PATH}`]: ok(fixture('cheat-view.json')),
      [`GET ${NAMES}`]: ok(fixture('cheat-names.json')),
    });
    const deps = new FakeDeps();
    const cheats = new CheatState(s.requester, 'Testrun', false, null, deps, new FakeSettings());
    await cheats.load();
    cheats.update(cheats.form.withSlot('Alice'));
    expect(cheats.names).toBeNull();
    await settled();
    expect(s.count(`GET ${NAMES}`)).toBe(1);
    expect(Array.from(cheats.names?.locations ?? [])).toContain('Fungal Map');
    // The same view again: not again
    await cheats.load();
    await settled();
    expect(s.count(`GET ${NAMES}`)).toBe(1);
    cheats.update(cheats.form.withAction('location').withOnlyAvailable(true));
    await settled();
    expect(s.count(`GET ${NAMES}`)).toBe(2);
    deps.advance(cheatLimitsShown.availableMs);
    await settled();
    expect(s.count(`GET ${NAMES}`)).toBe(3);
    cheats.update(cheats.form.withOnlyAvailable(false));
    deps.advance(5 * cheatLimitsShown.availableMs);
    await settled();
    expect(s.count(`GET ${NAMES}`)).toBe(3);
    // Another slot starts without names or picks
    cheats.update(cheats.form.withTick('Fungal Map', true));
    expect(cheats.form.pickCount).toBe(1);
    cheats.update(cheats.form.withSlot('Bob'));
    expect(cheats.form.pickCount).toBe(0);
    expect(cheats.names).toBeNull();
    cheats.stop();
  });
});

describe('a cheat', () => {
  it('for several is asked about, sent as one request, and the view asked for again', async () => {
    const s = fakeServer({
      [`GET ${PATH}`]: ok(fixture('cheat-view.json')),
      [`GET ${NAMES}`]: ok(fixture('cheat-names.json')),
      [`POST ${PATH}`]: { status: 204, body: '' },
    });
    const cheats = new CheatState(s.requester, 'Testrun', false, null, new FakeDeps(), new FakeSettings());
    await cheats.load();
    cheats.update(cheats.form.withSlot('Alice'));
    await settled();
    cheats.update(cheats.form.withTick('Mantis Claw', true).withTick('Simple Key', true).withCount('Simple Key', 2));
    // Two or more: asked about first, nothing sent
    cheats.press(true, true);
    expect(cheats.form.confirming).toBe(true);
    expect(s.count(`POST ${PATH}`)).toBe(0);
    const sending = cheats.send(true);
    expect(cheats.busy).toBe(true);
    // A second one while it goes: dropped
    await cheats.send(true);
    await sending;
    expect(s.count(`POST ${PATH}`)).toBe(1);
    const body = JSON.parse(s.asked.find((a) => a.key === `POST ${PATH}`)!.body!) as Record<string, unknown>;
    expect(body).toEqual({
      action: 'item',
      slot: 'Alice',
      pick: 'random',
      detail: 'slot',
      picks: [
        { value: 'Mantis Claw', count: 1 },
        { value: 'Simple Key', count: 3 },
      ],
    });
    expect(cheats.outcome).toEqual([true, 'Done: gave 4 items to Alice']);
    expect(cheats.busy).toBe(false);
    expect(cheats.form.pickCount).toBe(0);
    expect(s.count(`GET ${PATH}`)).toBe(2);
  });

  it('refused says why; a single one goes at once', async () => {
    const s = fakeServer({
      [`GET ${PATH}`]: ok(fixture('cheat-view.json')),
      [`GET ${NAMES}`]: ok(fixture('cheat-names.json')),
      [`POST ${PATH}`]: { status: 409, body: JSON.stringify({ message: 'The game server isn\'t running.' }) },
    });
    const cheats = new CheatState(s.requester, 'Testrun', false, null, new FakeDeps(), new FakeSettings());
    await cheats.load();
    cheats.update(cheats.form.withSlot('Alice'));
    await settled();
    cheats.update(cheats.form.withAction('hint_location').withValue('Greenpath Map'));
    cheats.press(false, true);
    await settled();
    expect(s.count(`POST ${PATH}`)).toBe(1);
    expect(JSON.parse(s.asked.find((a) => a.key === `POST ${PATH}`)!.body!)).toEqual({
      action: 'hint_location',
      slot: 'Alice',
      value: 'Greenpath Map',
      pick: 'random',
      detail: 'location',
      picks: [],
    });
    expect(cheats.outcome).toEqual([false, 'The game server isn\'t running.']);
  });

  it('keeps an item hint\'s copy and detail in the browser', () => {
    const settings = new FakeSettings();
    settings.save(cheatLimitsShown.hintDetailKey, 'LOCATION');
    const cheats = new CheatState(fakeServer({}).requester, 'Testrun', false, null, new FakeDeps(), settings);
    expect(cheats.form.hintDetail).toBe('LOCATION');
    cheats.chooseHintPick('NEXT');
    cheats.chooseHintDetail('SLOT');
    expect(settings.kept.get(cheatLimitsShown.hintPickKey)).toBe('NEXT');
    expect(settings.kept.get(cheatLimitsShown.hintDetailKey)).toBe('SLOT');
    expect(cheats.form.hintPick).toBe('NEXT');
  });
});
