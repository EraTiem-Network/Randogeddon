// The Blocked check: the slots to ask about, a lookup's request and its answer, and the release of the checks kept in
// its picture
import { hue } from '../colours.ts';
import { detail } from '../dashboard/models.ts';
import type { Summary } from '../dashboard/summary.ts';
import { initials } from '../game-chips.ts';
import { body, decode } from '../json.ts';
import { cheatLimits } from '../manage/cheats.ts';
import { managePath } from '../manage/common.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import type { Asked } from './chain.ts';
import { type BlockedLine, linesOf, summaryOf } from './lines.ts';
import { itemNames, itemStep, step, working } from './models.ts';
import { type BlockedPicture, type PictureCheck, pictureOf } from './picture.ts';

const LIMITS = {
  /** What the browser keeps the choices by. */
  checkNamesKey: 'ap-blocked-checks',
  everyWayKey: 'ap-blocked-all',
  whatKey: 'ap-blocked-what',
  viewKey: 'ap-blocked-view',
  fullKey: 'ap-blocked-full',
  /** How often a full lookup and the session's state are asked for; how long the first takes at most (s). */
  fullAskMs: 2_000,
  fullMostSeconds: 300,
  stateAskMs: 15_000,
  /** The text's height at most (px). */
  textMost: 600,
  /** The tracker hears of a release a moment later: how often and how long after each other it is looked for. */
  releaseSeenTries: 15,
  releaseSeenMs: 400,
};

export function blockedLimits(): typeof LIMITS {
  return LIMITS;
}

/** How many checks the question before a release names. */
const NAMED = 8;

export interface BlockedSlot {
  slot: number;
  name: string;
  game: string;
  checked: number;
  initials: string;
  hue: string;
}

/** The slots with checks left. */
export function blockedSlots({ data: { players } }: Summary): BlockedSlot[] {
  return players
    .filter(({ checked, total }) => checked < total)
    .map(({ slot, name, game, checked }) => ({ slot, name, game, checked, initials: initials(game), hue: hue(game) }));
}

export function blockedLogicRunning({ logicRunning }: Summary): boolean {
  return logicRunning;
}

/** `seconds` as "1:20". */
export function blockedMinutes(seconds: number): string {
  const s = Math.max(seconds, 0);
  return `${Math.floor(s / 60)}:${`${s % 60}`.padStart(2, '0')}`;
}

/** How far a lookup is followed: only the nearest way, every way as deep as usual, or resolved fully. */
export type BlockedHow = 'nearest' | 'tree' | 'full';

const asked = (checks: boolean, how: BlockedHow) => `&checks=${checks}${how === 'tree' ? '' : `&${how}=true`}`;

/** What blocks a check, and where an item still lies: `checks` with the checks' names. */
export function blockedPath(id: string, slot: number, location: string, checks: boolean, how: BlockedHow): string {
  return managePath(id, `manage/blocked?slot=${slot}&location=${pathSegment(location)}${asked(checks, how)}`);
}

export function blockedItemPath(id: string, slot: number, item: string, checks: boolean, how: BlockedHow): string {
  return managePath(id, `manage/blocked/item?slot=${slot}&item=${pathSegment(item)}${asked(checks, how)}`);
}

/** The session's full lookup (`DELETE`: stopped). */
export function blockedStopPath(id: string): string {
  return managePath(id, 'manage/blocked');
}

/** The items a slot can be asked about, and its details with its open checks. */
export function blockedItemsPath(id: string, slot: number): string {
  return managePath(id, `manage/blocked/items?slot=${slot}`);
}

export function blockedDetailPath(id: string, slot: number): string {
  return managePath(id, `player/${slot}`);
}

export function decodeBlockedItems(json: string): string[] | null {
  return decode(itemNames, json)?.items ?? null;
}

export function decodeOpenChecks(json: string): string[] | null {
  return decode(detail, json)?.missing ?? null;
}

/** The chain of a check or an item. */
export interface BlockedAnswer {
  isItem: boolean;
  slotName: string;
  game: string;
  /** The check asked about. */
  location: string | null;
  same(other: BlockedAnswer | null | undefined): boolean;
  /** `all` ways or the short one; `fully`: it was resolved so, more of it is shown. */
  picture(t: Texts, all: boolean, fully: boolean): BlockedPicture;
  lines(t: Texts, all: boolean, fully: boolean): BlockedLine[];
  /** The sentence under it. */
  summary(t: Texts): string;
  asked: Asked;
}

function answerOf(asked: Asked): BlockedAnswer {
  const { slotName, game } = asked.step ?? asked.item;
  return {
    isItem: asked.item !== null,
    slotName,
    game,
    location: asked.step?.location ?? null,
    same: (other) => !!other && JSON.stringify(other.asked) === JSON.stringify(asked),
    picture: (t, all, fully) => pictureOf(asked, t, all, fully),
    lines: (t, all, fully) => linesOf(asked, t, all, fully),
    summary: (t) => summaryOf(asked, t),
    asked,
  };
}

/** A lookup's reply: the answer, or how long the tracker is `working` on it (of `most` seconds). */
export interface BlockedReply {
  answer: BlockedAnswer | null;
  working: boolean;
  seconds: number;
  most: number;
}

export function decodeBlockedReply(json: string, item: boolean): BlockedReply | null {
  const about = item ? null : decode(step, json);
  const of = item ? decode(itemStep, json) : null;
  const done = { working: false, seconds: 0, most: 0 };
  if (about) return { answer: answerOf({ step: about, item: null }), ...done };
  if (of) return { answer: answerOf({ step: null, item: of }), ...done };
  const still = decode(working, json);
  return still && { answer: null, working: true, ...still };
}

/** The release of `checks`: a cheat for as many as one takes, and how many it has. */
export function releaseParts(checks: PictureCheck[]): { body: string; size: number }[] {
  const { maxPicks } = cheatLimits();
  return Array.from({ length: Math.ceil(checks.length / maxPicks) }, (_, i) => {
    const part = checks.slice(i * maxPicks, (i + 1) * maxPicks);
    const { slotName, slot } = part[0]!;
    // The slots by their numbers: their names may be aliases, which the game server doesn't know
    const picks = part.map((one) => ({ value: one.check, count: 1, slot: one.slotName, number: one.slot }));
    const cheat = { action: 'location', slot: slotName, pick: 'random', detail: 'slot', number: slot, picks };
    return { body: body(cheat), size: part.length };
  });
}

/** The question before it, asked by the session's `support` or a Session-Manager. */
export function blockedReleaseQuestion({ sessionAdmin: t }: Texts, checks: PictureCheck[], support: boolean): string {
  const named = checks.slice(0, NAMED).map(({ slotName, check }) => `${slotName} · ${check}`);
  const more = checks.length - named.length;
  const words = named.join(', ') + (more > 0 ? ` ${t.blockedReleaseMore(more)}` : '');
  return t.blockedReleaseConfirm(checks.length, words, support);
}

/** How it went: `done` of `total` released, then `refused` (`null`: all went). */
export function blockedReleaseOutcome(
  { sessionAdmin: t }: Texts,
  done: number,
  total: number,
  refused: string | null,
): { ok: boolean; text: string } {
  if (refused === null) return { ok: true, text: t.blockedReleased(done) };
  const went = done > 0 ? `${t.blockedReleased(done)} ` : '';
  return { ok: false, text: went + t.blockedReleaseRefused(total - done, refused) };
}
