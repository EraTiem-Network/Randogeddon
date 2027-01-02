// The games' pages: the guides' Markdown read into blocks, and what the page makes of a game
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { texts } from '../texts/index.ts';
import * as games from './games.ts';
import { guideLink, inline, plainText, readMarkdown, readNote, slug, type Block, type Inline } from './markdown.ts';

const t = texts('en');
const sample = readFileSync(
  fileURLToPath(new URL('../../../../../contract/gateway/game_guide.json', import.meta.url)),
  'utf8',
);

/** Blocks and lines in short: `h1(..)`, `ul[..|..]`, `<strong:..>`. */
const line = (of: Inline[]): string =>
  of
    .map((one) =>
      one.kind === 'text' ? one.text
      : one.kind === 'break' ? '\u23ce'
      : one.kind === 'code' ? `<code:${one.text}>`
      : one.kind === 'link' ? `<${one.href}:${line(one.of)}>`
      : `<${one.kind}:${line(one.of)}>`,
    )
    .join('');
const short = (blocks: Block[]): string =>
  blocks
    .map((block) => {
      if (block.kind === 'heading') return `h${block.level}(${line(block.of)})`;
      if (block.kind === 'paragraph') return line(block.of);
      if (block.kind === 'code') return `pre(${block.text})`;
      if (block.kind === 'quote') return `quote(${short(block.of)})`;
      if (block.kind === 'rule') return 'rule';
      if (block.kind === 'table') {
        return `table(${[block.head, ...block.rows].map((row) => row.map(line).join(',')).join(';')})`;
      }
      return `${block.start === null ? 'ul' : `ol${block.start}`}[${block.items.map(short).join('|')}]`;
    })
    .join(' / ');
const md = (text: string) => short(readMarkdown(text));

describe("a guide's Markdown", () => {
  it('is read into headings, paragraphs, code, quotes, rules', () => {
    expect(md('# A `b` #\r\n\r\nOne\ntwo  \nthree\n***\n> q\n> r')).toBe(
      'h1(A <code:b>) / One two\u23cethree / rule / quote(q r)',
    );
    expect(md('Title\n=====\nSub\n---\ntext')).toBe('h1(Title) / h2(Sub) / text');
    expect(md('```yaml\n# no heading\n\n- no list\n```\nafter')).toBe('pre(# no heading\n\n- no list) / after');
    expect(md('a\n\n    code\n\n      more\n\nb')).toBe('a / pre(code\n\n  more) / b');
    expect(md('```\nnever closed')).toBe('pre(never closed)');
    expect(md('<!-- not\nthis -->\n\nthis')).toBe('this');
    expect(md('')).toBe('');
  });

  it('is read into lists in lists, as loosely indented as the guides have them', () => {
    expect(md('1. a\n2. b\n  - c\n  - d\n3. e')).toBe('ol1[a|b / ul[c|d]|e]');
    expect(md('- a\n\n  more\n\n- b\nlazy\n\nafter')).toBe('ul[a / more|b lazy] / after');
    expect(md('3) x\n\n   ```\n   code\n   ```\n4) y')).toBe('ol3[x / pre(code)|y]');
    expect(md('- a\n1. b')).toBe('ul[a] / ol1[b]');
    expect(md('* a\n    * b\n        * c')).toBe('ul[a / ul[b / ul[c]]]');
  });

  it('is read into tables', () => {
    expect(md('| A | B |\n|:--|--:|\n| 1 | `x` |\n| 2 | a \\| b |\n\nend')).toBe('table(A,B;1,<code:x>;2,a | b) / end');
    expect(md('a | b')).toBe('a | b');
  });

  it('has emphasis, code and links in its lines', () => {
    const cases: [string, string][] = [
      ['**a** __b__ *c* _d_ ~~e~~', '<strong:a> <strong:b> <em:c> <em:d> <del:e>'],
      ['***a*** **a *b* c**', '<strong:<em:a>> <strong:a <em:b> c>'],
      ['snake_case_name 2 * 3 * 4 **', 'snake_case_name 2 * 3 * 4 **'],
      ['``a ` b`` `open', '<code:a ` b> `open'],
      ['\\*a\\* &amp; &lt;b&gt; &copy;', '*a* & <b> &copy;'],
      ['[a **b**](https://x.org/a_(b) "t")', '<https://x.org/a_(b):a <strong:b>>'],
      ['<https://x.org> https://x.org/a.', '<https://x.org:https://x.org> <https://x.org/a:https://x.org/a>.'],
      ['(https://x.org)', '(<https://x.org:https://x.org>)'],
      ['![pic](a.png) [![pic](a.png)](b)', '<a.png:pic> <b:pic>'],
      ['[no link] [a](', '[no link] [a]('],
      ['/connect <address>:<port> a<br>b <font color="red">c</font><!-- d -->', '/connect <address>:<port> a\u23ceb c'],
    ];
    for (const [text, parts] of cases) expect(line(inline(text)), text).toBe(parts);
    expect(md('[a][x] [x]\n\n[x]: https://x.org')).toBe('<https://x.org:a> <https://x.org:x>');
  });

  it('is read in no time, however it is written', () => {
    const start = performance.now();
    for (const part of ['*a ', '[', '`', '> ', '<a ', '- ', '_a_b', '(', '| ']) readMarkdown(part.repeat(3000));
    readMarkdown(Array.from({ length: 300 }, (_, at) => `${' '.repeat(at)}- a`).join('\n'));
    expect(performance.now() - start).toBeLessThan(3000);
  });

  it("keeps the lines of an option's text, and its lists", () => {
    const note = '**Full:** all\nsecond\n        indented\n\n- a\n- b';
    expect(short(readNote(note))).toBe('<strong:Full:> all\u23cesecond\u23ceindented / ul[a|b]');
  });

  it("joins a text's lines that were wrapped in the code, not the ones that end or begin something", () => {
    const long = 'An adventure game below the water, which follows a';
    expect(short(readNote(`${long}\ndiver home.\nBy someone`))).toBe(`${long} diver home.\u23ceBy someone`);
    expect(short(readNote(`${long}\nFull game: all`))).toBe(`${long}\u23ceFull game: all`);
    expect(short(readNote(`${long}.\nThe end`))).toBe(`${long}.\u23ceThe end`);
  });

  it('names its headings as links to them do', () => {
    expect(slug("What's in the Pokémon pool?")).toBe('whats-in-the-pokémon-pool');
    expect(plainText(inline('a *b* `c`'))).toBe('a b c');
  });

  it('leads only to the web', () => {
    const base = 'https://archipelago.gg/games/Hollow%20Knight/info/en';
    expect(guideLink('../player-options', base)).toBe('https://archipelago.gg/games/Hollow%20Knight/player-options');
    expect(guideLink('/tutorial', null)).toBe('https://archipelago.gg/tutorial');
    expect(guideLink('mailto:a@example.org', null)).toBe('mailto:a@example.org');
    for (const href of ['../player-options', 'javascript:alert(1)', 'data:text/html,x', '']) {
      expect(guideLink(href, null), href).toBeNull();
    }
  });
});

describe('a game', () => {
  const guide = { ...games.decodeGameGuide(sample)!, links: [{ title: 'Wiki', url: 'https://example.org/wiki' }] };

  it('has its own links, then the added ones; its pages at archipelago.gg only as one of the release', () => {
    expect(games.gameLinks(t, guide).map(({ title }) => title)).toEqual([t.games.bugPage, 'Wiki']);
    const bundled = { ...guide, source: 'bundled' as const, bugs: 'javascript:alert(1)' };
    expect(games.gameLinks(t, bundled).map(({ url }) => url)).toEqual([
      'https://archipelago.gg/games/Meadow%20Quest/info/en',
      'https://archipelago.gg/games/Meadow%20Quest/player-options',
      'https://example.org/wiki',
    ]);
    expect(games.docBase(guide, guide.guides[0]!)).toBeNull();
    expect(games.docBase(bundled, guide.guides[1]!)).toBe('https://archipelago.gg/tutorial/Meadow%20Quest/setup/en');
  });

  it('has its documents in the language shown first', () => {
    const doc = (language: string) => ({ ...guide.guides[1]!, language });
    const many = { ...guide, guides: ['Français', 'English', 'Deutsch', 'Klingon'].map(doc) };
    const german = games.docsOf(many, 'guide', 'de').map(({ language }) => language);
    expect(german).toEqual(['Deutsch', 'English', 'Français', 'Klingon']);
    expect(games.docsOf(many, 'guide', 'en')[0]!.language).toBe('English');
    expect(games.docsOf(many, 'info', 'en')).toEqual([]);
    expect(games.docTitle(t, doc('Français'))).toBe('Setup · French');
    expect(games.docTitle(t, { ...doc('de'), title: '' })).toBe('German');
    expect(games.languageName('Klingon', 'de')).toBe('Klingon');
  });

  it('says what its options take', () => {
    const [goal, bees, flowers, tools] = guide.groups.flatMap(({ options }) => options);
    const all = [goal!, bees!, flowers!, tools!];
    expect(all.map((one) => games.optionRange(t, one))).toEqual(['', '', '1 to 50 · few = 5', '']);
    expect(all.map(games.optionDefault)).toEqual(['harvest', 'true', '10', 'Spade']);
    expect(games.optionRange(t, { ...tools!, values: [], count: 1200 })).toBe('1,200 possible values');
    for (const none of [null, '', [], {}]) expect(games.optionDefault({ ...goal!, default: none })).toBeNull();
    expect(games.findOptions(guide.groups, 'flowers needed').map(({ name }) => name)).toEqual(['Harvest']);
    expect(games.findOptions(guide.groups, ' ')).toBe(guide.groups);
  });

  it('is found by its name, its YAML saved under it', () => {
    const rest = { version: '', about: '', source: 'bundled' as const, apworld: null, needsFile: null };
    const entry = (game: string) => ({ game, ...rest });
    const all = ['Hollow Knight', 'Celeste'].map(entry);
    expect(games.findGames(all, 'knight hol').map(({ game }) => game)).toEqual(['Hollow Knight']);
    expect(games.findGames(all, '')).toHaveLength(2);
    expect(games.yamlName('Jak: II', 'a/b')).toBe('Jak II - ab.yaml');
    expect(['', '0.0.0', '1.2.0'].map(games.worldVersion)).toEqual([null, null, '1.2.0']);
  });

  it('takes links to the web with a title', () => {
    const ready = (title: string, url: string) => games.linkReady({ title, url });
    expect(ready('Wiki', ' https://example.org ')).toBe(true);
    const bad = [['', 'https://a.b'], ['x', 'a.b'], ['x', 'javascript:1'], ['x', 'https://'], ['x'.repeat(81), 'https://a.b']];
    for (const [title, url] of bad) expect(ready(title!, url!), url).toBe(false);
  });
});
