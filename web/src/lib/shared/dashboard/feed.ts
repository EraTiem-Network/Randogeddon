// The live feed: its events by ranges and those that come in live, its filters, and how each event is written
import { contains } from '../any-case.ts';
import { colour, type ColourName } from '../colours.ts';
import { isProgression, itemColour } from '../items.ts';
import { decode, integer, list, object } from '../json.ts';
import type { Option } from '../option.ts';
import type { FeedTexts } from '../texts/dashboard.ts';
import type { Texts } from '../texts/index.ts';
import { event, type EventData } from './models.ts';
import { fillTemplate, type Part, part, type Style, templateParts } from './parts.ts';
import type { Summary } from './summary.ts';

export interface FeedEvent {
  id: number;
  ts: number;
  /** The slot the line is about (its game's icon beside it); `null`: none. */
  slot: number | null;
  data: EventData;
}

function feedEvent(data: EventData): FeedEvent {
  // Its own (a goal, a chat), else the one in whose world the item was found, else the hint's finder; 0: the server
  const slot = data.slot ?? data.sender ?? data.finder ?? 0;
  return { id: data.id, ts: data.ts, slot: slot > 0 ? slot : null, data };
}

/** A range of a long list: `rows` from `from` of `total`. */
export interface RangeOf<T> {
  total: number;
  from: number;
  rows: T[];
}

export function decodeEventRange(json: string): RangeOf<FeedEvent> | null {
  const range = decode(object({ total: integer, from: integer, events: list(event) }), json);
  return range && { total: range.total, from: range.from, rows: range.events.map(feedEvent) };
}

type EventType = EventData['type'];
interface FeedKind {
  /** The events route's `kind`. */
  value: string;
  label: (f: FeedTexts) => string;
  takes: (data: EventData) => boolean;
}
const ofType =
  (...types: EventType[]) =>
  (data: EventData) =>
    types.includes(data.type);
const isItem = ofType('item', 'handout');

const KINDS: FeedKind[] = [
  { value: 'all', label: (f) => f.allEvents, takes: () => true },
  { value: 'progression', label: (f) => f.progression, takes: (data) => isItem(data) && isProgression(data.flags) },
  { value: 'items', label: (f) => f.items, takes: isItem },
  { value: 'keys', label: (f) => f.keysAndGoals, takes: ofType('unlock', 'goal', 'release', 'collect') },
  { value: 'hints', label: (f) => f.hints, takes: ofType('hint') },
  { value: 'links', label: (f) => f.links, takes: ofType('link') },
  {
    value: 'other',
    label: (f) => f.connectionsAndChat,
    takes: ofType('chat', 'join', 'part', 'countdown', 'cheat'),
  },
];

/** The feed's filters of kinds. */
export function feedKinds(t: Texts): Option[] {
  return KINDS.map(({ value, label }) => ({ value, label: label(t.feed) }));
}

/** `q` is in one of the event's names or texts. */
function says(e: EventData, q: string): boolean {
  return [
    e.playerName, e.senderName, e.receiverName, e.finderName, e.itemName, e.locationName, e.message, e.cheatBy,
    e.cheatSlot, e.cheatValue, e.link, e.linkSource,
  ].some((text) => text !== null && contains(text, q));
}

/**
 * The events newer than the event `after` that the feed's filters show (`slots`: `null` anyone's), newest first: what
 * comes in live on top of the list loaded by ranges.
 */
export function liveEvents(
  { data }: Summary,
  after: number,
  slots: number[] | null,
  kind: string,
  q: string,
): FeedEvent[] {
  const { takes } = KINDS.find(({ value }) => value === kind) ?? KINDS[0]!;
  const search = q.trim();
  const concerns = (e: EventData) =>
    slots === null || [e.slot, e.sender, e.receiver, e.finder].some((slot) => slot !== null && slots.includes(slot));
  return data.events
    .filter((e) => e.id > after && concerns(e) && takes(e) && (search === '' || says(e, search)))
    .reverse()
    .map(feedEvent);
}

/**
 * The date above `event` where it begins another day than the event above it (`newer`; the first one: than `now`), in
 * the browser's time zone; `null`: the same day.
 */
export function feedDay(event: FeedEvent, newer: FeedEvent | null, now: number, t: Texts): string | null {
  const date = (at: number) => new Date(at).toDateString();
  return date(event.ts) === date(newer?.ts ?? now) ? null : t.day(event.ts);
}

/** A line of the feed. */
export interface FeedLine {
  color: string;
  /** Its mark's icon; `null`: a dot. */
  icon: string | null;
  /** On its colour's tint (a key found, a goal). */
  highlight: boolean;
  parts: Part[];
  /** Below it: a death's cause in its game's words, or where an item (or a key) was found. */
  cause: string | null;
  location: string | null;
}

const COLOURS: Partial<Record<EventType, ColourName>> = {
  unlock: 'key', goal: 'ok', hint: 'progression', release: 'progression', collect: 'progression', cheat: 'trap',
  link: 'trap',
};
const ICONS: Partial<Record<EventType, string>> = { unlock: 'KEY', goal: 'FLAG' };

const BOLD: Style = { weight: 600 };
const SYSTEM: Style = { color: 'muted', italic: true };
const TRAPPED: Style = { weight: 600, color: 'trap' };

export function feedLine({ data: e }: FeedEvent, t: Texts): FeedLine {
  const type = e.type === 'release' && e.afterGoal ? 'goal' : e.type;
  const parts = lineParts(e, t);
  // An item a client took with !getitem: Archipelago marks it as a cheat
  if (e.cheat && e.type !== 'cheat') parts.push(part(t.feed.cheatMark, TRAPPED));
  return {
    color: colour(isItem(e) ? itemColour(e.flags) : (COLOURS[type] ?? 'muted')),
    icon: ICONS[type] ?? null,
    highlight: type === 'unlock' || type === 'goal',
    parts,
    cause: (e.type === 'link' && e.link === 'DeathLink' && e.message) || null,
    location: ((e.type === 'item' || e.type === 'unlock') && e.locationName) || null,
  };
}

function lineParts(e: EventData, t: Texts): Part[] {
  const f = t.feed;
  const bold = (name: string | null) => part(name ?? '', BOLD);
  const item = part(e.itemName ?? '', { weight: 600, color: itemColour(e.flags) });
  /** The locked slot of a key. */
  const slot = part(e.playerName ?? f.aSlot, { weight: 700, color: 'key' });
  const sender = bold(e.senderName);
  const receiver = bold(e.receiverName);
  const player = (template: string) => templateParts(template, { player: bold(e.playerName) }, SYSTEM);

  switch (e.type) {
    case 'item':
      return templateParts(e.sender === e.receiver ? f.foundOwn : f.sent, { sender, item, receiver });
    case 'handout':
      return templateParts(f.handedOut, { item, receiver, slot });
    case 'unlock':
      return templateParts(f.unlocked, { sender, slot });
    case 'cheat':
      return [part(f.cheat, TRAPPED), part(cheated(e, t))];
    case 'hint': {
      // A hint that names only the slot has no location (an ordinary one always has a name)
      const line = templateParts(e.locationName ? f.hintLine : f.hintSomewhereLine, {
        receiver, item, location: part(e.locationName ?? ''), finder: bold(e.finderName),
      });
      return [part(f.hint, SYSTEM), ...line, ...(e.found ? [part(f.found, { weight: 600, color: 'ok' })] : [])];
    }
    case 'goal':
      return [part(fillTemplate(f.goal, { player: e.playerName ?? '' }), { weight: 700, color: 'ok' })];
    case 'release':
      if (!e.afterGoal) return player(f.released);
      return [part(fillTemplate(f.goalReleased, { player: e.playerName ?? '' }), { weight: 700, color: 'ok' })];
    case 'collect':
      return player(f.collected);
    case 'join':
      return player(f.joined);
    case 'part':
      return player(f.left);
    case 'chat':
      return [bold(e.playerName), part(`: ${e.message ?? ''}`)];
    case 'countdown':
      return [part(e.message ?? '', { weight: 700, color: 'ok' })];
    case 'link':
      return [part(`${e.link ?? ''}: `, TRAPPED), ...linked(e, f)];
  }
}

function cheated(e: EventData, t: Texts): string {
  const { cheatAction: action, cheatRole: role, cheatValue: value, cheatCount: count } = e;
  // Events from before 0.9.3 have only the English sentence
  if (action === null) return e.message ?? '';
  const by = e.cheatBy ?? '';
  const slot = e.cheatSlot ?? '';
  return count === null
    ? t.cheats.feedLine(by, role, action, slot, value)
    : t.cheats.feedLineSeveral(by, role, action, slot, value, count);
}

function linked(e: EventData, f: FeedTexts): Part[] {
  // Who it came from: their slot if their client names it, else what the client says
  const player = part(e.playerName ?? e.linkSource ?? f.someone, BOLD);
  if (e.link !== 'TrapLink') return templateParts(f.died, { player });
  if (!e.message) return templateParts(f.trappedSome, { player });
  return templateParts(f.trapped, { player, item: part(e.message, TRAPPED) });
}
