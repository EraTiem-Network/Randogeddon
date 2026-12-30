// What blocks a check, in words: the chain's lines, the sentence under it, the lookups and the release
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { decodeSummary } from '../dashboard/summary.ts';
import { texts } from '../texts/index.ts';
import * as b from './blocked.ts';
import {
  again,
  allOf,
  any,
  answer,
  CHAIN,
  check,
  itemAnswer,
  type Json,
  KEY,
  need,
  reach,
  SHARED,
  VAULT,
  wide,
} from './samples.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../../e2e/fixtures/${name}.json`, import.meta.url)), 'utf8');
const t = texts('en');
const { sessionAdmin: s } = t;
type Answer = b.BlockedAnswer;

/** Its lines as text, two spaces a level; a slot in brackets. */
const lines = (of: Answer, all = false, fully = false) =>
  of.lines(t, all, fully).map(({ depth, parts }) => {
    const words = parts.map(({ kind, text }) => ({ text, slot: `[${text}]`, icon: '', arrow: '→', mark: '✓' })[kind]);
    return '  '.repeat(depth) + words.filter((word) => word !== '').join(' ');
  });
const needs = s.blockedNeeds(false);
const further = s.blockedNeeds(true);
const lies = s.blockedLiesIn;
const now = (slot: string) => `${s.blockedReachable(slot)} ✓`;
const door = `Door · [Alice] · ${s.blockedState('BLOCKED')}`;

describe("the chain's lines", () => {
  it('go a level deeper each, down to who can do something now', () => {
    expect(lines(answer(CHAIN))).toEqual([
      door,
      `  ${needs} Glass Key → ${lies} [Bob] · Well`,
      `    ${further} Ladder → ${lies} [Carol] · Tree`,
      `      ${now('Carol')}`,
    ]);
    expect(answer(CHAIN).lines(t, true, false)).toEqual(answer(CHAIN).lines(t, false, false));
    expect(
      answer(CHAIN)
        .lines(t, false, false)
        .map(({ elbow, indent }) => [elbow, indent]),
    ).toEqual([
      [false, 0],
      [true, 0],
      [true, 18],
      [true, 36],
    ]);
  });

  it('are every way, or the nearest with how many others there are', () => {
    const vault = `Vault · [Alice] · ${s.blockedState('BLOCKED')}`;
    expect(lines(answer(VAULT), true)).toEqual([
      vault,
      `  ${s.blockedHeading('ANY', true, false)}`,
      `    Bronze Key ${s.blockedCopies(2)}`,
      `      ${lies} [Bob] · Shed`,
      `        ${now('Bob')}`,
      `      ${lies} [Carol] · Cellar`,
      `        ${further} Lantern → ${lies} [Dave] · Market`,
      `          ${now('Dave')}`,
      `    Silver Key → ${lies} [Erin] · Tower`,
      `      ${s.blockedHeading('ALL', true, true)}`,
      `        Boots → ${lies} [Erin] · Cliff`,
      `          ${now('Erin')}`,
      `        Feather → ${lies} [Bob] · Nest`,
      `          ${now('Bob')}`,
      `    Iron Key ${s.blockedCopies(4)}`,
      `      ${lies} [Bob] · Mill`,
      `        ${now('Bob')}`,
      `      ${lies} [Fay] · Cave`,
      `        ${s.blockedNotFollowed('NO_LOGIC')}`,
      `      ${lies} [Bob] · Barn`,
      `        ${now('Bob')}`,
      `      ${s.blockedMore(1)}`,
      `    ${s.blockedMore(1)}`,
    ]);
    expect(lines(answer(VAULT))).toEqual([
      vault,
      `  ${needs} Bronze Key → ${lies} [Bob] · Shed`,
      `    ${now('Bob')}`,
      `    ${s.blockedMorePlaces(1)}`,
      `  ${s.blockedOtherItems(3)}`,
    ]);
  });

  it('show every item that is needed', () => {
    const cliff = allOf('Alice: Door', [need('Boots', [reach('Bob')]), need('Rope', [reach('Carol')])], {
      enough: false,
    });
    const all = [
      door,
      `  ${s.blockedHeading('ALL', false, false)}`,
      `    Boots → ${lies} [Bob]`,
      `      ${now('Bob')}`,
      `    Rope → ${lies} [Carol]`,
      `      ${now('Carol')}`,
    ];
    expect([lines(answer(cliff)), lines(answer(cliff), true)]).toEqual([all, all]);
  });

  it('take the nearest of several, not the first', () => {
    const far = any('Bob: Tower', [need('Rope', [any('Carol', [need('Hook', [reach('Dave')])])])]);
    const near = any('Erin: Cave', [need('Spade', [reach('Fay')])]);
    const copies = itemAnswer(need('Key', [far, near]));
    expect(lines(copies)).toEqual([
      `Key · [Alice] · ${s.blockedItemCopies(2)}`,
      `  ${lies} [Erin] · Cave`,
      `    ${further} Spade → ${lies} [Fay]`,
      `      ${now('Fay')}`,
      `  ${s.blockedMorePlaces(1)}`,
    ]);
    expect(copies.summary(t)).toBe('Key is 1 item away. The next step is with Fay.');
    const items = answer(any('Alice: Door', [need('Key', [far]), need('Spade', [reach('Fay')])]));
    expect(lines(items)[1]).toBe(`  ${needs} Spade → ${lies} [Fay]`);
    expect(items.summary(t)).toBe('Door is 1 item away. The next step is with Fay.');
  });

  it('say why a way ends', () => {
    for (const by of ['UNCLEAR', 'NEVER'] as const) {
      expect(lines(answer(check('Alice: Door', 'BLOCKED', { by })))).toEqual([
        door,
        `  ${s.blockedHeading(by, true, false)}`,
      ]);
    }
    expect(lines(answer(any('Alice: Door', [need('Ghost', [])])))).toEqual([
      door,
      `  ${needs} Ghost ${s.blockedCopies(0)}`,
    ]);
    expect(lines(answer(check('Alice: Door', 'UNKNOWN', { note: 'TIME' })))[1]).toBe(
      `  ${s.blockedNotFollowed('TIME')}`,
    );
    expect(lines(answer(check('Alice: Door', 'UNKNOWN')))[1]).toBe(`  ${s.blockedState('UNKNOWN')}`);
    const checked = any('Alice: Door', [need('Key', [check('Bob', 'CHECKED')])]);
    expect(lines(answer(checked))[2]).toBe(`    ${s.blockedState('CHECKED')}`);
    for (const state of ['REACHABLE', 'CHECKED']) expect(lines(answer(check('Alice: Door', state)))).toHaveLength(1);
  });

  it('write a check out once, where the way comes to it first', () => {
    const [crank, oil] = [`${lies} [Carol] · Crank`, `${further} Oil → ${lies} [Dave] · Well`];
    expect(lines(answer(SHARED))).toEqual([
      door,
      `  ${needs} Lamp → ${crank}`,
      `    ${oil}`,
      `      ${now('Dave')}`,
      `  ${s.blockedOtherItems(1)}`,
    ]);
    const all = lines(answer(SHARED), true);
    expect(all.filter((line) => line.includes('Oil'))).toHaveLength(1);
    expect(all.slice(-2)).toEqual([`    Lamp → ${crank}`, `      ${s.blockedAgain}`]);
    // One without the rest anywhere ends there
    const lost = again(any('Bob: Altar', [], { ref: 9 }));
    expect(lines(answer(any('Alice: Door', [need('Key', [lost])], { ref: 1 })))).toHaveLength(2);
  });

  it('are cut where there are too many', () => {
    const long = (levels: number) => answer(wide(levels));
    expect(lines(long(40), true)).toHaveLength(162);
    const cut = lines(long(200), true);
    expect([cut.length, cut.at(-1)]).toEqual([301, s.blockedCut]);
    expect(lines(long(200), true, true)).toHaveLength(802);
    expect(lines(long(600), true, true)).toHaveLength(2001);
  });
});

describe('the sentence under it', () => {
  const says = (step: Json) => answer(step).summary(t);

  it('tells how far away it is, and who comes next', () => {
    expect(says(CHAIN)).toBe('Door is 2 items away. The next step is with Carol.');
    expect(answer(CHAIN).summary(texts('de'))).toBe('Door ist 2 Items entfernt. Der nächste Schritt liegt bei Carol.');
    // Something not named might be nearer
    expect(says(VAULT)).toBe('Vault is about 1 item away. The next step is with Bob.');
    expect(says(any('Alice: Door', [need('Key', [reach('Bob')], { copies: 2 })]))).toContain('is about 1 item away');
    // Of two as near, the one that is certain
    const [about, sure] = [reach('Bob'), reach('Carol')].map((at, i) => need('Key', [at], { copies: 2 - i }));
    expect(says(any('Alice: Door', [about!, sure!]))).toBe('Door is 1 item away. The next step is with Carol.');
    expect(says(SHARED)).toBe('Door is 2 items away. The next step is with Dave.');
    const both = allOf('Alice: Cliff', [
      need('Boots', [reach('Erin')]),
      need('Rope', [any('Bob', [need('Hook', [reach('Dave'), any('Fay', [need('Gem', [reach('Carol')])])])])]),
    ]);
    expect(says(both)).toBe('Cliff is 3 items away. The next steps are with Erin and Dave.');
    expect(says({ ...both, more: 2 })).toContain('is about 5 items away');
    expect(says({ ...both, enough: false })).toContain('is about 3 items away');
    const three = allOf(
      'Alice: Cliff',
      ['Bob', 'Carol', 'Dave'].map((slot) => need('Gem', [reach(slot)])),
    );
    expect(says(three)).toContain('with Bob, Carol and Dave.');
    expect(says(wide(40))).toBe('Check 0 is 40 items away. The next step is with Bob.');
  });

  it('tells where nothing is to be done', () => {
    expect(says(check('Alice: Door', 'REACHABLE'))).toBe('Alice can reach Door now.');
    expect(says(check('Alice: Door', 'CHECKED'))).toBe('Door is checked already.');
    const none = 'No way to Door can be told now. Nothing can be done for it now.';
    expect(says(check('Alice: Door', 'BLOCKED', { by: 'NEVER' }))).toBe(none);
    expect(says(any('Alice: Door', [need('Ghost', [])]))).toBe(none);
    expect(says(allOf('Alice: Door', [need('Ghost', []), need('Key', [reach('Bob')])]))).toMatch(
      /^No way to Door .* with Bob\.$/,
    );
    // A circle leads nowhere
    const circle = any('Alice: Door', [
      need('Key', [any('Bob: Well', [need('Rope', [again({ ...CHAIN, ref: 1 })])], { ref: 2 })]),
    ]);
    expect(says({ ...circle, ref: 1 })).toBe(none);
  });

  it('is about an item too', () => {
    const item = (of: Json, placed?: number) => itemAnswer(of, placed).summary(t);
    expect(item(KEY)).toBe('A copy of Glass Key can be collected now. The next step is with Dave.');
    expect(item(need('Lamp', []), 2)).toBe('Every copy of Lamp for Alice is found already.');
    expect(item(need('Lamp', []), 0)).toBe("Lamp isn't in this seed for Alice.");
    expect(item(need('Lamp', [], { copies: 2 }))).toBe(
      'No way to Lamp can be told now. Nothing can be done for it now.',
    );
    expect(lines(itemAnswer(need('Lamp', []), 2))).toEqual([`Lamp · [Alice] · ${s.blockedItemAllFound}`]);
    expect(lines(itemAnswer(need('Lamp', []), 0))).toEqual([`Lamp · [Alice] · ${s.blockedItemNotInSeed}`]);
    expect(lines(itemAnswer(need('Lamp', [], { copies: 2 })))[1]).toBe(`  ${s.blockedMore(2)}`);
  });
});

describe('a lookup', () => {
  it('asks for a check or an item', () => {
    const at = '/api/sessions/Testrun';
    expect(b.blockedPath('Testrun', 2, 'Crystal Heart?', true, 'tree')).toBe(
      `${at}/manage/blocked?slot=2&location=Crystal%20Heart%3F&checks=true`,
    );
    expect(b.blockedPath('Testrun', 2, 'Grubfather', false, 'nearest')).toBe(
      `${at}/manage/blocked?slot=2&location=Grubfather&checks=false&nearest=true`,
    );
    expect(b.blockedItemPath('Testrun', 2, 'Mantis Claw', false, 'full')).toBe(
      `${at}/manage/blocked/item?slot=2&item=Mantis%20Claw&checks=false&full=true`,
    );
    expect(b.blockedItemsPath('Testrun', 4)).toBe(`${at}/manage/blocked/items?slot=4`);
    expect(b.blockedDetailPath('Testrun', 4)).toBe(`${at}/player/4`);
    expect([80, 5, -3, 300].map(b.blockedMinutes)).toEqual(['1:20', '0:05', '0:00', '5:00']);
  });

  it('is answered with the chain, or with how long it takes', () => {
    const reply = b.decodeBlockedReply(JSON.stringify(CHAIN), false)!;
    expect([reply.working, reply.answer?.location, reply.answer?.slotName]).toEqual([false, 'Door', 'Alice']);
    expect(b.decodeBlockedReply('{"seconds": 12, "most": 300}', false)).toEqual({
      answer: null,
      working: true,
      seconds: 12,
      most: 300,
    });
    expect(itemAnswer(KEY)).toMatchObject({ isItem: true, location: null });
    expect(b.decodeBlockedReply('[]', true)).toBeNull();
    expect(answer(CHAIN).same(answer(CHAIN))).toBe(true);
    expect([answer(CHAIN).same(answer(VAULT)), answer(CHAIN).same(null)]).toEqual([false, false]);
    expect(b.decodeBlockedItems('{"items": ["Bow"]}')).toEqual(['Bow']);
    expect(b.decodeOpenChecks(fixture('player-1'))).toEqual(JSON.parse(fixture('player-1')).missing);
  });

  it('is about the slots with checks left, where the logic runs', () => {
    const own = JSON.parse(fixture('summary')) as { players: Json[]; logic: unknown };
    const [first] = own.players;
    const players = [
      { ...first, slot: 1, name: 'Alice', game: 'Game', checked: 3, total: 10 },
      { ...first, slot: 2, name: 'Bob', checked: 5, total: 5 },
    ];
    const summary = (logic: object | null) => decodeSummary(JSON.stringify({ ...own, players, logic }))!;
    expect(b.blockedSlots(summary(null))).toMatchObject([{ slot: 1, name: 'Alice', game: 'Game', checked: 3 }]);
    expect(
      [{ status: 'running' }, { status: 'stopped' }, null].map((logic) => b.blockedLogicRunning(summary(logic))),
    ).toEqual([true, false, false]);
  });
});

describe('the release of what is kept', () => {
  const checks = (count: number) =>
    Array.from({ length: count }, (_, i) => ({ slot: 1, slotName: 'Alice', check: `L${i + 1}` }));

  it('is a cheat for as many as one takes, the slots by their numbers', () => {
    const two = [
      { slot: 2, slotName: 'Alias', check: 'Cave' },
      { slot: 1, slotName: 'Alice', check: 'Tower' },
    ];
    const [part] = b.releaseParts(two);
    expect(JSON.parse(part!.body)).toMatchObject({
      ...{ action: 'location', slot: 'Alias', number: 2 },
      picks: [
        { value: 'Cave', slot: 'Alias', number: 2 },
        { value: 'Tower', slot: 'Alice', number: 1 },
      ],
    });
    expect(b.releaseParts(checks(501)).map(({ size }) => size)).toEqual([500, 1]);
    expect(b.releaseParts([])).toEqual([]);
    expect(b.blockedReleaseQuestion(t, two, false)).toBe(
      s.blockedReleaseConfirm(2, 'Alias · Cave, Alice · Tower', false),
    );
    expect(b.blockedReleaseQuestion(t, checks(9), true)).toContain(`Alice · L8 ${s.blockedReleaseMore(1)}`);
  });

  it('says how it went', () => {
    expect(b.blockedReleaseOutcome(t, 2, 2, null)).toEqual({ ok: true, text: s.blockedReleased(2) });
    expect(b.blockedReleaseOutcome(t, 0, 2, 'No.')).toEqual({ ok: false, text: s.blockedReleaseRefused(2, 'No.') });
    expect(b.blockedReleaseOutcome(t, 500, 501, 'No.')).toEqual({
      ok: false,
      text: `${s.blockedReleased(500)} ${s.blockedReleaseRefused(1, 'No.')}`,
    });
  });
});
