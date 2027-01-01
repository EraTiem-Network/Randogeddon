// One session in the panel: how it stands, what can be done with it, its slots
import { line } from '../dashboard/parts.ts';
import { body, decode } from '../json.ts';
import type { UserRef } from '../option.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import { type Question, question } from './common.ts';
import { adminSession, type SessionData } from './models.ts';
import { hostedQuestions, type SlotEdit, slotEdit, type SlotPlan, slotPlan } from './slots.ts';

/** A finished session's auto-deletion: its button's word, the question before it is switched. */
export interface KeepChoice {
  label: string;
  question: Question;
}

export function keepChoice({ sessionAdmin: s }: Texts, keep: boolean): KeepChoice {
  return keep
    ? { label: s.enableAutoDeletion, question: question(s.confirmEnable, s.yesEnable, false) }
    : { label: s.disableAutoDeletion, question: question(s.confirmDisable, s.yesDisable, false) };
}

/** A session whose auto-deletion is disabled leaves its files behind; any other goes for good. */
export function deleteQuestion({ sessionAdmin: s }: Texts, finished: boolean, keep: boolean): Question {
  const gone = finished ? s.confirmDeleteFinished : s.confirmDeleteRunning;
  return question(keep ? s.confirmDeleteKept : gone, s.yesDelete);
}

/** When a finished session is deleted by itself, or that it isn't; `null`: not known. */
export function deletion(t: Texts, { keep, deletesAt }: Pick<SessionData, 'keep' | 'deletesAt'>): string | null {
  if (keep) return t.sessionAdmin.autoDeletionDisabled;
  return deletesAt === null ? null : t.sessionAdmin.deletedAutomaticallyOn(t.date(deletesAt));
}

/** It can be reopened until `until`; `null`: not at all (it was completed). */
export function reopenable(until: number | null, now: number): boolean {
  return until !== null && now < until;
}

/** What a session offers to do. */
export interface SessionControls {
  /** Finished, and it can be reopened. */
  reopen: boolean;
  /** It ends by itself soon: ended now, or not. */
  ending: boolean;
  /** Pausing or ending a running one: the button's word and its tip. */
  finish: string | null;
  finishTip: string | null;
  finishQuestion: Question;
  deleteQuestion: Question;
  /** A finished one's auto-deletion. */
  keep: KeepChoice | null;
  /** Its game server is kept running without players; `null`: not offered (Administrators only). */
  keepRunning: boolean | null;
  /** How many own hints each player has open at a time; `null`: not one with them, or finished. */
  hintPicks: number | null;
}

/** By the counts: a big session's rounded percentage says 100 with a check or two left. */
function isComplete({ checked, total }: SessionData): boolean {
  return total > 0 && checked >= total;
}

function sessionControls(t: Texts, session: SessionData, now: number, administrator: boolean): SessionControls {
  const s = t.sessionAdmin;
  const finished = session.finishedAt !== null;
  const ending = !finished && session.finishesAt !== null;
  const complete = isComplete(session);
  const running = !finished && !ending;
  return {
    reopen: finished && reopenable(session.reopenUntil, now),
    ending,
    finish: running ? (complete ? s.endSession : s.pauseSession) : null,
    finishTip: running ? (complete ? t.tips.end : t.tips.pause) : null,
    finishQuestion: complete ? question(s.confirmEnd, s.yesEnd) : question(s.confirmPause, s.yesPause),
    deleteQuestion: deleteQuestion(t, finished, session.keep),
    keep: finished ? keepChoice(t, session.keep) : null,
    keepRunning: !finished && administrator ? session.keepRunning : null,
    hintPicks: !finished && session.options && session.options.hintPicks > 0 ? session.options.hintPicks : null,
  };
}

/** Archipelago's release, when it was created, the main options. */
function details(t: Texts, { apVersion, createdAt, options }: SessionData): string {
  const s = t.sessionAdmin;
  const chosen = options && [
    ...(options.pointHints ? [s.pointHints(options.hintCost)] : []),
    ...(options.hintPicks > 0 ? [s.ownHints(options.hintPicks)] : []),
    ...(options.autoHints ? [s.automaticHints] : []),
    s.releaseMode(options.releaseMode),
  ];
  return line(
    apVersion === null ? s.deployedWithCli : s.archipelagoVersion(apVersion),
    createdAt !== null && s.created(t.date(createdAt)),
    chosen && chosen.join(', '),
  );
}

/** Finished (when, whether it can be reopened, its deletion), or that it ends by itself soon; `null`: it runs. */
function sentence(t: Texts, session: SessionData, now: number): string | null {
  const { finishedAt, finishesAt, reopenUntil } = session;
  const s = t.sessionAdmin;
  if (finishedAt === null) return finishesAt === null ? null : s.endsByItselfAt(t.clock(finishesAt));
  let reopen = s.pausedTooLong;
  if (reopenUntil === null) reopen = s.completedNoReopen;
  else if (reopenable(reopenUntil, now)) reopen = s.reopenUntilSentence(t.date(reopenUntil));
  const said = [s.finishedSentence(isComplete(session), t.date(finishedAt)), reopen];
  const deleted = deletion(t, session);
  if (deleted !== null) said.push(s.onceNewer(deleted));
  return said.join(' ');
}

/** `GET /api/sessions/{id}/manage`: the session as its Session-Managers see it. */
export interface AdminSession {
  /** `false`: the session is gone. */
  known: boolean;
  /** Its auto-deletion is disabled. */
  keep: boolean;
  details(t: Texts): string;
  /** How it stands once finished or ending; `null`: it runs. */
  sentence(t: Texts, now: number): string | null;
  slots(t: Texts): SlotPlan[];
  /** `null`: the session is gone. */
  controls(t: Texts, now: number, administrator: boolean): SessionControls | null;
  /**
   * Slot `name`'s editor as changed here (`ids`, `open`), its players among the accounts that can play it and those
   * `invited` from here; `null`: no such slot.
   */
  editor(t: Texts, name: string, ids: string[], open: boolean, invited: UserRef[]): SlotEdit | null;
  /** The questions of slot `name`'s *Hosted*: on (asked once), off (twice). */
  hostedQuestions(t: Texts, name: string): Question[];
}

export function decodeAdminSession(json: string): AdminSession | null {
  const view = decode(adminSession, json);
  if (!view) return null;
  const { session, people } = view;
  const worlds = session?.worlds ?? [];
  const find = (name: string) => worlds.find((world) => world.name === name);
  return {
    known: session !== null,
    keep: session?.keep ?? false,
    details: (t) => (session ? details(t, session) : '…'),
    sentence: (t, now) => session && sentence(t, session, now),
    slots: (t) => worlds.map((world) => slotPlan(t, world, people)),
    controls: (t, now, administrator) => session && sessionControls(t, session, now, administrator),
    editor(t, name, ids, open, invited) {
      const world = find(name);
      return world ? slotEdit(t, world, ids, open, withInvited(people, invited)) : null;
    },
    hostedQuestions(t, name) {
      const world = find(name);
      return world ? hostedQuestions(t, world) : [];
    },
  };
}

/** `people`, then those `invited` from here that aren't among them. */
export function withInvited(people: UserRef[], invited: UserRef[]): UserRef[] {
  return [...people, ...invited.filter(({ id }) => people.every((one) => one.id !== id))];
}

/** The state section's subtitle; `…` until the session is had. */
export function adminSessionDetails(t: Texts, session: AdminSession | null): string {
  return session?.details(t) ?? '…';
}

/** Before a running session's spoiler log is shown. */
export function spoilerQuestion({ sessionAdmin: s }: Texts): Question {
  return question(s.confirmSpoiler, s.showIt);
}

/** `POST …/manage/keep`: `keep` disables the auto-deletion. */
export function keepBody(keep: boolean): string {
  return body({ keep });
}

/** `PUT …/manage/hint-picks`: so many own hints for each player at a time. */
export const hintPicksBody = (count: number): string => body({ count });

/** An Administrator's `PUT`: the session's game server runs on without players. */
export function keepRunningPath(id: string): string {
  return `/api/admin/sessions/${pathSegment(id)}/keep-running`;
}

export function keepRunningBody(keepRunning: boolean): string {
  return body({ keepRunning });
}
