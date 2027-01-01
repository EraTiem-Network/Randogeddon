// The panel's sections that ask by themselves (the spoiler log's run, the logic, the Minecraft servers) and the files
import { LOGIC_STATUSES, type LogicStatus, MINECRAFT_STATUSES, type MinecraftStatus } from '../codes.ts';
import { colour, type ColourName, hue } from '../colours.ts';
import { slotFilePath, type SlotFiles } from '../dashboard/connection.ts';
import type { Summary } from '../dashboard/summary.ts';
import { body, boolean, decode, type Decoded, integer, list, nullable, object, oneOf, or, string } from '../json.ts';
import { dotSegment, pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import { managePath } from './common.ts';

/** A section's state: its line, after a dot or an arc going round (`working`), and a pill. */
export interface StateLine {
  text: string;
  color: string;
  dot: string | null;
  working: boolean;
  pill: string | null;
}

function stateLine(text: string, color: ColourName, rest: Partial<StateLine> = {}): StateLine {
  return { text, color: colour(color), dot: null, working: false, pill: null, ...rest };
}

const spoilerProgress = object({
  level: integer,
  /** The level it works at, and with how much of a core. */
  running: nullable(integer),
  cpu: nullable(integer),
  /** Why it goes no further. */
  stopped: nullable(string),
  paused: or(boolean, false),
});

/** `GET …/{manage|support}/spoiler-run`: the spoiler log completed in the background. */
export interface SpoilerRun {
  /** `false`: no run (it is complete). */
  known: boolean;
  level(t: Texts): string;
  line(t: Texts): StateLine | null;
  /** Stopped, and tried again from `base` (`manage`; support looks on). */
  retry(base: string): boolean;
}

export function decodeSpoilerRun(json: string): SpoilerRun | null {
  const view = decode(object({ progress: nullable(spoilerProgress) }), json);
  if (!view) return null;
  const { progress } = view;
  return {
    known: progress !== null,
    level: (t) => (progress ? t.sessionAdmin.spoilerLevel(progress.level) : ''),
    line: (t) => progress && spoilerLine(t, progress),
    retry: (base) => base === 'manage' && progress !== null && progress.stopped !== null,
  };
}

function spoilerLine({ sessionAdmin: s }: Texts, progress: Decoded<typeof spoilerProgress>): StateLine {
  const { level, running, cpu, stopped, paused } = progress;
  if (stopped !== null) return stateLine(s.spoilerStopped(level, stopped), 'trap');
  if (paused) return stateLine(s.spoilerPaused, 'muted');
  if (running === null) return stateLine(s.spoilerWaiting, 'muted');
  const pill = cpu === null ? s.generationWorking : s.generationWorkingCpu(cpu);
  return stateLine(s.spoilerWorking(running), 'text', { working: true, pill });
}

const LOGIC_DOTS: Record<LogicStatus, ColourName> = { starting: 'ok', running: 'ok', stopped: 'muted', failed: 'trap' };

/** `GET …/manage/logic`. */
export interface LogicState {
  /** `false`: the session can have none. */
  known: boolean;
  line(t: Texts): StateLine | null;
  /** It can be built again (not while it is being built). */
  rebuild: boolean;
  failed: boolean;
}

export function decodeLogicState(json: string): LogicState | null {
  const logic = object({ status: oneOf(LOGIC_STATUSES), problem: nullable(string) });
  const view = decode(object({ progress: nullable(logic) }), json);
  if (!view) return null;
  const { progress } = view;
  return {
    known: progress !== null,
    line(t) {
      if (!progress) return null;
      const { status, problem } = progress;
      const rest = { dot: colour(LOGIC_DOTS[status]), working: status === 'starting' };
      return stateLine(t.sessionAdmin.logicState(status, problem), status === 'failed' ? 'trap' : 'text', rest);
    },
    rebuild: progress !== null && progress.status !== 'starting',
    failed: progress?.status === 'failed',
  };
}

/**
 * The slots whose logic doesn't fit the seed, each with the reason where there is one (left empty for whoever may not
 * read it); `null`: every one fits.
 */
export function logicMismatchWarning(t: Texts, summary: Summary | null): string | null {
  const lines = (summary?.data.players ?? []).flatMap(({ name, logicMismatch: why }) =>
    why === null ? [] : [why === '' ? `• ${name}` : `• ${name}: ${why}`],
  );
  return lines.length === 0 ? null : [t.sessionAdmin.logicMismatches(lines.length), ...lines].join('\n');
}

const minecraftServer = object({
  slot: string,
  status: oneOf(MINECRAFT_STATUSES),
  players: or(list(string), []),
  problem: nullable(string),
  /** Randogeddon runs it; else its Session-Managers do. */
  direct: or(boolean, false),
});
type MinecraftServer = Decoded<typeof minecraftServer>;

const MINECRAFT_DOTS: Record<MinecraftStatus, ColourName> = {
  asleep: 'muted', starting: 'ok', running: 'ok', crashed: 'trap',
};

export interface MinecraftRow {
  slot: string;
  dot: string;
  working: boolean;
  line: string;
  lineColor: string;
  problem: string | null;
}

/** A Minecraft server's button: its request (`POST`), and whether its success takes the server's last problem away. */
export interface MinecraftButton {
  action: 'dont_host' | 'host_here' | 'start' | 'stop';
  label: string;
  path: string;
  body: string | null;
  clears: boolean;
}

/** `GET …/manage/minecraft`: the session's hosted Minecraft servers. */
export interface Minecraft {
  slots: string[];
  /** This server can host them. */
  hosting: boolean;
  rows(t: Texts): MinecraftRow[];
  /** The servers whose logs show: the ones here, to Administrators. */
  logSlots(administrator: boolean): string[];
  /** Slot `slot`'s server's buttons in session `id`. */
  buttons(t: Texts, id: string, slot: string, administrator: boolean): MinecraftButton[];
}

export function decodeMinecraft(json: string): Minecraft | null {
  const view = decode(object({ servers: or(list(minecraftServer), []), hosting: or(boolean, false) }), json);
  if (!view) return null;
  const { servers, hosting } = view;
  return {
    slots: servers.map(({ slot }) => slot),
    hosting,
    rows: (t) => servers.map((server) => minecraftRow(t, server)),
    logSlots: (administrator) => (administrator ? servers.filter(({ direct }) => direct).map(({ slot }) => slot) : []),
    buttons(t, id, slot, administrator) {
      const server = servers.find((one) => one.slot === slot);
      return server ? minecraftButtons(t, id, server, hosting, administrator) : [];
    },
  };
}

function minecraftRow({ sessionAdmin: s }: Texts, server: MinecraftServer): MinecraftRow {
  const { slot, status, players, problem, direct } = server;
  return {
    slot,
    dot: colour(MINECRAFT_DOTS[status]),
    working: status === 'starting',
    line: direct ? s.minecraftState(status, players.join(', ')) : s.minecraftNotDirect,
    lineColor: colour(direct && status === 'crashed' ? 'trap' : 'muted'),
    problem,
  };
}

function minecraftButtons(
  { sessionAdmin: s }: Texts,
  id: string,
  { slot, status, direct }: MinecraftServer,
  hosting: boolean,
  administrator: boolean,
): MinecraftButton[] {
  if (dotSegment(slot)) return [];
  const path = (verb: string) => managePath(id, `manage/minecraft/${pathSegment(slot)}/${verb}`);
  const host = { path: path('direct'), body: body({ direct: !direct }), clears: true };
  if (!direct) return administrator ? [{ action: 'host_here', label: s.minecraftHostHere, ...host }] : [];
  const buttons: MinecraftButton[] = [{ action: 'dont_host', label: s.minecraftDontHost, ...host }];
  if (!hosting) return buttons;
  if (status === 'asleep' || status === 'crashed') {
    buttons.push({ action: 'start', label: s.minecraftStart, path: path('start'), body: null, clears: true });
  } else {
    buttons.push({ action: 'stop', label: s.minecraftStop, path: path('stop'), body: null, clears: false });
  }
  return buttons;
}

/** A seed's file: its slot's pill, its download (`null`: none by its name). */
export interface PatchFile {
  slot: string;
  hue: string;
  name: string;
  size: string;
  path: string | null;
}

export function patchFiles(t: Texts, id: string, { files }: SlotFiles): PatchFile[] {
  return files.map(({ name, slot, slotName, size }) => ({
    slot: slotName ?? t.sessionAdmin.slotNumber(slot),
    hue: hue(slotName ?? name),
    name,
    size: t.fileSize(size),
    path: slotFilePath(id, name),
  }));
}

/** `…` until the files are had. */
export function patchFilesSubtitle(t: Texts, files: SlotFiles | null): string {
  return files ? t.sessionAdmin.patchFilesSubtitle(files.count) : '…';
}
