// A slot's numbers, or several slots' together: the two bars and the pills
import { isProgression } from '../items.ts';
import type { Texts } from '../texts/index.ts';
import type { DetailData, SlotData } from './models.ts';
import { fraction, type Pill, pill, sum } from './parts.ts';

export interface Progress {
  checked: number;
  total: number;
  /** Of its locations that hold a progression item, the checked ones and all of them (`null`: not known yet). */
  progressionChecked: number;
  progressionChecks: number | null;
  /** The items it received, and those its locations held; no totals: its players would learn how much is missing. */
  received: number;
  sent: number;
  /** Those of them that are progression (`null`: not known). */
  progressionReceived: number;
  progressionSent: number | null;
  /** The checks available now; `null`: not known. */
  available: number | null;
  /** They are its tracker pack's: live, or its last count; `null`: the session's logic's. */
  availablePack: boolean | null;
  deaths: number;
  trapLinks: number;
  /** Why its logic's rebuild doesn't fit the seed (for several, one a line by name); `null`: it fits. */
  logicMismatch: string | null;
  /** More than one slot together. */
  several: boolean;
}

export function progressOf(slot: SlotData | DetailData): Progress {
  const { checked, total, progressionChecked, progressionChecks, available, availablePack } = slot;
  const items =
    'items' in slot
      ? {
          received: slot.items.length,
          sent: slot.sentItems.length,
          progressionSent: slot.sentItems.filter(({ flags }) => isProgression(flags)).length,
        }
      : { received: slot.itemsReceived, sent: slot.itemsSent, progressionSent: slot.progressionSent };
  const { deaths, trapLinks, logicMismatch, progressionReceived } = slot;
  return {
    checked, total, progressionChecked, progressionChecks, available, availablePack, deaths, trapLinks, logicMismatch,
    ...items, progressionReceived, several: false,
  };
}

export function progressOfAll(slots: SlotData[]): Progress {
  const all = slots.map(progressOf);
  const packs = all.map(({ availablePack }) => availablePack);
  const counted = all.filter(({ available }) => available !== null);
  return {
    checked: sum(all, (one) => one.checked),
    total: sum(all, (one) => one.total),
    progressionChecked: sum(all, (one) => one.progressionChecked),
    // Known only once it is for each of them
    progressionChecks: all.some((one) => one.progressionChecks === null)
      ? null
      : sum(all, (one) => one.progressionChecks ?? 0),
    received: sum(all, (one) => one.received),
    sent: sum(all, (one) => one.sent),
    progressionReceived: sum(all, (one) => one.progressionReceived),
    progressionSent: all.some((one) => one.progressionSent === null)
      ? null
      : sum(all, (one) => one.progressionSent ?? 0),
    // A slot the logic has no answer for adds none
    available: counted.length > 0 ? sum(counted, (one) => one.available ?? 0) : null,
    // A pack's as soon as one of them is, live as soon as one of those is
    availablePack: packs.includes(true) ? true : packs.includes(false) ? false : null,
    deaths: sum(all, (one) => one.deaths),
    trapLinks: sum(all, (one) => one.trapLinks),
    logicMismatch: mismatches(slots),
    several: slots.length > 1,
  };
}

/**
 * The logic's warning of several slots: each that doesn't fit by its name, one a line, with its reason where there is
 * one; empty when none has (the viewer gets the warning, not why); `null`: all fit.
 */
function mismatches(slots: SlotData[]): string | null {
  const off = slots.filter(({ logicMismatch }) => logicMismatch !== null);
  if (off.length === 0) return null;
  if (off.every(({ logicMismatch }) => !logicMismatch)) return '';
  return off.map(({ name, logicMismatch }) => (logicMismatch ? `${name}: ${logicMismatch}` : name)).join('\n');
}

/** The two bars: the checks, and the progression checks (`null`: not known, no bar). */
export interface Bars {
  checks: number;
  checksValue: string;
  progression: number | null;
  progressionValue: string;
}

export function bars({ checked, total, progressionChecked, progressionChecks }: Progress, t: Texts): Bars {
  return {
    checks: fraction(checked, total),
    checksValue: `${t.number(checked)} / ${t.number(total)}`,
    progression: progressionChecks === null ? null : fraction(progressionChecked, progressionChecks),
    progressionValue:
      progressionChecks === null ? '…' : `${t.number(progressionChecked)} / ${t.number(progressionChecks)}`,
  };
}

/**
 * The items received and sent, all of them and the progression (marked by the star, as the bars), the checks available
 * now (once counted), then the deaths and traps passed on, from the first one.
 */
export function progressPills(progress: Progress, t: Texts, logicRunning: boolean): Pill[] {
  const d = t.dashboard;
  const { received, sent, progressionReceived, progressionSent, available, deaths, trapLinks } = progress;
  const mark = 'STAR';
  const pills = [
    pill(t.number(received), 'useful', 'RECEIVED', d.tipReceived),
    pill(t.number(progressionReceived), 'progression', 'RECEIVED', d.tipProgressionReceived, { mark }),
    pill(t.number(sent), 'useful', 'SENT', d.tipSent),
  ];
  if (progressionSent !== null) {
    pills.push(pill(t.number(progressionSent), 'progression', 'SENT', d.tipProgressionSent, { mark }));
  }
  if (available !== null) pills.push(availablePill(available, progress, t, logicRunning));
  if (deaths > 0) pills.push(pill(t.number(deaths), 'trap', 'SKULL', d.tipDeaths));
  if (trapLinks > 0) pills.push(pill(t.number(trapLinks), 'warn', 'TRAP', d.tipTraps));
  return pills;
}

/** The available count: greyed where it is the last known, a map before it where it is the pack's. */
function availablePill(count: number, progress: Progress, t: Texts, logicRunning: boolean): Pill {
  const d = t.dashboard;
  const { availablePack: pack, logicMismatch: mismatch, several } = progress;
  const mark = pack === null ? null : 'MAP';
  if (mismatch !== null) {
    // Several slots' reasons, by name: the pack's sentence would speak of one count
    const tip = pack !== null && !several ? d.availableMismatchPack(mismatch) : d.availableMismatch(mismatch);
    return pill(t.number(count), 'warn', 'SIGNPOST', tip, { mark, warning: true });
  }
  // A pack's PopTracker can run while the session's logic doesn't
  const live = pack ?? logicRunning;
  let tip: string;
  if (pack === null) tip = live ? d.availableTip : d.availableLastKnown;
  else if (several) tip = d.availablePackSome;
  else tip = live ? d.availablePackTip : d.availablePackLastKnown;
  return pill(t.number(count), live ? 'ok' : 'muted', 'SIGNPOST', tip, { mark });
}
