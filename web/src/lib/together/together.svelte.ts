// A session its players put together: asked for every few seconds (answered only once something changed), and every
// change sent to it, after which it is asked for again at once
import { untrack } from 'svelte';
import { call, unexpected, type Called, type Requester } from '#lib/app/call.ts';
import { pollWait, type MapDeps } from '#lib/maps/maps.svelte.ts';
import {
  addDraftPersonBody,
  decodeDraft,
  decodeUserRefs,
  draftPath,
  draftSeenPath,
  errorText,
  inviteDraftPersonBody,
  type Draft,
  type UserRefJs,
} from '#lib/shared.ts';
import { t } from '#lib/i18n.svelte.ts';

export const DRAFT_EVERY_MS = 4_000;

export class Together {
  draft = $state.raw<Draft | null>(null);
  /** Why it can't be shown, until it can. */
  problem = $state<string | null>(null);
  /** It is no more (generated, or deleted), or the one asking no longer takes part. */
  gone = $state(false);
  /** Why the last change was refused. */
  refused = $state<string | null>(null);
  busy = $state(false);
  /** Who can be added (managers). */
  choices = $state.raw<UserRefJs[]>([]);
  private readonly life = new AbortController();
  /** Changes sent so far: an answer asked for before the last one is out of date. */
  private changes = 0;

  constructor(
    private readonly app: Requester,
    readonly id: string,
    private readonly deps: MapDeps,
  ) {}

  start() {
    untrack(() => {
      void (async () => {
        while (!this.life.signal.aborted && !this.gone) {
          await this.load();
          await pollWait(this.deps, DRAFT_EVERY_MS, this.life.signal);
        }
      })();
    });
  }

  stop() {
    this.life.abort();
  }

  async load() {
    const changes = this.changes;
    const answer = await this.app.request('GET', draftSeenPath(this.id, this.draft?.state ?? null));
    if (changes !== this.changes || this.life.signal.aborted) return;
    if (answer?.status === 204) {
      this.problem = null;
      return;
    }
    if (answer?.status === 404 || answer?.status === 403) {
      this.gone = true;
      return;
    }
    const draft = answer?.status === 200 ? decodeDraft(answer.body) : null;
    if (draft) this.draft = draft;
    this.problem =
      draft ? null
      : answer === null ? t().common.serverUnreachable
      : answer.status === 200 ? unexpected()
      : errorText(t(), answer.status, answer.body);
  }

  /** Sends a change of it ([parts]: of what); why it was refused, if it was. [quiet]: not one of the user's own. */
  async change(
    method: 'POST' | 'PUT' | 'DELETE',
    parts: string[],
    body: string | null = null,
    quiet = false,
  ): Promise<string | null> {
    if (!quiet) {
      if (this.busy) return null;
      this.busy = true;
      this.refused = null;
    }
    this.changes++;
    const answer: Called = await call(this.app, method, draftPath(this.id, ...parts), body);
    const problem = answer.ok ? null : answer.message;
    this.changes++;
    await this.load();
    if (!quiet) {
      this.busy = false;
      this.refused = problem;
    }
    return problem;
  }

  /** What [person] is from now on. */
  person(id: string, change: { role?: string; plays?: boolean; ready?: boolean; confirmed?: true }): Promise<string | null> {
    return this.change('PUT', ['people', id], JSON.stringify(change));
  }

  async loadChoices() {
    const answer = await call(this.app, 'GET', draftPath(this.id, 'choices'));
    const users = answer.ok ? decodeUserRefs(answer.body) : null;
    if (users) this.choices = users;
  }

  async add(user: UserRefJs) {
    await this.change('POST', ['people'], addDraftPersonBody(user));
    await this.loadChoices();
  }

  /** An address invited, as a player at once. */
  async invite(email: string): Promise<null> {
    await this.change('POST', ['people'], inviteDraftPersonBody(email));
    return null;
  }
}
