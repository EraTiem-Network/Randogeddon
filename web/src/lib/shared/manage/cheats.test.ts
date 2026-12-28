import { describe, expect, it } from 'vitest';
import type { CheatAction } from '../codes.ts';
import { texts } from '../texts/index.ts';
import {
  type CheatForm,
  cheatForm,
  cheatFormView,
  cheatLimits,
  cheatLog,
  cheatNamesPath,
  cheatPath,
  cheatSend,
  decodeCheatNames,
  decodeCheatView,
  incomingKey,
} from './cheats.ts';

const t = texts('en');
const c = t.cheats;

type Json = Record<string, unknown>;

const view = (more: Json = {}) =>
  decodeCheatView(
    JSON.stringify({
      slots: ['Alice', 'Bob'],
      cheatHints: true,
      available: true,
      locked: [{ slot: 'Testplayer', key: 'Key', keyLocation: 'Crossroads', keyWorld: 'Bob' }],
      ...more,
    }),
  )!;
const names = (more: Json = {}) =>
  decodeCheatNames(
    JSON.stringify({
      items: ['Bow', 'Small Key', 'Bow'],
      locations: ['Crossroads', 'Lake ', 'Tower'],
      incoming: [{ location: 'Cave', world: 'Bob', item: 'Bow' }],
      placementsKnown: true,
      hintLocations: ['Tower'],
      hintItems: ['Bow', 'Small Key'],
      slotHintItems: ['Small Key'],
      itemCopies: { Bow: 1, 'Small Key': 3 },
      availableLocations: ['Tower'],
      ...more,
    }),
  )!;

const form = (action: CheatAction = 'item', slot: string | null = 'Alice', detail = 'SLOT', pick = 'RANDOM') =>
  cheatForm(pick, detail).withAction(action).withSlot(slot);
const picks = ({ picks }: CheatForm) => [...picks];
const shown = (one: CheatForm, more: { view?: Json; names?: Json; support?: boolean; busy?: boolean } = {}) =>
  cheatFormView(t, one, view(more.view), names(more.names), more.support ?? false, true, more.busy ?? false);

describe("the cheats' form", () => {
  it('offers what the session, the viewer and the locked slots allow', () => {
    const offered = (more: Json, support: boolean) =>
      cheatFormView(t, form(), view(more), null, support, true, false).actions.map(({ value }) => value);
    const locks = ['key_hint', 'unlock'];
    const hints = ['hint', 'hint_location'];
    expect(offered({}, false)).toEqual(['item', 'location', 'release', 'collect', ...hints, ...locks]);
    expect(offered({}, true)).toEqual(['item', 'location', ...hints, ...locks]);
    expect(offered({ cheatHints: false, locked: [] }, false)).toEqual(['item', 'location', 'release', 'collect']);
    expect(cheatPath('Testrun', false)).toBe('/api/sessions/Testrun/manage/cheat');
    expect(cheatNamesPath('Testrun', true, 'Alice HK')).toBe('/api/sessions/Testrun/support/names?slot=Alice%20HK');
  });

  it('starts anew with another action, slot or direction', () => {
    const ticked = form().withTick('Bow', true).withQuery('bo').withOnlyAvailable(true);
    expect(picks(ticked)).toEqual([['Bow', 1]]);
    expect(picks(ticked.withAction('item'))).toEqual([['Bow', 1]]);
    const location = ticked.withAction('location');
    expect(location).toMatchObject({ pickCount: 0, query: '', onlyAvailable: false, slot: 'Alice' });
    // The slot isn't one of the locked ones
    expect(ticked.withAction('unlock').slot).toBeNull();
    expect(ticked.withSlot('Bob').pickCount).toBe(0);
    expect(ticked.withSlot('Alice').same(ticked)).toBe(true);
    expect(location.withTick('Tower', true).withDirection(true)).toMatchObject({ toSlot: true, pickCount: 0 });
  });

  it('counts copies, ticks all shown and none', () => {
    let one = form().withTick('Small Key', true).withCount('Small Key', 1).withCount('Small Key', 1);
    expect(one.count('Small Key')).toBe(3);
    expect(one.withCount('Small Key', -5).count('Small Key')).toBe(1);
    one = one.withCount('Small Key', 500);
    expect(one.count('Small Key')).toBe(cheatLimits().maxCopies);
    const { rows } = shown(one);
    expect(rows).toEqual([
      { key: 'Bow', label: 'Bow', countable: false },
      { key: 'Small Key', label: 'Small Key', countable: true },
    ]);
    one = one.withAllShown(shown(one));
    expect(picks(one)).toEqual([
      ['Small Key', 99],
      ['Bow', 1],
    ]);
    expect(one.withNone().pickCount).toBe(0);
    const many = { items: Array.from({ length: 505 }, (_, i) => `L${i}`) };
    expect(form().withAllShown(shown(form(), { names: many })).pickCount).toBe(500);
    // Another tick takes the question back
    expect(one.asking(true).confirming).toBe(true);
    expect(one.asking(true).withTick('Bow', false).confirming).toBe(false);
    expect(shown(form('location').withQuery(' TOW ')).rows.map(({ key }) => key)).toEqual(['Tower']);
  });

  it('drops what is gone with the names loaded again', () => {
    const ticked = form('location').withOnlyAvailable(true).withTick('Crossroads', true).withTick('Tower', true);
    const again = ticked.withNames(names({ locations: ['Tower'], availableLocations: null }), t);
    expect(picks(again)).toEqual([['Tower', 1]]);
    expect(again.onlyAvailable).toBe(false);
    const hint = form('hint', 'Alice', 'LOCATION').withValue('Bow');
    expect(hint.withNames(names(), t).value).toBe('Bow');
    expect(hint.withHintDetail('SLOT', names()).value).toBeNull();
    expect(hint.withNames(names({ hintItems: ['Small Key'] }), t).value).toBeNull();
    const place = form('hint_location').withValue('Tower');
    expect(place.withNames(names(), t).value).toBe('Tower');
    expect(place.withNames(names({ hintLocations: [] }), t).value).toBeNull();
    // A slot done meanwhile isn't one to pick
    expect(form().withView(view({ slots: ['Bob'] })).slot).toBeNull();
    expect(form('unlock', 'Testplayer').withView(view()).slot).toBe('Testplayer');
  });
});

describe('what the form shows', () => {
  it('waits for the cheats, a slot and the game server', () => {
    const none = form('item', null);
    const stage = (more: Json | null) =>
      cheatFormView(t, none, more && decodeCheatView(JSON.stringify(more)), null, false, true, false).stage;
    expect([stage(null), stage({ done: true, slots: ['a'] }), stage({}), stage({ slots: ['a'] })]).toEqual([
      'loading',
      'done',
      'no_slots',
      'form',
    ]);
    expect(shown(none, { view: { available: false } }).notice).toBe(c.onlyWhileRunning);
    expect(shown(none)).toMatchObject({
      notice: null,
      several: true,
      note: c.pickSlotFirst,
      ready: false,
      button: 'Cheat',
    });
    expect(shown(none, { support: true }).button).toBe('Send');
  });

  it('asks before a cheat for several', () => {
    const two = form().withTick('Small Key', true).withCount('Small Key', 1);
    expect(shown(two)).toMatchObject({
      ready: true,
      asks: true,
      button: 'Give 2 items',
      picked: '1 picked',
      question: null,
    });
    expect(shown(two.asking(true))).toMatchObject({
      ready: false,
      question: 'Give 2 items to Alice: 2 × Small Key? One cheat, logged with your name and shown in the live feed.',
    });
    expect(shown(two, { busy: true }).button).toBe('Sending…');
  });

  it('lists the locations to check', () => {
    const location = form('location');
    const available = location.withOnlyAvailable(true);
    expect(shown(location).rows).toHaveLength(3);
    expect(shown(available)).toMatchObject({ switchable: true, narrowed: true, availableKnown: true });
    expect(shown(available).rows.map(({ key }) => key)).toEqual(['Tower']);
    expect(shown(available, { names: { availableLocations: [] } }).note).toBe(c.noneAvailable);
    const unknown = { availableLocations: null, availableUnknown: 'not_yet' };
    expect(shown(available, { names: unknown })).toMatchObject({
      availableKnown: false,
      narrowed: false,
      availableTip: c.availableUnknown('not_yet'),
    });
    expect(shown(location.withQuery('zzz')).note).toBe(t.common.nothingFound);
    const incoming = location.withDirection(true);
    expect(shown(incoming).rows.map(({ label }) => label)).toEqual(['Bow · Cave (in Bob)']);
    expect(shown(incoming, { names: { placementsKnown: false, incoming: [] } }).note).toBe(c.noPlacements);
  });

  it('has what a hint, a locked slot and a release need', () => {
    expect(shown(form('hint'))).toMatchObject({
      detail: true,
      copy: true,
      needsValue: true,
      choices: ['Small Key'],
      valuePlaceholder: c.item,
      ready: false,
    });
    expect(cheatFormView(t, form('hint'), view(), names(), false, false, false).copy).toBe(false);
    expect(shown(form('unlock', 'Testplayer'))).toMatchObject({
      slots: ['Testplayer'],
      keyLine: 'Its key is at Crossroads (in Bob)',
      keyKnown: true,
      ready: true,
      needsValue: false,
    });
    expect(shown(form('release', 'Bob')).ready).toBe(true);
  });
});

describe('a cheat', () => {
  const send = (one: CheatForm, more: Json = {}, playthrough = true) =>
    cheatSend(t, one, view(), names(more), playthrough);
  const sent = (...args: Parameters<typeof send>) => JSON.parse(send(...args)!.body) as Json;

  it('is sent for several in the order ticked', () => {
    const items = form().withTick('Small Key', true).withCount('Small Key', 4).withTick('Bow', true);
    expect(send(items)).toEqual({
      body:
        '{"action":"item","slot":"Alice","pick":"random","detail":"slot",' +
        '"picks":[{"value":"Small Key","count":5},{"value":"Bow","count":1}]}',
      done: 'Done: gave 6 items to Alice',
    });
    const one = form().withTick('Small Key', true).withCount('Small Key', 1);
    expect(send(one)!.done).toBe('Done: gave 2 × Small Key to Alice');
    const incoming = form('location').withDirection(true).withTick(incomingKey('Bob', 'Cave'), true);
    expect(sent(incoming).picks).toEqual([{ value: 'Cave', from: 'Bob', count: 1 }]);
    expect(send(incoming)!.done).toBe('Done: checked Cave in Bob');
    expect(send(form())).toBeNull();
    expect(send(form('item', null))).toBeNull();
  });

  it("names a hint's copy with the playthrough, its location where it is to", () => {
    const hint = form('hint', 'Alice', 'SLOT', 'NEXT').withValue('Small Key');
    expect(sent(hint)).toMatchObject({ value: 'Small Key', pick: 'next', detail: 'slot' });
    expect(send(hint)!.done).toBe('Done: hinted Small Key for Alice, without its location');
    expect(sent(hint, {}, false).pick).toBe('random');
    const placed = hint.withHintDetail('LOCATION', names()).withValue('Bow');
    expect(sent(placed).detail).toBe('location');
    expect(send(placed)!.done).toBe('Done: hinted Bow for Alice');
    // Without the placements it is Archipelago's own hint, with the location
    expect(sent(hint, { placementsKnown: false }).detail).toBe('location');
  });

  it("says where a locked slot's key lies", () => {
    expect(send(form('unlock', 'Testplayer'))!.done).toBe('Done: unlocked Testplayer (its key at Crossroads (in Bob))');
    expect(sent(form('key_hint', 'Testplayer')).detail).toBe('slot');
    expect(send(form('key_hint', 'Testplayer'))!.done).toBe(
      'Done: hinted which world holds the key to Testplayer, without its location',
    );
    expect(send(form('release', 'Bob'))!.done).toBe('Done: released Bob');
  });

  it('is listed, one for several with all of them', () => {
    const NOW = 1_795_000_000_000;
    const log = [
      { ts: NOW, admin: 'Bob', action: 'location', slot: 'Alice', value: 'A, B, C', count: 4, values: [...'ABCD'] },
      { ts: 1, admin: 'Alice', action: 'item', slot: 'Bob', value: 'Bow' },
      ...Array.from({ length: 18 }, (_, i) => ({ ts: i, admin: 'Alice', action: 'release', slot: 'Bob' })),
    ];
    const lines = cheatLog(t, view({ log }));
    expect(lines).toHaveLength(15);
    expect(lines[0]).toEqual({
      text: `${t.clock(NOW)} · Bob: checked locations in Alice: A, B, C (4 in all)`,
      several: true,
      more: true,
      values: [...'ABCD'],
      key: `${NOW}\0Bob`,
    });
    expect(lines[1]).toMatchObject({ text: `${t.clock(1)} · Alice: gave Bow to Bob`, several: false, more: false });
  });
});
