// A new session's generation as it goes on: its creation, its steps, its log
import { GENERATION_STAGES, GENERATION_STEPS, type GenerationStage, type GenerationStep } from '../codes.ts';
import { colour, type ColourName } from '../colours.ts';
import { decode, type Decoded, integer, list, nullable, object, oneOf, or, string } from '../json.ts';
import { apiError, errorDetail, errorText, word } from '../refusals.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import { Log } from './logs.ts';
import { newSessionLimits } from './new-session.ts';

const progress = object({
  stage: oneOf(GENERATION_STAGES),
  /** How far in all. */
  percent: integer,
  /** Generate.py's share of a core, in percent. */
  cpu: nullable(integer),
});
export type Progress = Decoded<typeof progress>;

const creation = object({
  id: string,
  state: oneOf(['running', 'done', 'failed', 'cancelled']),
  progress: nullable(progress),
  created: nullable(object({ id: string, locked: or(list(string), []) })),
  error: nullable(apiError),
  startedAt: or(integer, 0),
});

/** The creation of a session. */
export interface Creation {
  id: string;
  state: Decoded<typeof creation>['state'];
  running: boolean;
  progress: Progress | null;
  /** `null`: not known. */
  startedAt: number | null;
  /** The session made, and its slots that start locked. */
  createdId: string | null;
  locked: string[];
  /** Why it failed, and Generate.py's output. */
  error: string;
  detail: string | null;
}

/** `null`: none (an empty answer: the tracker doesn't know one). */
export function decodeCreation(t: Texts, json: string): Creation | null {
  const it = decode(creation, json);
  return it && {
    id: it.id,
    state: it.state,
    running: it.state === 'running',
    progress: it.progress,
    startedAt: it.startedAt > 0 ? it.startedAt : null,
    createdId: it.created?.id ?? null,
    locked: it.created?.locked ?? [],
    error: it.error ? word(t, it.error) : t.common.failed(500),
    detail: it.error?.detail ?? null,
  };
}

/** `GET`: how far creation `id` is; `DELETE`: cancelled or forgotten. */
export function creationPath(id: string): string {
  return `${newSessionLimits().creationPath}/${pathSegment(id)}`;
}

/** Its log from line `since` on. */
export function creationLogPath(id: string, since: number): string {
  return `${creationPath(id)}/log?since=${since}`;
}

/** All of its log as a file. */
export function creationLogFile(id: string): string {
  return `${creationPath(id)}/log.txt`;
}

/** The refusal of an answer in words, and what another program said; no answer at all has status 0. */
export function refusal(t: Texts, status: number, body: string): { message: string; detail: string | null } {
  if (status === 0) return { message: t.common.serverUnreachable, detail: null };
  return { message: errorText(t, status, body), detail: errorDetail(body) };
}

/** Below this share of a core (percent) Generate.py does nothing; for so long (ms), it doesn't respond. */
const QUIET_CPU = 5;
const QUIET_FOR = 60_000;

/** Since when it does next to nothing, after `at` came `now`; `null`: it works. */
export function quietSince(at: Progress | null, before: number | null, now: number): number | null {
  return at && at.cpu !== null && at.cpu < QUIET_CPU ? (before ?? now) : null;
}

const STEPS: Partial<Record<GenerationStage, GenerationStep>> = {
  CHECKING: 'CHECK', SAVING: 'SET_UP', SERVER: 'START',
};

/** A generation as it shows. */
export interface GenerationView {
  steps: { text: string; state: 'done' | 'current' | 'todo' }[];
  fraction: number;
  line: string;
  /** How long it has run. */
  time: string | null;
  pill: string;
  pillColor: string;
}

export function generationView(
  { sessionAdmin: s }: Texts,
  at: Progress | null,
  startedAt: number | null,
  quiet: number | null,
  now: number,
): GenerationView {
  const { stage, percent, cpu } = at ?? { stage: 'CHECKING', percent: 0, cpu: null };
  const current = GENERATION_STEPS.indexOf(STEPS[stage] ?? 'GENERATE');
  const quietFor = quiet === null ? 0 : now - quiet;
  let [pill, color]: [string, ColourName] = [cpu === null ? s.generationWorking : s.generationWorkingCpu(cpu), 'ok'];
  if (stage === 'WAITING') [pill, color] = [s.generationWaitingTurn, 'muted'];
  else if (quietFor >= QUIET_FOR) [pill, color] = [s.generationQuiet(Math.trunc(quietFor / 60_000)), 'trap'];
  return {
    steps: GENERATION_STEPS.map((step, i) => ({
      text: `${i + 1}. ${s.generationStep(step)}`,
      state: i < current ? 'done' : i === current ? 'current' : 'todo',
    })),
    fraction: percent / 100,
    line: `${s.generationStage(stage)} ${percent} %`,
    time: startedAt === null ? null : s.generationTime(clock(now - startedAt)),
    pill,
    pillColor: colour(color),
  };
}

/** `4:05`, `1:02:03`. */
function clock(ms: number): string {
  const seconds = Math.max(0, Math.trunc(ms / 1000));
  const two = (n: number) => `${n % 60}`.padStart(2, '0');
  const minutes = Math.trunc(seconds / 60);
  const hours = Math.trunc(minutes / 60);
  return hours > 0 ? `${hours}:${two(minutes)}:${two(seconds)}` : `${minutes}:${two(seconds)}`;
}

/** A generation's log, empty: the gateway's notes and what ran stand out. */
export function generationLog(): Log {
  return new Log([], 0, (text) => text.startsWith('[gateway]') || text.startsWith('$ '));
}

/** With an answer to `creationLogPath`; `again`: asked on at once. */
export function withGenerationPart(log: Log, json: string): { log: Log; again: boolean } {
  return log.withPart(json);
}

/** The card of a session just created: its game server starts; the slots that start `locked`. */
export function createdLines({ sessionAdmin: s }: Texts, locked: string[]): string[] {
  return locked.length > 0 ? [s.sessionCreated, s.startLocked(locked.join(', '))] : [s.sessionCreated];
}
