// The panel's sessions as the server sends them: the list, a session's own view, its game server
import { GAME_SERVER_STATUSES } from '../codes.ts';
import { entryFields } from '../home.ts';
import { boolean, type Decoded, integer, list, nullable, object, oneOf, or, record, string } from '../json.ts';
import { userRef } from '../option.ts';

export const gameServer = object({
  status: oneOf(GAME_SERVER_STATUSES),
  /** The seed's file. */
  seed: nullable(string),
  /** Running since then. */
  since: nullable(integer),
  lastExitCode: nullable(integer),
  restarts: or(integer, 0),
});
export type GameServerState = Decoded<typeof gameServer>;

/** It ended for good because it can't read its save (exit code 3). */
export function saveUnreadable({ status, lastExitCode }: GameServerState): boolean {
  return status === 'failed' && lastExitCode === 3;
}

const entry = object({
  ...entryFields,
  seedName: string,
  spoilerReady: or(boolean, true),
  finishedBy: nullable(string),
  players: or(list(string), []),
  /** Their avatars' hashes, by their names; who isn't in it has none. */
  avatars: or(record(string), {}),
  goals: or(integer, 0),
  /** Until when a finished one can be reopened; `null`: it was completed. */
  reopenUntil: nullable(integer),
  /** Its auto-deletion is disabled; else it is deleted then. */
  keep: or(boolean, false),
  deletesAt: nullable(integer),
  server: nullable(gameServer),
});
export type EntryData = Decoded<typeof entry>;

export const overview = object({
  /** The newest first. */
  sessions: or(list(entry), []),
  /** Archipelago's releases, the newest first. */
  apVersions: or(list(string), []),
  people: or(list(userRef), []),
  /** How many game servers may run at once (0: no limit), and how many do. */
  capacity: or(integer, 0),
  inUse: or(integer, 0),
  suggestedId: or(string, ''),
  /** The IDs of sessions the user doesn't see. */
  taken: or(list(string), []),
  /** How many more running sessions the user may create; `null`: no limit. */
  left: nullable(integer),
});
export type OverviewData = Decoded<typeof overview>;

const slotPlan = object({
  name: string,
  /** The accounts that play it. */
  userIds: or(list(string), []),
  hosted: or(boolean, false),
  /** Its Minecraft server runs here. */
  direct: or(boolean, false),
  /** Everyone may play it. */
  open: or(boolean, false),
});
export type SlotPlanData = Decoded<typeof slotPlan>;

const session = object({
  id: string,
  apVersion: nullable(string),
  createdAt: nullable(integer),
  options: nullable(
    object({
      pointHints: or(boolean, true),
      autoHints: or(boolean, true),
      hintPicks: or(integer, 0),
      hintCost: or(integer, 10),
      releaseMode: or(string, 'auto'),
    }),
  ),
  worlds: or(list(slotPlan), []),
  /** It ends by itself then. */
  finishesAt: nullable(integer),
  finishedAt: nullable(integer),
  reopenUntil: nullable(integer),
  keep: or(boolean, false),
  /** Its game server runs on without players. */
  keepRunning: or(boolean, false),
  deletesAt: nullable(integer),
  checked: or(integer, 0),
  total: or(integer, 0),
});
export type SessionData = Decoded<typeof session>;

/** `session` `null`: it is gone; `people`: the accounts that can play its slots. */
export const adminSession = object({ session: nullable(session), people: or(list(userRef), []) });
