// The players' *Watchers* card: who watches the session with them, adding watchers and taking them away, and the
// session's share link
import { SESSION_ROLES, type SessionRole } from '../codes.ts';
import { colour, type ColourName, hue } from '../colours.ts';
import { body, boolean, decode, type Decoded, integer, list, nullable, object, oneOf, or, string } from '../json.ts';
import { emailReady, normalized } from '../names.ts';
import { type Option, userRef } from '../option.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';

/** The card's requests under session `id`: `watchers`, `watchers/choices`, `share`. */
export function watchersPath(id: string, rest: string): string {
  return `/api/sessions/${pathSegment(id)}/${rest}`;
}

/** Taking watcher `userId` away (`DELETE`). */
export function watcherPath(id: string, userId: string): string {
  return watchersPath(id, `watchers/${pathSegment(userId)}`);
}

/** Someone with a part in the session. */
export const person = object({
  id: string,
  name: string,
  role: oneOf(SESSION_ROLES),
  slots: or(list(string), []),
  deleted: or(boolean, false),
  /** Their avatar's hash; `null`: none. */
  avatar: nullable(string),
});

export const ROLE_COLOURS: Record<SessionRole, ColourName> = {
  manager: 'accent', support: 'useful', watcher: 'muted', player: 'ok',
};

/** A watcher's row: their name (marked where deleted), their account as its tip, their role's pill, their slots. */
export interface Watcher {
  id: string;
  name: string;
  initial: string;
  avatar: string | null;
  hue: string;
  account: string;
  deleted: boolean;
  role: string;
  roleColor: string;
  slots: string | null;
  /** The question before taking their part. */
  takeAway: string;
}

function watcher(t: Texts, { id, name, role, slots, deleted, avatar }: Decoded<typeof person>): Watcher {
  return {
    id,
    name: deleted ? t.dashboard.deleted(name) : name,
    initial: name.slice(0, 1).toUpperCase(),
    avatar,
    hue: hue(name),
    account: t.dashboard.account(id, deleted),
    deleted,
    role: t.people.role(role),
    roleColor: colour(ROLE_COLOURS[role]),
    slots: slots.length > 0 ? slots.join(', ') : null,
    takeAway: t.people.takeAway(role),
  };
}

/** `GET /api/sessions/{id}/watchers`. */
export interface Watchers {
  count: number;
  rows(t: Texts): Watcher[];
}

export function decodeWatchers(json: string): Watchers | null {
  const answer = object({ people: or(list(person), []), you: nullable(string), mayLeave: or(boolean, false) });
  const people = decode(answer, json)?.people;
  return people ? { count: people.length, rows: (t) => people.map((one) => watcher(t, one)) } : null;
}

/** The card's line under its title: `…` while the watchers aren't known, nobody yet, or how many. */
export function watchersSubtitle(t: Texts, watchers: Watchers | null | undefined): string {
  if (!watchers) return '…';
  return watchers.count === 0 ? t.people.nobodyWatches : t.people.watching(watchers.count);
}

/** `GET /api/sessions/{id}/watchers/choices`: the accounts that can be added, by ID. */
export interface WatcherChoices {
  options: Option[];
}

export function decodeWatcherChoices(json: string): WatcherChoices | null {
  const users = decode(list(userRef), json);
  return users && { options: users.map(({ id, label }) => ({ value: id, label })) };
}

/** Adding a watcher: ready to be sent, its request, the button's word. */
export interface WatcherAdd {
  byAddress: boolean;
  ready: boolean;
  /** `POST …/watchers`. */
  body: string;
  label: string;
}

export function watcherAdd(t: Texts, userId: string | null | undefined, email: string, busy: boolean): WatcherAdd {
  const { who, ...add } = someone(t, userId, email, busy);
  return { ...add, body: body(who) };
}

/** By the account `userId` picked, or by a new address (it wins once anything is typed): an invitation. */
export function someone(t: Texts, userId: string | null | undefined, email: string, busy: boolean) {
  const address = normalized(email);
  const byAddress = email.trim() !== '';
  const p = t.people;
  return {
    byAddress,
    ready: !busy && (byAddress ? emailReady(address) : userId != null),
    who: byAddress ? { email: address } : { userId: userId ?? null },
    label: busy ? p.adding : byAddress ? p.invite : p.add,
  };
}

/** What adding said: the address invited as `role`, or the account (by its name in `choices`) is it now. */
export function personAdded(
  t: Texts,
  choices: WatcherChoices | null | undefined,
  role: string,
  userId: string | null | undefined,
  email: string,
): string {
  if (email.trim() !== '') return t.people.invited(normalized(email), roleOf(role));
  const name = choices?.options.find(({ value }) => value === userId)?.label ?? '';
  return t.people.isNow(name, roleOf(role));
}

export function watcherAdded(
  t: Texts,
  choices: WatcherChoices | null | undefined,
  userId: string | null | undefined,
  email: string,
): string {
  return personAdded(t, choices, 'watcher', userId, email);
}

/** The part `code` names; an unknown one is the least. */
export function roleOf(code: string): SessionRole {
  return SESSION_ROLES.find((role) => role === code) ?? 'watcher';
}

/** The ⓘ beside the card's title: what a watcher may do. */
export function watcherRoleTip(t: Texts): string {
  return t.people.roleTip('watcher');
}

/** `GET`/`POST /api/sessions/{id}/share`: the share link on or off; `token` only in the answer that made it. */
export interface ShareLink {
  on: boolean;
  token: string | null;
  /** Off, or on since when and by whom. */
  line(t: Texts): string;
}

export function decodeShareLink(json: string): ShareLink | null {
  const link = decode(
    object({
      on: or(boolean, false),
      createdBy: nullable(string),
      createdAt: nullable(integer),
      token: nullable(string),
    }),
    json,
  );
  if (!link) return null;
  const { on, token, createdBy, createdAt } = link;
  return {
    on,
    token,
    line: (t) => (on ? t.people.onSince(createdAt === null ? '…' : t.date(createdAt), createdBy) : t.people.off),
  };
}

/** The share link `token`'s address on the page it was made on (`page`, without its hash). */
export function shareLinkUrl(page: string, token: string): string {
  return `${page}#/watch/${token}`;
}

/** The share link's state while it isn't known yet. */
export function shareLinkUnknown(): string {
  return '…';
}
