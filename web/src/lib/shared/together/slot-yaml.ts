// A player YAML beside the form: options written into its text, everything else (comments, what the form can't show) as
// it is, and read out of it. Only what such files use of YAML; where that isn't enough the text stays alone
import type { GameGuide, GameOption } from '../games/games.ts';
import { type OptionValue, RANGE_DRAWS, type SlotForm, slotYaml, valueOf, withOption } from './slot-form.ts';

/** `key: inline` at `indent`; with its lines up to `end` (not included). */
interface Entry {
  at: number;
  end: number;
  indent: number;
  key: string;
  inline: string;
}

const KEY = /^( *)(?:"((?:[^"\\]|\\.)*)"|'((?:[^']|'')*)'|([^\s#'"].*?)) *:(?: +(.*)|)$/;
const indentOf = (line: string) => line.length - line.trimStart().length;
const isNothing = (line: string) => /^\s*(#.*)?$/.test(line);
const linesOf = (text: string) => text.replaceAll('\r\n', '\n').split('\n');

/** The entries at `indent` from line `from` to `to`. */
function entriesOf(lines: string[], from: number, to: number, indent: number): Entry[] {
  const entries: Entry[] = [];
  for (let at = from; at < to; at++) {
    const line = lines[at]!;
    const found = isNothing(line) || indentOf(line) !== indent ? null : KEY.exec(line);
    if (!found) continue;
    const [, , double, single, plain, inline = ''] = found;
    const key = double !== undefined ? unescaped(double) : (single?.replaceAll("''", "'") ?? plain!);
    let end = at + 1;
    const inside = (one: string) => indentOf(one) > indent || /^ *-( |$)/.test(one);
    while (end < to && (isNothing(lines[end]!) || inside(lines[end]!))) end++;
    // Blank lines and comments before the next entry are that one's
    while (end > at + 1 && isNothing(lines[end - 1]!) && !(lines[end - 1]!.trim() && indentOf(lines[end - 1]!) > indent)) {
      end--;
    }
    entries.push({ at, end, indent, key, inline: withoutComment(inline) });
  }
  return entries;
}

function unescaped(text: string): string {
  try {
    return JSON.parse(`"${text}"`) as string;
  } catch {
    return text;
  }
}

/** Without the comment after a value. */
function withoutComment(text: string): string {
  const quoted = /^("(?:[^"\\]|\\.)*"|'(?:[^']|'')*')/.exec(text)?.[0];
  return quoted ?? text.replace(/(^|\s)#.*$/, '').trim();
}

/** The YAML's lines, its game and that game's options; `null`: not the plain blocks a player YAML has. */
function parts(text: string) {
  const lines = linesOf(text);
  const top = entriesOf(lines, 0, lines.length, 0);
  const named = (key: string) => top.find((entry) => entry.key === key);
  const games = named('game');
  const game = games && single(valueIn(lines, games, 'pick'));
  const start = lines.findIndex((line) => !isNothing(line));
  // Several players in one file
  if (!game || lines.some((line, at) => at > start && /^---/.test(line))) return null;
  const block = named(game);
  if (block && !['', '{}'].includes(block.inline)) return null;
  const first = block && lines.slice(block.at + 1, block.end).find((line) => !isNothing(line));
  const indent = first === undefined ? 2 : indentOf(first);
  const options = block ? entriesOf(lines, block.at + 1, block.end, indent) : [];
  return { lines, game, name: named('name'), block, indent, options };
}

/** An entry with its value now `value`, its comments kept above it. */
function written(lines: string[], { at, end, indent }: Entry, value: string): string[] {
  const after = KEY.exec(lines[at]!)?.[5] ?? '';
  const header = lines[at]!.slice(0, lines[at]!.length - after.length).trimEnd();
  const comments = lines.slice(at + 1, end).filter((line) => line.trim().startsWith('#'));
  if (comments.length === 0) return [`${header} ${value}`];
  return [header, ...comments, `${' '.repeat(indentOf(comments[0]!) || indent + 2)}${value}`];
}

/** `text` with the player's name and `options` of its game in it; `null`: it can't be changed from here. */
export function yamlWith(text: string, name: string, options: Record<string, OptionValue>): string | null {
  const found = parts(text);
  if (!found) return null;
  let { lines } = found;
  const put = (entry: Entry, value: string) => lines.splice(entry.at, entry.end - entry.at, ...written(lines, entry, value));
  const { block, indent } = found;
  const set = new Map(Object.entries(options).map(([key, value]) => [key, JSON.stringify(value)]));
  const known = new Set(found.options.map(({ key }) => key));
  const added = [...set].filter(([key]) => !known.has(key));
  const addedLines = added.map(([key, value]) => `${' '.repeat(indent)}${JSON.stringify(key)}: ${value}`);
  const changes: { at: number; run: () => void }[] = found.options
    .filter(({ key }) => set.has(key))
    .map((entry) => ({ at: entry.at, run: () => put(entry, set.get(entry.key)!) }));
  if (found.name) changes.push({ at: found.name.at, run: () => put(found.name!, JSON.stringify(name)) });
  if (block && added.length > 0) {
    changes.push({ at: block.end, run: () => lines.splice(block.end, 0, ...addedLines) });
    if (block.inline !== '') changes.push({ at: block.at, run: () => (lines[block.at] = `${JSON.stringify(block.key)}:`) });
  }
  // From the end, so the lines before keep their places
  for (const { run } of changes.toSorted((a, b) => b.at - a.at)) run();
  if (!found.name) lines = [`name: ${JSON.stringify(name)}`, ...lines];
  if (!block && added.length > 0) {
    lines = [...lines.join('\n').trimEnd().split('\n'), `${JSON.stringify(found.game)}:`, ...addedLines, ''];
  }
  return lines.join('\n');
}

/** What the YAML view shows for a form: the game's `template` with the form's values, else the bare YAML. */
export function formYaml(form: SlotForm, template: string): string {
  return (template === '' ? null : yamlWith(template, form.name.trim(), form.options)) ?? slotYaml(form);
}

/** What `next` changed of `form`, as the YAML has to say it: an option back at its default too. */
export function changedOptions(form: SlotForm, next: SlotForm, guide: GameGuide): Record<string, OptionValue> {
  const all = guide.groups.flatMap(({ options }) => options);
  const differ = all.filter((one) => JSON.stringify(valueOf(form, one)) !== JSON.stringify(valueOf(next, one)));
  return Object.fromEntries(differ.map((one) => [one.name, valueOf(next, one)]));
}

/** The game and the player's name (`null`: none) of a YAML; `null`: none the form can show. */
export function yamlHead(text: string): { game: string; name: string | null } | null {
  const found = parts(text);
  return found && { game: found.game, name: found.name ? single(valueIn(found.lines, found.name, 'pick')) : null };
}

/** The lines that say `option` in `found`, without comments; `undefined`: none. */
function said(found: ReturnType<typeof parts>, option: string): string | undefined {
  const entry = found?.options.find(({ key }) => key === option);
  const own = entry && found!.lines.slice(entry.at + 1, entry.end).filter((line) => !isNothing(line));
  return own && [entry.inline, ...own.map((line) => line.trim())].join('\n').trim();
}

/**
 * A YAML as a form, and the options it sets in a way the form can't show (left as the template has them, they are no
 * news); `null`: not as a form at all.
 */
export function yamlForm(text: string, guide: GameGuide): { form: SlotForm; unshown: string[] } | null {
  const found = parts(text);
  const head = yamlHead(text);
  if (!found || head?.game !== guide.game) return null;
  let form: SlotForm = { name: head.name ?? '', game: found.game, options: {} };
  const unshown: string[] = [];
  const template = parts(guide.template);
  for (const option of guide.groups.flatMap(({ options }) => options)) {
    const entry = found.options.find(({ key }) => key === option.name);
    const value = entry && read(option, valueIn(found.lines, entry, option.kind));
    if (entry && value === undefined) {
      if (said(found, option.name) !== said(template, option.name)) unshown.push(option.name);
    } else if (value !== undefined) form = withOption(form, option, value);
  }
  return { form, unshown };
}

/** A value as its text says it: plain and quoted ones apart, a list, pairs by their names. */
type Raw = { text: string; quoted: boolean };
type Read = Raw | Raw[] | Record<string, Raw> | null;

const isRaw = (value: Read | undefined): value is Raw =>
  typeof value === 'object' && value !== null && !Array.isArray(value) && typeof value.text === 'string';

function raw(text: string): Raw {
  const inner = text.slice(1, -1);
  if (/^".*"$/.test(text)) return { text: unescaped(inner), quoted: true };
  if (/^'.*'$/.test(text)) return { text: inner.replaceAll("''", "'"), quoted: true };
  return { text, quoted: false };
}

/** The parts of a list or of pairs on one line; `null`: nested ones. */
function flow(text: string): string[] | null {
  const inner = text.slice(1, -1).trim();
  if (inner === '') return [];
  const found = inner.match(/(?:"(?:[^"\\]|\\.)*"|'(?:[^']|'')*'|[^,"'[\]{}])+/g) ?? [];
  return found.join(',') === inner ? found.map((one) => one.trim()) : null;
}

/** The value of `entry`; weights count as the one that is certain. `null`: none, or none that is certain. */
function valueIn(lines: string[], entry: Entry, kind: string): Read {
  const own = lines.slice(entry.at + 1, entry.end).filter((line) => !isNothing(line));
  const one = entry.inline !== '' ? entry.inline : own.length === 1 ? withoutComment(own[0]!.trim()) : '';
  if (entry.inline !== '' && own.length > 0) return null;
  if (/^\[.*\]$/.test(one)) return flow(one)?.map(raw) ?? null;
  const pair = (text: string): [string, Raw] | null => {
    const found = KEY.exec(text.trim()) ?? /^()(?:"((?:[^"\\]|\\.)*)"|'((?:[^']|'')*)'|([^:]+)):()(.*)$/.exec(text.trim());
    if (!found) return null;
    const key = found[2] !== undefined ? unescaped(found[2]) : (found[3]?.replaceAll("''", "'") ?? found[4]!);
    return [key, raw(withoutComment(found.at(-1)?.trim() ?? ''))];
  };
  if (/^\{.*\}$/.test(one)) return pairs(flow(one)?.map(pair) ?? [null], kind);
  if (own.length > 0 && own.every((line) => /^ *- /.test(line))) {
    return own.map((line) => raw(withoutComment(line.replace(/^ *- +/, '').trim())));
  }
  if (own.length > 0 && own.every((line) => KEY.test(line) && indentOf(line) === indentOf(own[0]!))) {
    return pairs(own.map(pair), kind);
  }
  return one === '' || /^[&*!|>]/.test(one) ? null : raw(one);
}

function pairs(found: ([string, Raw] | null)[], kind: string): Read {
  if (found.some((one) => one === null)) return null;
  const all = found as [string, Raw][];
  if (kind === 'dict') return Object.fromEntries(all);
  const likely = all.filter(([, { text }]) => text !== '0');
  return likely.length === 1 ? { text: likely[0]![0], quoted: false } : null;
}

const single = (value: Read): string | null => (isRaw(value) ? value.text : null);

const plainOf = ({ text, quoted }: Raw): string | number | boolean => {
  // With zeros before it (a colour's `000808`) a text
  if (quoted) return text;
  if (/^-?(0|[1-9]\d*)$/.test(text)) return Number(text);
  return /^(true|false)$/i.test(text) ? text.toLowerCase() === 'true' : text;
};

/** What `option` is by `value`; `undefined`: the form can't show it. */
function read(option: GameOption, value: Read): OptionValue | undefined {
  if (Array.isArray(value)) {
    return option.kind === 'set' || option.kind === 'list' ? value.map(plainOf) : undefined;
  }
  if (!isRaw(value)) {
    const nested = value !== null && Object.values(value).some((one) => !one.quoted && /^[[{]/.test(one.text));
    return option.kind !== 'dict' || value === null || nested
      ? undefined
      : Object.fromEntries(Object.entries(value).map(([key, one]) => [key, plainOf(one)]));
  }
  const { text } = value;
  switch (option.kind) {
    case 'toggle':
      if (/^(true|yes|on|1)$/i.test(text)) return true;
      if (/^(false|no|off|0)$/i.test(text)) return false;
      return text === 'random' ? text : undefined;
    case 'choice':
      return option.values.includes(text) || text === 'random' ? text : undefined;
    case 'range': {
      const number = /^-?\d+$/.test(text) ? Number(text) : NaN;
      if (number >= (option.from ?? 0) && number <= (option.to ?? 0)) return number;
      // Its default's name is its default
      if (Object.hasOwn(option.named, text) && option.named[text] === option.default) return option.named[text];
      return Object.hasOwn(option.named, text) || RANGE_DRAWS.some((one) => one === text) ? text : undefined;
    }
    case 'text':
    case 'text_choice':
      return text;
    default:
      return undefined;
  }
}
