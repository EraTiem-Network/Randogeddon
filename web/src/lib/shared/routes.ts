// Where the web app's page is, kept in the URL's hash so a view survives a reload and can be linked: `#/` the sessions,
// `#/<id>` a session's dashboard, `#/<id>/spoiler` its spoiler log, `#/manage` the panel (`#/admin` before),
// `#/manage/<id>` and `#/manage/<id>/<part>` a session in it (one of its tabs), `#/manage/new` a new session,
// `#/manage/<id>/spoiler` a spoiler log opened from it, `#/manage/+general` and `#/manage/+general/<section>` its
// *General* tab (no session ID has a `+`), `#/together/<id>` a session its players put together, `#/games` the
// games, `#/games/<game>` and `#/games/<game>/<part>` one's page, `#/settings` the user's account; `#/invite/<token>`,
// `#/email/<token>` and `#/reset/<token>` are the links of the mails, `#/watch/<token>` a share link (without a login).
// No session ID is one of the words (they are reserved).

export type RouteKind =
  | 'home' | 'dashboard' | 'spoiler' | 'together' | 'manage' | 'games' | 'settings' | 'invite' | 'email' | 'reset'
  | 'watch';

/** The sections of the panel's *General* tab, in their order; the first is the one shown without its name. */
export const GENERAL_SECTIONS = ['users', 'server', 'archipelago', 'icons', 'packs'] as const;
export type GeneralSection = (typeof GENERAL_SECTIONS)[number];

/** A session's tabs in the panel, in their order; the first is the one shown without its name. */
export const SESSION_PARTS = ['people', 'cheats', 'blocked', 'files', 'logs'] as const;
export type SessionPart = (typeof SESSION_PARTS)[number];

/** A game's tabs, in their order; the first is the one shown without its name. */
export const GAME_PARTS = ['about', 'guide', 'options', 'yaml'] as const;
export type GamePart = (typeof GAME_PARTS)[number];

export interface Route {
  kind: RouteKind;
  /**
   * The session (a dashboard's, a spoiler log's, one being put together); the panel's page: a session, `+new`, `null`
   * for its first.
   */
  id: string | null;
  /** The panel's *General* tab: its section; `null`: the sessions' tab, or another page. */
  general: GeneralSection | null;
  /** The tab of the panel's session. */
  part: SessionPart;
  /** The game whose page it is; `null`: the games, or another page. */
  game: string | null;
  /** The tab of the game's page. */
  gamePart: GamePart;
  /** A link's token. */
  token: string | null;
  /** A spoiler log opened from the panel: back goes there. */
  fromAdmin: boolean;
  /** The hash it is written as. */
  hash: string;
}

/** The panel's page of a new session; no session ID looks like it. */
export const NEW_PAGE = '+new';
const GENERAL = '+general';
/** The first parts of the links that carry a token in their second. */
const TOKEN_LINKS = ['invite', 'email', 'reset', 'watch'] as const;
/** Wider than today's session IDs, so a session of an older rule still opens. */
const SESSION_ID = /^[A-Za-z0-9_-]{1,64}$/;
/** The server's tokens: base64url. */
const TOKEN = /^[A-Za-z0-9_-]{16,128}$/;

function route(kind: RouteKind, hash: string, rest: Partial<Route> = {}): Route {
  const none = { id: null, general: null, part: SESSION_PARTS[0], game: null, gamePart: GAME_PARTS[0], token: null };
  return { kind, ...none, fromAdmin: false, hash, ...rest };
}

const home = () => route('home', '#/');
const dashboard = (id: string) => route('dashboard', `#/${id}`, { id });
function panel(page: string | null, part: SessionPart = SESSION_PARTS[0]): Route {
  if (page === null) return route('manage', '#/manage');
  if (page === NEW_PAGE) return route('manage', '#/manage/new', { id: page });
  return route('manage', `#/manage/${page}${part === SESSION_PARTS[0] ? '' : `/${part}`}`, { id: page, part });
}
function gamePage(game: string | null, gamePart: GamePart = GAME_PARTS[0]): Route {
  if (game === null) return route('games', '#/games');
  const tab = gamePart === GAME_PARTS[0] ? '' : `/${gamePart}`;
  return route('games', `#/games/${encodeURIComponent(game)}${tab}`, { game, gamePart });
}
const general = (section: GeneralSection) =>
  route('manage', `#/manage/${GENERAL}${section === GENERAL_SECTIONS[0] ? '' : `/${section}`}`, { general: section });
const together = (id: string) => route('together', `#/together/${id}`, { id });
const spoiler = (id: string, fromAdmin: boolean) =>
  route('spoiler', fromAdmin ? `#/manage/${id}/spoiler` : `#/${id}/spoiler`, { id, fromAdmin });

/**
 * The route of the page's `hash`. Its IDs and tokens go into the API's paths, so only what such a one is made of
 * passes: a link with anything else (`..`, `?`, `%`) is the sessions' page.
 */
export function parseRoute(hash: string): Route {
  const [first, second, third] = hash.replace(/^#/, '').split('/').filter((part) => part !== '');
  if (first === undefined) return home();
  if (first === 'manage' || first === 'admin') {
    if (second === 'new') return panel(NEW_PAGE);
    if (second === GENERAL) return general(GENERAL_SECTIONS.find((one) => one === third) ?? GENERAL_SECTIONS[0]);
    if (second === undefined || !SESSION_ID.test(second)) return panel(null);
    return third === 'spoiler' ? spoiler(second, true) : panel(second, SESSION_PARTS.find((one) => one === third));
  }
  if (first === 'together') return second !== undefined && SESSION_ID.test(second) ? together(second) : home();
  if (first === 'games') return gamePage(decoded(second), GAME_PARTS.find((one) => one === third));
  if (first === 'settings') return route('settings', '#/settings');
  const link = TOKEN_LINKS.find((kind) => kind === first);
  if (link) {
    // Without a token, or with a broken one: the sessions' page
    if (second === undefined || !TOKEN.test(second)) return home();
    return route(link, `#/${link}/${second}`, { token: second });
  }
  // The login form's own links
  if (first === 'login' || first === 'login-problem') return home();
  if (!SESSION_ID.test(first)) return home();
  return second === 'spoiler' ? spoiler(first, false) : dashboard(first);
}

/** `part` of a hash as the name it stands for; `null`: none, or a broken one. */
function decoded(part: string | undefined): string | null {
  try {
    return part === undefined ? null : decodeURIComponent(part);
  } catch {
    return null;
  }
}

/** The hash of `game`'s page with its tab `part`; `null`: the games'. */
export function gamesHash(game: string | null, part?: GamePart): string {
  return gamePage(game, part).hash;
}

/** The hash of session `id`'s dashboard. */
export function dashboardHash(id: string): string {
  return dashboard(id).hash;
}

/** The hash of session `id` while its players put it together. */
export function togetherHash(id: string): string {
  return together(id).hash;
}

/** The hash of the panel at `page` (a session, `+new`; `null`: its first page), a session's with its tab `part`. */
export function panelHash(page: string | null, part?: SessionPart): string {
  return panel(page, part).hash;
}

/** The hash of `section` in the panel's *General* tab. */
export function generalHash(section: GeneralSection): string {
  return general(section).hash;
}

/** A share link's token; `null`: the hash is none. */
export function watchToken(hash: string): string | null {
  const { kind, token } = parseRoute(hash);
  return kind === 'watch' ? token : null;
}

/** The hash is one of the login form's links (`#/login/<token>`, `#/login-problem`), which the route doesn't keep. */
export function loginLink(hash: string): boolean {
  return /^#\/login(-problem)?(\/|$)/.test(hash);
}

/** Back from the provider without a login (`#/login-problem`): the login form says why. */
export function loginProblemLink(hash: string): boolean {
  return hash.startsWith('#/login-problem');
}
