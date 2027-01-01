// The settings of a session being put together, as its managers share them: a new session's form (NewSession) whose
// slots are the draft's. A change here is saved a moment later, one made elsewhere taken unless one here waits; the
// session is generated as any new one
import type { Requester } from '#lib/app/call.ts';
import type { MapDeps } from '#lib/maps/maps.svelte.ts';
import { NewSession } from '#lib/manage/new/newsession.svelte.ts';
import { draftPath, type AdminOverviewJs, type CreationJs, type Draft, type DraftView } from '#lib/shared.ts';
import type { Together } from './together.svelte.ts';

export const SAVED_AFTER_MS = 600;

export class SharedSettings {
  readonly session: NewSession;
  /** As the server has them. */
  private saved: string | null = null;
  /** The slots the form has. */
  private slots = '';
  private timer: unknown = null;

  constructor(
    app: Requester,
    private readonly together: Together,
    private readonly deps: MapDeps,
    oncreated: (creation: CreationJs) => void,
  ) {
    this.session = new NewSession(app, deps, oncreated);
  }

  /** The draft as it is now: its slots, and the settings where another manager changed them. */
  follow(overview: AdminOverviewJs, draft: Draft, view: DraftView) {
    const session = this.session;
    session.begin(overview, draft.id);
    const first = this.saved === null;
    let form = session.form;
    const slots = JSON.stringify([view.files, [...view.users]]);
    const other = slots !== this.slots;
    if (other) form = form.withDraft(view.files, view.users, view.accounts);
    const unsaved = !first && form.draftSettings() !== this.saved;
    if (!unsaved) {
      const release = form.version;
      if (draft.settings !== null) form = form.withDraftSettings(draft.settings);
      // A release picked that is installed no longer
      if (release !== null && !overview.data.apVersions.includes(form.version ?? '')) form = form.withVersion(release);
      this.saved = form.draftSettings();
    }
    const again = other || form.version !== session.form.version;
    this.slots = slots;
    session.form = form;
    if (again && view.files.length > 0) void session.inspect();
  }

  /** The form as it is now: saved a moment after its last change. */
  keep() {
    if (this.saved === null || this.session.form.draftSettings() === this.saved) return;
    this.deps.clearTimeout(this.timer);
    this.timer = this.deps.setTimeout(() => void this.save(), SAVED_AFTER_MS);
  }

  private async save(): Promise<boolean> {
    this.deps.clearTimeout(this.timer);
    const settings = this.session.form.draftSettings();
    if (settings === this.saved) return true;
    const before = this.saved;
    this.saved = settings;
    const problem = await this.together.change('PUT', ['settings'], settings, true);
    if (problem === null) return true;
    if (this.saved === settings) this.saved = before;
    this.together.refused = problem;
    return false;
  }

  async generate(draft: Draft) {
    // A failed one leaves the draft: its settings as they are now
    if (!(await this.save())) return;
    await this.session.generate(draft.id, draftPath(draft.id, 'generate'), this.session.form.draftBody(draft.revision));
    if (!this.session.busy) await this.together.load();
  }

  stop() {
    this.deps.clearTimeout(this.timer);
    void this.save();
    this.session.stop();
  }
}
