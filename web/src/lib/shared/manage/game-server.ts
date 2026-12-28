// A session's game server in the panel: its state, its buttons, its console
import type { GameServerStatus } from '../codes.ts';
import { colour, type ColourName } from '../colours.ts';
import { line } from '../dashboard/parts.ts';
import { body, decode } from '../json.ts';
import type { Texts } from '../texts/index.ts';
import { type Question, question } from './common.ts';
import type { Log } from './logs.ts';
import { gameServer, type GameServerState, saveUnreadable } from './models.ts';

/** The stream's `state`. */
export function decodeGameServerState(json: string): GameServerState | null {
  return decode(gameServer, json);
}

/** The game server's block. */
export interface ServerView {
  pill: string;
  pillColor: string;
  uptime: string | null;
  details: string;
  /** Why the gateway can't be reached. */
  problem: string | null;
  /** Its own last line says why it stays stopped. */
  failedBecause: string | null;
}

/** Stopped, without a seed or not known, its colour is the gateway's: `null`. */
const STATUS_COLOURS: Record<GameServerStatus, ColourName | null> = {
  running: 'ok', starting: 'useful', crashed: 'trap', failed: 'trap', idle: 'muted', stopped: null, no_seed: null,
};

/** `state` `null`: not known yet; `problem`: the gateway can't be reached; `log`: its output so far. */
export function serverView(
  { panel: p, duration }: Texts,
  state: GameServerState | null,
  problem: string | null,
  now: number,
  log: Log,
): ServerView {
  let pill = '…';
  if (problem !== null) pill = p.gatewayUnreachable;
  else if (state) pill = saveUnreadable(state) ? p.saveUnreadable : p.status(state.status);
  const known = state && STATUS_COLOURS[state.status];
  const lastLine = state?.status === 'failed' ? log.lines.findLast(({ gateway }) => !gateway) : undefined;
  return {
    pill,
    pillColor: colour(known ?? (problem === null ? 'muted' : 'trap')),
    uptime: state && state.since !== null ? p.up(duration(now - state.since)) : null,
    details: line(
      state && state.seed !== null ? p.seedFile(state.seed) : p.runByGateway,
      state && state.lastExitCode !== null && p.lastExitCode(state.lastExitCode),
      state && state.restarts > 0 && p.restarts(state.restarts),
    ),
    problem,
    failedBecause: lastLine ? p.failedBecause(lastLine.text) : null,
  };
}

/** *Start* while it doesn't run, *Stop* and *Restart* while it does. */
export function serverControls(state: GameServerState | null): { start: boolean; stop: boolean } {
  const running = state?.status === 'running' || state?.status === 'starting';
  return { start: !running, stop: running };
}

/** Stopping and restarting end every running game. */
export function serverQuestion({ panel: p }: Texts, restart: boolean): Question {
  return question(p.confirm(restart), p.yes(restart));
}

/** `POST …/manage/command`: a line for its console. */
export function commandBody(line: string): string {
  return body({ line });
}
