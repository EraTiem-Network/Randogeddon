// The games' pages: what the server knows of them (`GET /api/games`, `/guide`), and what the page makes of it
import { boolean, decode, integer, list, nullable, object, oneOf, or, record, string, type Decoded } from '../json.ts';
import type { Lang } from '../language.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';

const SOURCES = ['bundled', 'manual', 'uploaded'] as const;

const index = object({
  /** The Archipelago release they are of. */
  release: string,
  games: list(
    object({
      game: string,
      /** Its world's version; "0.0.0" or "": it says none. */
      version: or(string, ''),
      about: or(string, ''),
      source: oneOf(SOURCES),
      /** Its APWorld's file; `null`: the release brings the game itself. */
      apworld: nullable(string),
      /** The file (a ROM) the server lacks: without it the game can't be generated here. */
      needsFile: nullable(string),
    }),
  ),
});
export type GameIndex = Decoded<typeof index>;
export type GameEntry = GameIndex['games'][number];

/** A value as YAML has it. */
const plain = (value: unknown): unknown => value ?? null;

const option = object({
  name: string,
  label: string,
  kind: string,
  text: or(string, ''),
  values: or(list(string), []),
  from: nullable(integer),
  to: nullable(integer),
  named: or(record(integer), {}),
  /** How many values it knows; its `values` are missing when they are too many. */
  count: nullable(integer),
  default: plain,
});
export type GameOption = Decoded<typeof option>;

const doc = object({
  kind: oneOf(['info', 'guide']),
  title: or(string, ''),
  description: or(string, ''),
  /** A code (`en`) or a name (`English`), as its world says. */
  language: or(string, ''),
  authors: or(list(string), []),
  text: string,
});
export type GameDoc = Decoded<typeof doc>;

const link = object({ title: string, url: string });
export type GameLink = Decoded<typeof link>;

const guide = object({
  game: string,
  release: string,
  source: oneOf(SOURCES),
  apworld: nullable(string),
  needsFile: nullable(string),
  about: or(string, ''),
  version: or(string, ''),
  bugs: or(string, ''),
  optionsPage: or(string, ''),
  groups: or(list(object({ name: string, collapsed: or(boolean, false), options: list(option) })), []),
  template: or(string, ''),
  /** `values`: its options' own, as their defaults are. */
  presets: or(list(object({ name: string, template: string, values: or(record(plain), {}) })), []),
  guides: or(list(doc), []),
  links: or(list(link), []),
});
export type GameGuide = Decoded<typeof guide>;

export const decodeGameIndex = (json: string) => decode(index, json);
export const decodeGameGuide = (json: string) => decode(guide, json);

const asked = (what: string, game: string) => `/api/games/${what}?game=${pathSegment(game)}`;
export const gameGuidePath = (game: string) => asked('guide', game);
export const gameApworldPath = (game: string) => asked('apworld', game);

/** The games whose name has every word of `query`. */
export function findGames(games: GameEntry[], query: string): GameEntry[] {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  return games.filter(({ game }) => words.every((word) => game.toLowerCase().includes(word)));
}

/** A world's version as shown; `null`: it says none. */
export function worldVersion(version: string): string | null {
  return version === '' || version === '0.0.0' ? null : version;
}

/** Its page at archipelago.gg, where the release's own games have one. */
function home(guide: GameGuide, what: string): string | null {
  return guide.source === 'bundled' ? `https://archipelago.gg/games/${encodeURIComponent(guide.game)}/${what}` : null;
}

/** The links of `guide`'s page: its own, then what Administrators added. */
export function gameLinks(t: Texts, guide: GameGuide): GameLink[] {
  const web = (url: string) => (/^https?:\/\//.test(url) ? url : null);
  const own: [string, string | null][] = [
    [t.games.infoPage, home(guide, 'info/en')],
    [t.games.optionsPage, web(guide.optionsPage) ?? home(guide, 'player-options')],
    [t.games.bugPage, web(guide.bugs)],
  ];
  const links = own.flatMap(([title, url]) => (url === null ? [] : [{ title, url }]));
  return [...links, ...guide.links.filter(({ url }) => web(url) !== null)];
}

/** The page at archipelago.gg `doc`'s own links count from; `null`: it is on none. */
export function docBase(guide: GameGuide, doc: GameDoc): string | null {
  if (doc.kind === 'info') return home(guide, 'info/en');
  return guide.source === 'bundled'
    ? `https://archipelago.gg/tutorial/${encodeURIComponent(guide.game)}/setup/en`
    : null;
}

const LANGUAGES: Record<string, string> = {
  english: 'en', german: 'de', deutsch: 'de', french: 'fr', français: 'fr', francais: 'fr', spanish: 'es',
  español: 'es', spanisch: 'es', italian: 'it', italiano: 'it', swedish: 'sv', svenska: 'sv', portuguese: 'pt', português: 'pt',
  japanese: 'ja', chinese: 'zh', dutch: 'nl', polish: 'pl', russian: 'ru', korean: 'ko',
};

/** The code of a guide's language, given as a code or a name; `null`: neither. */
export function docLanguage(language: string): string | null {
  const given = language.trim().toLowerCase();
  const name = given.replace(/\s*\(.*\)$/, '');
  return LANGUAGES[name] ?? (/^[a-z]{2}([-_][a-z]{2})?$/.test(given) ? given.slice(0, 2) : null);
}

/** `language` as it is called in `lang`; what no language is, as given. */
export function languageName(language: string, lang: Lang): string {
  const code = docLanguage(language);
  return (code && new Intl.DisplayNames([lang], { type: 'language' }).of(code)) || language;
}

/** `guide`'s documents of `kind`: those in `lang` first, then the English ones, then the others. */
export function docsOf(guide: GameGuide, kind: GameDoc['kind'], lang: Lang): GameDoc[] {
  const rank = ({ language }: GameDoc) => {
    const code = docLanguage(language);
    return code === lang ? 0 : code === 'en' ? 1 : 2;
  };
  return guide.guides.filter((doc) => doc.kind === kind).sort((a, b) => rank(a) - rank(b));
}

/** What `doc` is called in the choice of them. */
export function docTitle(t: Texts, doc: GameDoc): string {
  const language = languageName(doc.language, t.language);
  return doc.title === '' ? language : `${doc.title} · ${language}`;
}

/** The groups with the options whose name, label or text has every word of `query` (none: all). */
export function findOptions(groups: GameGuide['groups'], query: string): GameGuide['groups'] {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  if (words.length === 0) return groups;
  return groups
    .map((group) => ({
      ...group,
      options: group.options.filter((option) => {
        const all = `${option.label}\n${option.name}\n${option.text}`.toLowerCase();
        return words.every((word) => all.includes(word));
      }),
    }))
    .filter(({ options }) => options.length > 0);
}

/** What `option` takes, in a line; "": nothing to say (free text), or its values say it. */
export function optionRange(t: Texts, option: GameOption): string {
  if (option.from !== null && option.to !== null) {
    const names = Object.entries(option.named).map(([name, value]) => `${name} = ${value}`);
    return [t.games.fromTo(option.from, option.to), ...names].join(' · ');
  }
  if (option.values.length === 0 && option.count) return t.games.valueCount(t.number(option.count));
  return '';
}

/** `option`'s default in a line; `null`: nothing. */
export function optionDefault(option: GameOption): string | null {
  const value = option.default;
  if (value === null || value === '') return null;
  if (Array.isArray(value)) return value.length === 0 ? null : value.join(', ');
  if (typeof value === 'object') return Object.keys(value).length === 0 ? null : JSON.stringify(value);
  return String(value);
}

/** The name `game`'s YAML is saved under. */
export function yamlName(game: string, preset: string | null): string {
  return `${(preset === null ? game : `${game} - ${preset}`).replace(/[<>:"/\\|?*]/g, '')}.yaml`;
}

/** The most links an Administrator can add to a game. */
export const MOST_LINKS = 12;

/** `link` is one the server takes. */
export function linkReady({ title, url }: GameLink): boolean {
  if (title.trim() === '' || title.trim().length > 80 || url.trim().length > 500) return false;
  return /^https?:\/\//i.test(url.trim()) && URL.canParse(url.trim());
}

export function linksBody(game: string, links: GameLink[]): string {
  return JSON.stringify({ game, links: links.map(({ title, url }) => ({ title: title.trim(), url: url.trim() })) });
}
