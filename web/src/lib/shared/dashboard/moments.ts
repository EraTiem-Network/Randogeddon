// The moments of a session's slots: unlocked, at the goal, complete, released. Which of them a browser hasn't shown
// yet, and the banner that tells them
import { colour, type ColourName } from '../colours.ts';
import type { Texts } from '../texts/index.ts';
import type { SlotData } from './models.ts';
import { line } from './parts.ts';
import type { Summary } from './summary.ts';

export type MomentKind = 'unlocked' | 'goal' | 'complete' | 'released';

export interface Moment {
  slot: number;
  kind: MomentKind;
}

/** At most this many are told one by one; more in one banner. */
export const MOMENTS_APART = 3;

/** The moments a slot has had, the last one last. The goal and complete are one: what follows is its open checks. */
function momentsOf({ status, lock }: SlotData): MomentKind[] {
  const had: MomentKind[] = lock?.unlocked ? ['unlocked'] : [];
  if (status === 'goal' || status === 'complete' || status === 'released') had.push(status);
  return had;
}

const markOf = (slot: number, kind: MomentKind) => `${slot}${kind === 'complete' ? 'g' : kind[0]}`;

/** What a browser keeps of a session's moments: each slot's number with its moment's first letter. */
export const momentMarks = ({ data }: Summary): string[] =>
  data.players.flatMap((slot) => momentsOf(slot).map((kind) => markOf(slot.slot, kind)));

/** The moments that aren't among `seen` (`momentMarks`), one a slot: its last. */
export const newMoments = ({ data }: Summary, seen: ReadonlySet<string>): Moment[] =>
  data.players.flatMap((slot) => {
    const kind = momentsOf(slot).findLast((one) => !seen.has(markOf(slot.slot, one)));
    return kind ? [{ slot: slot.slot, kind }] : [];
  });

/** A short text of a session that doesn't say which one it is. `where`: its ID, or its share link's path. */
export function sessionHash(where: string, at: number | null): string {
  let hash = 7;
  for (const char of `${where} ${at}`) hash = (Math.imul(hash, 31) + char.codePointAt(0)!) | 0;
  return (hash >>> 0).toString(36);
}

/** Under what a browser keeps a session's moments. */
export const momentsKey = (where: string, { data }: Summary) => sessionHash(where, data.createdAt);

/** The banner of one moment, or of several together. */
export interface MomentBanner {
  title: string;
  line: string;
  icon: string;
  color: string;
}

const LOOKS: Record<MomentKind, [icon: string, color: ColourName]> = {
  unlocked: ['KEY', 'key'], goal: ['FLAG', 'ok'], complete: ['CHECK', 'ok'], released: ['RELEASE', 'progression'],
};

/** `late`: they happened while the page wasn't looked at. `null`: none of their slots is there (any more). */
export function momentBanner(moments: Moment[], { data }: Summary, t: Texts, late: boolean): MomentBanner | null {
  const m = t.moments;
  const [first] = moments;
  if (!first) return null;
  if (moments.length > 1) {
    const count = (...kinds: MomentKind[]) => moments.filter(({ kind }) => kinds.includes(kind)).length;
    const [unlocked, done, released] = [count('unlocked'), count('goal', 'complete'), count('released')];
    return {
      title: late ? m.sinceLastVisit : m.justNow,
      line: line(unlocked > 0 && m.unlocked(unlocked), done > 0 && m.done(done), released > 0 && m.released(released)),
      icon: 'STAR',
      color: colour('accent'),
    };
  }
  const slot = data.players.find((one) => one.slot === first.slot);
  if (!slot) return null;
  const [icon, color] = LOOKS[first.kind];
  const finder = first.kind === 'unlocked' ? (slot.lock?.foundBy ?? null) : null;
  return {
    title: m.title(first.kind, slot.name),
    line: line(slot.game, finder && m.keyFrom(finder)),
    icon,
    color: colour(color),
  };
}
