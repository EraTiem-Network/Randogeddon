// The cheats and support's help: what the form holds and how each choice changes it, what it shows, what it sends
import { contains, folded } from '../any-case.ts';
import { AVAILABLE_UNKNOWNS, CHEAT_ACTIONS, type CheatAction } from '../codes.ts';
import {
  body,
  boolean,
  decode,
  type Decoded,
  integer,
  list,
  nullable,
  object,
  oneOf,
  or,
  record,
  string,
} from '../json.ts';
import type { Option } from '../option.ts';
import { pathSegment } from '../requests.ts';
import type { CheatTexts } from '../texts/cheats.ts';
import type { Texts } from '../texts/index.ts';
import { managePath } from './common.ts';
import type { GameServerState } from './models.ts';

/** How often the section asks (ms), the most one cheat takes, what the browser keeps a hint's choices by. */
const LIMITS = {
  askMs: 10_000,
  availableMs: 5_000,
  maxPicks: 500,
  maxCopies: 99,
  hintPickKey: 'ap-hint-pick',
  hintDetailKey: 'ap-hint-detail',
};

export function cheatLimits(): typeof LIMITS {
  return LIMITS;
}

/** How many picks the question before a cheat names; how many cheats are listed, and how many items each line names. */
const PICKS_NAMED = 8;
const LOG_SHOWN = 15;
const LOG_NAMED = 3;

const withItem = (action: CheatAction) => action === 'item' || action === 'hint';
const withLocation = (action: CheatAction) => action === 'location' || action === 'hint_location';
/** For a locked slot, by its key. */
const ofLock = (action: CheatAction) => action === 'key_location' || action === 'key_hint' || action === 'unlock';
/** Takes several items or locations at once, ticked in a list. */
const forSeveral = (action: CheatAction) => action === 'item' || action === 'location';

/** Session `id`'s cheats, its Session-Managers' or its support's: `GET` the view, `POST` a cheat. */
export function cheatPath(id: string, support: boolean): string {
  return managePath(id, support ? 'support' : 'manage/cheat');
}

/** `slot`'s items and open locations. */
export function cheatNamesPath(id: string, support: boolean, slot: string): string {
  return `${cheatPath(id, support)}/names?slot=${pathSegment(slot)}`;
}

const lockedSlot = object({ slot: string, keyLocation: nullable(string), keyWorld: nullable(string) });

const cheatView = object({
  /** The slots with something left. */
  slots: or(list(string), []),
  /** Every check is done. */
  done: or(boolean, false),
  /** The session allows hints by cheat. */
  cheatHints: or(boolean, false),
  /** The game server runs. */
  available: or(boolean, false),
  log: or(
    list(
      object({
        ts: integer,
        admin: string,
        action: oneOf(CHEAT_ACTIONS),
        slot: string,
        value: nullable(string),
        count: or(integer, 1),
        values: or(list(string), []),
      }),
    ),
    [],
  ),
  locked: or(list(lockedSlot), []),
});
/** The slots to cheat for, the session's cheats so far. */
export type CheatView = Decoded<typeof cheatView>;

export function decodeCheatView(json: string): CheatView | null {
  return decode(cheatView, json);
}

const cheatNames = object({
  items: or(list(string), []),
  /** Its open ones. */
  locations: or(list(string), []),
  /** Other worlds' locations that hold its items. */
  incoming: or(list(object({ location: string, world: string, item: string })), []),
  /** The spoiler log says where the items are. */
  placementsKnown: or(boolean, false),
  /** What can still be hinted: with its location, and with its slot alone. */
  hintLocations: or(list(string), []),
  hintItems: or(list(string), []),
  slotHintItems: or(list(string), []),
  itemCopies: or(record(integer), {}),
  /** Those its logic reaches now; `null`: it can't say (`availableUnknown`: why). */
  availableLocations: nullable(list(string)),
  availableUnknown: nullable(oneOf(AVAILABLE_UNKNOWNS)),
});
export type CheatNames = Decoded<typeof cheatNames>;

export function decodeCheatNames(json: string): CheatNames | null {
  return decode(cheatNames, json);
}

/** Another state or seed of the game server loads the cheats again. */
export function cheatServerKey(state: GameServerState | null): string {
  return state ? `${state.status}\0${state.seed ?? ''}` : '';
}

export type HintPick = 'RANDOM' | 'NEXT';
export type HintDetail = 'SLOT' | 'LOCATION';

/** What the form holds. */
interface State {
  action: CheatAction;
  slot: string | null;
  /** A hint's item or location. */
  value: string | null;
  /** Check a location: one of another world, holding the slot's item. */
  toSlot: boolean;
  /** The rows ticked, by their keys in the order ticked, with their copies. */
  picks: ReadonlyMap<string, number>;
  /** The list's search. */
  query: string;
  onlyAvailable: boolean;
  /** Asked once more before two or more. */
  confirming: boolean;
  /** Which copy an item hint names, and whether its location too. */
  hintPick: HintPick;
  hintDetail: HintDetail;
}

/** The form: each change makes a new one. */
export interface CheatForm extends State {
  pickCount: number;
  /** A ticked row's copies; 0: not ticked. */
  count(key: string): number;
  withAction(action: string): CheatForm;
  withSlot(slot: string | null): CheatForm;
  withDirection(toSlot: boolean): CheatForm;
  withValue(value: string | null): CheatForm;
  withQuery(query: string): CheatForm;
  withHintPick(name: string): CheatForm;
  withHintDetail(name: string, names: CheatNames | null): CheatForm;
  withOnlyAvailable(on: boolean): CheatForm;
  withTick(key: string, on: boolean): CheatForm;
  /** One copy more or less (`step`). */
  withCount(key: string, step: number): CheatForm;
  /** Every row the search shows ticked, as many as one cheat takes. */
  withAllShown(shown: CheatFormView): CheatForm;
  withNone(): CheatForm;
  asking(on: boolean): CheatForm;
  /** The cheat was sent: picked anew. */
  sent(): CheatForm;
  withView(view: CheatView): CheatForm;
  withNames(names: CheatNames, t: Texts): CheatForm;
  /** A change that changed nothing. */
  same(other: CheatForm | null): boolean;
}

/** A new form with an item hint's copy and detail as the browser keeps them. */
export function cheatForm(hintPick: string | null, hintDetail: string | null): CheatForm {
  return formOf({
    action: 'item',
    slot: null,
    value: null,
    toSlot: false,
    picks: NONE,
    query: '',
    onlyAvailable: false,
    confirming: false,
    hintPick: pickOf(hintPick),
    hintDetail: detailOf(hintDetail),
  });
}

const NONE: ReadonlyMap<string, number> = new Map();
const pickOf = (name: string | null): HintPick => (name === 'NEXT' ? 'NEXT' : 'RANDOM');
const detailOf = (name: string | null): HintDetail => (name === 'LOCATION' ? 'LOCATION' : 'SLOT');

function formOf(state: State): CheatForm {
  const { picks } = state;
  const change = (next: Partial<State>) => formOf({ ...state, ...next });
  return {
    ...state,
    pickCount: picks.size,
    count: (key) => picks.get(key) ?? 0,
    withAction: (action) => formOf(withAction(state, action as CheatAction)),
    withSlot: (slot) => formOf(withSlot(state, slot)),
    withDirection(toSlot) {
      const anew = toSlot === state.toSlot ? {} : { ...picked(state, NONE), query: '', onlyAvailable: false };
      return change({ ...anew, toSlot, value: null });
    },
    withValue: (value) => change({ value }),
    withQuery: (query) => change({ query }),
    withHintPick: (name) => change({ hintPick: pickOf(name) }),
    withHintDetail(name, names) {
      const next = { ...state, hintDetail: detailOf(name) };
      const items = hintItems(next, names);
      return formOf(items && next.value !== null && !items.includes(next.value) ? { ...next, value: null } : next);
    },
    withOnlyAvailable: (onlyAvailable) => change({ onlyAvailable }),
    withTick(key, on) {
      const next = new Map(picks);
      if (on) next.set(key, 1);
      else next.delete(key);
      return change(picked(state, next));
    },
    withCount(key, step) {
      const count = picks.get(key);
      if (count === undefined) return formOf(state);
      const next = Math.min(Math.max(count + step, 1), LIMITS.maxCopies);
      return change(picked(state, new Map(picks).set(key, next)));
    },
    withAllShown({ rows }) {
      const room = Math.max(LIMITS.maxPicks - picks.size, 0);
      const more = rows.filter(({ key }) => !picks.has(key)).slice(0, room);
      return change(picked(state, new Map([...picks, ...more.map(({ key }) => [key, 1] as const)])));
    },
    withNone: () => change(picked(state, NONE)),
    asking: (confirming) => change({ confirming }),
    sent: () => change(picked(state, NONE)),
    withView({ slots, locked }) {
      const pickable = ofLock(state.action) ? locked.map(({ slot }) => slot) : slots;
      return formOf(state.slot !== null && !pickable.includes(state.slot) ? withSlot(state, null) : state);
    },
    withNames: (names, t) => formOf(withNames(state, names, t.cheats)),
    same: (other) => other !== null && sameState(state, other),
  };
}

function sameState(a: State, b: State): boolean {
  return (Object.keys(a) as (keyof State)[]).every((name) =>
    name === 'picks' ? samePicks(a.picks, b.picks) : a[name] === b[name],
  );
}

function samePicks(a: State['picks'], b: State['picks']): boolean {
  return a.size === b.size && [...a].every(([key, count]) => b.get(key) === count);
}

/** With other picks: the question before a cheat for several goes. */
function picked(state: State, picks: State['picks']): State {
  return samePicks(state.picks, picks) ? state : { ...state, picks, confirming: false };
}

/** Another slot starts anew, with the whole list. */
function withSlot(state: State, slot: string | null): State {
  return slot === state.slot ? state : { ...picked(state, NONE), slot, value: null, onlyAvailable: false };
}

/** Another action starts its list anew; the slot goes where only the locked ones can be picked now, or no longer. */
function withAction(state: State, action: CheatAction): State {
  let next = state;
  if (ofLock(action) !== ofLock(state.action)) next = withSlot(next, null);
  if (action !== state.action) next = { ...picked(next, NONE), query: '', onlyAvailable: false };
  return { ...next, action, value: null };
}

/**
 * The names loaded again: what is no longer offered (checked meanwhile) isn't picked any more, a pick only hidden by
 * *available* stays; where the logic can't say any more, the whole list shows again.
 */
function withNames(state: State, names: CheatNames, c: CheatTexts): State {
  const { action, value, picks, toSlot } = state;
  let next = state;
  if (forSeveral(action) && picks.size > 0) {
    const keys = new Set(pickRows(names, action, toSlot, c).map(({ key }) => key));
    next = picked(next, new Map([...picks].filter(([key]) => keys.has(key))));
  }
  if (names.availableLocations === null) next = { ...next, onlyAvailable: false };
  if (value === null) return next;
  const gone =
    (withLocation(action) && !names.locations.includes(value)) ||
    (action === 'hint_location' && !names.hintLocations.includes(value)) ||
    (action === 'hint' && !hintItems(next, names)?.includes(value));
  return gone ? { ...next, value: null } : next;
}

/** An item hint that names only the slot: where the placements are known (else it is Archipelago's own). */
function slotOnly({ action, hintDetail }: State, names: CheatNames | null): boolean {
  return action === 'hint' && hintDetail === 'SLOT' && names?.placementsKnown === true;
}

function hintItems(state: State, names: CheatNames | null): string[] | undefined {
  return slotOnly(state, names) ? names?.slotHintItems : names?.hintItems;
}

/** A row of the list with ticks; `countable`: a ticked one has its copies. */
export interface PickRow {
  /** The item, the location, or another world's location with its world. */
  key: string;
  label: string;
  countable: boolean;
}

/** Another world's location as a row's key. */
export const incomingKey = (world: string, location: string) => `${world}\0${location}`;

function splitIncoming(key: string): [world: string, location: string] {
  const at = key.indexOf('\0');
  return [key.slice(0, at), key.slice(at + 1)];
}

function pickRows(names: CheatNames, action: CheatAction, toSlot: boolean, c: CheatTexts): PickRow[] {
  let rows: PickRow[];
  if (action === 'item') {
    rows = names.items.map((item) => ({ key: item, label: item, countable: names.itemCopies[item] !== 1 }));
  } else if (toSlot) {
    rows = names.incoming.map(({ item, location, world }) => ({
      key: incomingKey(world, location), label: c.incoming(item, location, world), countable: false,
    }));
  } else {
    rows = names.locations.map((location) => ({ key: location, label: location, countable: false }));
  }
  const had = new Set<string>();
  return rows.filter(({ key }) => !had.has(key) && had.add(key));
}

/** The rows with each word of `query`. */
function searched(rows: PickRow[], query: string): PickRow[] {
  const words = query.split(/\s+/).filter((word) => word !== '');
  if (words.length === 0) return rows;
  return rows.filter(({ label }) => {
    const text = folded(label);
    return words.every((word) => contains(text, word));
  });
}

/** A pick as the cheat's log names it: `5 × Small Key`, `Bow`, another world's location as `World · Location`. */
function named(action: CheatAction, incoming: boolean, key: string, count: number): string {
  if (incoming) return splitIncoming(key).join(' · ');
  return action === 'item' && count > 1 ? `${count} × ${key}` : key;
}

/** What the form shows. */
export interface CheatFormView {
  stage: 'loading' | 'done' | 'no_slots' | 'form';
  /** The cheats wait for the game server. */
  notice: string | null;
  actions: Option[];
  actionTip: string;
  slots: string[];
  slotPlaceholder: string;
  /** A cheat for several: the list with ticks. */
  several: boolean;
  /** What stands on the form's line: from the slot or to it, an item hint's detail and copy, an item or location. */
  direction: boolean;
  detail: boolean;
  copy: boolean;
  needsValue: boolean;
  choices: string[];
  valuePlaceholder: string;
  ready: boolean;
  /** The button asks once more first. */
  asks: boolean;
  button: string;
  /** How many it is for, copies counted. */
  total: number;
  question: string | null;
  questionYes: string;
  picked: string;
  /** *available* is offered, can be pressed, narrows the list. */
  switchable: boolean;
  availableKnown: boolean;
  narrowed: boolean;
  availableTip: string;
  rows: PickRow[];
  /** Instead of the rows. */
  note: string | null;
  /** Where the locked slot's key lies. */
  keyLine: string | null;
  keyKnown: boolean;
}

/** The locked slot a cheat with its key is for. */
function lockOf({ action, slot }: State, view: CheatView | null) {
  return (ofLock(action) && view?.locked.find((one) => one.slot === slot)) || null;
}

const totalOf = ({ picks }: State) => [...picks.values()].reduce((total, count) => total + count, 0);
const isIncoming = ({ action, toSlot }: State) => toSlot && action === 'location';

/** `view` and `names` `null`: not had yet; `playthrough`: an item hint can name the next copy; `busy`: one is sent. */
export function cheatFormView(
  t: Texts,
  form: CheatForm,
  view: CheatView | null,
  names: CheatNames | null,
  support: boolean,
  playthrough: boolean,
  busy: boolean,
): CheatFormView {
  const c = t.cheats;
  const { action, slot, value, picks, confirming } = form;
  const lock = lockOf(form, view);
  const keyKnown = lock !== null && lock.keyLocation !== null;
  const several = forSeveral(action);
  const needsValue = !several && (withItem(action) || withLocation(action));
  const total = totalOf(form);
  const slots = (ofLock(action) ? view?.locked.map((one) => one.slot) : view?.slots) ?? [];
  const filled = several ? picks.size > 0 && !confirming : value !== null || !needsValue;
  const choices = needsValue ? (action === 'hint' ? hintItems(form, names) : names?.hintLocations) : undefined;
  const placed = action === 'hint' && names?.placementsKnown === true;
  let stage: CheatFormView['stage'] = 'form';
  if (!view) stage = 'loading';
  else if (view.done) stage = 'done';
  else if (view.slots.length === 0) stage = 'no_slots';
  let button = support ? c.send : c.cheat;
  if (busy) button = c.sending;
  else if (several && total >= 2) button = c.sendSeveral(action, total);
  return {
    stage,
    notice: stage === 'form' && !view?.available ? c.onlyWhileRunning : null,
    actions: view ? actionsOf(view, support).map((code) => ({ value: code, label: c.action(code) })) : [],
    actionTip: c.tip(action),
    slots,
    slotPlaceholder: slots.length === 0 ? c.noLocked : c.slot,
    several,
    direction: action === 'location',
    detail: placed || (action === 'key_hint' && keyKnown),
    copy: placed && playthrough,
    needsValue,
    choices: choices ?? [],
    valuePlaceholder: valuePlaceholder(c, form, choices),
    ready: view?.available === true && slot !== null && !busy && filled && (action !== 'key_hint' || keyKnown),
    total,
    button,
    asks: several && total >= 2,
    question: several && confirming && slot !== null && picks.size > 0 ? question(c, form, slot, support) : null,
    questionYes: c.sendSeveral(action, total),
    picked: c.picked(picks.size),
    ...listOf(t, form, names),
    keyLine: lock && (lock.keyLocation !== null && lock.keyWorld !== null
      ? c.keyAt(lock.keyLocation, lock.keyWorld)
      : c.keyUnknown),
    keyKnown,
  };
}

/** Hints only where the session allows them, no release or collect by support, a key's while a slot is locked. */
function actionsOf({ cheatHints, locked }: CheatView, support: boolean): CheatAction[] {
  return CHEAT_ACTIONS.filter((action) => {
    // Unlock does it
    if (action === 'key_location') return false;
    if (ofLock(action)) return locked.length > 0;
    if (action === 'hint' || action === 'hint_location') return cheatHints;
    return !support || forSeveral(action);
  });
}

function valuePlaceholder(c: CheatTexts, { action, slot }: State, choices: string[] | undefined): string {
  if (slot === null) return c.pickSlotFirst;
  if (!choices) return '…';
  if (choices.length === 0) return withItem(action) ? c.noItems : c.noLocations;
  return withItem(action) ? c.item : c.location;
}

/** Before two or more: the first ones named as the log will. */
function question(c: CheatTexts, form: State, slot: string, support: boolean): string {
  const { action, picks } = form;
  const first = [...picks].slice(0, PICKS_NAMED).map(([key, count]) => named(action, isIncoming(form), key, count));
  const more = picks.size > PICKS_NAMED ? ` ${c.more(picks.size - PICKS_NAMED)}` : '';
  return c.confirmSeveral(action, slot, totalOf(form), first.join(', ') + more, support);
}

/** The list with ticks: its rows or the note instead, and *available*. */
function listOf(t: Texts, form: State, names: CheatNames | null) {
  const c = t.cheats;
  const { action, slot, toSlot, query, onlyAvailable } = form;
  const all = names && pickRows(names, action, toSlot, c);
  const switchable = action === 'location' && !toSlot;
  const reachable = names?.availableLocations ?? null;
  const narrowed = onlyAvailable && switchable && reachable !== null;
  const within = new Set(narrowed ? reachable : []);
  const listed = (all ?? []).filter(({ key }) => !narrowed || within.has(key));
  const rows = searched(listed, query);
  let note: string | null = null;
  if (slot === null) note = c.pickSlotFirst;
  else if (!names || !all) note = '…';
  else if (isIncoming(form) && !names.placementsKnown) note = c.noPlacements;
  else if (all.length === 0) note = isIncoming(form) ? c.noIncoming : action === 'item' ? c.noItems : c.noLocations;
  else if (listed.length === 0) note = c.noneAvailable;
  else if (rows.length === 0) note = t.common.nothingFound;
  const availableKnown = reachable !== null;
  const availableTip = availableKnown || !names ? c.availableTip : c.availableUnknown(names.availableUnknown);
  return { switchable, availableKnown, narrowed, availableTip, rows, note };
}

/** A cheat to send: the request's body, and what is said once it went through. */
export interface CheatSend {
  body: string;
  done: string;
}

/** The cheat `form` sends now; `null`: none. */
export function cheatSend(
  { cheats: c }: Texts,
  form: CheatForm,
  view: CheatView | null,
  names: CheatNames | null,
  playthrough: boolean,
): CheatSend | null {
  const { slot, action, value, hintPick, hintDetail } = form;
  if (slot === null) return null;
  if (forSeveral(action)) return form.picks.size > 0 ? sendPicks(c, form, slot) : null;
  const lock = lockOf(form, view);
  const itemOnly = slotOnly(form, names);
  const keyOnly = action === 'key_hint' && hintDetail === 'SLOT' && lock !== null && lock.keyLocation !== null;
  let what = value;
  if (ofLock(action)) {
    const { keyLocation, keyWorld } = lock ?? { keyLocation: null, keyWorld: null };
    what = keyLocation !== null && keyWorld !== null ? c.locationIn(keyLocation, keyWorld) : keyLocation;
  }
  let done = c.done(action, slot, what);
  if (itemOnly) done = c.doneSlotOnly(slot, value ?? '');
  else if (keyOnly) done = c.doneKeySlotOnly(slot);
  return {
    body: body({
      action,
      slot,
      value,
      pick: playthrough && hintPick === 'NEXT' ? 'next' : 'random',
      detail: itemOnly || keyOnly ? 'slot' : 'location',
      picks: [],
    }),
    done,
  };
}

/** Several in one request, in the order ticked; one is said as a cheat for one is. */
function sendPicks(c: CheatTexts, form: State, slot: string): CheatSend {
  const { action, picks } = form;
  const incoming = isIncoming(form);
  const pickOf = ([key, count]: [string, number]) => {
    if (!incoming) return { value: key, count: action === 'item' ? count : 1 };
    const [from, value] = splitIncoming(key);
    return { value, from, count: 1 };
  };
  const all = [...picks];
  let done = c.doneSeveral(action, slot, totalOf(form), incoming);
  if (all.length === 1) {
    const [key, count] = all[0]!;
    done = incoming ? c.done(action, ...splitIncoming(key)) : c.done(action, slot, named(action, false, key, count));
  }
  return { body: body({ action, slot, pick: 'random', detail: 'slot', picks: all.map(pickOf) }), done };
}

/** A cheat of the session; one for several with `more` than its line names opens to all of them (`values`). */
export interface CheatLogLine {
  text: string;
  several: boolean;
  more: boolean;
  values: string[];
  key: string;
}

/** The session's latest cheats. */
export function cheatLog(t: Texts, { log }: CheatView): CheatLogLine[] {
  const c = t.cheats;
  return log.slice(0, LOG_SHOWN).map(({ ts, admin, action, slot, value, count, values }) => {
    const several = count > 1;
    const time = t.clock(ts);
    return {
      text: several
        ? c.logLineSeveral(time, admin, action, slot, value, count)
        : c.logLine(time, admin, action, slot, value),
      several,
      more: several && values.length > LOG_NAMED,
      values: several ? values : [],
      key: `${ts}\0${admin}`,
    };
  });
}
