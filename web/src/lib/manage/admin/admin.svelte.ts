// The Session-Management panel's Administrator sections: the accounts (`/api/admin/users`) with an invitation, an
// account's link sent again or to another address, its own limit, its time-out, suspension, letting in and deletion;
// the settings for everyone (`/api/admin/settings`); the versions; the APWorlds of each release with their upload (as
// few requests as the size allows, what would replace something asked first, a file at a time), a try of another
// release's, their removal; the game icons with their upload (a picture compacted in the browser first) and removal;
// the tracker packs with their upload (one that is there asked first), their game, variant and use, their deletion. One
// action at a time per card (a second click while one goes is dropped); what each said. Bodies, answers and words are
// lib/shared's.
import { Action } from '#lib/app/action.svelte.ts';
import { call, unexpected, type Requester } from '#lib/app/call.ts';
import { t } from '#lib/i18n.svelte.ts';
import {
  accountActionBody,
  adminErrorDetail,
  adminLimits,
  adminPickProblem,
  adminTexts,
  adminUserPath,
  adminWithDetail,
  apworldParts,
  apworldRemovalBody,
  apworldUploadBody,
  compactSize,
  decodeAdminUser,
  decodeAdminUsers,
  decodeAppSettings,
  decodeApworldResult,
  decodeApworldResults,
  decodeArchipelagoInfo,
  decodeGameIconList,
  decodeTrackerPackList,
  decodeTrackerPackResult,
  decodeVersions,
  errorText,
  gameIconOutcome,
  gameIconRemovalBody,
  gameIconRemoved,
  gameIconUploadBody,
  sessionLimitBody,
  settingsForm,
  trackerPackPath,
  trackerPackUploadBody,
  userEmailBody,
  userInviteBody,
  type AdminUserJs,
  type AppSettingsJs,
  type ApworldResultJs,
  type ArchipelagoInfoJs,
  type GameIconListJs,
  type OtherApworldJs,
  type SettingsFormJs,
  type TrackerPackJs,
  type TrackerPackListJs,
  type TrackerPackResultJs,
  type VersionsJs,
} from '#lib/shared.ts';
import type { PickedFile, PickProblem } from '#lib/ui/files.ts';
import { send } from '../manage.svelte.ts';
import { browserImages, type ImageTools } from './images.ts';

export const limits = adminLimits();

/** What a card said: taken ([ok]) or not, in its words. */
export interface Said {
  ok: boolean;
  text: string;
}

/** How an uploaded file stands (lib/shared's UploadState, by its name). */
export type UploadState = 'WAITING' | 'CHECKING' | 'ASKING' | 'ADDED' | 'SKIPPED' | 'FAILED';

/** An uploaded file's pill: its name, how it stands, its own words (its tip; `null`: the state's). */
export interface UploadPill {
  file: string;
  state: UploadState;
  detail: string | null;
}

/** Waits [ms] (the browser's timer, or the tests'). */
export type Wait = (ms: number) => Promise<void>;

export const browserWait: Wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** [path]'s answer decoded with [decode]; or why not. */
async function load<T>(
  app: Requester,
  path: string,
  decode: (json: string) => T | null | undefined,
): Promise<{ value: T } | { problem: string }> {
  const answer = await call(app, 'GET', path);
  if (!answer.ok) return { problem: answer.message };
  const value = decode(answer.body);
  return value == null ? { problem: unexpected() } : { value };
}

/** A request whose refusal shows with what the tracker or the gateway said below it (the game icons'). */
async function detailed(
  app: Requester,
  method: string,
  path: string,
  body: string | null = null,
): Promise<{ ok: true; body: string } | { ok: false; message: string }> {
  const answer = await app.request(method, path, body);
  if (!answer) return { ok: false, message: t().common.serverUnreachable };
  if (answer.status >= 200 && answer.status < 300) return { ok: true, body: answer.body };
  return {
    ok: false,
    message: adminWithDetail(errorText(t(), answer.status, answer.body), adminErrorDetail(answer.body)),
  };
}

/** A question whose answer an upload waits for. */
function question<T>(set: (asking: { about: T; answer: (yes: boolean) => void } | null) => void, about: T) {
  return new Promise<boolean>((resolve) =>
    set({
      about,
      answer: (yes) => {
        set(null);
        resolve(yes);
      },
    }),
  );
}

// The users

/**
 * The accounts and an invitation (*Invite*, one at a time; what it said under the form). [changed]: the panel's list
 * asked for again (the new session's form gets the new accounts).
 */
export class UsersState {
  users = $state.raw<AdminUserJs[] | null>(null);
  problem = $state<string | null>(null);
  readonly inviting = new Action();
  /** What the last invitation said (shown muted). */
  invited = $state<string | null>(null);

  constructor(
    private readonly app: Requester,
    private readonly changed: () => void,
  ) {}

  async load() {
    const answer = await load(this.app, limits.usersPath, decodeAdminUsers);
    if ('problem' in answer) this.problem = answer.problem;
    else {
      this.users = answer.value;
      this.problem = null;
    }
  }

  /** The list and the panel's, after a change. */
  async reload() {
    await this.load();
    this.changed();
  }

  /** Invites [email] with a suggested [name]; `true`: it went (the form empties). */
  async invite(email: string, name: string): Promise<boolean> {
    let sent = false;
    await this.inviting.run(async () => {
      const answer = await call(this.app, 'POST', limits.usersPath, userInviteBody(email, name));
      if (!answer.ok) {
        this.invited = answer.message;
        return null;
      }
      const user = decodeAdminUser(answer.body);
      if (!user) {
        this.invited = unexpected();
        return null;
      }
      sent = true;
      await this.load();
      this.changed();
      this.invited = adminTexts(t()).users.invited(user.email ?? '');
      return null;
    });
    return sent;
  }
}

/**
 * What an Administrator does to one account in its panel: its link sent again or to another address, its own limit
 * (or the default again), a time-out or a suspension with a reason, letting it in again, its
 * avatar, its deletion. Each kind one
 * at a time; what happened on the panel's line ([said]), why not under its part. [changed] after each that went;
 * [deleted] once it is gone.
 */
export class UserActions {
  /** Its link sent again, or to another address. */
  readonly sending = new Action();
  /** Its own limit. */
  readonly saving = new Action();
  /** A time-out, a suspension, letting in, its avatar, its deletion. */
  readonly action = new Action();
  said = $state<string | null>(null);

  constructor(
    private readonly app: Requester,
    private readonly user: () => AdminUserJs,
    private readonly changed: () => void,
    private readonly deleted: () => void,
  ) {}

  private path(rest: string) {
    return adminUserPath(this.user().id, rest);
  }

  sendAgain() {
    return this.sending.run(async () => {
      const problem = await send(this.app, 'POST', this.path('invite'));
      this.said = problem ?? adminTexts(t()).users.newLinkWent(this.user().email ?? '');
      this.changed();
      return null;
    });
  }

  /** The link to [address] instead; `true`: it went. */
  async sendThere(address: string): Promise<boolean> {
    let sent = false;
    await this.sending.run(async () => {
      const problem = await send(this.app, 'PUT', this.path('email'), userEmailBody(address));
      if (problem !== null) {
        this.said = problem;
        return null;
      }
      sent = true;
      this.changed();
      this.said = adminTexts(t()).users.linkWentTo(address.trim());
      return null;
    });
    return sent;
  }

  /** Its own limit, or the default again (`null`). */
  saveLimit(limit: number | null) {
    return this.saving.run(async () => {
      const problem = await send(this.app, 'PUT', this.path('session-limit'), sessionLimitBody(limit));
      if (problem !== null) return problem;
      this.said = adminTexts(t()).users.limitSaved(this.user().name ?? '');
      this.changed();
      return null;
    });
  }

  /** Kept out for [timeOut] (its code; `null`: suspended) with [reason]; `true`: done. */
  async block(timeOut: string | null, reason: string): Promise<boolean> {
    const u = adminTexts(t()).users;
    const name = this.user().label;
    return this.act('POST', 'block', accountActionBody(timeOut, reason), () =>
      timeOut === null ? u.suspendedDone(name) : u.timedOutDone(name),
    );
  }

  letIn() {
    const name = this.user().label;
    return this.act('DELETE', 'block', null, () => adminTexts(t()).users.letInDone(name));
  }

  removeAvatar() {
    const name = this.user().label;
    return this.act('DELETE', 'avatar', null, () => adminTexts(t()).users.avatarRemoved(name));
  }

  /** Kept from uploading an avatar (the one it has goes), or allowed again. */
  blockAvatar(blocked: boolean) {
    const name = this.user().label;
    return this.act(blocked ? 'POST' : 'DELETE', 'avatar-block', null, () => {
      const u = adminTexts(t()).users;
      return blocked ? u.avatarBlockedDone(name) : u.avatarAllowed(name);
    });
  }

  /** Deleted (asked first) with [reason]; gone once it went. */
  async remove(reason: string): Promise<boolean> {
    let gone = false;
    await this.action.run(async () => {
      const problem = await send(this.app, 'POST', this.path('delete'), accountActionBody(null, reason));
      if (problem !== null) return problem;
      gone = true;
      this.changed();
      this.deleted();
      return null;
    });
    return gone;
  }

  private async act(method: string, rest: string, body: string | null, done: () => string): Promise<boolean> {
    let went = false;
    await this.action.run(async () => {
      const problem = await send(this.app, method, this.path(rest), body);
      if (problem !== null) return problem;
      went = true;
      this.said = done();
      this.changed();
      return null;
    });
    return went;
  }
}

/**
 * The settings for everyone, a row of the users' card: the sessions per user, the game servers at once (empty: no
 * limit), a game server's minutes without a player, the live streams per address (empty: no limit); saved when they
 * changed and fit. [loaded]: the sessions per user, for the accounts' panels.
 */
export class SettingsState {
  saved = $state.raw<AppSettingsJs | null>(null);
  perUser = $state('');
  servers = $state('');
  idle = $state('');
  minecraftIdle = $state('');
  watch = $state('');
  /** What loading or the last save said. */
  said = $state.raw<Said | null>(null);
  readonly saving = new Action();

  /** It was asked for once: the first section that needs it does. */
  private asked = false;

  constructor(private readonly app: Requester) {}

  /** The sessions per user for everyone, as saved; `null` until the settings are had. */
  get defaultLimit(): number | null {
    return this.saved?.sessionsPerUser ?? null;
  }

  ensure() {
    if (!this.asked) void this.load();
  }

  async load() {
    this.asked = true;
    const answer = await load(this.app, limits.settingsPath, decodeAppSettings);
    if ('problem' in answer) {
      this.said = { ok: false, text: answer.problem };
      return;
    }
    const settings = answer.value;
    this.saved = settings;
    this.perUser = settings.perUser;
    this.servers = settings.servers;
    this.idle = settings.idle;
    this.minecraftIdle = settings.minecraftIdle;
    this.watch = settings.watch;
  }

  get form(): SettingsFormJs {
    return settingsForm(t(), this.saved, this, this.saving.busy);
  }

  /** A field typed into: what was said goes. */
  edited() {
    this.said = null;
  }

  save() {
    const form = this.form;
    const settings = form.settings;
    const body = form.body;
    if (!form.ready || !settings || body == null) return Promise.resolve();
    return this.saving.run(async () => {
      const problem = await send(this.app, 'PUT', limits.settingsPath, body);
      if (problem !== null) {
        this.said = { ok: false, text: problem };
        return null;
      }
      this.saved = settings;
      this.said = { ok: true, text: adminTexts(t()).users.saved };
      return null;
    });
  }
}

/** What runs now: the tracker's and the gateway's versions, this page's, the gateway's Archipelago releases. */
export class VersionsState {
  versions = $state.raw<VersionsJs | null>(null);
  problem = $state<string | null>(null);

  constructor(private readonly app: Requester) {}

  async load() {
    const answer = await load(this.app, limits.versionsPath, decodeVersions);
    if ('problem' in answer) this.problem = answer.problem;
    else this.versions = answer.value;
  }
}

// The APWorlds

/**
 * The APWorlds' card: the releases and their libraries; an upload, a try or a removal going on ([busy]: what it does),
 * what the last one said ([outcome], a line each), an upload's files as [pills] and its question ([asking]: the file
 * that would replace something).
 */
export class ApworldsState {
  info = $state.raw<ArchipelagoInfoJs | null>(null);
  problem = $state<string | null>(null);
  busy = $state<string | null>(null);
  outcome = $state.raw<Said[]>([]);
  pills = $state.raw<UploadPill[]>([]);
  asking = $state.raw<{ about: ApworldResultJs; answer: (yes: boolean) => void } | null>(null);
  /** The last upload's lines go once this one brings something (a file, or one left out). */
  private fresh = false;

  constructor(
    private readonly app: Requester,
    private readonly wait: Wait = browserWait,
  ) {}

  async load() {
    const answer = await load(this.app, limits.apworldsPath, decodeArchipelagoInfo);
    if ('problem' in answer) this.problem = answer.problem;
    else {
      this.info = answer.value;
      this.problem = null;
    }
  }

  private pill(file: string, state: UploadState, detail: string | null = null) {
    this.pills = this.pills.map((pill) => (pill.file === file ? { file, state, detail } : pill));
  }

  /** Files arrived from the picker. */
  picking() {
    this.fresh = true;
  }

  private startOver() {
    if (!this.fresh) return;
    this.fresh = false;
    this.outcome = [];
    this.pills = [];
  }

  /** A picked file left out unread: a line. */
  pickProblem(file: string, problem: PickProblem) {
    this.startOver();
    this.outcome = [...this.outcome, { ok: false, text: adminPickProblem(t(), file, problem, limits.apworldBytes) }];
  }

  /** [files] of [release] together: it lists its games once for all of them. */
  private async send(
    release: string,
    files: PickedFile[],
    replace: boolean,
    label: string,
  ): Promise<{ value: ApworldResultJs[] } | { problem: string }> {
    this.busy = label;
    const body = apworldUploadBody(
      release,
      files.map((file) => file.fileName),
      files.map((file) => file.content),
      replace,
    );
    const answer = await call(this.app, 'POST', limits.apworldsPath, body);
    if (!answer.ok) return { problem: answer.message };
    const results = decodeApworldResults(t(), answer.body);
    return results ? { value: Array.from(results) } : { problem: unexpected() };
  }

  /** The picked [files] into [release]'s library: in as few requests as the size allows, what replaces asked first. */
  async upload(release: string, files: PickedFile[]) {
    // One upload at a time (a second pick while one goes is dropped)
    if (files.length === 0 || this.busy !== null) return;
    const a = adminTexts(t()).apworlds;
    this.startOver();
    this.pills = files.map((file) => ({ file: file.fileName, state: 'WAITING', detail: null }));
    const parts = Array.from(apworldParts(files.map((file) => file.content.length)), (part) =>
      Array.from(part, (i) => files[i]!),
    );
    for (const [i, part] of parts.entries()) {
      const label = a.uploading(part.map((file) => file.fileName).join(', '), i + 1, parts.length);
      for (const file of part) this.pill(file.fileName, 'CHECKING');
      const sent = await this.send(release, part, false, label);
      if ('problem' in sent) {
        for (const file of part) this.pill(file.fileName, 'FAILED', sent.problem);
        continue;
      }
      for (const r of sent.value) {
        // What it brought, or why not: its pill's tip
        if (!r.conflict) this.pill(r.file, r.ok ? 'ADDED' : 'FAILED', r.line);
      }
      void this.load();
      const held = part.flatMap((file, k) => {
        const r = sent.value[k];
        return r?.conflict ? [{ file, r }] : [];
      });
      for (const { r } of held) this.pill(r.file, 'ASKING');
      const replacing: typeof held = [];
      for (const h of held) {
        if (await question((asking) => (this.asking = asking), h.r)) replacing.push(h);
      }
      for (const h of held) if (!replacing.includes(h)) this.pill(h.r.file, 'SKIPPED', a.skipped(h.r.file));
      if (replacing.length === 0) continue;
      for (const { file } of replacing) this.pill(file.fileName, 'CHECKING');
      const again = await this.send(
        release,
        replacing.map(({ file }) => file),
        true,
        label,
      );
      if ('problem' in again) {
        for (const { file } of replacing) this.pill(file.fileName, 'FAILED', again.problem);
      } else {
        for (const r of again.value) this.pill(r.file, r.ok ? 'ADDED' : 'FAILED', r.line);
      }
      void this.load();
    }
    this.busy = null;
    // Everything added: the pills go by themselves after a while (what went wrong stays until cleared)
    const finished = this.pills;
    if (finished.every((pill) => pill.state === 'ADDED')) {
      await this.wait(limits.clearMs);
      if (this.pills === finished) this.pills = [];
    }
  }

  /** [other] (another release's uploaded file) tried with [release]. */
  async tryWith(release: string, other: OtherApworldJs) {
    // One at a time: busy at once, so a second click before the request goes is dropped
    if (this.busy !== null) return;
    this.busy = adminTexts(t()).apworlds.trying(other.file, release);
    this.outcome = [];
    this.pills = [];
    const answer = await call(this.app, 'POST', limits.apworldsTryPath, other.tryBody(release));
    if (answer.ok) {
      const r = decodeApworldResult(t(), answer.body);
      this.outcome = [r ? { ok: r.ok, text: r.line } : { ok: false, text: unexpected() }];
    } else {
      this.outcome = [{ ok: false, text: answer.message }];
    }
    this.busy = null;
    void this.load();
  }

  /** The uploaded [files] (their names) out of [release]'s library, together. */
  async remove(release: string, files: string[]) {
    if (this.busy !== null) return;
    await this.removing(release, files, apworldRemovalBody(release, files));
  }

  /** The older version [hash] of [release], shown as [title], for good. */
  async removeOlder(release: string, { hash, title }: { hash: string; title: string }) {
    if (this.busy !== null) return;
    await this.removing(release, [title], apworldRemovalBody(release, [], [hash]));
  }

  private async removing(release: string, names: string[], body: string) {
    const a = adminTexts(t()).apworlds;
    this.busy = a.removing(names.join(', '));
    this.outcome = [];
    this.pills = [];
    const problem = await send(this.app, 'POST', limits.apworldsRemovePath, body);
    this.outcome =
      problem === null ?
        names.map((name) => ({ ok: true, text: a.removed(name, release) }))
      : [{ ok: false, text: problem }];
    this.busy = null;
    void this.load();
  }

  /** What the last one said goes (a click). */
  clear() {
    this.pills = [];
    this.outcome = [];
  }
}

// The game icons

/**
 * The game icons' card: every icon and the sessions' games without one; an upload (the picture compacted first) or a
 * removal going on ([busy]: what it says), what the last one said, the removal's question ([removing]: its game), a
 * game typed in ([other]). [refresh]: every chip on the page shows the change.
 */
export class GameIconsState {
  list = $state.raw<GameIconListJs | null>(null);
  problem = $state<string | null>(null);
  busy = $state<string | null>(null);
  outcome = $state.raw<Said | null>(null);
  other = $state('');
  removing = $state<string | null>(null);

  constructor(
    private readonly app: Requester,
    private readonly refresh: () => void,
    private readonly images: ImageTools = browserImages,
  ) {}

  async load() {
    const answer = await detailed(this.app, 'GET', limits.gameIconsPath);
    if (!answer.ok) {
      this.problem = answer.message;
      return;
    }
    const list = decodeGameIconList(t(), answer.body);
    if (list) {
      this.list = list;
      this.problem = null;
    } else this.problem = unexpected();
  }

  private changed() {
    void this.load();
    this.refresh();
  }

  pickProblem(file: string, problem: PickProblem) {
    this.outcome = { ok: false, text: adminPickProblem(t(), file, problem, limits.gameIconBytes) };
  }

  /** [base64] (a picture) drawn at most [limits.gameIconEdge] px on its longer side; `null`: not a picture. */
  private async compacted(base64: string): Promise<string | null> {
    const size = await this.images.size(base64);
    if (!size) return null;
    const [width = 0, height = 0] = Array.from(compactSize(size.width, size.height));
    if (width === size.width && height === size.height) return base64;
    return this.images.compact(base64, width, height);
  }

  /** [file] (a picture, base64) as [game]'s icon: compacted to its edge first (a smaller one goes as it is). */
  async upload(game: string, file: PickedFile) {
    if (this.busy !== null || game.trim() === '') return;
    const g = adminTexts(t()).gameIcons;
    const compacted = await this.compacted(file.content);
    if (compacted === null) {
      this.outcome = { ok: false, text: g.notAdded(game, g.notAnImage) };
      return;
    }
    if (this.busy !== null) return;
    this.busy = g.uploading(game);
    this.outcome = null;
    const answer = await detailed(this.app, 'POST', limits.gameIconsPath, gameIconUploadBody(game, compacted));
    const outcome =
      answer.ok ?
        (gameIconOutcome(t(), game, answer.body) ?? { ok: false, text: g.notAdded(game, unexpected()) })
      : { ok: false, text: g.notAdded(game, answer.message) };
    this.outcome = { ok: outcome.ok, text: outcome.text };
    if (outcome.ok && game === this.other.trim()) this.other = '';
    this.busy = null;
    this.changed();
  }

  /** [game]'s icon removed (asked first). */
  async remove(game: string) {
    this.removing = null;
    this.busy = game;
    const answer = await detailed(this.app, 'POST', limits.gameIconsRemovePath, gameIconRemovalBody(game));
    this.outcome =
      answer.ok ?
        gameIconRemoved(answer.body) ?
          { ok: true, text: adminTexts(t()).gameIcons.removed(game) }
        : { ok: false, text: unexpected() }
      : { ok: false, text: answer.message };
    this.busy = null;
    this.changed();
  }
}

// The tracker packs

/**
 * The tracker packs' card: the packs and the games they can be for; an upload, a pack prepared again or a deletion
 * going on ([busy]: what it says), what the last one said ([outcome]), an upload's [pill] and its question
 * ([asking]: the pack of its ID that is there).
 */
export class TrackerPacksState {
  list = $state.raw<TrackerPackListJs | null>(null);
  problem = $state<string | null>(null);
  busy = $state<string | null>(null);
  outcome = $state.raw<Said | null>(null);
  pill = $state.raw<UploadPill | null>(null);
  asking = $state.raw<{ about: TrackerPackJs; answer: (yes: boolean) => void } | null>(null);

  constructor(
    private readonly app: Requester,
    private readonly wait: Wait = browserWait,
  ) {}

  async load() {
    const answer = await load(this.app, limits.trackerPacksPath, decodeTrackerPackList);
    if ('problem' in answer) this.problem = answer.problem;
    else {
      this.list = answer.value;
      this.problem = null;
    }
  }

  pickProblem(file: string, problem: PickProblem) {
    this.pill = null;
    this.outcome = { ok: false, text: adminPickProblem(t(), file, problem, limits.trackerPackBytes) };
  }

  private async send(
    file: PickedFile,
    replace: boolean,
  ): Promise<{ value: TrackerPackResultJs } | { problem: string }> {
    const body = trackerPackUploadBody(file.fileName, file.content, replace);
    const answer = await call(this.app, 'POST', limits.trackerPacksPath, body);
    if (!answer.ok) return { problem: answer.message };
    const result = decodeTrackerPackResult(t(), answer.body);
    return result ? { value: result } : { problem: unexpected() };
  }

  /** The upload's pill for [r]: taken, or why not. */
  private ended(r: TrackerPackResultJs) {
    this.pill = { file: r.file, state: r.ended.ok ? 'ADDED' : 'FAILED', detail: r.ended.text };
  }

  /** A picked pack (a zip, base64): one of the same pack and version is replaced only once that is confirmed. */
  async upload(file: PickedFile) {
    if (this.busy !== null) return;
    const p = adminTexts(t()).trackerPacks;
    const name = file.fileName;
    this.busy = p.uploading(name);
    this.outcome = null;
    this.pill = { file: name, state: 'CHECKING', detail: p.pillChecking };
    const sent = await this.send(file, false);
    if ('problem' in sent) {
      this.pill = { file: name, state: 'FAILED', detail: sent.problem };
    } else if (!sent.value.conflict) {
      this.ended(sent.value);
    } else {
      this.pill = { file: name, state: 'ASKING', detail: p.pillAsking };
      const replace = await question((asking) => (this.asking = asking), sent.value.conflict);
      if (!replace) {
        this.pill = { file: name, state: 'SKIPPED', detail: p.skipped(name) };
      } else {
        this.pill = { file: name, state: 'CHECKING', detail: p.pillChecking };
        const again = await this.send(file, true);
        if ('problem' in again) this.pill = { file: name, state: 'FAILED', detail: again.problem };
        else this.ended(again.value);
      }
    }
    this.busy = null;
    void this.load();
    // Taken without trouble: its pill goes by itself after a while
    const shown = this.pill;
    if (shown?.state === 'ADDED') {
      await this.wait(limits.clearMs);
      if (this.pill === shown) this.pill = null;
    }
  }

  private async change(pack: TrackerPackJs, method: string, body: string | null) {
    if (this.busy !== null) return;
    this.busy = adminTexts(t()).trackerPacks.working(pack.name(t()));
    this.outcome = null;
    const answer = await call(this.app, method, trackerPackPath(pack.id), body);
    if (answer.ok) {
      const list = decodeTrackerPackList(answer.body);
      if (list) this.list = list;
      else this.outcome = { ok: false, text: unexpected() };
    } else this.outcome = { ok: false, text: answer.message };
    this.busy = null;
  }

  /** [pack] set as [body] says (prepared again where its game or variant changes: a moment). */
  set(pack: TrackerPackJs, body: string) {
    return this.change(pack, 'PUT', body);
  }

  /** [pack] deleted (asked first). */
  remove(pack: TrackerPackJs) {
    return this.change(pack, 'DELETE', null);
  }

  clear() {
    this.pill = null;
    this.outcome = null;
  }
}
