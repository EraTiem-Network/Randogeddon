// The Session-Management panel's actions on a session (manage/RunningSession.kt's SessionSection, Admin.kt's
// SelectedSession, ServerControls and ConsoleSection, PastSessionsAdmin.kt, SlotsSection.kt's SlotEditor), as the old
// app sends them: the same requests to the same routes with the same bodies, one at a time per kind (a second click
// while one is sent is dropped; what went wrong stays until the next one). The session's own (finish, its cancel,
// reopen, its auto-deletion, its game server kept running, delete), its game server's (start, stop, restart) and its
// console's lines each go one at a time; the finished sessions' below the frame together; a slot's save and its
// invitations together. What they offer and ask is the library's (shared's web/manage/Actions.kt); the sections'
// own actions are their states' (manage.svelte.ts).
import { Action } from '#lib/app/action.svelte.ts';
import { call, unexpected, type Requester } from '#lib/app/call.ts';
import {
  commandBody,
  decodeUserRef,
  inviteBody,
  keepBody,
  keepRunningBody,
  keepRunningPath,
  managePath,
  slotPath,
  type UserRefJs,
} from '#lib/shared.ts';
import { send } from './manage.svelte.ts';

/** What the game server's buttons send: `…/manage/server/<action>`. */
export type ServerAction = 'start' | 'stop' | 'restart';

/**
 * A running session's actions in its *State and Control*, its game server's and its console's. After one of the
 * session's: its view asked for again ([reload]) and the panel's list ([changed]); after the game server's or a
 * console line: the list. A deleted session is [gone].
 */
export class SessionActions {
  /** Finish, its cancel, reopen, the auto-deletion, the game server kept running, delete. */
  readonly action = new Action();
  /** Start, stop, restart. */
  readonly control = new Action();
  /** A console line. */
  readonly console = new Action();
  gone = $state(false);

  constructor(
    private readonly app: Requester,
    readonly id: string,
    private readonly reload: () => Promise<unknown>,
    private readonly changed: () => void,
  ) {}

  /** After one of the session's own: the game server's last problem goes (the old panel's onChanged). */
  private sessionChanged() {
    this.control.problem = null;
    this.changed();
  }

  private act(rest: string, body: string | null = null) {
    return this.action.run(async () => {
      const problem = await send(this.app, 'POST', managePath(this.id, `manage/${rest}`), body);
      void this.reload();
      this.sessionChanged();
      return problem;
    });
  }

  /** Pauses or ends it (asked first), or ends one that ends by itself now. */
  finish() {
    return this.act('finish');
  }

  /** Doesn't end it by itself after all. */
  cancelFinish() {
    return this.act('finish/cancel');
  }

  reopen() {
    return this.act('reopen');
  }

  /** [keep]: its auto-deletion disabled. */
  keep(keep: boolean) {
    return this.act('keep', keepBody(keep));
  }

  /** An Administrator's: its game server keeps running without players (the tracker refuses it to anyone else). */
  keepRunning(keep: boolean) {
    return this.action.run(async () => {
      const problem = await send(this.app, 'PUT', keepRunningPath(this.id), keepRunningBody(keep));
      void this.reload();
      return problem;
    });
  }

  /** Deletes it (asked first): gone, once the tracker took it. */
  remove() {
    return this.action.run(async () => {
      const problem = await send(this.app, 'DELETE', managePath(this.id, 'manage'));
      if (problem !== null) return problem;
      this.gone = true;
      this.sessionChanged();
      return null;
    });
  }

  /** Starts, stops or restarts its game server (stop and restart asked first). */
  server(action: ServerAction) {
    return this.control.run(async () => {
      const problem = await send(this.app, 'POST', managePath(this.id, `manage/server/${action}`));
      this.changed();
      return problem;
    });
  }

  /** Sends [line] to its game server's console. */
  command(line: string) {
    return this.console.run(async () => {
      const problem = await send(this.app, 'POST', managePath(this.id, 'manage/command'), commandBody(line));
      this.changed();
      return problem;
    });
  }
}

/**
 * The console's line and the commands sent before it (manage/Admin.kt's ConsoleSection): up and down walk through
 * them, newest first; a command sent again moves to the newest.
 */
export class ConsoleHistory {
  input = $state('');
  private readonly sent: string[] = [];
  private back = 0;

  /** The line to send (trimmed), kept and the field emptied; `null`: nothing to send. */
  take(): string | null {
    const line = this.input.trim();
    if (line === '') return null;
    const at = this.sent.indexOf(line);
    if (at >= 0) this.sent.splice(at, 1);
    this.sent.push(line);
    this.input = '';
    this.back = 0;
    return line;
  }

  /** One command further back, if there is one. */
  up() {
    if (this.back >= this.sent.length) return;
    this.back++;
    this.input = this.sent[this.sent.length - this.back]!;
  }

  /** One command nearer; past the newest, the empty line. */
  down() {
    if (this.back <= 0) return;
    this.back--;
    this.input = this.back === 0 ? '' : this.sent[this.sent.length - this.back]!;
  }
}

/** The finished sessions' actions below the frame: reopen, the auto-deletion, delete; the list asked for again. */
export class PastActions {
  readonly action = new Action();

  constructor(
    private readonly app: Requester,
    private readonly changed: () => void,
  ) {}

  private act(method: string, path: string, body: string | null = null) {
    return this.action.run(async () => {
      const problem = await send(this.app, method, path, body);
      this.changed();
      return problem;
    });
  }

  reopen(id: string) {
    return this.act('POST', managePath(id, 'manage/reopen'));
  }

  keep(id: string, keep: boolean) {
    return this.act('POST', managePath(id, 'manage/keep'), keepBody(keep));
  }

  /** Deletes it (asked first). */
  remove(id: string) {
    return this.act('DELETE', managePath(id, 'manage'));
  }
}

/**
 * A slot's editor's requests: saving who plays it, *Open to all* and *Hosted* ([saved] after one that went through),
 * and an address invited from its picker; one at a time, an invitation's problem shown as the save's.
 */
export class SlotSaving {
  readonly saving = new Action();

  constructor(
    private readonly app: Requester,
    readonly id: string,
    private readonly saved: () => void,
  ) {}

  /** Saves slot [slot] ([body]: the library's `slotBody`); a slot that can't be named in a path isn't sent. */
  save(slot: string, pathSafe: boolean, body: string) {
    return this.saving.run(async () => {
      if (!pathSafe) return null;
      const problem = await send(this.app, 'POST', slotPath(this.id, slot), body);
      if (problem === null) this.saved();
      return problem;
    });
  }

  /** Invites [email] (a new account); `null`: it wasn't (why: the save's problem). */
  async invite(email: string): Promise<UserRefJs | null> {
    const answer = await call(this.app, 'POST', managePath(this.id, 'manage/invite'), inviteBody(email));
    if (!answer.ok) {
      this.saving.problem = answer.message;
      return null;
    }
    const user = decodeUserRef(answer.body);
    if (!user) this.saving.problem = unexpected();
    return user ?? null;
  }
}
