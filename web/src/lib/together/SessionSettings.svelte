<!--
  What only the managers see of a session being put together: how many slots each player may add, the session's settings
  (a new session's form, with the players' slots) and its generation, once everyone is ready. [oncreated]: it is made.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { browserPanelDeps, ManageOverview, type PanelDeps } from '#lib/manage/manage.svelte.ts';
  import CreateForm from '#lib/manage/new/CreateForm.svelte';
  import Labeled from '#lib/manage/new/Labeled.svelte';
  import {
    newSessionHead,
    newSessionView,
    SLOTS_EACH_MAX,
    type Draft,
    type DraftView,
  } from '#lib/shared.ts';
  import NumberField from '#lib/ui/NumberField.svelte';
  import { SharedSettings } from './settings.svelte.ts';
  import type { Together } from './together.svelte.ts';

  let {
    app,
    together,
    draft,
    view,
    administrator,
    oncreated,
    onbusy,
    deps = browserPanelDeps,
  }: {
    app: Requester;
    together: Together;
    draft: Draft;
    view: DraftView;
    administrator: boolean;
    oncreated: () => void;
    /** It generates from here: its progress shows here. */
    onbusy: (busy: boolean) => void;
    deps?: PanelDeps;
  } = $props();

  const overview = untrack(() => new ManageOverview(app, deps, () => {}));
  const settings = untrack(() => new SharedSettings(app, together, deps, () => oncreated()));
  const session = untrack(() => settings.session);
  let now = $state(untrack(() => deps.now()));
  let each = $derived(String(draft.slotsEach));

  const w = $derived(t().together);
  const head = $derived(newSessionHead(t(), overview.overview));
  const ready = $derived(view.ready && !draft.generating && !head.full && !head.atLimit);
  const form = $derived(newSessionView(t(), session.form, overview.overview, administrator, ready));

  $effect(() => {
    overview.start();
    return () => {
      overview.stop();
      settings.stop();
    };
  });
  $effect(() => {
    const [loaded, now, shown] = [overview.overview, draft, view];
    if (loaded && !session.busy) untrack(() => settings.follow(loaded, now, shown));
  });
  $effect(() => {
    void session.form;
    untrack(() => settings.keep());
  });
  $effect(() => {
    const shown = form;
    untrack(() => session.follow(shown));
  });
  $effect(() => {
    onbusy(session.busy);
    if (!session.busy) return;
    now = deps.now();
    const timer = setInterval(() => (now = deps.now()), 1000);
    return () => clearInterval(timer);
  });

  function setEach(value: string) {
    each = value;
    const most = Number(value);
    if (value !== '' && most >= 1 && most <= SLOTS_EACH_MAX && most !== draft.slotsEach) {
      void together.change('PUT', [], JSON.stringify({ slotsEach: most }));
    }
  }
</script>

<div class="card form" data-testid="draft-session">
  {#if !session.busy}
    <Labeled label={w.slotsEach} tip={w.slotsEachTip}>
      <NumberField
        value={each}
        min={1}
        max={SLOTS_EACH_MAX}
        minHeight={34}
        label={w.slotsEach}
        onchange={setEach}
        testid="draft-slots-each"
      />
    </Labeled>
    {#if head.full}<p class="trap">{t().sessionAdmin.everyServerInUse}</p>{/if}
    {#if head.atLimit}<p class="trap">{t().sessionAdmin.atLimit}</p>{/if}
  {/if}
  {#if overview.problem && !overview.overview}<p class="trap">{overview.problem}</p>{/if}
  {#if view.files.length === 0}<p class="muted">{w.settingsLater}</p>{/if}
  {#if view.files.length > 0 || session.busy || session.failedId !== null}
    <CreateForm {session} view={form} id={draft.id} {now} ongenerate={() => void settings.generate(draft)} />
  {/if}
  {#if view.waiting && !session.busy}<p class="warn" data-testid="draft-waiting">{view.waiting}</p>{/if}
</div>

<style>
  .form {
    display: flex;
    flex-direction: column;
    gap: 12px;
    min-width: 0;
    padding: 16px;
  }

  .muted,
  .warn,
  .trap {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .warn {
    color: var(--c-warn);
  }

  .trap {
    color: var(--c-trap);
  }
</style>
