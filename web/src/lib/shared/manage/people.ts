// The panel's people: everyone with a part in the session, a person's panel, parts given and taken
import { SESSION_ROLES, type SessionRole } from '../codes.ts';
import { colour, hue } from '../colours.ts';
import { type Fact, fact, line, type Pill, sum } from '../dashboard/parts.ts';
import { finishablePill, playTime, statusPill } from '../dashboard/people.ts';
import type { Summary } from '../dashboard/summary.ts';
import { person, ROLE_COLOURS, roleOf, someone, type WatcherAdd } from '../dashboard/watchers.ts';
import { initials } from '../game-chips.ts';
import { body, boolean, decode, type Decoded, list, nullable, object, or, string } from '../json.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import { managePath } from './common.ts';

const sessionPeople = object({
  people: or(list(person), []),
  /** The one asking. */
  you: nullable(string),
  /** They may take their own part as Session-Manager (Administrators). */
  mayLeave: or(boolean, false),
});
type People = Decoded<typeof sessionPeople>;
type Person = People['people'][number];

/** A person as their pill shows them. */
export interface ManagePerson {
  id: string;
  name: string;
  initial: string;
  avatar: string | null;
  hue: string;
  account: string;
  deleted: boolean;
  role: string;
  roleColor: string;
  /** The pill's ground: its role's colour, faint. */
  tint: string;
}

/** A slot of a person's panel. */
export interface PartSlot {
  name: string;
  game: string;
  initials: string;
  hue: string;
  locked: boolean;
  pills: Pill[];
  /** `null`: how far it is isn't known. */
  line: string | null;
  fraction: number;
}

/** A person's panel: their part, how far they are (as far as that is known), their slots. */
export interface PartPanel {
  name: string;
  initial: string;
  avatar: string | null;
  hue: string;
  role: string;
  roleColor: string;
  percent: string | null;
  fraction: number;
  facts: Fact[];
  lastSeen: string | null;
  online: boolean;
  slots: PartSlot[];
  /** Said of the session's only Session-Manager. */
  lastManager: string | null;
}

/** What a person's panel offers: other parts, taking theirs (`remove`: the button's word). */
export interface PartChoices {
  roles: { code: SessionRole; label: string }[];
  remove: string | null;
  /** The question before. */
  takeAway: string;
}

/** `GET /api/sessions/{id}/people`. */
export interface ManagePeople {
  count: number;
  pills(t: Texts): ManagePerson[];
  /** Person `id`'s panel, how far they are by `summary`; `null`: no such person. */
  panel(t: Texts, id: string, summary: Summary | null, now: number): PartPanel | null;
  choices(t: Texts, id: string): PartChoices | null;
  data: People;
}

export function decodeManagePeople(json: string): ManagePeople | null {
  const data = decode(sessionPeople, json);
  if (!data) return null;
  const find = (id: string) => data.people.find((one) => one.id === id);
  return {
    data,
    count: data.people.length,
    pills: (t) => data.people.map((one) => ({ id: one.id, ...shown(t, one), ...ground(one) })),
    panel(t, id, summary, now) {
      const one = find(id);
      return one ? partPanel(t, one, managers(data), summary, now) : null;
    },
    choices(t, id) {
      const one = find(id);
      return one ? partChoices(t, one, data) : null;
    },
  };
}

function managers({ people }: People): number {
  return people.filter(({ role }) => role === 'manager').length;
}

/** What a person's pill and panel both show. */
function shown(t: Texts, { id, name, role, deleted, avatar }: Person) {
  return {
    name: deleted ? t.dashboard.deleted(name) : name,
    initial: name.slice(0, 1).toUpperCase(),
    avatar,
    hue: hue(name),
    account: t.dashboard.account(id, deleted),
    deleted,
    role: t.people.role(role),
    roleColor: colour(ROLE_COLOURS[role]),
  };
}

function ground({ role }: Person): { tint: string } {
  return { tint: `color-mix(in srgb, ${colour(ROLE_COLOURS[role])} 14%, transparent)` };
}

function partPanel(t: Texts, one: Person, managing: number, summary: Summary | null, now: number): PartPanel {
  const p = t.people;
  const stats = summary?.data.people.find(({ userId, name }) =>
    userId === null ? name === one.name : userId === one.id,
  );
  const players = summary?.data.players ?? [];
  const worlds = players.filter(({ name }) => one.slots.includes(name));
  const facts = stats
    ? [
        fact(p.progressLabel, `${stats.checked} / ${stats.total}`),
        fact(t.dialogs.goals, `${stats.goals} / ${worlds.length}`, stats.goals > 0 ? 'ok' : 'text'),
        fact(p.playedLabel, t.duration(sum(worlds, (slot) => playTime(slot, now)))),
      ]
    : [];
  let lastSeen = p.never;
  if (stats?.online) lastSeen = p.nowOnline;
  else if (stats && stats.lastActivity !== null) lastSeen = t.date(stats.lastActivity);
  const { account: _, deleted: __, ...person } = shown(t, one);
  return {
    ...person,
    percent: stats ? `${t.decimal(stats.percent)}%` : null,
    fraction: (stats?.percent ?? 0) / 100,
    facts,
    lastSeen: stats ? `${p.lastSeenLabel}: ${lastSeen}` : null,
    online: stats?.online ?? false,
    slots: one.slots.map((name) => partSlot(t, name, summary, now)),
    lastManager: one.role === 'manager' && managing <= 1 ? p.lastManager : null,
  };
}

function partSlot(t: Texts, name: string, summary: Summary | null, now: number): PartSlot {
  const slot = summary?.data.players.find((world) => world.name === name);
  const game = slot?.game ?? '';
  const chip = { name, game, initials: initials(game), hue: hue(game) };
  if (!summary || !slot) return { ...chip, locked: false, pills: [], line: null, fraction: 0 };
  const { checked, total, goalAt, status, percent } = slot;
  const finishable = finishablePill(slot, t, summary.logicRunning);
  const done = goalAt === null ? null : t.clock(goalAt);
  return {
    ...chip,
    locked: status === 'locked',
    pills: [...(finishable ? [finishable] : []), statusPill(slot, t)],
    line: t.dialogs.slotLine(checked, total, t.duration(playTime(slot, now)), done),
    fraction: percent / 100,
  };
}

/**
 * One's own part as Session-Manager isn't one's to take (Administrators may), the last one's nobody's; a player gets a
 * part besides their slots, but not watcher. The tracker refuses the rest too.
 */
function partChoices({ people: p }: Texts, { id, role, slots }: Person, all: People): PartChoices {
  const mayLeave = role !== 'manager' || (managers(all) > 1 && (id !== all.you || all.mayLeave));
  const others = (['manager', 'support', 'watcher'] as const).filter(
    (code) => code !== role && (slots.length === 0 || code !== 'watcher'),
  );
  let remove: string | null = null;
  if (role !== 'player' && mayLeave) remove = slots.length === 0 ? p.remove : p.onlyPlayer;
  return {
    roles: mayLeave ? others.map((code) => ({ code, label: p.makeRole(code) })) : [],
    remove,
    takeAway: p.takeAway(role),
  };
}

/** The people's section's subtitle: how many of each part; `…` until they are had. */
export function managePeopleSubtitle(t: Texts, people: ManagePeople | null): string {
  const counts = SESSION_ROLES.map((role) => {
    const n = people?.data.people.filter((one) => one.role === role).length ?? 0;
    return n > 0 && t.people.roleCount(role, n);
  });
  return line(...counts) || '…';
}

/** A part to give: its name, what it may do. */
export interface RoleChoice {
  code: SessionRole;
  label: string;
  tip: string;
}

/** The parts a Session-Manager gives, the first one picked at first (players come with the slots). */
export function givenRoles({ people: p }: Texts): RoleChoice[] {
  const roles = ['watcher', 'support', 'manager'] as const;
  return roles.map((code) => ({ code, label: p.role(code), tip: p.roleTip(code) }));
}

/** Someone given `role` (`POST …/people`), as a watcher is added. */
export function personAdd(
  t: Texts,
  role: string,
  userId: string | null,
  email: string,
  busy: boolean,
): WatcherAdd {
  const { who, ...add } = someone(t, userId, email, busy);
  return { ...add, body: body({ role: roleOf(role), ...who }) };
}

/** Another part for them (`PUT`, `roleBody`), or theirs taken (`DELETE`). */
export function personPath(id: string, userId: string): string {
  return managePath(id, `people/${pathSegment(userId)}`);
}

export function roleBody(role: string): string {
  return body({ role: roleOf(role) });
}
