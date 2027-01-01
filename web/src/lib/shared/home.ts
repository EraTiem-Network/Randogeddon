// Who is logged in and their sessions: the top card, the sessions' page, the way to the panel
import { FONT_SCOPES, SESSION_ROLES, SESSION_STATUSES, THEME_MODES, THEMES, type SessionStatus } from './codes.ts';
import { colour, type ColourName } from './colours.ts';
import {
  boolean,
  decode,
  type Decoded,
  integer,
  list,
  nullable,
  number,
  object,
  oneOf,
  or,
  string,
} from './json.ts';
import { line } from './dashboard/parts.ts';
import { LANGUAGES } from './language.ts';
import type { Texts } from './texts/index.ts';

/** Who is logged in (`GET /api/me`); `null` where the account chose nothing. */
const me = object({
  id: nullable(string),
  name: string,
  /** Sees and manages every session, the APWorlds, the users and the settings. */
  administrator: or(boolean, false),
  /** The sessions they are a Session-Manager of. */
  manages: or(list(string), []),
  language: nullable(oneOf(LANGUAGES)),
  theme: nullable(oneOf(THEMES)),
  themeMode: nullable(oneOf(THEME_MODES)),
  font: nullable(string),
  fontScope: or(oneOf(FONT_SCOPES), 'auto'),
  /** They may create sessions at all. */
  createsSessions: or(boolean, false),
  /** The time zone the mails give their times in; `null`: not known. */
  timeZone: nullable(string),
  /** Their avatar's hash; `null`: none. */
  avatar: nullable(string),
});
export type Me = Decoded<typeof me>;

export function decodeMe(json: string): Me | null {
  return decode(me, json);
}

/** A session in a list, as both its players' and the panel's have it. */
export const entryFields = {
  id: string,
  title: string,
  status: or(oneOf(SESSION_STATUSES), 'live'),
  createdAt: nullable(integer),
  finishedAt: nullable(integer),
  /** The slots of the one asking. */
  mySlots: or(list(string), []),
  /** What the one asking is in it; `null`: an Administrator without a role there. */
  myRole: nullable(oneOf(SESSION_ROLES)),
  slots: or(integer, 0),
  percent: or(number, 0),
  /** Players with a game client connected now. */
  online: or(integer, 0),
};
const sessionEntry = object(entryFields);

/** A session the user sees (`GET /api/sessions`). */
export interface SessionEntry extends Decoded<typeof sessionEntry> {
  /** Not finished yet. */
  running: boolean;
}

export function isRunning({ status }: { status: SessionStatus }): boolean {
  return status === 'live' || status === 'finishing';
}

/** The sessions' list; `null`: it isn't one. */
export function decodeSessions(json: string): SessionEntry[] | null {
  return (
    decode(list(sessionEntry), json)?.map((entry) => ({
      ...entry,
      running: isRunning(entry),
    })) ?? null
  );
}

/** The sessions the user has a role in (an Administrator also sees the others). */
function own(sessions: SessionEntry[]): SessionEntry[] {
  return sessions.filter((session) => session.myRole !== null);
}

/** The user's own, then the others they see (an Administrator). */
function ownFirst(sessions: SessionEntry[]): SessionEntry[] {
  return [...own(sessions), ...sessions.filter((session) => session.myRole === null)];
}

/**
 * The session the sessions' page opens by itself: the only one they see, always; `arriving` (the first page after
 * loading it or the login), their only one, or their only running one with a slot of theirs. `null`: the page lists
 * them, as it does while they put one together (`drafts`).
 */
export function homeTarget(sessions: SessionEntry[], arriving: boolean, drafts = 0): string | null {
  if (drafts > 0) return null;
  if (sessions.length === 1) return own(sessions)[0]?.id ?? null;
  if (!arriving) return null;
  const mine = own(sessions);
  if (mine.length === 1) return mine[0]!.id;
  const played = sessions.filter((session) => session.mySlots.length > 0 && session.running);
  return played.length === 1 ? played[0]!.id : null;
}

/** Where "back to the sessions" goes, by its words: for someone who sees one session, that one. */
export function toSessions(t: Texts, sessions: SessionEntry[]): string {
  return sessions.length === 1 ? t.common.yourSession : t.common.allYourSessions;
}

/** The session is one of the list's. */
export function knownSession(sessions: SessionEntry[], id: string): boolean {
  return sessions.some((session) => session.id === id);
}

/** A choice of the top card's switch: a session's ID (empty: all sessions), its name and its line. */
export interface SwitchOption {
  value: string;
  label: string;
  detail: string;
}

/** The top card without a session's summary. */
export interface Hero {
  /** The heading is a switch of `options`: the user has more than one session of their own. */
  switches: boolean;
  /** The heading without a switch, and the switch's placeholder. */
  heading: string;
  placeholder: string;
  /** All sessions first, then the user's, then the others they see (an Administrator). */
  options: SwitchOption[];
  /** The line under the heading; `null`: none. */
  line: string | null;
  /** The bubble at the panel's button (the sessions' page, no session of the user's, may create one). */
  newSessionHint: boolean;
}

/** The top card for `me` with `sessions` (`null`: not loaded yet), `shown` the session shown; `home`: `#/`. */
export function hero(
  t: Texts,
  me: Me,
  sessions: SessionEntry[] | null,
  shown: string | null,
  isHome: boolean,
): Hero {
  const switchable = ownFirst(sessions ?? []);
  const none = switchable.length === 0;
  return {
    switches: switchable.length > 1,
    heading: shown ?? (none ? t.frame.noSession : t.frame.pickASession),
    placeholder: t.frame.pickASession,
    options: [
      { value: '', label: t.frame.allSessions, detail: '' },
      ...switchable.map((session) => ({
        value: session.id,
        label: session.id,
        detail: line(
          t.sessions.status(session.status),
          `${t.decimal(session.percent)}%`,
          session.mySlots.length > 0 && session.mySlots.join(', '),
        ),
      })),
    ],
    line: shown !== null || none ? null : t.frame.pickOneOfYourSessions,
    newSessionHint: isHome && sessions !== null && own(sessions).length === 0 && me.createsSessions,
  };
}

/**
 * The session the panel's button opens: `selected`, if the panel has it (the user manages or supports it; an
 * Administrator: any); `null`: the panel's first page.
 */
export function panelTarget(me: Me, sessions: SessionEntry[], selected: string | null): string | null {
  if (selected === null) return null;
  const has =
    me.administrator ||
    me.manages.includes(selected) ||
    sessions.some((session) => session.id === selected && session.myRole === 'support');
  return has ? selected : null;
}

/** A session's state by its colour: live, ending soon, paused, ended. */
export const STATUS_COLOURS: Record<SessionStatus, ColourName> = {
  live: 'ok', finishing: 'key', paused: 'warn', ended: 'muted',
};

/** A session's card: its name (its ID) and state, its date, its progress, the user's slots and who is online. */
export interface SessionCard {
  id: string;
  status: string;
  statusColor: string;
  /** Since when, or until when. */
  when: string;
  fraction: number;
  percent: string;
  people: string;
}

function sessionCard(t: Texts, session: SessionEntry): SessionCard {
  const { id, status, createdAt, finishedAt, mySlots, online } = session;
  let when = '';
  if (finishedAt !== null) when = t.sessions.finishedOn(t.date(finishedAt));
  else if (createdAt !== null) when = t.sessions.since(t.date(createdAt));
  const people = line(
    mySlots.length > 0 && t.sessions.yourSlots(mySlots.join(', ')),
    online > 0 && session.running && t.sessions.online(online),
  );
  return {
    id,
    status: t.sessions.status(status),
    statusColor: colour(STATUS_COLOURS[status]),
    when,
    fraction: session.percent / 100,
    percent: `${t.decimal(session.percent)}%`,
    people: people || t.sessions.slots(session.slots),
  };
}

/** A group of the sessions' page: running or finished. */
export interface SessionGroup {
  title: string;
  subtitle: string;
  cards: SessionCard[];
}

/** The sessions' page: the running sessions, then the finished, the user's own first; only groups with some. */
export function sessionGroups(sessions: SessionEntry[], t: Texts): SessionGroup[] {
  const s = t.sessions;
  const group = (title: string, subtitle: string, running: boolean) => ({
    title,
    subtitle,
    cards: ownFirst(sessions)
      .filter((session) => session.running === running)
      .map((session) => sessionCard(t, session)),
  });
  return [group(s.running, s.runningSubtitle, true), group(s.finished, s.finishedSubtitle, false)].filter(
    ({ cards }) => cards.length > 0,
  );
}

/** How many session cards stand in a row `width` wide: cards of 360 at least, 16 apart, one to three. */
export function pickerColumns(width: number): number {
  return Math.min(Math.max(Math.trunc((width + 16) / (360 + 16)), 1), 3);
}
