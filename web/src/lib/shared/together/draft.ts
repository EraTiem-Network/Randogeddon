// A session its players put together (a draft): what the server says of it, what its page shows, and the requests
import { colour, hue } from '../colours.ts';
import { initials } from '../game-chips.ts';
import { body, boolean, decode, type Decoded, integer, list, nullable, object, oneOf, or, string } from '../json.ts';
import { question, type Question } from '../manage/common.ts';
import type { UserRef } from '../option.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import { slotForm, type SlotForm } from './slot-form.ts';

/** What the players see of each other's slots: everything, name and game, only who is ready. */
export const VISIBILITIES = ['all', 'games', 'ready'] as const;
export type Visibility = (typeof VISIBILITIES)[number];
/** The most slots a manager may let each player add. */
export const SLOTS_EACH_MAX = 20;

const entry = object({
  id: string,
  manager: or(boolean, false),
  /** They agreed to take part. */
  confirmed: or(boolean, true),
  ready: or(boolean, false),
  players: or(integer, 0),
  playersReady: or(integer, 0),
});
export type DraftEntry = Decoded<typeof entry>;

const slot = object({
  id: string,
  name: string,
  game: string,
  /** Only where the one asking sees all of it. */
  yaml: nullable(string),
  /** `null`: it is a YAML of its own. */
  form: nullable(slotForm),
});
export type DraftSlot = Decoded<typeof slot>;

const person = object({
  id: string,
  name: string,
  role: oneOf(['manager', 'player']),
  plays: boolean,
  ready: boolean,
  /** They have no account yet. */
  invited: or(boolean, false),
  /** They agreed to take part; asked by `addedBy`. */
  confirmed: or(boolean, true),
  addedBy: nullable(string),
  avatar: nullable(string),
  /** `null`: not shown to the one asking. */
  slots: nullable(list(slot)),
});
export type DraftPerson = Decoded<typeof person>;

const draft = object({
  id: string,
  visibility: oneOf(VISIBILITIES),
  slotsEach: integer,
  revision: integer,
  you: string,
  manager: boolean,
  generating: boolean,
  people: list(person),
  /** Who didn't want to take part (managers). */
  declined: or(list(string), []),
  /** The session's settings as its managers left them (`draftSettings`). */
  settings: (value: unknown): unknown => value ?? null,
  state: string,
});
export type Draft = Decoded<typeof draft>;

export const decodeDrafts = (json: string): DraftEntry[] | null => decode(list(entry), json);
export const decodeDraft = (json: string): Draft | null => decode(draft, json);

const DRAFTS = '/api/drafts';
export const draftsPath = DRAFTS;
/** The draft `id`, or something of it (`people`, a person's ID). */
export const draftPath = (id: string, ...parts: string[]): string =>
  [DRAFTS, ...[id, ...parts].map(pathSegment)].join('/');
/** Nothing comes back while it is as in `state`. */
export const draftSeenPath = (id: string, state: string | null): string =>
  state === null ? draftPath(id) : `${draftPath(id)}?seen=${pathSegment(state)}`;

export const startDraftBody = (id: string, visibility: Visibility, slotsEach: number, plays: boolean): string =>
  body({ id, visibility, slotsEach, plays });
export const addDraftPersonBody = (user: UserRef): string => body({ userId: user.id, role: 'player' });
export const inviteDraftPersonBody = (email: string): string => body({ email: email.trim(), role: 'player' });
/** A slot's form, or its YAML; `owner`: whose it is, for another one's. */
export const draftSlotBody = (
  content: { form: SlotForm } | { yaml: string; fileName: string },
  owner: string | null,
): string => body({ ...content, owner });

// ------------------------------------------------------------------------------------------------------- its page

export interface DraftSlotRow {
  slot: DraftSlot;
  name: string;
  game: string;
  initials: string;
  hue: string;
  /** What is set of it, as far as it is seen. */
  detail: string | null;
}

export interface DraftPersonRow {
  id: string;
  name: string;
  initial: string;
  hue: string;
  avatar: string | null;
  you: boolean;
  manager: boolean;
  plays: boolean;
  ready: boolean;
  confirmed: boolean;
  state: string;
  stateColor: string;
  /** `null`: not shown. */
  slots: DraftSlotRow[] | null;
}

export interface DraftView {
  subtitle: string;
  /** What the players see of each other. */
  sees: string;
  people: DraftPersonRow[];
  me: DraftPersonRow | null;
  /** One hasn't agreed to take part yet: who asks. */
  asked: string | null;
  declined: string | null;
  /** One may add another slot of one's own; why not. */
  mayAdd: boolean;
  limit: string;
  /** Everyone who plays is ready, and there are slots. */
  ready: boolean;
  /** How many of those who play are ready, of 1. */
  fraction: number;
  /** Who it waits for: who hasn't agreed yet, who of the others isn't ready. */
  waiting: string[];
  /** Everyone's slots, as managers have them: who plays each. */
  files: { fileName: string; content: string }[];
  users: Map<string, string[]>;
  accounts: UserRef[];
}

export function draftSlotRow({ together: w }: Texts, one: DraftSlot): DraftSlotRow {
  const changed = one.form ? Object.keys(one.form.options).length : null;
  return {
    slot: one,
    name: one.name,
    game: one.game,
    initials: initials(one.game),
    hue: hue(one.game),
    detail: one.yaml === null ? null : changed === null ? w.ownYaml : w.optionsSet(changed),
  };
}

export function draftView(t: Texts, it: Draft): DraftView {
  const w = t.together;
  const people = it.people.map((one): DraftPersonRow => {
    const [state, color] =
      !one.confirmed ? [one.invited ? w.invitedStill : w.unconfirmed, 'muted' as const]
      : !one.plays ? [w.onlyManages, 'muted' as const]
      : one.ready ? [w.ready, 'ok' as const]
      : [w.notReady, 'warn' as const];
    return {
      id: one.id,
      name: one.name,
      initial: one.name.slice(0, 1).toUpperCase(),
      hue: hue(one.name),
      avatar: one.avatar,
      you: one.id === it.you,
      manager: one.role === 'manager',
      plays: one.plays,
      ready: one.ready,
      confirmed: one.confirmed,
      state,
      stateColor: colour(color),
      slots: one.slots && one.slots.map((slot) => draftSlotRow(t, slot)),
    };
  });
  const players = people.filter(({ plays }) => plays);
  const waiting = players.filter(({ ready }) => !ready).map(({ name }) => name);
  const unconfirmed = it.people.filter(({ confirmed }) => !confirmed).map(({ name }) => name);
  const choosing = players.filter(({ ready, confirmed }) => !ready && confirmed).map(({ name }) => name);
  const own = it.people.find(({ id }) => id === it.you);
  const owned = it.people.flatMap(({ id, slots }) => (slots ?? []).map((slot) => ({ id, slot })));
  const me = people.find(({ you }) => you) ?? null;
  return {
    subtitle: w.readyOf(players.length - waiting.length, players.length),
    sees: w.sees(it.visibility),
    people,
    me,
    asked: own && !own.confirmed ? w.askedBy(own.addedBy) : null,
    declined: it.declined.length > 0 ? w.declined(it.declined.join(', ')) : null,
    mayAdd: !it.generating && me !== null && own?.confirmed !== false && !me.ready && (it.manager || (me.slots?.length ?? 0) < it.slotsEach),
    limit: w.slotLimit(it.slotsEach),
    ready: owned.length > 0 && waiting.length === 0 && unconfirmed.length === 0,
    fraction: players.length === 0 ? 0 : (players.length - waiting.length) / players.length,
    waiting: [
      ...(unconfirmed.length > 0 ? [w.unconfirmedFor(unconfirmed.join(', '))] : []),
      ...(choosing.length > 0 ? [w.waitingFor(choosing.join(', '))] : []),
    ],
    files: owned.map(({ slot }) => ({ fileName: `${slot.name}.yaml`, content: slot.yaml ?? '' })),
    users: new Map(owned.map(({ id, slot }) => [slot.name, [id]])),
    accounts: it.people.map(({ id, name, invited }) => ({ id, label: name, invited })),
  };
}

/** The slots of a form under who added them: `rows` the form's, `unchecked` theirs it has none for (yet). */
export interface SlotGroup<R> {
  /** `null`: the form's slots that are nobody's. */
  person: DraftPersonRow | null;
  rows: R[];
  unchecked: DraftSlotRow[];
}

/** Everyone who plays or has slots, in the page's order, each with their slots of `rows`. */
export function slotGroups<R extends { name: string }>({ people }: DraftView, rows: R[]): SlotGroup<R>[] {
  const left = new Map(rows.map((row) => [row.name, row]));
  const groups = people
    .filter(({ plays, slots }) => plays || (slots?.length ?? 0) > 0)
    .map((person): SlotGroup<R> => {
      const own = (person.slots ?? []).map((slot) => ({ slot, row: left.get(slot.name) }));
      for (const { slot } of own) left.delete(slot.name);
      return {
        person,
        rows: own.flatMap(({ row }) => (row ? [row] : [])),
        unchecked: own.flatMap(({ slot, row }) => (row ? [] : [slot])),
      };
    });
  return left.size > 0 ? [...groups, { person: null, rows: [...left.values()], unchecked: [] }] : groups;
}

/** A card of the sessions' page. */
export function draftCard({ together: w }: Texts, { id, manager, confirmed, ready, players, playersReady }: DraftEntry) {
  const everyone = players > 0 && players === playersReady;
  return {
    id,
    line: w.readyOf(playersReady, players),
    fraction: players === 0 ? 0 : playersReady / players,
    state: !confirmed ? w.asked : manager && everyone ? w.canGenerate : ready ? w.ready : manager ? w.inProgress : w.yourTurn,
    color: colour(!confirmed ? 'warn' : everyone || ready ? 'ok' : manager ? 'accent' : 'warn'),
  };
}

export const draftQuestions = {
  delete: ({ together: w }: Texts): Question => question(w.deleteQuestion, w.yesDelete),
  decline: ({ together: w }: Texts): Question => question(w.declineQuestion, w.yesDecline),
  leave: ({ together: w }: Texts): Question => question(w.leaveQuestion, w.yesLeave),
  person: ({ together: w }: Texts, name: string): Question => question(w.personQuestion(name), w.yesRemove),
  slot: ({ together: w }: Texts, name: string): Question => question(w.slotQuestion(name), w.yesRemove),
  only: ({ together: w }: Texts): Question => question(w.onlyManageQuestion, w.yesOnlyManage),
};
