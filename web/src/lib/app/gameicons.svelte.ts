// The games' uploaded icons for the logged-in user (ui/GameIconImages.kt): which games have one, asked for once
// (`GET /api/gameicons`, again only after an asking that failed) and given to the game chips through the frame's
// context; a game without one keeps its initials. The share link's page has none: its chips keep their initials, as
// the old one's. The browser keeps the pictures themselves (they are versioned by their hash).
import { getContext, setContext } from 'svelte';
import type { Answer } from '#lib/app/http.ts';
import { decodeGameIcons, type GameIconsJs } from '#lib/shared.ts';

export class GameIcons {
  /** The games' icons; `null`: not had (yet). */
  icons = $state.raw<GameIconsJs | null>(null);
  private asking = false;
  /** Raised by [forget]: an answer to an asking before it is dropped. */
  private round = 0;

  constructor(private readonly request: (method: string, path: string) => Promise<Answer | null>) {}

  /** Asks for them, unless they are had or being asked for. */
  ensure() {
    if (this.icons !== null || this.asking) return;
    this.asking = true;
    const round = this.round;
    void this.request('GET', '/api/gameicons').then((answer) => {
      if (round !== this.round) return;
      this.asking = false;
      if (answer && answer.status >= 200 && answer.status < 300) this.icons = decodeGameIcons(answer.body) ?? null;
    });
  }

  /** [game]'s icon (a path from the origin); `null`: it has none, or they aren't known yet. */
  path(game: string | null | undefined): string | null {
    if (!game) return null;
    return this.icons?.path(game) ?? null;
  }

  /** Whether any of [games] has an icon (the feed keeps room for one on every line then). */
  any(games: Iterable<string>): boolean {
    for (const game of games) if (this.path(game) !== null) return true;
    return false;
  }

  /** Forgotten at a logout: the next account asks again. */
  forget() {
    this.round++;
    this.asking = false;
    this.icons = null;
  }
}

const KEY = Symbol('game-icons');

export function setGameIcons(icons: GameIcons) {
  setContext(KEY, icons);
}

/** The frame's icons; `undefined` without a login (the share link's page). */
export function gameIcons(): GameIcons | undefined {
  return getContext<GameIcons | undefined>(KEY);
}
