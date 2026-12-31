// The people and their slots: the cards on the dashboard and a person's panel
import { folded } from '../any-case.ts';
import type { PlayerStatus } from '../codes.ts';
import { colour, type ColourName, hue } from '../colours.ts';
import { initials } from '../game-chips.ts';
import type { Option } from '../option.ts';
import type { Texts } from '../texts/index.ts';
import { hintsEnabled, type OpenHint, openHints } from './hints.ts';
import type { LockData, PersonData, SlotData, SummaryData } from './models.ts';
import { type Fact, fact, type Pill, pill, sum } from './parts.ts';
import { type Bars, bars, progressOf, progressOfAll, progressPills } from './progress.ts';
import type { Summary } from './summary.ts';

/** Whether a slot is done: complete, at its goal, or released. */
export function isDone({ status }: SlotData): boolean {
  return status === 'complete' || status === 'goal' || status === 'released';
}

/** Whether every slot is done, whatever checks are left: the session has a finishing animation then. */
export const everySlotDone = ({ players }: SummaryData) => players.length > 0 && players.every(isDone);

/** Connected time of a slot so far, with the running session. */
export function playTime({ playTimeMs, onlineSince }: SlotData, now: number): number {
  return playTimeMs + (onlineSince === null ? 0 : Math.max(0, now - onlineSince));
}

/**
 * A slot name without its person's name in front, where the person is clear anyway: "Alice-HK" of Alice is "HK". Only
 * with a separator after the name; otherwise, and if nothing would be left, the full name.
 */
export function shortSlotName(slot: string, person: string | null): string {
  if (!person || !folded(slot).startsWith(folded(person))) return slot;
  const rest = slot.slice(person.length);
  return /^[-_ .]/.test(rest) ? rest.replace(/^[-_ .]+/, '') || slot : slot;
}

const STATUS_COLOURS: Record<PlayerStatus, ColourName> = {
  goal: 'ok', complete: 'ok', released: 'progression', online: 'useful', locked: 'locked', idle: 'muted',
  not_started: 'muted',
};

/** Its goal is in reach with what it has: not said where it is done or locked, or its logic may be wrong. */
function showsFinishable(slot: SlotData): boolean {
  return slot.finishable === true && !isDone(slot) && slot.status !== 'locked' && slot.logicMismatch === null;
}

/** Before a slot's state while its goal is in reach: the goal's flag, hollow; greyed, the last known. */
export function finishablePill(slot: SlotData, t: Texts, logicRunning: boolean): Pill | null {
  if (!showsFinishable(slot)) return null;
  const d = t.dashboard;
  return logicRunning
    ? pill('', 'ok', 'FLAG_OPEN', d.finishableTip)
    : pill('', 'muted', 'FLAG_OPEN', d.finishableLastKnown);
}

/** What a slot's row has on the dashboard and in its person's panel. */
interface SlotRow {
  slot: number;
  game: string;
  initials: string;
  /** Its chip's colour: the game's hue, the locked colour while locked. */
  hue: string;
  locked: boolean;
  finishable: Pill | null;
  bars: Bars;
}

function slotRow(slot: SlotData, t: Texts, logicRunning: boolean): SlotRow {
  const locked = slot.status === 'locked';
  return {
    slot: slot.slot,
    game: slot.game,
    initials: initials(slot.game),
    hue: locked ? colour('locked') : hue(slot.game),
    locked,
    finishable: finishablePill(slot, t, logicRunning),
    bars: bars(progressOf(slot), t),
  };
}

export const statusPill = ({ status }: SlotData, t: Texts, icon: string | null = null) =>
  pill(t.dashboard.status(status), STATUS_COLOURS[status], icon);

/** A locked slot's badge: a key once its key was found (else a lock), and what it means. */
export interface Lock {
  unlocked: boolean;
  text: string;
}

/** Who found a slot's key and when, or where it was hinted, or which key it waits for. */
function lockText(t: Texts, lock: LockData, now: number): string {
  const d = t.dashboard;
  if (lock.unlocked) {
    const said = [d.unlockedBy(lock.foundBy ?? '')];
    if (lock.foundAt !== null) said.push(t.ago(lock.foundAt, now));
    if (lock.byServer) said.push(d.byServer);
    return said.join(' · ');
  }
  if (lock.hintedAt === null) return d.waitingForKey(lock.key);
  if (lock.hintLocation !== null) return d.keyHinted(d.hintPlace(lock.hintLocation, lock.hintSlot ?? ''));
  // Hinted by its slot alone: the world, never a location
  return d.keyHinted(lock.hintSlot === null ? lock.hintedAt : d.hintWorld(lock.hintSlot));
}

/** The hints a slot can buy with its points ("3 hints · 12 pts"); `null`: none. */
function hintBubble(t: Texts, { hintPoints, hintCost, status }: SlotData, byPoints: boolean): string | null {
  if (hintPoints === null || !byPoints || status === 'locked') return null;
  const d = t.dashboard;
  if (hintCost === null) return d.points(hintPoints);
  return hintCost === 0 ? d.hintsFree : d.hintsForPoints(Math.trunc(hintPoints / hintCost), hintPoints);
}

/** The time beside a slot's state: since it was done; `null`: it isn't. */
function stateTime(t: Texts, { status, completedAt, goalAt, releasedAt }: SlotData, now: number): string | null {
  const at = { complete: completedAt, goal: goalAt, released: releasedAt }[status as string] ?? null;
  return at === null ? null : t.ago(at, now);
}

/** A slot's last check (its own: not once a release may have made it) and, offline, its last connection. */
function lastSeen(t: Texts, { status, lastCheckAt, lastOnlineAt }: SlotData, now: number): string | null {
  const own = status !== 'complete' && status !== 'released' && status !== 'locked';
  const said: string[] = [];
  if (own && lastCheckAt !== null) said.push(t.dashboard.lastCheck(t.ago(lastCheckAt, now)));
  if (lastOnlineAt !== null) said.push(t.dashboard.lastOnline(t.ago(lastOnlineAt, now)));
  return said.join(' · ') || null;
}

/** When a person was last connected with any of their slots; `null`: they are, or never were. */
function personLastOnline(t: Texts, { online }: PersonData, slots: SlotData[], now: number): string | null {
  const last = Math.max(...slots.map(({ lastOnlineAt }) => lastOnlineAt ?? 0));
  return online || last <= 0 ? null : t.dashboard.lastOnline(t.ago(last, now));
}

/** The time played, from the first moment on. */
function playedPill(played: number, t: Texts): Pill[] {
  return played > 0 ? [pill(t.duration(played), 'useful', 'CLOCK', t.dashboard.tipPlayed)] : [];
}

/** A slot's row in a person's card. */
export interface WorldRow extends SlotRow {
  lock: Lock | null;
  /** The hints it can buy with its points; `null`: none. */
  hintBubble: string | null;
  /** Its state; `null` while locked (the badge says it). */
  status: Pill | null;
  slotName: string;
  stateTime: string | null;
  /** Its last check and connection, how long ago. */
  lastSeen: string | null;
  /** More than one game client on it (played together, or a second device). */
  connections: string | null;
  pills: Pill[];
}

/** A person's card on the dashboard: their name, state and numbers, then their slots. */
export interface PersonCard {
  name: string;
  /** Marked where their account is deleted. */
  shownName: string;
  /** Their account's ID as the name's tip; `null`: a session from before accounts. */
  accountTip: string | null;
  deleted: boolean;
  online: boolean;
  /** When they were last connected; `null`: they are, or never were. */
  lastOnline: string | null;
  hue: string;
  initial: string;
  /** Their avatar's hash; `null`: none. */
  avatar: string | null;
  percent: string;
  pills: Pill[];
  bars: Bars;
  worlds: WorldRow[];
}

/** How the players can be sorted. */
export type PeopleSort = 'PLAYER' | 'SLOT' | 'PROGRESS' | 'SLOT_PROGRESS' | 'ACTIVITY';
const SORTS: PeopleSort[] = ['PLAYER', 'SLOT', 'PROGRESS', 'SLOT_PROGRESS', 'ACTIVITY'];

/** The sort of `code` (what this browser keeps in `ap-people-sort`); unknown: by player. */
export function peopleSort(code: string | null): PeopleSort {
  return SORTS.find((sort) => sort === code) ?? 'PLAYER';
}

/** The sorts as the players' section offers them. */
export function peopleSorts(t: Texts): Option[] {
  const d = t.dashboard;
  const labels: Record<PeopleSort, string> = {
    PLAYER: d.sortPlayer, SLOT: d.sortSlot, PROGRESS: d.sortProgress, SLOT_PROGRESS: d.sortSlotProgress,
    ACTIVITY: d.sortActivity,
  };
  return SORTS.map((value) => ({ value, label: labels[value] }));
}

/** The first difference of two lists, compared by `order`; the longer one after, where one starts with the other. */
function compared<V>(a: V[], b: V[], order: (a: V, b: V) => number): number {
  const at = a.findIndex((value, i) => i < b.length && order(value, b[i]!) !== 0);
  return at < 0 ? a.length - b.length : order(a[at]!, b[at]!);
}

const byText = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);
const mostFirst = (a: number, b: number) => b - a;
const shownName = (slot: SlotData) => shortSlotName(slot.name, slot.person).toLowerCase();

/** A person's slots by name, or by `sort`: the most progress, or what happened last. */
function sortedSlots(slots: SlotData[], sort: PeopleSort): SlotData[] {
  const byName = slots.toSorted((a, b) => byText(a.name.toLowerCase(), b.name.toLowerCase()));
  if (sort === 'PROGRESS' || sort === 'SLOT_PROGRESS') return byName.sort((a, b) => mostFirst(a.percent, b.percent));
  if (sort === 'ACTIVITY') return byName.sort((a, b) => mostFirst(a.lastActivity ?? 0, b.lastActivity ?? 0));
  return byName;
}

/**
 * The people with their slots, by name first (equal ones always come alike), then by `sort`: their own progress or
 * last activity, or their slots' names or progress (the first slot, then the next where those are alike).
 */
function sortedPeople(data: SummaryData, sort: PeopleSort): { person: PersonData; slots: SlotData[] }[] {
  const all = data.people
    .map((person) => ({ person, slots: sortedSlots(slotsOf(data, person), sort) }))
    .sort((a, b) => byText(a.person.name.toLowerCase(), b.person.name.toLowerCase()));
  switch (sort) {
    case 'PLAYER':
      return all;
    case 'SLOT': {
      const names = ({ slots }: { slots: SlotData[] }) => slots.map(shownName).sort(byText);
      return all.sort((a, b) => compared(names(a), names(b), byText));
    }
    case 'PROGRESS':
      return all.sort((a, b) => mostFirst(a.person.percent, b.person.percent));
    case 'SLOT_PROGRESS': {
      const percents = ({ slots }: { slots: SlotData[] }) => slots.map(({ percent }) => percent);
      return all.sort((a, b) => compared(percents(a), percents(b), mostFirst));
    }
    case 'ACTIVITY':
      return all.sort((a, b) => mostFirst(a.person.lastActivity ?? 0, b.person.lastActivity ?? 0));
  }
}

/** A person's slots, in the order they are listed there. */
function slotsOf({ players }: SummaryData, { slots }: PersonData): SlotData[] {
  return slots.flatMap((number) => players.find(({ slot }) => slot === number) ?? []);
}

/**
 * The people in `sort`'s order, each with their slots in the same; the person of the account `first` before all.
 * `logicRunning`: the available counts are current (else greyed, the last known).
 */
export function peopleCards(
  { data }: Summary,
  t: Texts,
  now: number,
  sort: PeopleSort,
  logicRunning: boolean,
  first: string | null = null,
): PersonCard[] {
  const d = t.dashboard;
  const { pointHints } = data.hintSettings;
  const row = (slot: SlotData): WorldRow => ({
    ...slotRow(slot, t, logicRunning),
    lock: slot.lock && { unlocked: slot.lock.unlocked, text: lockText(t, slot.lock, now) },
    hintBubble: hintBubble(t, slot, pointHints),
    status: slot.status === 'locked' ? null : statusPill(slot, t, slot.status === 'goal' ? 'FLAG' : null),
    slotName: d.slot(shortSlotName(slot.name, slot.person)),
    stateTime: stateTime(t, slot, now),
    lastSeen: lastSeen(t, slot, now),
    connections: slot.connections > 1 ? d.connections(slot.connections) : null,
    pills: [...progressPills(progressOf(slot), t, logicRunning), ...playedPill(playTime(slot, now), t)],
  });
  const people = sortedPeople(data, sort);
  const own = people.filter(({ person }) => first !== null && person.userId === first);
  return [...own, ...people.filter((one) => !own.includes(one))].map(({ person, slots }) => {
    const { name, userId, deleted, online, percent, avatar } = person;
    return {
      name,
      shownName: deleted ? d.deleted(name) : name,
      accountTip: userId === null ? null : d.account(userId, deleted),
      deleted,
      online,
      lastOnline: personLastOnline(t, person, slots, now),
      hue: hue(name),
      initial: name.slice(0, 1).toUpperCase(),
      avatar,
      percent: `${t.decimal(percent)}%`,
      pills: personPills(person, slots, t, now, logicRunning),
      bars: bars(progressOfAll(slots), t),
      worlds: slots.map(row),
    };
  });
}

/** Their slots and how many are done, those whose goal is in reach, those locked, the time played, the numbers. */
function personPills(person: PersonData, slots: SlotData[], t: Texts, now: number, logicRunning: boolean): Pill[] {
  const d = t.dashboard;
  const finishable = slots.filter(showsFinishable).length;
  const locked = slots.filter(({ status }) => status === 'locked').length;
  const pills = [pill(`${person.goals} / ${slots.length}`, person.goals > 0 ? 'ok' : 'muted', 'FLAG', d.tipDone)];
  if (finishable > 0) {
    const tip = logicRunning ? d.tipFinishable : d.finishableLastKnown;
    pills.push(pill(`${finishable}`, logicRunning ? 'ok' : 'muted', 'FLAG_OPEN', tip));
  }
  if (locked > 0) pills.push(pill(`${locked}`, 'locked', 'LOCK', d.tipLocked));
  pills.push(...playedPill(sum(slots, (slot) => playTime(slot, now)), t));
  return [...pills, ...progressPills(progressOfAll(slots), t, logicRunning)];
}

/** A slot in a person's panel. */
export interface PersonWorld extends SlotRow {
  status: Pill;
  /** `12 / 340 · 2h 5m played · done 20:15`. */
  line: string;
}

/** A person's panel: their numbers, their slots, their open hints. */
export interface PersonPanel {
  name: string;
  hue: string;
  initial: string;
  /** Their avatar's hash; `null`: none. */
  avatar: string | null;
  online: boolean;
  line: string;
  percent: string;
  bars: Bars;
  pills: Pill[];
  facts: Fact[];
  worlds: PersonWorld[];
  /** Their slots' numbers (the activity's range) and names (the connections' lines). */
  slots: number[];
  slotNames: string[];
  /** The open hints are listed: a hint system is in play, or there are some. */
  showOpenHints: boolean;
  openHintsTitle: string;
  openHints: OpenHint[];
}

/** `name`'s panel; `null`: no such person (any more). */
export function personPanel(
  { data }: Summary,
  name: string,
  t: Texts,
  now: number,
  logicRunning: boolean,
): PersonPanel | null {
  const person = data.people.find((one) => one.name === name);
  if (!person) return null;
  const d = t.dialogs;
  const { online, checked, total, goals } = person;
  const slots = slotsOf(data, person);
  const slotNames = slots.map((slot) => slot.name);
  const together = progressOfAll(slots);
  const hints = openHints(data, slotNames, t);
  const facts = [
    fact(d.played, t.duration(sum(slots, (slot) => playTime(slot, now)))),
    fact(d.goals, `${goals} / ${slots.length}`, goals > 0 ? 'ok' : 'text'),
    fact(d.locked, `${slots.filter(({ status }) => status === 'locked').length}`),
  ];
  if (data.hintSettings.pointHints) facts.push(fact(d.hintPoints, `${sum(slots, (slot) => slot.hintPoints ?? 0)}`));
  return {
    name,
    hue: hue(name),
    initial: name.slice(0, 1).toUpperCase(),
    avatar: person.avatar,
    online,
    line: d.personLine(slots.length, checked, total, online ? d.online : personLastOnline(t, person, slots, now)),
    percent: `${t.decimal(person.percent)}%`,
    bars: bars(together, t),
    pills: progressPills(together, t, logicRunning),
    facts,
    worlds: slots.map((slot) => ({
      ...slotRow(slot, t, logicRunning),
      status: statusPill(slot, t),
      line: d.slotLine(
        slot.checked, slot.total, t.duration(playTime(slot, now)), slot.goalAt === null ? null : t.clock(slot.goalAt),
      ),
    })),
    slots: slots.map(({ slot }) => slot),
    slotNames,
    showOpenHints: hintsEnabled(data) || hints.length > 0,
    openHintsTitle: d.openHints(name, hints.length),
    openHints: hints,
  };
}
