// What the games' pages show: the list, asked for once, and the game opened last
import { call, unexpected, type Requester } from '#lib/app/call.ts';
import {
  decodeGameGuide,
  decodeGameIndex,
  gameGuidePath,
  linksBody,
  type GameGuideJs,
  type GameIndexJs,
  type GameLinkJs,
} from '#lib/shared.ts';

export class GamesState {
  index = $state.raw<GameIndexJs | null>(null);
  indexProblem = $state<string | null>(null);
  guide = $state.raw<GameGuideJs | null>(null);
  guideProblem = $state<string | null>(null);
  private asking = false;
  /** The game asked for last: an answer for another one comes too late. */
  private game: string | null = null;

  constructor(private readonly app: Requester) {}

  /** Asks for the list, unless it is had or being asked for. */
  async load() {
    if (this.index || this.asking) return;
    this.asking = true;
    this.indexProblem = null;
    const answer = await call(this.app, 'GET', '/api/games');
    this.asking = false;
    this.index = answer.ok ? decodeGameIndex(answer.body) : null;
    if (!this.index) this.indexProblem = answer.ok ? unexpected() : answer.message;
  }

  /** Asks for [game]'s page, in place of the one shown. */
  async open(game: string) {
    this.game = game;
    this.guideProblem = null;
    if (this.guide?.game !== game) this.guide = null;
    const answer = await call(this.app, 'GET', gameGuidePath(game));
    if (this.game !== game) return;
    const guide = answer.ok ? decodeGameGuide(answer.body) : null;
    if (guide) this.guide = guide;
    else this.guideProblem = answer.ok ? unexpected() : answer.message;
  }

  /** Sets the links Administrators added to [game]; the answer: what went wrong, if anything. */
  async setLinks(game: string, links: GameLinkJs[]): Promise<string | null> {
    const answer = await call(this.app, 'PUT', '/api/admin/games/links', linksBody(game, links));
    if (!answer.ok) return answer.message;
    if (this.guide?.game === game) this.guide = { ...this.guide, links };
    return null;
  }
}
