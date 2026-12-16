// One request at a time (the old app's rememberAction): a second click, or Enter, while one goes is dropped; what
// went wrong is [problem] until the next one.

export class Action {
  busy = $state(false);
  problem = $state<string | null>(null);

  /** Runs [work] unless one runs already; its answer (`null`: it went well) is the problem shown. */
  async run(work: () => Promise<string | null>) {
    if (this.busy) return;
    this.busy = true;
    this.problem = null;
    try {
      this.problem = await work();
    } finally {
      this.busy = false;
    }
  }
}
