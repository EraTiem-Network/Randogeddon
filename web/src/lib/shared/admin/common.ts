// What the Administrators' sections share: their routes and limits, a pill, a line of facts, what a request said
import { colour, type ColourName } from '../colours.ts';
import { GAME_ICON_EDGE } from '../game-chips.ts';
import type { Texts } from '../texts/index.ts';

const MB = 1024 * 1024;

export const SESSIONS_PER_USER = { min: 0, max: 20 };
export const GAME_SERVERS = { min: 1, max: 100 };
export const IDLE_MINUTES = { min: 0, max: 1440 };
export const WATCH_STREAMS = { min: 1, max: 1000 };

export const PATHS = {
  users: '/api/admin/users',
  settings: '/api/admin/settings',
  versions: '/api/admin/versions',
  backup: '/api/admin/backup',
  apworlds: '/api/admin/apworlds',
  gameIcons: '/api/admin/gameicons',
  trackerPacks: '/api/admin/trackerpacks',
};

/** The sections' routes, the pickers' limits (bytes), how long a clean upload's pills stay, the fields' ranges. */
const LIMITS = {
  usersPath: PATHS.users,
  settingsPath: PATHS.settings,
  versionsPath: PATHS.versions,
  backupPath: PATHS.backup,
  apworldsPath: PATHS.apworlds,
  apworldsTryPath: `${PATHS.apworlds}/try`,
  apworldsRemovePath: `${PATHS.apworlds}/remove`,
  gameIconsPath: PATHS.gameIcons,
  gameIconsRemovePath: `${PATHS.gameIcons}/remove`,
  trackerPacksPath: PATHS.trackerPacks,
  apworldBytes: 64 * MB,
  trackerPackBytes: 96 * MB,
  gameIconBytes: 4 * MB,
  clearMs: 10_000,
  gameNameMax: 200,
  gameIconEdge: GAME_ICON_EDGE,
  sessionsPerUserMin: SESSIONS_PER_USER.min,
  sessionsPerUserMax: SESSIONS_PER_USER.max,
  gameServersMin: GAME_SERVERS.min,
  gameServersMax: GAME_SERVERS.max,
  idleMinutesMin: IDLE_MINUTES.min,
  idleMinutesMax: IDLE_MINUTES.max,
  watchStreamsMin: WATCH_STREAMS.min,
  watchStreamsMax: WATCH_STREAMS.max,
};
export type AdminLimits = typeof LIMITS;

export function adminLimits(): AdminLimits {
  return LIMITS;
}

/** A pill: its words and its colour (CSS). */
export interface AdminPill {
  text: string;
  color: string;
}

export const pill = (text: string, color: ColourName): AdminPill => ({ text, color: colour(color) });

/** What a request said: taken or not, in words. */
export interface AdminOutcome {
  ok: boolean;
  text: string;
}

/** A line of label and value (no label: one that goes on the line before); `copy`: the value can be copied. */
export interface AdminFact {
  label: string;
  value: string;
  copy: boolean;
}

/** `message` with what another program said below it (none when blank). */
export function adminWithDetail(message: string, detail: string | null | undefined): string {
  return detail?.trim() ? `${message}\n${detail}` : message;
}

/** Why a picked file was left out unread (`too-large` or `unreadable`); `limit` the picker's, in bytes. */
export function adminPickProblem(t: Texts, file: string, problem: string, limit: number): string {
  return problem === 'too-large'
    ? t.sessionAdmin.fileTooLarge(file, t.fileSize(limit))
    : t.sessionAdmin.fileUnreadable(file);
}
