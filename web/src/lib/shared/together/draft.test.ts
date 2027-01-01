import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { texts } from '../texts/index.ts';
import {
  decodeDraft,
  decodeDrafts,
  type Draft,
  draftCard,
  draftPath,
  draftSeenPath,
  draftSlotBody,
  draftView,
  slotGroups,
  startDraftBody,
} from './draft.ts';

const t = texts('en');
const sample = (name: string) =>
  readFileSync(new URL(`../../../../../contract/tracker/${name}.json`, import.meta.url), 'utf8');
const draft = decodeDraft(sample('draft_view'))!;
const as = (id: number, more: Partial<Draft> = {}) => ({ ...draft, you: draft.people[id]!.id, ...more });

describe('a session being put together', () => {
  it('reads what the server sends, and nothing else', () => {
    expect(draft.people.map(({ name }) => name)).toEqual(['Ada', 'Bob', 'Invited-3c4d']);
    expect(draft.people[0]!.slots![0]!.form!.options).toEqual({ goal: 'the_storm', flowers: 12, friendly_bees: false });
    expect(decodeDraft('{"id": "x"}')).toBeNull();
    expect(decodeDrafts('nothing')).toBeNull();
  });

  it('shows who is ready and who it waits for', () => {
    const view = draftView(t, draft);
    expect(view.subtitle).toBe('1 of 3 players locked in');
    expect(view.people.map(({ state }) => state)).toEqual(['Locked in', 'Still choosing', 'Invited']);
    expect(view.waiting).toEqual(['Not agreed yet: Invited-3c4d', 'Not locked in yet: Bob']);
    expect(view.fraction).toBeCloseTo(1 / 3);
    expect(view.declined).toBe('Declined: Dan');
    expect(view.asked).toBeNull();
    expect(view.ready).toBe(false);
    expect(view.me?.name).toBe('Ada');
    expect(view.people.map(({ slots }) => slots?.map(({ detail }) => detail))).toEqual([
      ['3 options changed'],
      ['own YAML'],
      [],
    ]);
  });

  it('asks who was added first', () => {
    const asked = draftView(t, as(2, { slotsEach: 2, manager: false }));
    expect(asked).toMatchObject({ asked: 'Ada added you to this session.', mayAdd: false });
    const all = draft.people.map((one) => ({ ...one, confirmed: true }));
    expect(draftView(t, { ...draft, people: all }).waiting).toEqual(['Not locked in yet: Bob, Invited-3c4d']);
  });

  it('is ready once everyone who plays is, with a slot', () => {
    const people = draft.people.map((one, at) => (at === 2 ? { ...one, plays: false, confirmed: true } : { ...one, ready: true }));
    expect(draftView(t, { ...draft, people })).toMatchObject({ ready: true, waiting: [], fraction: 1 });
    const none = people.map((one) => ({ ...one, plays: false, slots: [] }));
    expect(draftView(t, { ...draft, people: none })).toMatchObject({ ready: false, fraction: 0 });
  });

  it('lets a player add up to the limit, a manager more; nobody who is ready', () => {
    const player = { manager: false, slotsEach: 1 };
    expect(draftView(t, as(1, player)).mayAdd).toBe(false);
    expect(draftView(t, as(1, { ...player, slotsEach: 2 })).mayAdd).toBe(true);
    expect(draftView(t, as(1, { manager: true, slotsEach: 1 })).mayAdd).toBe(true);
    expect(draftView(t, as(0)).mayAdd).toBe(false);
    expect(draftView(t, as(1, { generating: true })).mayAdd).toBe(false);
  });

  it('is a new session’s YAMLs, each played by its owner', () => {
    const view = draftView(t, draft);
    expect(view.files.map(({ fileName }) => fileName)).toEqual(['Ada-HK.yaml', 'Bob-SM64.yaml']);
    expect(view.files[1]!.content).toContain('Super Mario 64');
    expect(view.users.get('Bob-SM64')).toEqual([draft.people[1]!.id]);
  });

  it("puts a form's slots under who added them", () => {
    const view = draftView(t, draft);
    const rows = [{ name: 'Bob-SM64' }, { name: 'Stray' }, { name: 'Ada-HK' }];
    const groups = slotGroups(view, rows);
    expect(groups.map(({ person, rows }) => [person?.name ?? null, rows.map(({ name }) => name)])).toEqual([
      ['Ada', ['Ada-HK']],
      ['Bob', ['Bob-SM64']],
      ['Invited-3c4d', []],
      [null, ['Stray']],
    ]);
    // The form doesn't have it (yet): still theirs
    const early = slotGroups(view, [{ name: 'Ada-HK' }]);
    expect(early.map(({ unchecked }) => unchecked.map(({ name }) => name))).toEqual([[], ['Bob-SM64'], []]);
    // Who only manages has none
    const people = draft.people.map((one, at) => (at === 0 ? { ...one, plays: false, slots: [] } : one));
    expect(slotGroups(draftView(t, { ...draft, people }), rows)[0]!.person?.name).toBe('Bob');
  });

  it('asks for it, and sends its changes', () => {
    expect(draftPath('a-b', 'people', 'x/y')).toBe('/api/drafts/a-b/people/x%2Fy');
    expect(draftSeenPath('a-b', null)).toBe('/api/drafts/a-b');
    expect(draftSeenPath('a-b', 's_1')).toBe('/api/drafts/a-b?seen=s_1');
    expect(JSON.parse(startDraftBody('a-b', 'ready', 2, false))).toEqual({
      id: 'a-b',
      visibility: 'ready',
      slotsEach: 2,
      plays: false,
    });
    expect(JSON.parse(draftSlotBody({ yaml: 'x', fileName: 'a.yaml' }, null))).toMatchObject({ yaml: 'x' });
  });

  it('is a card on the sessions’ page', () => {
    const entry = { id: 'a-b', manager: false, confirmed: true, ready: false, players: 2, playersReady: 1 };
    expect(draftCard(t, entry)).toMatchObject({ state: 'Your turn', fraction: 0.5 });
    expect(draftCard(t, { ...entry, ready: true }).state).toBe('Locked in');
    expect(draftCard(t, { ...entry, confirmed: false }).state).toBe('Take part?');
    expect(draftCard(t, { ...entry, manager: true, playersReady: 2 }).state).toBe('Ready to generate');
    expect(draftCard(t, { ...entry, players: 0, playersReady: 0 }).fraction).toBe(0);
  });
});
