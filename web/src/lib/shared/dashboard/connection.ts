// *Your connection*: the server and its copy menu, the user's slot with its password and files, and Randogeddon Bridge
import type { SessionRole } from '../codes.ts';
import { hue } from '../colours.ts';
import { initials } from '../game-chips.ts';
import { boolean, decode, type Decoded, integer, list, nullable, object, or, string } from '../json.ts';
import { dotSegment, pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import type { SlotData } from './models.ts';
import { type Pill, pill } from './parts.ts';
import { shortSlotName } from './people.ts';
import type { Summary } from './summary.ts';

/** A link of a menu or a row of buttons: what it says and where it goes (or what it copies). */
export interface Link {
  label: string;
  target: string;
}

const mySlot = object({
  name: string,
  game: string,
  password: string,
  /** Its patch files are for its players; all of it for its Session-Managers. */
  hosted: or(boolean, false),
  /** Its key isn't found yet: no password until then. */
  locked: or(boolean, false),
  tunnel: or(string, ''),
});
type MySlot = Decoded<typeof mySlot>;

const sessionConnection = object({ server: string, slots: or(list(mySlot), []) });

/** `GET /api/sessions/{id}/connection`: where game clients connect, the user's slots with their passwords. */
export interface SessionConnection {
  server: string;
  /** The slots' names (a choice is kept by its name). */
  slots: string[];
  data: Decoded<typeof sessionConnection>;
}

export function decodeConnection(json: string): SessionConnection | null {
  const data = decode(sessionConnection, json);
  return data && { server: data.server, slots: data.slots.map(({ name }) => name), data };
}

const slotFile = object({
  name: string,
  slot: integer,
  size: or(integer, 0),
  slotName: nullable(string),
  game: nullable(string),
});

/** `GET /api/sessions/{id}/files`: the seed's files the user may download. */
export interface SlotFiles {
  count: number;
  files: Decoded<typeof slotFile>[];
}

export function decodeSlotFiles(json: string): SlotFiles | null {
  const files = decode(object({ files: or(list(slotFile), []) }), json)?.files;
  return files ? { count: files.length, files } : null;
}

/** One of the slot's files; `path` `null`: it can't be asked for by its name. */
export interface SlotFile {
  name: string;
  size: string;
  path: string | null;
}

/** The slot shown: its name and password where `fields`, its note (a warning where `warn`), its files. */
export interface ConnectionSlot {
  name: string;
  game: string;
  initials: string;
  hue: string;
  /** Empty: none. */
  password: string;
  note: string | null;
  warn: boolean;
  fields: boolean;
  /** `null`: no files' part. */
  files: SlotFile[] | null;
}

/** A slot in the choice: its name, its short name, its game with its chip. */
export interface SlotChoice {
  value: string;
  label: string;
  detail: string;
  initials: string;
  hue: string;
}

export interface ConnectionCard {
  subtitle: string;
  role: Pill | null;
  server: string;
  /** The server's copy menu: as shown, its host, its port, as a `wss://` address. */
  copies: Link[];
  /** What it says in place of a slot. */
  note: string | null;
  /** More than one slot: the choice of them. */
  choices: SlotChoice[] | null;
  slot: ConnectionSlot | null;
  /** The bridge's part shows: for who plays. */
  bridge: boolean;
}

/**
 * *Your connection* for `name` in session `id`: `connection` and `files` (`null`: not had yet), `mine`: they play in
 * it, `role` (`null`: an Administrator without one), the slot `picked` (`null`: the one played last).
 */
export function connectionCard(
  t: Texts,
  name: string,
  id: string,
  connection: SessionConnection | null,
  files: SlotFiles | null,
  summary: Summary,
  mine: boolean,
  role: string | null | undefined,
  picked: string | null,
): ConnectionCard {
  const c = t.connection;
  const slots = connection?.data.slots ?? [];
  const shown = shownSlot(slots, summary.data.players, picked);
  const note = instead(t, mine, role, slots, shown);
  return {
    subtitle: c.loggedInAs(name),
    role: rolePill(t, role as SessionRole | null),
    server: connection?.server ?? '…',
    copies: connection ? serverCopies(t, connection.server) : [],
    note,
    choices:
      note !== null || slots.length <= 1
        ? null
        : slots.map(({ name: value, game }) => ({
            value, label: shortSlotName(value, name), detail: game, initials: initials(game), hue: hue(game),
          })),
    slot: shown && note === null ? connectionSlot(t, shown, mine, files, id) : null,
    bridge: mine,
  };
}

/** The slot `picked`, else the one played last (online now first), a hosted one only if there is nothing else. */
function shownSlot(slots: MySlot[], players: SlotData[], picked: string | null): MySlot | null {
  const chosen = slots.find(({ name }) => name === picked);
  if (chosen) return chosen;
  const lastPlayed = ({ name }: MySlot) => {
    const world = players.findLast((one) => one.name === name);
    if (!world) return -1;
    return world.online ? Infinity : (world.lastActivity ?? 0);
  };
  const own = slots.filter(({ hosted }) => !hosted);
  const [first, ...others] = own.length > 0 ? own : slots;
  if (!first) return null;
  return others.reduce((best, one) => (lastPlayed(one) > lastPlayed(best) ? one : best), first);
}

/** To someone who doesn't play (without a hosted slot), or before the slots are known; `null`: a slot shows. */
function instead(
  t: Texts,
  mine: boolean,
  role: string | null | undefined,
  slots: MySlot[],
  shown: MySlot | null,
): string | null {
  const c = t.connection;
  if (!mine && !slots.some(({ hosted }) => hosted)) {
    if (role === 'watcher') return c.watcherNote;
    return role === 'support' ? c.supportNote : c.notPlaying;
  }
  return shown ? null : c.slotsAppear;
}

function rolePill({ connection: c }: Texts, role: SessionRole | null | undefined): Pill | null {
  if (role === 'watcher') return pill(c.watching, 'muted');
  if (role === 'support') return pill(c.support, 'useful');
  return role === 'manager' ? pill(c.sessionManager, 'accent') : null;
}

/** `server`: `host:port`, or a local address with its scheme and path (`ws://localhost:38281/<id>`). */
function serverCopies({ connection: c }: Texts, server: string): Link[] {
  const at = server.indexOf('://');
  const scheme = at < 0 ? null : server.slice(0, at);
  const [hostPort] = (at < 0 ? server : server.slice(at + 3)).split('/') as [string];
  const colon = hostPort.indexOf(':');
  const host = colon < 0 ? hostPort : hostPort.slice(0, colon);
  const port = (colon < 0 ? '' : hostPort.slice(colon + 1)) || (scheme === 'ws' ? '80' : '443');
  return [
    { label: c.copyAsShown, target: server },
    { label: c.copyHost, target: host },
    { label: c.copyPort, target: port },
    { label: c.copyWss, target: scheme === null ? `wss://${server}` : server },
  ];
}

function connectionSlot(t: Texts, slot: MySlot, mine: boolean, all: SlotFiles | null, id: string): ConnectionSlot {
  const { name, game, password, hosted, locked } = slot;
  const c = t.connection;
  let note: string | null = null;
  if (locked) note = c.lockedNote;
  else if (hosted) note = password === '' ? c.hostedNote : c.hostedManagerNote;
  return {
    name, game, password, note,
    initials: initials(game),
    hue: hue(game),
    warn: locked,
    fields: !locked && (!hosted || password !== ''),
    // A locked slot's files wait for its key, like its password
    files: (mine || hosted) && !locked ? filesOf(t, name, all, id) : null,
  };
}

function filesOf(t: Texts, slot: string, all: SlotFiles | null, id: string): SlotFile[] {
  return (all?.files ?? [])
    .filter(({ slotName }) => slotName === slot)
    .map(({ name, size }) => ({
      name,
      size: t.fileSize(size),
      path: slotFilePath(id, name),
    }));
}

/** The download of session `id`'s slot file `name`; `null`: it can't be asked for by that name. */
export function slotFilePath(id: string, name: string): string | null {
  return dotSegment(name) ? null : `/api/sessions/${pathSegment(id)}/files/${pathSegment(name)}`;
}

const bridgeDownloads = object({
  version: nullable(string),
  downloads: or(list(object({ os: string, arch: string, file: string, bytes: integer })), []),
  /** The checksums are signed. */
  signed: or(boolean, false),
});
/** `GET /downloads/bridge`: what the dashboard offers of the bridge. */
export type BridgeDownloads = Decoded<typeof bridgeDownloads>;

export function decodeBridgeDownloads(json: string): BridgeDownloads | null {
  return decode(bridgeDownloads, json);
}

/** A system's row of the downloads: its name and its builds, x86 first. */
export interface BridgeRow {
  system: string;
  builds: Link[];
}

export interface BridgeView {
  /** There are some. */
  shown: boolean;
  heading: string;
  rows: BridgeRow[];
  /** What to check them by. */
  checks: Link[];
  /** The signing key's fingerprint. */
  fingerprint: string;
}

/**
 * The fingerprint of the key that signs the bridge's checksums (bridge/signing-key.pub), as `ssh-keygen -l` shows it:
 * from this build, not from the tracker that serves the downloads and the key beside them.
 */
const FINGERPRINT = 'SHA256:Y/hZRRTeTgoizXJ9CVzWCpIcr3RISfCy+STg3hp+v6w';
/** The systems, and what their processors are called there. */
const SYSTEMS = [
  { os: 'windows', system: 'Windows', arm: 'ARM64', x86: 'x86_64' },
  { os: 'macos', system: 'macOS', arm: 'Apple Silicon', x86: 'Intel' },
  { os: 'linux', system: 'Linux', arm: 'ARM64', x86: 'x86_64' },
];

export function bridgeView({ version, downloads, signed }: BridgeDownloads, t: Texts): BridgeView {
  const c = t.connection;
  const link = (label: string, file: string): Link => ({ label, target: `/downloads/bridge/${file}` });
  const rows = SYSTEMS.map(({ os, system, arm, x86 }) => {
    const own = downloads.filter((one) => one.os === os);
    const sorted = [...own.filter(({ arch }) => arch === 'amd64'), ...own.filter(({ arch }) => arch !== 'amd64')];
    return { system, builds: sorted.map(({ arch, file }) => link(arch === 'arm64' ? arm : x86, file)) };
  });
  const checks = [link(c.checksums, 'SHA256SUMS')];
  if (signed) checks.push(link(c.signature, 'SHA256SUMS.sig'), link(c.signingKey, 'signing-key.pub'));
  return {
    shown: downloads.length > 0,
    heading: c.downloads(version ?? ''),
    rows: rows.filter(({ builds }) => builds.length > 0),
    checks,
    fingerprint: FINGERPRINT,
  };
}

/** A title and its text. */
export interface TipPart {
  name: string;
  meaning: string;
}

/** The bridge's ⓘ: what it is, what it does, how to use it, then starting it on each system. */
export function bridgeTip({ connection: c }: Texts): TipPart[] {
  return [
    { name: c.bridgeWhatTitle, meaning: c.bridgeWhat },
    { name: c.bridgeDoesTitle, meaning: c.bridgeDoes },
    { name: c.bridgeHowTitle, meaning: c.bridgeHow },
    { name: 'Windows', meaning: c.bridgeWindows },
    { name: 'macOS', meaning: c.bridgeMacos },
    { name: 'Linux', meaning: c.bridgeLinux },
  ];
}

/** A new bridge key (`POST /api/account/bridge-keys`), shown once: the key, and until when it works. */
export interface NewBridgeKey {
  key: string;
  line(t: Texts): string;
}

export function decodeBridgeKey(json: string): NewBridgeKey | null {
  const made = decode(object({ key: string, expiresAt: integer }), json);
  return made && { key: made.key, line: (t) => t.connection.keyMade(t.date(made.expiresAt)) };
}
