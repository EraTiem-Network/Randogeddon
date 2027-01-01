// A new session's page: the ID checked with the server a moment after the last key; the form (the YAMLs checked by the
// server as they are picked or removed, again with each release picked and with the locks switched; files that aren't
// player YAMLs left out and the others checked again; YAMLs waiting for an APWorld checked again every 8 s; a seed from
// elsewhere uploaded and forgotten; an address invited from a slot's picker); the generation (sent, asked about twice a
// second with its log as it grows, cancelled, lost after a tracker's restart, failed with its log, done: the creation
// forgotten and the session handed on); after a reload the user's own creation comes back. What the form is and shows,
// and what it sends, is lib/shared's.
import { untrack } from 'svelte';
import { call, unexpected, type Requester } from '#lib/app/call.ts';
import type { Answer } from '#lib/app/http.ts';
import { t } from '#lib/i18n.svelte.ts';
import { pollWait, type MapDeps } from '#lib/maps/maps.svelte.ts';
import {
  creationLogPath,
  creationPath,
  decodeCreation,
  decodeUserRef,
  generationLog,
  idCheckPath,
  newInviteBody,
  newSessionForm,
  newSessionHead,
  newSessionLimits,
  pickProblem,
  quietSince,
  refusal,
  seedBody,
  seedPath,
  withGenerationPart,
  yamlsTooLarge,
  type AdminOverviewJs,
  type CreationJs,
  type LogJs,
  type NewSessionFormJs,
  type NewSessionViewJs,
  type ProgressJs,
  type UserRefJs,
} from '#lib/shared.ts';
import type { PickedFile, PickProblem } from '#lib/ui/files.ts';

export const limits = newSessionLimits();

/** Why something was refused, and what another program said about it (Generate.py's output, the gateway's). */
export interface Failure {
  message: string;
  detail: string | null;
}

function taken(answer: Answer | null): answer is Answer {
  return answer !== null && answer.status >= 200 && answer.status < 300;
}

/** A refusal with its detail (`call` keeps only the words): no answer at all, the server's, a status. */
function refused(answer: Answer | null): Failure {
  const r = refusal(t(), answer?.status ?? 0, answer?.body ?? '');
  return { message: r.message, detail: r.detail ?? null };
}

/** The server's word on the ID chosen: asked [limits.idCheckMs] after the last change, only while it looks fine. */
export class IdCheck {
  refused = $state<string | null>(null);
  private asked: string | null = null;
  private timer: unknown = null;

  constructor(
    private readonly app: Requester,
    private readonly deps: MapDeps,
  ) {}

  /** The ID is now [chosen] ("": none), [problem] what's wrong with it before the server is asked. */
  follow(chosen: string, problem: string | null) {
    if (chosen === this.asked) return;
    this.asked = chosen;
    this.refused = null;
    this.deps.clearTimeout(this.timer);
    if (chosen === '' || problem != null) return;
    this.timer = this.deps.setTimeout(() => {
      void (async () => {
        const answer = await call(this.app, 'GET', idCheckPath(chosen));
        if (this.asked === chosen) this.refused = answer.ok ? null : answer.message;
      })();
    }, limits.idCheckMs);
  }

  stop() {
    this.deps.clearTimeout(this.timer);
  }
}

/**
 * The form and its generation. [begin] once the panel's overview is there (the newest release picked, the user's own
 * creation asked for); [stop] when the page goes. [oncreated]: a creation that ended with its session.
 */
export class NewSession {
  form = $state.raw<NewSessionFormJs>(newSessionForm(null));
  /** A free ID to start with: the first overview's, kept for this form (the overview's changes every time). */
  suggested = $state('');
  /** Why picked files weren't read or added, until the next pick. */
  pickProblems = $state.raw<string[]>([]);
  seedChecking = $state(false);
  /** The YAML whose removal is asked; "": all of them; `null`: none asked. */
  removing = $state<string | null>(null);
  /** Why an invitation from a slot's picker failed, by slot. */
  inviteProblems = $state.raw<Record<string, string>>({});
  /** It generates: the form gives way to the generation's view. */
  busy = $state(false);
  /** The ID it was sent with: what is asked about and shown, whatever the form's is meanwhile. */
  sentId = $state<string | null>(null);
  progress = $state.raw<ProgressJs | null>(null);
  startedAt = $state<number | null>(null);
  /** Since when Generate.py has used next to no CPU; `null`: it works. */
  quietSince = $state<number | null>(null);
  log = $state.raw<LogJs>(generationLog());
  /** The creation that failed: its log stays to be read and downloaded until *Back to the form*. */
  failedId = $state<string | null>(null);
  error = $state.raw<Failure | null>(null);
  cancelledNote = $state(false);
  lostNote = $state(false);
  cancelling = $state(false);
  private begun = false;
  /** The tracker answered the creation: one it no longer knows afterwards was lost. */
  private accepted = false;
  /** The latest check: an answer to an earlier one (the YAMLs changed meanwhile) is dropped. */
  private checks = 0;
  private readonly life = new AbortController();
  private following: AbortController | null = null;
  private missing: AbortController | null = null;

  constructor(
    private readonly app: Requester,
    private readonly deps: MapDeps,
    private readonly oncreated: (creation: CreationJs) => void,
  ) {}

  /**
   * The overview is there (the first time): the newest release, the suggestion, the user's own creation (or only the
   * one of session [id]).
   */
  begin(overview: AdminOverviewJs, id: string | null = null) {
    if (this.begun) return;
    this.begun = true;
    this.form = newSessionForm(overview);
    this.suggested = newSessionHead(t(), overview).suggested;
    void this.resume(id === null ? limits.creationPath : creationPath(id));
  }

  /** A new form after a session was created, with a new suggestion. */
  restart(overview: AdminOverviewJs | null) {
    this.following?.abort();
    this.waitForApworlds(false);
    this.checks++;
    this.form = newSessionForm(overview);
    this.suggested = overview ? newSessionHead(t(), overview).suggested : '';
    this.pickProblems = [];
    this.removing = null;
    this.inviteProblems = {};
    this.busy = false;
    this.sentId = null;
    this.progress = null;
    this.startedAt = null;
    this.quietSince = null;
    this.log = generationLog();
    this.failedId = null;
    this.error = null;
    this.cancelledNote = false;
    this.lostNote = false;
    this.cancelling = false;
  }

  stop() {
    this.life.abort();
    this.following?.abort();
    this.missing?.abort();
    this.missing = null;
  }

  // The YAMLs and the seed

  /** The server checks the YAMLs (with the release picked, and whether the session would use locks). */
  async inspect(): Promise<void> {
    const round = ++this.checks;
    const answer = await call(this.app, 'POST', limits.inspectPath, this.form.inspectBody());
    if (round !== this.checks || this.life.signal.aborted) return;
    if (!answer.ok) {
      this.form = this.form.withInspectFailed(answer.message);
      return;
    }
    const inspected = this.form.withInspected(answer.body);
    if (!inspected) {
      this.form = this.form.withInspectFailed(unexpected());
      return;
    }
    this.form = inspected.form;
    // Files that aren't player YAMLs aren't taken: the others are checked again without them
    if (inspected.again) void this.inspect();
  }

  /** The files picked go; a new pick says its own problems. */
  picking() {
    this.pickProblems = [];
  }

  pickFailed(fileName: string, problem: PickProblem, limit: number) {
    this.pickProblems = [...this.pickProblems, pickProblem(t(), fileName, problem, limit)];
  }

  /** YAMLs picked: added (one of the same name replaced) and checked, unless together they'd be too large. */
  picked(files: PickedFile[]) {
    const next = this.form.withPicked(JSON.stringify(files));
    if (!next) {
      this.pickProblems = [...this.pickProblems, yamlsTooLarge(t(), files.map((file) => file.fileName))];
      return;
    }
    this.form = next;
    void this.inspect();
  }

  /** The removal of YAML [file] ("": all) answered yes. */
  remove(file: string) {
    this.removing = null;
    this.form = this.form.withoutYaml(file === '' ? null : file);
    // None left: a check still under way is of no interest now
    if (this.form.yamlCount === 0) this.checks++;
    else void this.inspect();
  }

  /** A seed from elsewhere picked: the gateway checks it and keeps it for the session. */
  async seedPicked(files: PickedFile[]) {
    const file = files[0];
    if (!file || this.seedChecking) return;
    this.seedChecking = true;
    this.form = this.form.seedChecking();
    const body = seedBody(file.fileName, file.content, this.form.version ?? null);
    const answer = await this.app.request('POST', limits.seedPath, body);
    if (taken(answer)) {
      this.form = this.form.withSeed(answer.body, file.fileName) ?? this.form.withSeedRefused(unexpected(), null);
    } else {
      const why = refused(answer);
      this.form = this.form.withSeedRefused(why.message, why.detail);
    }
    this.seedChecking = false;
  }

  /** The seed's chip's ×: forgotten by the gateway too. */
  removeSeed() {
    const token = this.form.seedToken;
    if (token != null) void this.app.request('DELETE', seedPath(token));
    this.form = this.form.withoutSeed();
  }

  /** Another release: other games, the YAMLs checked again. */
  setVersion(version: string) {
    this.form = this.form.withVersion(version);
    if (this.form.yamlCount > 0) void this.inspect();
  }

  /** What the form shows now: with or without locks, its YAMLs are checked again (the locks' slot's name). */
  follow(view: NewSessionViewJs) {
    if (view.slots.length > 0 && view.usesLocks !== this.form.usesLocks) {
      this.form = this.form.withUsesLocks(view.usesLocks);
      void this.inspect();
    }
    this.waitForApworlds(view.waiting);
  }

  /** While YAMLs wait for an APWorld, they are checked again every [limits.missingCheckMs] (an upload helps them). */
  private waitForApworlds(waiting: boolean) {
    if (waiting === (this.missing !== null)) return;
    this.missing?.abort();
    this.missing = null;
    if (!waiting) return;
    const stop = new AbortController();
    this.missing = stop;
    untrack(() => {
      void (async () => {
        while (!stop.signal.aborted) {
          await pollWait(this.deps, limits.missingCheckMs, stop.signal);
          if (stop.signal.aborted) return;
          await this.inspect();
        }
      })();
    });
  }

  /** An address invited from slot [slot]'s picker: the new account (a choice for every slot), or why not. */
  async invite(slot: string, email: string): Promise<UserRefJs | null> {
    const answer = await call(this.app, 'POST', limits.invitePath, newInviteBody(email));
    const user = answer.ok ? (decodeUserRef(answer.body) ?? null) : null;
    if (!user) {
      this.inviteProblems = { ...this.inviteProblems, [slot]: answer.ok ? unexpected() : answer.message };
      return null;
    }
    this.form = this.form.withInvited(user);
    this.inviteProblems = Object.fromEntries(Object.entries(this.inviteProblems).filter(([key]) => key !== slot));
    return user;
  }

  // The generation

  /** Creates session [id] as the form is set, in the background ([path], [body]: another request for it). */
  async generate(id: string, path: string = limits.createPath, body: string = this.form.createBody(id)) {
    if (this.busy) return;
    this.busy = true;
    this.sentId = id;
    this.accepted = false;
    this.lostNote = false;
    this.error = null;
    this.failedId = null;
    this.cancelledNote = false;
    this.log = generationLog();
    this.progress = null;
    this.startedAt = this.deps.now();
    this.quietSince = null;
    this.followCreation(id);
    const answer = await this.app.request('POST', path, body);
    const creation = taken(answer) ? decodeCreation(t(), answer.body) : null;
    if (creation) {
      this.progress = creation.progress ?? null;
      this.accepted = true;
    } else {
      this.error = taken(answer) ? { message: unexpected(), detail: null } : refused(answer);
      this.busy = false;
    }
  }

  /** Cancels the generation: its end comes with the next answer about it. */
  async cancel() {
    const id = this.sentId;
    if (id == null || this.cancelling) return;
    this.cancelling = true;
    const answer = await call(this.app, 'DELETE', creationPath(id));
    if (!answer.ok) {
      this.error = { message: answer.message, detail: null };
      this.cancelling = false;
    }
  }

  /** The failed creation forgotten: the form as it was. */
  backToForm() {
    const failed = this.failedId;
    if (failed == null) return;
    this.failedId = null;
    this.error = null;
    this.log = generationLog();
    void this.app.request('DELETE', creationPath(failed));
  }

  /** After a reload: the user's own creation that runs comes back (one that ended shows how). */
  private async resume(path: string) {
    const answer = await call(this.app, 'GET', path);
    if (!answer.ok || this.life.signal.aborted) return;
    const own = decodeCreation(t(), answer.body);
    if (!own || this.busy || this.failedId != null) return;
    this.sentId = own.id;
    this.accepted = true;
    this.progress = own.progress ?? null;
    this.startedAt = own.startedAt ?? null;
    await this.loadLog(own.id);
    if (own.running) {
      this.busy = true;
      this.followCreation(own.id);
    } else await this.ended(own);
  }

  /** Asks about creation [id] every [limits.creationPollMs] while it generates. */
  private followCreation(id: string) {
    this.following?.abort();
    const stop = new AbortController();
    this.following = stop;
    untrack(() => {
      void (async () => {
        // Answers in a row that the tracker doesn't know the creation
        let unknown = 0;
        while (this.busy && !stop.signal.aborted && !this.life.signal.aborted) {
          await pollWait(this.deps, limits.creationPollMs, stop.signal);
          if (!this.busy || stop.signal.aborted || this.life.signal.aborted) return;
          const answer = await this.app.request('GET', creationPath(id));
          if (stop.signal.aborted || this.life.signal.aborted) return;
          const now = taken(answer) ? (decodeCreation(t(), answer.body) ?? null) : null;
          // Known once, then gone: the tracker was restarted, and the creation (kept in its memory) with it
          unknown = taken(answer) && now === null && this.accepted ? unknown + 1 : 0;
          if (unknown >= limits.lostAfter) {
            this.busy = false;
            this.cancelling = false;
            this.lostNote = true;
            return;
          }
          const progress = now?.progress;
          if (progress != null) {
            this.progress = progress;
            this.quietSince = quietSince(progress, this.quietSince, this.deps.now()) ?? null;
          }
          if (now?.startedAt != null) this.startedAt = now.startedAt;
          await this.loadLog(id);
          if (now && !now.running) await this.ended(now);
        }
      })();
    });
  }

  /** Generate.py's output from the last line had on, a part at a time while the gateway has more. */
  private async loadLog(id: string) {
    for (;;) {
      const answer = await call(this.app, 'GET', creationLogPath(id, this.log.last));
      if (!answer.ok || this.life.signal.aborted) return;
      const part = withGenerationPart(this.log, answer.body);
      this.log = part.log;
      if (!part.again) return;
    }
  }

  /** The creation ended: the session (the creation forgotten), or why not (its log stays), or cancelled. */
  private async ended(creation: CreationJs) {
    this.busy = false;
    this.cancelling = false;
    switch (creation.state) {
      case 'done':
        await this.app.request('DELETE', creationPath(creation.id));
        this.oncreated(creation);
        break;
      case 'failed':
        this.error = { message: creation.error, detail: creation.detail ?? null };
        this.failedId = creation.id;
        break;
      case 'cancelled':
        await this.app.request('DELETE', creationPath(creation.id));
        this.cancelledNote = true;
        break;
    }
  }
}
