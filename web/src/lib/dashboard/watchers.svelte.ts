// The players' *Watchers* card on a session's dashboard (manage/People.kt's WatchersSection and ShareLinkPart): the
// session's watchers and the accounts that can be added (asked for together), a watcher added (by account or a new
// address: an invitation) or taken away (the list asked for again either way), and the session's share link: on or
// off, a new one (shown once, to copy; it replaces the old one) or turned off. A new link or turning it off goes one
// at a time: two clicks would make two links, the first one shown already dead. What the card says is lib/shared's.
import { Action } from '#lib/app/action.svelte.ts';
import { call, unexpected, type Requester } from '#lib/app/call.ts';
import {
  decodeShareLink,
  decodeWatcherChoices,
  decodeWatchers,
  shareLinkUrl,
  watcherPath,
  watchersPath,
  type ShareLinkJs,
  type WatcherChoicesJs,
  type WatchersJs,
} from '#lib/shared.ts';

export class WatchersState {
  /** The session's watchers; `null`: not had (yet). */
  watchers = $state.raw<WatchersJs | null>(null);
  /** The accounts that can be added; `null`: not had. */
  choices = $state.raw<WatcherChoicesJs | null>(null);
  /** Why the watchers couldn't be had or one couldn't be taken away. */
  problem = $state<string | null>(null);
  /** The share link: on or off; `null`: not known (yet). */
  share = $state.raw<ShareLinkJs | null>(null);
  /** A new share link's address, shown once (until it is turned off or the card goes). */
  link = $state<string | null>(null);
  /** A new link or turning it off, one at a time; its problem, or why the link's state couldn't be had. */
  readonly linking = new Action();

  constructor(
    private readonly app: Requester,
    readonly id: string,
  ) {}

  /** The watchers and the accounts that can be added. */
  async load() {
    const answer = await call(this.app, 'GET', watchersPath(this.id, 'watchers'));
    if (answer.ok) {
      const decoded = decodeWatchers(answer.body);
      if (decoded) this.watchers = decoded;
      this.problem = decoded ? null : unexpected();
    } else {
      this.problem = answer.message;
    }
    const choices = await call(this.app, 'GET', watchersPath(this.id, 'watchers/choices'));
    if (choices.ok) this.choices = decodeWatcherChoices(choices.body) ?? this.choices;
  }

  /** Adds a watcher ([body]: lib/shared's `watcherAdd`); its problem, or `null` (the list asked for again then). */
  async add(body: string): Promise<string | null> {
    const answer = await call(this.app, 'POST', watchersPath(this.id, 'watchers'), body);
    if (!answer.ok) return answer.message;
    await this.load();
    return null;
  }

  /** Takes watcher [userId]'s part; a refusal stays as [problem]. */
  async remove(userId: string) {
    const answer = await call(this.app, 'DELETE', watcherPath(this.id, userId));
    const problem = answer.ok ? null : answer.message;
    await this.load();
    if (problem) this.problem = problem;
  }

  /** Whether the share link is on (by whom, since when). */
  async loadShare() {
    const answer = await call(this.app, 'GET', watchersPath(this.id, 'share'));
    if (!answer.ok) {
      this.linking.problem = answer.message;
      return;
    }
    const view = decodeShareLink(answer.body);
    if (view) this.share = view;
    else this.linking.problem = unexpected();
  }

  /** A new share link (the old one stops working); its address on [page] (this page, without its hash). */
  makeLink(page: string) {
    return this.linking.run(async () => {
      const answer = await call(this.app, 'POST', watchersPath(this.id, 'share'));
      if (!answer.ok) return answer.message;
      const view = decodeShareLink(answer.body);
      if (!view) return unexpected();
      this.share = view;
      this.link = view.token ? shareLinkUrl(page, view.token) : null;
      return null;
    });
  }

  /** Turns the share link off: whoever has it sees nothing any more. */
  turnOff() {
    return this.linking.run(async () => {
      const answer = await call(this.app, 'DELETE', watchersPath(this.id, 'share'));
      this.link = null;
      await this.loadShare();
      return answer.ok ? this.linking.problem : answer.message;
    });
  }
}
