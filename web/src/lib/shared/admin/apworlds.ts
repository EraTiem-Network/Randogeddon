// The APWorlds' section: per Archipelago release of the gateway its games, the upload in as few requests as the size
// allows (what would replace something is asked first), a try of another release's APWorld, the removal of uploaded
// ones; and an upload's pills, which every card's uploads share
import { GAME_SOURCES } from '../codes.ts';
import { colour, type ColourName } from '../colours.ts';
import { body, boolean, decode, type Decoded, integer, list, nullable, object, oneOf, or, string } from '../json.ts';
import type { Texts } from '../texts/index.ts';

const apworldFile = object({
  file: string,
  release: string,
  source: oneOf(GAME_SOURCES),
  /** Copied from the library of this release: not tested with `release`. */
  from: nullable(string),
  size: or(integer, 0),
  /** Its game, its own version, the oldest Archipelago release it needs. */
  game: nullable(string),
  version: nullable(string),
  minimumAp: nullable(string),
});
type ApworldFile = Decoded<typeof apworldFile>;

const archipelagoInfo = object({
  /** Newest first. */
  releases: or(
    list(
      object({
        version: string,
        games: or(list(
          object({
            game: string,
            source: oneOf(GAME_SOURCES),
            apworld: nullable(string),
            /** The file (a ROM) the gateway lacks to generate it. */
            needsFile: nullable(string),
          }),
        ), []),
        /** The APWorlds that didn't load, and why. */
        failed: or(list(object({ name: string, reason: string })), []),
        /** The games couldn't be listed. */
        error: nullable(string),
      }),
    ),
    [],
  ),
  apworlds: or(list(apworldFile), []),
  /** The ones an upload replaced, still kept. */
  versions: or(
    list(
      object({
        file: string,
        release: string,
        hash: string,
        game: nullable(string),
        version: nullable(string),
        size: or(integer, 0),
        sessions: or(list(string), []),
      }),
    ),
    [],
  ),
});

/** `GET /api/admin/apworlds`: the gateway's releases and their libraries. */
export interface ArchipelagoInfo extends Decoded<typeof archipelagoInfo> {
  /** It has no release at all. */
  empty: boolean;
}

export function decodeArchipelagoInfo(json: string): ArchipelagoInfo | null {
  const info = decode(archipelagoInfo, json);
  return info && { ...info, empty: info.releases.length === 0 };
}

/** A release's pill: its version, whether it is the one shown. */
export interface ReleasePill {
  version: string;
  on: boolean;
}

/** One game, or one APWorld of the library with its games, as a chip. */
export interface ApworldChip {
  /** Its key in the list: the file, else the bundled game. */
  key: string;
  title: string;
  /** The APWorld's name; `null`: a bundled game. */
  file: string | null;
  /** By where it comes from. */
  color: string;
  version: string | null;
  tip: string | null;
  /** It can be picked while removing. */
  uploaded: boolean;
}

/** Another release's uploaded file to try with the one shown. */
export interface OtherApworld {
  file: string;
  line: string;
  /** The request that tries it with `release`. */
  tryBody(release: string): string;
}

/** An older version still kept. */
export interface OlderVersion {
  hash: string;
  title: string;
  line: string;
  /** No session uses it. */
  removable: boolean;
}

/** The release shown and its games. */
export interface ReleaseView {
  version: string;
  error: string | null;
  pills: ReleasePill[];
  heading: string;
  /** Bundled and custom together, by name. */
  chips: ApworldChip[];
  /** The custom games are shown and there are none. */
  noneYet: boolean;
  /** Its uploaded files' names. */
  uploaded: string[];
  failed: string[];
  /** The games that can't be generated for want of a file, in one line; `null`: none. */
  needsFile: string | null;
  others: OtherApworld[];
  older: OlderVersion[];
}

/**
 * The release `shown` (its version; else the newest), its games narrowed to `source` (`bundled`, `custom`, else all)
 * and to `filter`; `null`: there is none.
 */
export function releaseView(
  t: Texts,
  info: ArchipelagoInfo,
  shown: string | null,
  filter: string,
  source: string,
): ReleaseView | null {
  const release = info.releases.find(({ version }) => version === shown) ?? info.releases[0];
  if (!release) return null;
  const own = info.apworlds.filter((file) => file.release === release.version);

  // Uploaded for another release and not in this one's library yet, each once
  const others = new Map<string, ApworldFile>();
  for (const file of info.apworlds) {
    if (file.release === release.version || file.source !== 'uploaded' || others.has(file.file)) continue;
    if (!own.some((one) => one.file === file.file)) others.set(file.file, file);
  }

  const bundled = release.games.filter((game) => game.source === 'bundled').map(({ game }) => bundledChip(game));
  const custom = own.map((file) =>
    apworldChip(t, file, release.games.filter((game) => game.apworld === file.file).map(({ game }) => game)),
  );
  const without = release.games
    .filter(({ needsFile }) => needsFile !== null)
    .map(({ game, needsFile }) => `${game} (${needsFile})`);
  const q = filter.trim().toLowerCase();
  const sortKey = (chip: ApworldChip) => chip.title.toLowerCase();
  const chips = [...(source === 'custom' ? [] : bundled), ...(source === 'bundled' ? [] : custom)]
    .filter(({ title, file }) => title.toLowerCase().includes(q) || file?.toLowerCase().includes(q))
    .sort((a, b) => (sortKey(a) < sortKey(b) ? -1 : sortKey(a) > sortKey(b) ? 1 : 0));

  return {
    version: release.version,
    error: release.error,
    pills: info.releases.map(({ version }) => ({ version, on: version === release.version })),
    heading: t.apworlds.supportedGames(release.games.length),
    chips,
    noneYet: own.length === 0 && source === 'custom',
    uploaded: own.filter((file) => file.source === 'uploaded').map(({ file }) => file),
    failed: release.failed.map(({ name, reason }) => t.apworlds.didntLoad(name, reason)),
    needsFile: without.length === 0 ? null : t.apworlds.needsFile(without.join(', ')),
    others: [...others.values()].map((file) => ({
      file: file.file,
      line: t.apworlds.fromRelease(file.file, file.release),
      tryBody: (to) => body({ release: to, from: file.release, file: file.file }),
    })),
    older: info.versions
      .filter((one) => one.release === release.version)
      .map(({ hash, file, game, version, size, sessions }) => ({
        hash,
        title: `${game ?? file} ${version ?? `(${hash.slice(0, 7)})`}`,
        line: [
          t.fileSize(size),
          sessions.length > 0 ? t.apworlds.usedBy(sessions.join(', ')) : t.apworlds.unused,
        ].join(' · '),
        removable: sessions.length === 0,
      })),
  };
}

function bundledChip(game: string): ApworldChip {
  return {
    key: `bundled:${game}`, title: game, file: null, color: colour('muted'), version: null, tip: null, uploaded: false,
  };
}

function apworldChip(t: Texts, file: ApworldFile, games: string[]): ApworldChip {
  let color: ColourName = 'key';
  if (games.length === 0) color = 'trap';
  else if (file.source === 'manual') color = 'muted';
  else if (file.from !== null) color = 'warn';

  const tip = [`${file.file} – ${t.fileSize(file.size)}`];
  if (games.length === 0) tip.push(t.apworlds.noGame);
  if (file.from !== null) tip.push(t.apworlds.from(file.from));
  if (file.minimumAp !== null) tip.push(t.apworlds.needsAp(file.minimumAp));

  return {
    key: file.file,
    title: games.join(', ') || (file.game ?? file.file),
    file: file.file,
    color: colour(color),
    version: file.version,
    tip: tip.join('\n'),
    uploaded: file.source === 'uploaded',
  };
}

/** Several picked files go up in one request, up to this much base64 together (the tracker's limit for one). */
const BATCH_BASE64 = Math.trunc((64 * 1024 * 1024) / 3) * 4;

/** The picked files by the lengths of their base64 `sizes`, in as few requests as the size allows: their indexes. */
export function apworldParts(sizes: number[]): number[][] {
  const parts: number[][] = [];
  let filled = 0;
  sizes.forEach((size, i) => {
    const last = parts.at(-1);
    if (last && filled + size <= BATCH_BASE64) {
      last.push(i);
      filled += size;
    } else {
      parts.push([i]);
      filled = size;
    }
  });
  return parts;
}

/** The files `names` with their base64 `contents` for `release`'s library; `replace`: what they'd replace goes. */
export function apworldUploadBody(release: string, names: string[], contents: string[], replace: boolean): string {
  return body({ release, files: names.map((fileName, i) => ({ fileName, base64: contents[i] })), replace });
}

/** The uploaded files `names` out of `release`'s library, or the older `versions` (their hashes). */
export const apworldRemovalBody = (release: string, names: string[], versions: string[] = []) =>
  body({ release, files: names, versions });

const apworldResult = object({
  file: string,
  /** The games it adds. */
  games: or(list(string), []),
  error: nullable(string),
  /** It would replace something and wasn't added: a file of the same name, and/or the uploaded one of its game. */
  conflict: nullable(object({ sameFile: or(boolean, false), game: nullable(string), otherFile: nullable(string) })),
});

/** What an upload or a try did with one file. */
export interface ApworldResult {
  file: string;
  /** It would replace something, and wasn't added: the question's lines. */
  conflict: boolean;
  conflictLines: string[];
  /** Added or not, and what it brings or why not. */
  ok: boolean;
  line: string;
}

function resultOf(t: Texts, { file, games, error, conflict }: Decoded<typeof apworldResult>): ApworldResult {
  const conflictLines: string[] = [];
  if (conflict?.sameFile) conflictLines.push(t.apworlds.replacesFile(file));
  if (conflict && conflict.otherFile !== null) {
    conflictLines.push(t.apworlds.replacesGame(file, conflict.game ?? '', conflict.otherFile));
  }
  return {
    file,
    conflict: conflict !== null,
    conflictLines,
    ok: error === null,
    line: error === null ? t.apworlds.brings(file, games.join(', ')) : t.apworlds.notAdded(file, error),
  };
}

/** An upload's answer, one result per file, in their order. */
export function decodeApworldResults(t: Texts, json: string): ApworldResult[] | null {
  const answer = decode(object({ results: list(apworldResult) }), json);
  return answer && answer.results.map((result) => resultOf(t, result));
}

/** A try's answer. */
export function decodeApworldResult(t: Texts, json: string): ApworldResult | null {
  const result = decode(apworldResult, json);
  return result && resultOf(t, result);
}

/** How an uploaded file stands: its turn to come, checked, waiting for the answer to replace, then how it ended. */
export type UploadState = 'WAITING' | 'CHECKING' | 'ASKING' | 'ADDED' | 'SKIPPED' | 'FAILED';

const UPLOAD_COLOURS: Record<UploadState, ColourName> = {
  WAITING: 'muted', CHECKING: 'warn', ASKING: 'warn', ADDED: 'ok', SKIPPED: 'muted', FAILED: 'trap',
};

export function adminUploadPillColor(state: UploadState): string {
  return colour(UPLOAD_COLOURS[state]);
}

/** An upload's pill's tip: its `detail`, else how it stands. */
export function adminUploadPillTip(t: Texts, state: UploadState, detail: string | null | undefined): string {
  if (detail != null) return detail;
  if (state === 'WAITING') return t.apworlds.pillWaiting;
  return state === 'ASKING' ? t.apworlds.pillAsking : t.apworlds.pillChecking;
}
