// The moments' effects on the slots' rows (`Moments.svelte` starts them, `MomentEffect.svelte` draws them), and which
// moments this browser has shown, by session (lib/shared's `momentsKey`, which doesn't say which session it is). Kept
// over a logout, or every login would show them again.
import type { Attachment } from 'svelte/attachments';
import type { MomentKindJs } from '#lib/shared.ts';
import { motion, still } from '#lib/ui/motion.ts';

const KEY = 'ap-moments-seen';
const MOST = 40;

function all(): [string, string[]][] {
  try {
    const kept: unknown = JSON.parse(localStorage.getItem(KEY) ?? '[]');
    const entry = (one: unknown): one is [string, string[]] =>
      Array.isArray(one) && typeof one[0] === 'string' && Array.isArray(one[1]);
    return Array.isArray(kept) ? kept.filter(entry) : [];
  } catch {
    return [];
  }
}

/** The marks kept of the session [key]; `null`: this browser never saw it. */
export const momentsSeen = (key: string) => all().find(([one]) => one === key)?.[1] ?? null;

export function keepMomentsSeen(key: string, marks: string[]) {
  try {
    localStorage.setItem(KEY, JSON.stringify([...all().filter(([one]) => one !== key), [key, marks]].slice(-MOST)));
  } catch {
    // Storage refused: kept for this page only
  }
}

/** The effects playing, by their slots; `run`: another one of the same kind starts anew. */
export const effects: Record<number, { kind: MomentKindJs; run: number }> = $state({});
let runs = 0;

/** Plays [kind]'s effect on [slot]'s row (nothing with reduced motion). */
export function celebrate(slot: number, kind: MomentKindJs) {
  if (still()) return;
  const run = ++runs;
  effects[slot] = { kind, run };
  setTimeout(() => {
    if (effects[slot]?.run === run) delete effects[slot];
  }, motion().moment);
}

const rows = new Map<number, Element>();

/** An attachment: the element is [slot]'s row. */
export function rowOf(slot: number): Attachment<Element> {
  return (node) => {
    rows.set(slot, node);
    return () => {
      if (rows.get(slot) === node) rows.delete(slot);
    };
  };
}

/** Scrolls to [slot]'s row. */
export function showRow(slot: number) {
  rows.get(slot)?.scrollIntoView({ block: 'center', behavior: still() ? 'auto' : 'smooth' });
}
