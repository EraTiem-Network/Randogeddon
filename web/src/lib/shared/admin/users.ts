// The users' section: an invitation, the settings for everyone, the accounts as pills, an account's panel with its
// facts, its own limit, its time-out, suspension and deletion; and the versions' card
import { ACCOUNT_STATES, AUTO_DELETES, TIME_OUTS, type TimeOut } from '../codes.ts';
import { hue } from '../colours.ts';
import {
  body,
  boolean,
  decode,
  type Decoded,
  integer,
  list,
  nullable,
  object,
  oneOf,
  or,
  string,
} from '../json.ts';
import { LANGUAGE, languageOf } from '../language.ts';
import { emailReady, userNameProblem } from '../names.ts';
import type { Option } from '../option.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import {
  type AdminFact,
  type AdminPill,
  GAME_SERVERS,
  IDLE_MINUTES,
  PATHS,
  pill,
  SESSIONS_PER_USER,
  WATCH_STREAMS,
} from './common.ts';

/** Account `id`'s `rest` (`email`, `invite`, `session-limit`, `block`, `avatar`, `avatar-block`, `delete`). */
export function adminUserPath(id: string, rest: string): string {
  return `${PATHS.users}/${pathSegment(id)}/${rest}`;
}

const adminUser = object({
  id: string,
  /** `null` while invited. */
  name: nullable(string),
  email: nullable(string),
  state: or(oneOf(ACCOUNT_STATES), 'active'),
  administrator: or(boolean, false),
  /** The sessions they play in, by ID. */
  sessions: or(list(string), []),
  createdAt: or(integer, 0),
  /** When the invitation's link stops working. */
  invitationExpiresAt: nullable(integer),
  /** An Administrator keeps them out: `until` when (`null`: until it is taken back), why and who did it. */
  block: nullable(object({ since: integer, until: nullable(integer), reason: nullable(string), by: nullable(string) })),
  /** How many running sessions of their own they may have; `null`: the default. */
  sessionLimit: nullable(integer),
  sessionsRunning: or(integer, 0),
  autoDelete: or(oneOf(AUTO_DELETES), 'never'),
  deletesAt: nullable(integer),
  password: or(boolean, false),
  singleSignOn: or(boolean, false),
  provider: nullable(string),
  /** Whether the provider calls their address verified; `null`: not its address, or it didn't say. */
  emailVerified: nullable(boolean),
  twoFactor: or(boolean, false),
  language: nullable(string),
  /** Its avatar's hash; `null`: none. */
  avatar: nullable(string),
  /** An Administrator keeps it from uploading one. */
  avatarBlock: nullable(object({ since: integer, by: string })),
});
type Account = Decoded<typeof adminUser>;

/** An account as the users' card lists it (`GET /api/admin/users`). */
export interface AdminUser extends Pick<
  Account,
  'id' | 'name' | 'email' | 'administrator' | 'sessionLimit' | 'sessions' | 'avatar'
> {
  /** Its name, or an invited one's address. */
  label: string;
  invited: boolean;
  blocked: boolean;
  /** It can't upload an avatar: an Administrator keeps it from that. */
  avatarBlocked: boolean;
  /** Its avatar's initial and hue (CSS). */
  initial: string;
  hue: string;
  /** What it is: invited, an Administrator, timed out or suspended. */
  pills(t: Texts): AdminPill[];
  /** Everything about it with its labels; `perUser`: the sessions per user (`null`: not loaded). */
  facts(t: Texts, perUser: number | null, now: number): AdminFact[];
}

function shown(user: Account): AdminUser {
  const { id, name, email, administrator, sessionLimit, sessions, avatar } = user;
  const label = name ?? email ?? '';
  return {
    id, name, email, administrator, sessionLimit, sessions, avatar, label,
    invited: user.state === 'invited',
    blocked: user.block !== null,
    avatarBlocked: user.avatarBlock !== null,
    initial: label.slice(0, 1).toUpperCase(),
    hue: hue(label),
    pills: (t) => pills(t, user),
    facts: (t, perUser, now) => facts(t, user, perUser, now),
  };
}

export function decodeAdminUsers(json: string): AdminUser[] | null {
  return decode(list(adminUser), json)?.map(shown) ?? null;
}

export function decodeAdminUser(json: string): AdminUser | null {
  const user = decode(adminUser, json);
  return user && shown(user);
}

function pills(t: Texts, { state, administrator, block }: Account): AdminPill[] {
  const said: AdminPill[] = [];
  if (state === 'invited') said.push(pill(t.users.invitedPill, 'accent'));
  if (administrator) said.push(pill(t.users.administrator, 'ok'));
  if (block) said.push(block.until === null ? pill(t.users.suspendedPill, 'trap') : pill(t.users.timedOutPill, 'warn'));
  return said;
}

/** Everything about `user`, *n/a* for what it doesn't have, as its panel lists it. */
function facts(t: Texts, user: Account, perUser: number | null, now: number): AdminFact[] {
  const u = t.users;
  const none = u.notAvailable;
  const invited = user.state === 'invited';
  const { block, avatarBlock } = user;

  // An Administrator with single sign-on has no other way in (their password is one nobody knows)
  const logins: string[] = [];
  if (user.password && !(user.singleSignOn && user.administrator)) logins.push(u.passwordLogin);
  if (user.singleSignOn) logins.push(u.ssoLogin(user.provider));

  let email = user.email ?? none;
  if (user.email !== null && user.emailVerified !== null && user.provider !== null) {
    email += ` (${u.emailVerifiedBy(user.provider, user.emailVerified)})`;
  }

  let language: string = none;
  if (!invited) {
    const chosen = languageOf(user.language);
    language = chosen ? LANGUAGE[chosen].label : u.browserLanguage;
  }

  let invitation = none;
  if (user.invitationExpiresAt !== null) {
    const { invitationExpiresAt } = user;
    invitation = invitationExpiresAt < now ? u.linkExpired : u.linkWorksUntil(t.date(invitationExpiresAt));
  }

  let deletion = none;
  if (user.deletesAt !== null) deletion = u.deletedOn(t.date(user.deletesAt));
  else if (user.autoDelete !== 'never' && !invited) deletion = u.autoDeletion(t.account.autoDelete(user.autoDelete));

  // Their running sessions against their limit (their own number, or the default)
  let sessions = none;
  const limit = user.sessionLimit ?? perUser;
  if (user.administrator) sessions = u.noLimit;
  else if (!invited && limit !== null) {
    sessions = u.sessionsOf(user.sessionsRunning, limit) + (user.sessionLimit === null ? ` ${u.theDefault}` : '');
  }

  let access = u.mayLogIn;
  if (invited) access = none;
  else if (block) {
    access = block.until === null ? u.suspended : u.timedOutUntil(t.date(block.until));
    if (block.by !== null) access += ` ${u.keptOutBy(block.by)}`;
  }

  const fact = (label: string, value: string, copy = false): AdminFact => ({ label, value, copy });
  return [
    fact(u.nameLabel, user.name ?? none),
    fact(u.emailLabel, email),
    fact(u.idLabel, user.id, true),
    fact(u.stateLabel, invited ? u.invitedPill : u.active),
    fact(u.groupLabel, user.administrator ? u.administrator : u.userGroup),
    fact(u.loginLabel, logins.join(' + ') || none),
    fact(u.twoFactorLabel, invited ? none : user.twoFactor ? u.on : u.off),
    fact(u.languageLabel, language),
    fact(u.madeLabel, user.createdAt > 0 ? t.date(user.createdAt) : none),
    fact(u.invitationLabel, invitation),
    fact(u.deletionLabel, deletion),
    fact(u.ownSessionsLabel, sessions),
    fact(u.accessLabel, access),
    ...(avatarBlock ? [fact(u.avatarLabel, u.avatarBlockedBy(t.date(avatarBlock.since), avatarBlock.by))] : []),
    ...(block?.reason != null ? [fact('', u.keptOutFor(block.reason))] : []),
  ];
}

/** The users' card's subtitle: how many signed up, how many are invited. */
export function usersSubtitle(t: Texts, users: AdminUser[]): string {
  const invited = users.filter((user) => user.invited).length;
  return t.users.subtitle(users.length - invited, invited);
}

/** An invitation as typed: why the suggested name won't do (`null`: it will), whether it can be sent. */
export interface InviteForm {
  nameProblem: string | null;
  ready: boolean;
}

export function inviteForm(t: Texts, email: string, name: string, busy: boolean): InviteForm {
  const problem = name.trim() === '' ? null : userNameProblem(name.trim());
  return {
    nameProblem: problem && t.problems.text(problem, {}),
    ready: emailReady(email) && problem === null && !busy,
  };
}

export function userInviteBody(email: string, suggestedName: string): string {
  return body({ email: email.trim(), suggestedName: suggestedName.trim() || null });
}

/** Another address for an invited one. */
export const userEmailBody = (email: string) => body({ email: email.trim() });

export function addressReady(address: string, current: string | null, busy: boolean): boolean {
  return emailReady(address) && address.trim() !== current && !busy;
}

/** An account's own limit of running sessions; `null`: the default again. */
export const sessionLimitBody = (limit: number | null) => body({ limit });

/** A time-out by its code (`null`: a suspension), or a deletion, with its reason. */
export function accountActionBody(timeOut: string | null, reason: string): string {
  const known = TIME_OUTS.find((code) => code === timeOut) ?? defaultTimeOut();
  return body({ timeOut: timeOut === null ? null : known, reason: reason.trim() || null });
}

export function timeOutChoices(t: Texts): Option[] {
  return TIME_OUTS.map((code) => ({ value: code, label: t.users.timeOut(code) }));
}

/** The time-out chosen at first. */
export function defaultTimeOut(): TimeOut {
  return '1d';
}

/** `text` as a whole number within `range`; `null`: it is none. */
function typed(text: string, range: { min: number; max: number }): number | null {
  const value = /^[+-]?\d+$/.test(text.trim()) ? Number(text) : NaN;
  // `+ 0`: never a -0
  return value >= range.min && value <= range.max ? value + 0 : null;
}

/** An account's own limit as typed: the number (`null`: none), whether it can be saved, why not. */
export interface LimitForm {
  value: number | null;
  ready: boolean;
  problem: string | null;
}

export function ownLimitForm(t: Texts, text: string, current: number | null, busy: boolean): LimitForm {
  const value = typed(text, SESSIONS_PER_USER);
  return {
    value,
    ready: value !== null && value !== current && !busy,
    problem: value === null && text.trim() !== '' ? t.users.zeroToTwenty : null,
  };
}

const REASON_MAX = 200;

/** Why a `reason` won't do (too long); `null`: it will. */
export function reasonProblem(t: Texts, reason: string): string | null {
  return reason.trim().length > REASON_MAX ? t.problems.text('REASON_TOO_LONG', { max: String(REASON_MAX) }) : null;
}

const appSettings = object({
  /** How many running sessions one user (not an Administrator) may manage at once. */
  sessionsPerUser: or(integer, 1),
  /** How many game servers may run at once; 0: no limit. */
  gameServers: or(integer, 8),
  /** How many minutes a game server runs without a player before it sleeps; 0: never. */
  idleMinutes: or(integer, 30),
  /** How many minutes a hosted Minecraft server runs without a player before it stops; 0: never. */
  minecraftIdleMinutes: or(integer, 5),
  /** How many live streams by share links one address may hold at once; 0: no limit. */
  watchStreams: or(integer, 20),
});

/** The settings for everyone (`GET /api/admin/settings`), and as their fields show them (no limit: empty). */
export interface AppSettings extends Decoded<typeof appSettings> {
  perUser: string;
  servers: string;
  idle: string;
  minecraftIdle: string;
  watch: string;
}

function withFields(settings: Decoded<typeof appSettings>): AppSettings {
  const limit = (value: number) => (value > 0 ? String(value) : '');
  return {
    ...settings,
    perUser: String(settings.sessionsPerUser),
    servers: limit(settings.gameServers),
    idle: String(settings.idleMinutes),
    minecraftIdle: String(settings.minecraftIdleMinutes),
    watch: limit(settings.watchStreams),
  };
}

export function decodeAppSettings(json: string): AppSettings | null {
  const settings = decode(appSettings, json);
  return settings && withFields(settings);
}

const sent = ({ sessionsPerUser, gameServers, idleMinutes, minecraftIdleMinutes, watchStreams }: AppSettings) =>
  body({ sessionsPerUser, gameServers, idleMinutes, minecraftIdleMinutes, watchStreams });

/** The settings' fields. */
export type SettingsFields = Pick<AppSettings, 'perUser' | 'servers' | 'idle' | 'minecraftIdle' | 'watch'>;

/** The settings as typed. */
export interface SettingsForm {
  /** The settings to save (`null`: a field won't do), and the request's body. */
  settings: AppSettings | null;
  body: string | null;
  /** They can be saved: other than the saved ones. */
  ready: boolean;
  /** Why not, a line each. */
  problems: string[];
}

export function settingsForm(
  t: Texts,
  saved: AppSettings | null,
  { perUser, servers, idle, minecraftIdle, watch }: SettingsFields,
  busy: boolean,
): SettingsForm {
  // Empty: no limit
  const limit = (text: string, range: { min: number; max: number }) => (text.trim() === '' ? 0 : typed(text, range));
  const sessionsPerUser = typed(perUser, SESSIONS_PER_USER);
  const gameServers = limit(servers, GAME_SERVERS);
  const idleMinutes = typed(idle, IDLE_MINUTES);
  const minecraftIdleMinutes = typed(minecraftIdle, IDLE_MINUTES);
  const watchStreams = limit(watch, WATCH_STREAMS);

  const problems: string[] = [];
  if (sessionsPerUser === null && perUser.trim() !== '') problems.push(t.users.zeroToTwenty);
  if (gameServers === null) problems.push(t.users.oneToHundred);
  const badMinutes = (minutes: number | null, text: string) => minutes === null && text.trim() !== '';
  if (badMinutes(idleMinutes, idle) || badMinutes(minecraftIdleMinutes, minecraftIdle)) {
    problems.push(t.users.zeroToDay);
  }
  if (watchStreams === null) problems.push(t.users.oneToThousand);

  if (
    sessionsPerUser === null || gameServers === null || idleMinutes === null || minecraftIdleMinutes === null ||
    watchStreams === null
  ) {
    return { settings: null, body: null, ready: false, problems };
  }
  const settings = withFields({ sessionsPerUser, gameServers, idleMinutes, minecraftIdleMinutes, watchStreams });
  const request = sent(settings);
  return { settings, body: request, ready: !busy && (saved === null || sent(saved) !== request), problems };
}

const versions = object({
  tracker: string,
  /** `null`: it can't be reached. */
  gateway: nullable(string),
  /** The gateway's Archipelago releases. */
  releases: or(list(string), []),
});
/** What runs now (`GET /api/admin/versions`). */
export type Versions = Decoded<typeof versions>;

export function decodeVersions(json: string): Versions | null {
  return decode(versions, json);
}

const backup = object({ state: string, at: or(nullable(integer), null) });
/** How the server's nightly dump stands (`GET /api/admin/backup`). */
export type Backup = Decoded<typeof backup>;

export function decodeBackup(json: string): Backup | null {
  return decode(backup, json);
}

/** What an Administrator is to know of it; `null`: nothing is wrong. */
export function backupNotice(t: Texts, { state, at }: Backup, now: number): string | null {
  if (state === 'failed') return t.panel.backupFailed(at === null ? null : t.ago(at, now));
  return state === 'late' && at !== null ? t.panel.backupLate(t.ago(at, now)) : null;
}

/** The versions' card's lines (`…` until they are had). */
export function versionLines(t: Texts, versions: Versions | null): AdminFact[] {
  const u = t.users;
  const line = (label: string, value: string): AdminFact => ({ label, value, copy: false });
  return [
    line(u.trackerVersion, versions ? versions.tracker : '…'),
    line(u.gatewayVersion, versions ? (versions.gateway ?? u.notReachable) : '…'),
    line(u.pageVersion, __APP_VERSION__),
    line(u.releasesLabel, versions ? versions.releases.join(', ') || u.notReachable : '…'),
  ];
}
