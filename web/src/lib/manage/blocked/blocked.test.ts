// The Blocked check's state with a made-up server, a clock and timers that move only when told and a page that can be
// hidden: the session's slots and its logic every 15 s; a slot's open checks as the cheats get them, from its details
// where that fails; its items while an item is asked about; the first lookup of the session asked first (once per tab);
// a full lookup asked again every 2 s while it is worked out, given up when another check is chosen; the kept checks
// released in one cheat, the lookup asked again with the picture's size kept; the choices kept in the browser. The
// answers are the e2e tests' fixtures.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { i18n } from '#lib/i18n.svelte.ts';
import { blockedTexts, texts } from '#lib/shared.ts';
import { FakeDeps, FakeSettings, fakeServer, noFullScreen, ok, settled } from '../cheats/fakes.ts';
import { BlockedState, blockedLimitsShown, forgetBlockedConsent } from './blocked.svelte.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const BASE = '/api/sessions/Testrun';
const STATE = `GET ${BASE}/state`;
const NAMES = `GET ${BASE}/manage/cheat/names?slot=Alice`;
const TREE = `GET ${BASE}/manage/blocked?slot=1&location=Fungal%20Map&checks=false`;
const LOOKUP = `${TREE}&nearest=true`;
const FULL = `${TREE}&full=true`;
const SUMMARY = JSON.stringify({ ...JSON.parse(fixture('summary.json')), logic: { status: 'running' } });

beforeAll(() => {
  i18n.lang = 'en';
  i18n.t = texts('en');
});

beforeEach(() => forgetBlockedConsent());

function answers() {
  return fakeServer({
    [STATE]: ok(SUMMARY),
    [NAMES]: ok(fixture('cheat-names.json')),
    [LOOKUP]: ok(fixture('blocked-step.json')),
    [`GET ${BASE}/manage/blocked/items?slot=1`]: ok(fixture('blocked-items.json')),
    [`GET ${BASE}/manage/blocked/item?slot=1&item=Monarch%20Wings&checks=false&nearest=true`]: ok(
      fixture('blocked-item.json'),
    ),
    [`POST ${BASE}/manage/cheat`]: { status: 204, body: '' },
    [`GET ${BASE}/player/3`]: ok(JSON.stringify({ ...JSON.parse(fixture('player-1-pack.json')), slot: 3 })),
  });
}

async function picked(s: ReturnType<typeof fakeServer>, deps = new FakeDeps(), settings = new FakeSettings()) {
  const blocked = new BlockedState(s.requester, 'Testrun', false, deps, settings, noFullScreen);
  blocked.start();
  await settled();
  blocked.chooseSlot(1);
  await settled();
  blocked.chooseLocation('Fungal Map');
  return blocked;
}

describe('the Blocked check', () => {
  it('has the slots with checks left every 15 s, their open checks, from the details where that fails', async () => {
    const s = answers();
    const deps = new FakeDeps();
    const blocked = new BlockedState(s.requester, 'Testrun', false, deps, new FakeSettings(), noFullScreen);
    blocked.start();
    await settled();
    expect(blocked.slots?.map((slot) => slot.name)).toEqual(['Alice', 'Alice-2', 'Bob', 'Testplayer']);
    expect(blocked.logicRunning).toBe(true);
    deps.advance(blockedLimitsShown.stateAskMs);
    await settled();
    expect(s.count(STATE)).toBe(2);
    blocked.chooseSlot(1);
    await settled();
    expect(blocked.locations).toContain('Fungal Map');
    s.answers[`GET ${BASE}/manage/cheat/names?slot=Bob`] = { status: 403, body: '{}' };
    blocked.chooseSlot(3);
    await settled();
    expect(blocked.locations).toEqual(JSON.parse(fixture('player-1-pack.json')).missing);
    blocked.stop();
  });

  it('asks before the session\'s first lookup, once per tab; cancel asks nothing', async () => {
    const s = answers();
    const blocked = await picked(s);
    expect(blocked.ready).toBe(true);
    blocked.ask();
    expect(blocked.confirming).toBe(true);
    expect(blocked.ready).toBe(false);
    blocked.cancelConfirm();
    expect(s.count(LOOKUP)).toBe(0);
    blocked.ask();
    blocked.confirm();
    expect(blocked.asking).toBe(true);
    await settled();
    expect(s.count(LOOKUP)).toBe(1);
    expect(blocked.answer?.location).toBe('Fungal Map');
    expect(blocked.asking).toBe(false);
    // Asked once: not again in this tab
    const again = await picked(answers());
    again.ask();
    expect(again.confirming).toBe(false);
    expect(again.asking).toBe(true);
    blocked.stop();
    again.stop();
  });

  it('stops a full lookup: the tracker is told, nothing is asked any more', async () => {
    const STOP = `DELETE ${BASE}/manage/blocked`;
    const s = answers();
    s.answers[FULL] = { status: 202, body: fixture('blocked-working.json') };
    s.answers[STOP] = { status: 502, body: '' };
    const deps = new FakeDeps();
    const blocked = await picked(s, deps);
    await blocked.stopFull();
    expect(s.count(STOP)).toBe(0);
    blocked.chooseFull(true);
    blocked.ask();
    blocked.confirm();
    await settled();
    // A failed stop is said, the lookup goes on
    await blocked.stopFull();
    expect(blocked.asking).toBe(true);
    expect(blocked.problem).not.toBeNull();
    s.answers[STOP] = { status: 204, body: '' };
    const stopping = blocked.stopFull();
    expect(blocked.stopping).toBe(true);
    await stopping;
    expect([blocked.asking, blocked.stopping, blocked.working, blocked.ready]).toEqual([false, false, null, true]);
    deps.advance(5 * blockedLimitsShown.fullAskMs);
    await settled();
    expect(s.count(FULL)).toBe(1);
    blocked.stop();
  });

  it('asks a full lookup again every 2 s while it is worked out, and gives it up for another check', async () => {
    const s = answers();
    s.answers[FULL] = { status: 202, body: fixture('blocked-working.json') };
    const deps = new FakeDeps();
    const blocked = await picked(s, deps);
    blocked.chooseFull(true);
    blocked.ask();
    blocked.confirm();
    await settled();
    expect(blocked.askingFully).toBe(true);
    expect(blocked.working).toEqual({ seconds: 12, most: 300 });
    deps.advance(blockedLimitsShown.fullAskMs);
    await settled();
    expect(s.count(FULL)).toBe(2);
    s.answers[FULL] = ok(fixture('blocked-step.json'));
    deps.advance(blockedLimitsShown.fullAskMs);
    await settled();
    expect(s.count(FULL)).toBe(3);
    expect(blocked.answer).not.toBeNull();
    expect(blocked.answeredFully).toBe(true);
    // Again, then another check: given up at once
    s.answers[FULL] = { status: 202, body: fixture('blocked-working.json') };
    blocked.lookUp();
    await settled();
    expect(blocked.asking).toBe(true);
    blocked.chooseLocation('Greenpath Map');
    expect(blocked.asking).toBe(false);
    expect(blocked.answer).toBeNull();
    deps.advance(5 * blockedLimitsShown.fullAskMs);
    await settled();
    expect(s.count(FULL)).toBe(4);
    blocked.stop();
  });

  it('asks for the nearest way only, for the rest once every way is ticked', async () => {
    const s = answers();
    const whole = JSON.parse(fixture('blocked-step.json'));
    s.answers[TREE] = ok(JSON.stringify({ ...whole, more: 1 }));
    const blocked = await picked(s);
    blocked.ask();
    blocked.confirm();
    await settled();
    expect([s.count(LOOKUP), s.count(TREE)]).toEqual([1, 0]);
    blocked.size('WINDOW');
    const nearest = blocked.answer;
    blocked.chooseEveryWay(true);
    // The answer at hand stays, in the short form, until the rest is there; the picture keeps its size
    expect(blocked.asking).toBe(true);
    expect(blocked.answer).toBe(nearest);
    expect(blocked.showsEveryWay).toBe(false);
    await settled();
    expect(s.count(TREE)).toBe(1);
    expect(blocked.showsEveryWay).toBe(true);
    expect(blocked.answer?.same(nearest)).toBe(false);
    expect(blocked.sizing.size).toBe('WINDOW');
    // The whole tree has the nearest way too: nothing is asked again
    blocked.chooseEveryWay(false);
    blocked.chooseEveryWay(true);
    await settled();
    expect([s.count(LOOKUP), s.count(TREE)]).toEqual([1, 1]);
    blocked.stop();
  });

  it('asks for every way at once where it is ticked while the nearest is asked for', async () => {
    const s = answers();
    s.answers[TREE] = ok(fixture('blocked-step.json'));
    const blocked = await picked(s);
    blocked.ask();
    blocked.confirm();
    blocked.chooseEveryWay(true);
    await settled();
    expect([s.count(LOOKUP), s.count(TREE)]).toEqual([1, 1]);
    expect(blocked.asking).toBe(false);
    expect(blocked.showsEveryWay).toBe(true);
    // Refused: the nearest way stays, said why
    blocked.chooseEveryWay(false);
    blocked.ask();
    await settled();
    s.answers[TREE] = { status: 409, body: JSON.stringify({ message: 'The logic isn\'t running.' }) };
    blocked.chooseEveryWay(true);
    await settled();
    expect(blocked.problem).toBe('The logic isn\'t running.');
    expect(blocked.answer).not.toBeNull();
    expect(blocked.showsEveryWay).toBe(false);
    blocked.stop();
  });

  it('says why a lookup was refused, and asks about an item with its items', async () => {
    const s = answers();
    s.answers[LOOKUP] = { status: 409, body: JSON.stringify({ message: 'The logic isn\'t running.' }) };
    const settings = new FakeSettings();
    const blocked = await picked(s, new FakeDeps(), settings);
    blocked.ask();
    blocked.confirm();
    await settled();
    expect(blocked.problem).toBe('The logic isn\'t running.');
    blocked.chooseByItem(true);
    expect(settings.kept.get(blockedLimitsShown.whatKey)).toBe('item');
    expect(blocked.problem).toBeNull();
    await settled();
    expect(blocked.items).toEqual(['Mantis Claw', 'Monarch Wings']);
    blocked.chooseItem('Monarch Wings');
    blocked.ask();
    await settled();
    expect(blocked.answer?.isItem).toBe(true);
    blocked.stop();
  });

  it('releases the kept checks in one cheat, then asks again with the picture\'s size kept', async () => {
    const s = answers();
    const blocked = await picked(s);
    blocked.ask();
    blocked.confirm();
    await settled();
    const picture = blocked.answer!.picture(texts('en'), false, false);
    const box = Array.from(picture.boxes).find((b) => b.lines[0]?.text === 'Morph Ball Room')!;
    blocked.setPins(Array.from(picture.clickPins([], box.x + 5, box.y + 5, false)));
    blocked.size('WINDOW');
    blocked.askRelease('window');
    expect(blocked.releaseQuestion).toBe('window');
    const checks = Array.from(picture.toRelease(blocked.pins));
    const releasing = blocked.release(checks);
    expect(blocked.releasing).toBe(true);
    expect(blocked.releaseQuestion).toBeNull();
    await releasing;
    await settled();
    expect(JSON.parse(s.asked.find((a) => a.key === `POST ${BASE}/manage/cheat`)!.body!)).toEqual({
      action: 'location',
      slot: 'Bob',
      pick: 'random',
      detail: 'slot',
      number: 3,
      picks: [{ value: 'Morph Ball Room', count: 1, slot: 'Bob', number: 3 }],
    });
    expect(blocked.releaseOutcome).toEqual([true, blockedTexts(texts('en')).blockedReleased(1)]);
    expect(s.count(`GET ${BASE}/player/3`)).toBe(1);
    expect(s.count(LOOKUP)).toBe(2);
    expect(blocked.sizing.size).toBe('WINDOW');
    // Another check chosen: the outcome goes, the picture back in the card
    blocked.chooseLocation('Greenpath Map');
    expect(blocked.releaseOutcome).toBeNull();
    expect(blocked.sizing.size).toBe('PANEL');
    blocked.stop();
  });

  it('keeps its ticks, the switch and the view in the browser', () => {
    const settings = new FakeSettings();
    settings.save(blockedLimitsShown.viewKey, 'text');
    settings.save(blockedLimitsShown.fullKey, 'true');
    const blocked = new BlockedState(fakeServer({}).requester, 'Testrun', true, new FakeDeps(), settings, noFullScreen);
    expect(blocked.asText).toBe(true);
    expect(blocked.full).toBe(true);
    blocked.chooseWithNames(true);
    blocked.chooseEveryWay(true);
    blocked.chooseText(false);
    expect(settings.kept.get(blockedLimitsShown.checkNamesKey)).toBe('true');
    expect(settings.kept.get(blockedLimitsShown.everyWayKey)).toBe('true');
    expect(settings.kept.has(blockedLimitsShown.viewKey)).toBe(false);
  });
});
