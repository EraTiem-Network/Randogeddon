// The panel's sessions: which one's page is shown, the switch, the finished ones below, support's card
import { colour, hue } from '../colours.ts';
import { capital, type Fact, fact, line } from '../dashboard/parts.ts';
import { isRunning, STATUS_COLOURS, type SwitchOption } from '../home.ts';
import { decode } from '../json.ts';
import { NEW_PAGE } from '../routes.ts';
import type { Texts } from '../texts/index.ts';
import type { Question } from './common.ts';
import { type EntryData, type GameServerState, overview, type OverviewData, saveUnreadable } from './models.ts';
import { deleteQuestion, deletion, type KeepChoice, keepChoice, reopenable } from './session.ts';

/** A name with its avatar's initial and hue. */
export interface Named {
  name: string;
  initial: string;
  avatar: string | null;
  hue: string;
}

/** A session of the panel's list. */
export interface ManageEntry {
  id: string;
  title: string;
  seed: string;
  running: boolean;
  finished: boolean;
  spoilerReady: boolean;
  /** The user helps its players and doesn't manage it. */
  supportOnly: boolean;
  statusText: string;
  statusColor: string;
  /** Support's card's line. */
  supportLine: string;
  percent: string;
  fraction: number;
  facts: Fact[];
  players: Named[];
  /** A finished one's line in the list. */
  line: string;
  /** A finished one's auto-deletion is disabled. */
  keep: boolean;
  /** A finished one's overview, below its numbers. */
  rows(t: Texts, now: number): { label: string; value: string }[];
  reopenable(now: number): boolean;
  keepChoice(t: Texts): KeepChoice;
  deleteQuestion(t: Texts): Question;
}

/** `GET /api/manage`: the sessions the user manages (an Administrator: every one), the game servers in use. */
export interface AdminOverview {
  noneRunning: boolean;
  /** The running sessions' IDs. */
  running: string[];
  /** The switch's choices: each running session with its line. */
  options(t: Texts): SwitchOption[];
  /** How session `id` stands, and how many game servers are in use. */
  stateLines(t: Texts, id: string | null): string[];
  entry(t: Texts, id: string, administrator: boolean): ManageEntry | null;
  /** The finished sessions, without the ones the user only supports. */
  past(t: Texts, administrator: boolean): ManageEntry[];
  /** With session `id`'s game server as its stream has it: the list is up to half a minute behind. */
  withServer(id: string | null, server: GameServerState | null): AdminOverview;
  data: OverviewData;
}

export function decodeAdminOverview(json: string): AdminOverview | null {
  const data = decode(overview, json);
  return data && overviewOf(data);
}

function overviewOf(data: OverviewData): AdminOverview {
  const { sessions, inUse, capacity } = data;
  const running = sessions.filter(isRunning);
  const find = (id: string | null) => sessions.find((session) => session.id === id);
  return {
    data,
    noneRunning: running.length === 0,
    running: running.map(({ id }) => id),
    options: (t) => running.map((session) => ({ value: session.id, label: session.id, detail: details(t, session) })),
    stateLines(t, id) {
      const session = find(id);
      const servers = t.sessionAdmin.sessionsRunning(running.length, inUse, capacity);
      return session ? [capital(details(t, session)), servers] : [servers];
    },
    entry(t, id, administrator) {
      const session = find(id);
      return session ? manageEntry(t, session, administrator) : null;
    },
    past: (t, administrator) =>
      sessions
        .filter((session) => !isRunning(session) && !supportOnly(session, administrator))
        .map((session) => manageEntry(t, session, administrator)),
    withServer(id, server) {
      if (!server) return this;
      return overviewOf({ ...data, sessions: sessions.map((one) => (one.id === id ? { ...one, server } : one)) });
    },
  };
}

function supportOnly({ myRole }: EntryData, administrator: boolean): boolean {
  return !administrator && myRole === 'support';
}

/** How a session stands, how far it got, its game server, who is online. */
function details(t: Texts, { status, percent, server, online, finishedAt }: EntryData): string {
  const s = t.sessionAdmin;
  return line(
    t.sessions.status(status),
    `${t.decimal(percent)}%`,
    server && (saveUnreadable(server) ? s.serverSaveUnreadable : s.server(server.status)),
    online > 0 && t.sessions.online(online),
    finishedAt !== null && t.sessions.finishedOn(t.date(finishedAt)),
  );
}

function manageEntry(t: Texts, session: EntryData, administrator: boolean): ManageEntry {
  const { id, title, status, percent, slots, goals, finishedAt, finishedBy, keep, reopenUntil } = session;
  const { players, avatars } = session;
  const far = `${t.decimal(percent)}%`;
  return {
    id,
    title,
    seed: t.frame.seed(session.seedName),
    running: isRunning(session),
    finished: finishedAt !== null,
    spoilerReady: session.spoilerReady,
    supportOnly: supportOnly(session, administrator),
    statusText: t.sessions.status(status),
    statusColor: colour(STATUS_COLOURS[status]),
    supportLine: line(id, far, t.sessions.slots(slots)),
    percent: far,
    fraction: percent / 100,
    facts: [
      fact(t.dialogs.slots, `${slots}`),
      fact(t.dialogs.goals, `${goals} / ${slots}`, goals > 0 ? 'ok' : 'text'),
      fact(t.dashboard.players, `${players.length}`),
    ],
    players: players.map((name) => ({
      name, initial: name.slice(0, 1).toUpperCase(), avatar: avatars[name] ?? null, hue: hue(name),
    })),
    line: line(
      finishedAt !== null && t.sessionAdmin.finishedOn(t.date(finishedAt), finishedBy),
      far,
      deletion(t, session),
    ),
    keep,
    rows: (texts, now) => pastRows(texts, session, now),
    reopenable: (now) => reopenable(reopenUntil, now),
    keepChoice: (texts) => keepChoice(texts, keep),
    deleteQuestion: (texts) => deleteQuestion(texts, finishedAt !== null, keep),
  };
}

function pastRows(t: Texts, session: EntryData, now: number): { label: string; value: string }[] {
  const { createdAt, finishedAt, finishedBy, reopenUntil } = session;
  const s = t.sessionAdmin;
  let reopen = s.reopenNoLonger;
  if (reopenUntil === null) reopen = s.reopenNotPossible;
  else if (reopenable(reopenUntil, now)) reopen = s.reopenPossibleUntil(t.date(reopenUntil));
  const rows = [
    { label: s.finishedLabel, value: s.finishedValue(finishedAt === null ? null : t.date(finishedAt), finishedBy) },
    { label: s.reopenLabel, value: reopen },
    { label: s.deletionLabel, value: deletion(t, session) ?? s.notAutomatic },
  ];
  return createdAt === null ? rows : [{ label: s.createdLabel, value: t.date(createdAt) }, ...rows];
}

/**
 * The panel's page: the new session's once asked for, or `picked` from the route while it runs, else the newest running
 * session; `null`: none, or the sessions aren't had yet.
 */
export function managePage(picked: string | null, all: AdminOverview | null): string | null {
  if (picked === NEW_PAGE) return NEW_PAGE;
  const running = all?.running ?? [];
  return picked !== null && running.includes(picked) ? picked : (running[0] ?? null);
}

/** The panel's page of a new session; no session's ID looks like it. */
export function newPage(): string {
  return NEW_PAGE;
}

/** The list's state of session `id`'s game server; `null`: none (yet). */
export function overviewServer(all: AdminOverview | null, id: string): GameServerState | null {
  return all?.data.sessions.find((session) => session.id === id)?.server ?? null;
}
