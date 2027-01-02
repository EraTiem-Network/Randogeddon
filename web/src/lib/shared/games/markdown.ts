// The games' guides (Markdown, written by their worlds' authors) read into blocks the page draws itself: no HTML of
// theirs reaches it. What Archipelago's guides use: headings, paragraphs, lists in lists, code, quotes, tables, rules;
// inside them emphasis, code, links, pictures (as links: the page loads none from elsewhere). HTML tags are left out,
// their content stays; a `<port>` that is no tag stays as written. Lists may be indented less than Markdown wants.

export type Inline =
  | { kind: 'text'; text: string }
  | { kind: 'code'; text: string }
  | { kind: 'strong'; of: Inline[] }
  | { kind: 'em'; of: Inline[] }
  | { kind: 'del'; of: Inline[] }
  | { kind: 'link'; href: string; of: Inline[] }
  | { kind: 'break' };

export type Block =
  | { kind: 'heading'; level: number; slug: string; of: Inline[] }
  | { kind: 'paragraph'; of: Inline[] }
  | { kind: 'code'; text: string }
  | { kind: 'quote'; of: Block[] }
  | { kind: 'list'; start: number | null; items: Block[][] }
  | { kind: 'table'; head: Inline[][]; rows: Inline[][][] }
  | { kind: 'rule' };

/** Lists and quotes in each other deeper than this are text. */
const DEEPEST = 12;
const TAGS = new Set(
  ('a abbr b blockquote br center code dd del details div dl dt em font h1 h2 h3 h4 h5 h6 hr i img kbd li ol p ' +
    'picture pre s small source span strong sub summary sup table tbody td th thead tr u ul').split(' '),
);
const ENTITIES: Record<string, string> = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: '\u00a0' };

const FENCE = /^ {0,3}(`{3,}|~{3,})/;
const HEADING = /^ {0,3}(#{1,6})(?:\s+(.*?))?(?:\s+#+)?\s*$/;
const RULE = /^ {0,3}([-*_])(?:\s*\1){2,}\s*$/;
const ITEM = /^(\s*)([-*+]|\d{1,9}[.)])(\s+|$)/;
const QUOTE = /^ {0,3}> ?/;
const COLUMNS = /^ {0,3}\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$/;
// `(address "title")` after a link's `[label]`; the address may be in `<>`, or have a pair of brackets in it
const ADDRESS = /^\(\s*(?:<([^<>\n]*)>|((?:[^\s()\\]|\\.|\((?:[^\s()])*\))*))(?:\s+(?:"[^"]*"|'[^']*'))?\s*\)/;
const DEFINITION = /^ {0,3}\[([^\]]+)\]:\s*<?([^\s>]+)>?.*$/;

type References = Map<string, string>;

export function readMarkdown(text: string): Block[] {
  const references: References = new Map();
  const lines: string[] = [];
  let fence: string | null = null;
  const plain = text.replace(/\r\n?/g, '\n').replace(/\t/g, '    ');
  for (const line of plain.split('\n')) {
    const mark = FENCE.exec(line.trimStart())?.[1];
    if (mark && (fence === null || (mark[0] === fence[0] && mark.length >= fence.length))) {
      fence = fence === null ? mark : null;
    }
    const definition = fence === null ? DEFINITION.exec(line) : null;
    if (definition) references.set(definition[1]!.toLowerCase(), definition[2]!);
    else lines.push(line);
  }
  return blocks(lines, references, 0);
}

/** `line` goes on in `next`, only wrapped at its editor's width: long, no end of a sentence, no `name:` after it. */
const wrapped = (line: string, next: string) =>
  line.trim().length >= 50 && !/[.:!?]$/.test(line) && !/^\s*([-*+\d]|[^\s:]+( [^\s:]+){0,2}:)/.test(next);

/**
 * A text of a world's code (what an option does): its lines stay lines, but for those wrapped in the code; what is
 * indented far is no code.
 */
export function readNote(text: string): Block[] {
  const lines = text.replace(/^ {4,}(?![-*+\d])/gm, '');
  return readMarkdown(
    lines.replace(/([^\n]*\S)[ \t]*\n(?=([^\n]+))/g, (_, line: string, next: string) =>
      wrapped(line, next) ? `${line}\n` : `${line}  \n`,
    ),
  );
}

const indent = (line: string) => line.length - line.trimStart().length;
const blank = (line: string | undefined) => line === undefined || line.trim() === '';
const without = (line: string, columns: number) => line.slice(Math.min(indent(line), columns));

/** `line` begins a block of its own: it ends the paragraph before it. */
function begins(line: string): boolean {
  return FENCE.test(line) || HEADING.test(line) || RULE.test(line) || QUOTE.test(line) || ITEM.test(line);
}

function blocks(lines: string[], references: References, depth: number): Block[] {
  const found: Block[] = [];
  let at = 0;
  while (at < lines.length) {
    const line = lines[at]!;
    if (blank(line)) {
      at++;
      continue;
    }
    if (line.trimStart().startsWith('<!--')) {
      while (at < lines.length && !lines[at]!.includes('-->')) at++;
      at++;
      continue;
    }
    const fence = FENCE.exec(line)?.[1];
    if (fence) {
      const code: string[] = [];
      for (at++; at < lines.length && !lines[at]!.trimStart().startsWith(fence); at++) {
        code.push(without(lines[at]!, indent(line)));
      }
      at++;
      found.push({ kind: 'code', text: code.join('\n') });
      continue;
    }
    const heading = HEADING.exec(line);
    if (heading) {
      const of = inline(heading[2] ?? '', references);
      found.push({ kind: 'heading', level: heading[1]!.length, slug: slug(plainText(of)), of });
      at++;
      continue;
    }
    if (RULE.test(line)) {
      found.push({ kind: 'rule' });
      at++;
      continue;
    }
    if (depth < DEEPEST && QUOTE.test(line)) {
      const quoted: string[] = [];
      for (; at < lines.length && !blank(lines[at]); at++) quoted.push(lines[at]!.replace(QUOTE, ''));
      found.push({ kind: 'quote', of: blocks(quoted, references, depth + 1) });
      continue;
    }
    if (depth < DEEPEST && ITEM.test(line)) {
      const [list, end] = readList(lines, at, references, depth);
      found.push(list);
      at = end;
      continue;
    }
    if (indent(line) >= 4) {
      const code: string[] = [];
      for (; at < lines.length && (blank(lines[at]) || indent(lines[at]!) >= 4); at++) code.push(lines[at]!.slice(4));
      found.push({ kind: 'code', text: code.join('\n').trimEnd() });
      continue;
    }
    if (line.includes('|') && COLUMNS.test(lines[at + 1] ?? '') && lines[at + 1]!.includes('|')) {
      const row = (one: string) => cells(one).map((cell) => inline(cell, references));
      const rows: Inline[][][] = [];
      const head = row(line);
      for (at += 2; at < lines.length && !blank(lines[at]) && lines[at]!.includes('|'); at++) {
        rows.push(row(lines[at]!));
      }
      found.push({ kind: 'table', head, rows });
      continue;
    }
    const paragraph = [line.trimStart()];
    for (at++; at < lines.length && !blank(lines[at]) && !begins(lines[at]!); at++) {
      const under = /^ {0,3}(=+|-+)\s*$/.exec(lines[at]!);
      if (under) break;
      paragraph.push(lines[at]!.trimStart());
    }
    const under = /^ {0,3}(=|-)\1*\s*$/.exec(lines[at] ?? '');
    const of = inline(paragraph.join('\n').trimEnd(), references);
    if (under && !blank(lines[at])) {
      found.push({ kind: 'heading', level: under[1] === '=' ? 1 : 2, slug: slug(plainText(of)), of });
      at++;
    } else if (of.length > 0) {
      found.push({ kind: 'paragraph', of });
    }
  }
  return found;
}

/** The list whose first item is at line `from`, and the line after it. What is indented past a mark is in its item. */
function readList(lines: string[], from: number, references: References, depth: number): [Block, number] {
  const first = ITEM.exec(lines[from]!)!;
  const column = first[1]!.length;
  const ordered = /\d/.test(first[2]!);
  const items: Block[][] = [];
  let at = from;
  while (at < lines.length) {
    const mark = ITEM.exec(lines[at]!);
    if (!mark || mark[1]!.length > column + 1 || mark[1]!.length < column || /\d/.test(mark[2]!) !== ordered) break;
    if (RULE.test(lines[at]!)) break;
    const content = mark[0].length;
    const item = [lines[at]!.slice(content)];
    for (at++; at < lines.length; at++) {
      const line = lines[at]!;
      if (blank(line)) {
        // A blank line ends the list unless what follows is in it
        const next = lines.slice(at).find((one) => !blank(one));
        if (next === undefined || (indent(next) <= column && !ITEM.test(next))) break;
        item.push('');
      } else if (indent(line) > column + (ITEM.test(line) ? 1 : 0)) {
        item.push(without(line, content));
      } else if (begins(line) || blank(lines[at - 1])) {
        break;
      } else {
        item.push(line);
      }
    }
    items.push(blocks(item, references, depth + 1));
    while (at < lines.length && blank(lines[at])) at++;
  }
  return [{ kind: 'list', start: ordered ? Number.parseInt(first[2]!, 10) : null, items }, at];
}

function cells(row: string): string[] {
  const inner = row.trim().replace(/^\|/, '').replace(/(?<!\\)\|$/, '');
  return inner.split(/(?<!\\)\|/).map((cell) => cell.trim().replaceAll('\\|', '|'));
}

/** `text`'s inline parts; `links`: links in it are links (not inside another one). */
export function inline(text: string, references: References = new Map(), links = true): Inline[] {
  const found: Inline[] = [];
  let plain = '';
  let at = 0;
  const flush = () => {
    if (plain !== '') found.push({ kind: 'text', text: plain });
    plain = '';
  };
  const add = (one: Inline, length: number) => {
    flush();
    found.push(one);
    at += length;
  };
  const inner = (part: string, linked = links) => inline(part, references, linked);
  const addLink = (label: string, href: string, length: number) => {
    const of = inner(label, false);
    if (links) return add({ kind: 'link', href, of: of.length > 0 ? of : [{ kind: 'text', text: href }] }, length);
    flush();
    found.push(...of);
    at += length;
  };
  while (at < text.length) {
    const char = text[at]!;
    const rest = () => text.slice(at);
    if (char === '\\') {
      const next = text[at + 1];
      if (next === '\n') add({ kind: 'break' }, 2);
      else if (next !== undefined && /[!-/:-@[-`{-~]/.test(next)) {
        plain += next;
        at += 2;
      } else {
        plain += char;
        at++;
      }
    } else if (char === '\n') {
      if (/ {2,}$/.test(plain)) {
        plain = plain.trimEnd();
        add({ kind: 'break' }, 1);
      } else {
        plain += ' ';
        at++;
      }
    } else if (char === '`') {
      const mark = /^`+/.exec(rest())![0];
      const end = codeEnd(text, at + mark.length, mark.length);
      if (end < 0) {
        plain += mark;
        at += mark.length;
      } else {
        const code = text.slice(at + mark.length, end).replaceAll('\n', ' ');
        const padded = /^ .*[^ ].* $/.test(code);
        add({ kind: 'code', text: padded ? code.slice(1, -1) : code }, end + mark.length - at);
      }
    } else if (char === '<') {
      const auto = /^<((?:https?:\/\/|mailto:)[^\s<>]+)>/.exec(rest());
      const tag = /^<\/?([a-zA-Z][a-zA-Z0-9]*)(?:\s[^<>]*)?\/?>/.exec(rest());
      const comment = text.startsWith('<!--', at) ? text.indexOf('-->', at) : -1;
      if (auto) addLink(auto[1]!, auto[1]!, auto[0].length);
      else if (comment >= 0) at = comment + 3;
      else if (tag && TAGS.has(tag[1]!.toLowerCase())) {
        if (tag[1]!.toLowerCase() === 'br') add({ kind: 'break' }, tag[0].length);
        else at += tag[0].length;
      } else {
        plain += char;
        at++;
      }
    } else if (char === '[' || (char === '!' && text[at + 1] === '[')) {
      const open = char === '!' ? at + 1 : at;
      const link = readLink(text, open, references);
      if (link) {
        addLink(link.label, link.href, link.end - at);
      } else {
        plain += char;
        at++;
      }
    } else if (char === '*' || char === '_' || (char === '~' && text[at + 1] === '~')) {
      const double = text[at + 1] === char;
      const mark = double ? char + char : char;
      const end = emphasisEnd(text, at, mark);
      if (end < 0) {
        plain += mark;
        at += mark.length;
      } else {
        const kind = char === '~' ? 'del' : double ? 'strong' : 'em';
        add({ kind, of: inner(text.slice(at + mark.length, end)) }, end + mark.length - at);
      }
    } else if (char === 'h' && !/\w/.test(text[at - 1] ?? '') && /^https?:\/\/[^\s<>]/.test(text.slice(at, at + 9))) {
      let url = /^[^\s<>]+/.exec(rest())![0].replace(/[.,;:!?'"*_]+$/, '');
      while (url.endsWith(')') && url.split('(').length < url.split(')').length) url = url.slice(0, -1);
      addLinkText(url);
    } else if (char === '&') {
      const entity = /^&([a-z]{2,4});/.exec(rest());
      const known = entity ? ENTITIES[entity[1]!] : undefined;
      plain += known ?? char;
      at += known === undefined ? 1 : entity![0].length;
    } else {
      plain += char;
      at++;
    }
  }
  flush();
  return found;

  function addLinkText(url: string) {
    const of: Inline[] = [{ kind: 'text', text: url }];
    add(links ? { kind: 'link', href: url, of } : of[0]!, url.length);
  }
}

/** Where the run of exactly `length` backticks after `from` begins; -1: there is none. */
function codeEnd(text: string, from: number, length: number): number {
  for (let at = text.indexOf('`', from); at >= 0; at = text.indexOf('`', at)) {
    const start = at;
    while (text[at] === '`') at++;
    if (at - start === length) return start;
  }
  return -1;
}

/** Where the emphasis `mark` at `at` ends; -1: it is none (a lone star, a name's underscore). */
function emphasisEnd(text: string, at: number, mark: string): number {
  const word = (char: string | undefined) => char !== undefined && /[\p{L}\p{N}_]/u.test(char);
  const from = at + mark.length;
  if (/^(\s|$)/.test(text.slice(from, from + 1)) || (mark[0] === '_' && word(text[at - 1]))) return -1;
  for (let end = text.indexOf(mark, from + 1); end >= 0; end = text.indexOf(mark, end + 1)) {
    if (/[\s\\]/.test(text[end - 1]!)) continue;
    if (mark.length === 1 && (text[end + 1] === mark || text[end - 1] === mark)) {
      // Part of a longer mark: the strong one's inside
      while (text[end + 1] === mark) end++;
      continue;
    }
    if (mark.length === 2 && text[end + 2] === mark[0]) end++;
    if (mark[0] === '_' && word(text[end + mark.length])) continue;
    return end;
  }
  return -1;
}

/** The link whose `[` is at `open`: `[label](address "title")`, `[label][name]`, `[name]`; `null`: it is none. */
function readLink(text: string, open: number, references: References) {
  let depth = 0;
  let close = open;
  for (; close < text.length; close++) {
    if (text[close] === '\\') close++;
    else if (text[close] === '[') depth++;
    else if (text[close] === ']' && --depth === 0) break;
  }
  if (close >= text.length) return null;
  const label = text.slice(open + 1, close);
  const rest = text.slice(close + 1);
  const address = ADDRESS.exec(rest);
  if (address) return { label, href: address[1] ?? address[2] ?? '', end: close + 1 + address[0].length };
  const named = /^\[([^\]]*)\]/.exec(rest);
  const href = references.get((named?.[1] || label).toLowerCase());
  return href === undefined ? null : { label, href, end: close + 1 + (named?.[0].length ?? 0) };
}

/** The text of `of` alone. */
export function plainText(of: Inline[]): string {
  return of
    .map((one) => (one.kind === 'break' ? ' ' : 'text' in one ? one.text : plainText(one.of)))
    .join('');
}

/** What a heading is called in a link to it (`#installing-the-mod`). */
export function slug(heading: string): string {
  return heading.trim().toLowerCase().replace(/[^\p{L}\p{N}\s_-]/gu, '').replace(/\s/g, '-');
}

/**
 * Where a guide's link leads: an address of the web or a mail's; one without a host is on `base`, the page the guide
 * has at archipelago.gg (`null`: it has none; from its root on, it is there all the same). `null`: nowhere.
 */
export function guideLink(href: string, base: string | null): string | null {
  try {
    const url = new URL(href, base ?? (href.startsWith('/') ? 'https://archipelago.gg/' : undefined));
    return ['https:', 'http:', 'mailto:'].includes(url.protocol) ? url.href : null;
  } catch {
    return null;
  }
}
