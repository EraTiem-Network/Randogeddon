<!--
  What only the managers see of a session being put together. On top whether it can be generated: how many are locked
  in, who it waits for, what is wrong, *Generate and start* (while it generates: the generation, and how a failed one
  ended). Below it, in groups that fold: the slots and locks (how many slots each player may add, the locks, everyone's
  slots under who added them: PlayerSlots.svelte), and once there are slots the options by topic
  (OptionGroups.svelte). [oncreated]: it is made.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import Icon from '#lib/icons/Icon.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { browserPanelDeps, ManageOverview, type PanelDeps } from '#lib/manage/manage.svelte.ts';
  import Generating from '#lib/manage/new/Generating.svelte';
  import GenerationEnd from '#lib/manage/new/GenerationEnd.svelte';
  import GenerationError from '#lib/manage/new/GenerationError.svelte';
  import Labeled from '#lib/manage/new/Labeled.svelte';
  import LockSettings from '#lib/manage/new/LockSettings.svelte';
  import OptionGroups from '#lib/manage/new/OptionGroups.svelte';
  import {
    newSessionHead,
    newSessionView,
    slotGroups,
    SLOTS_EACH_MAX,
    type Draft,
    type DraftView,
  } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import FoldGroup from '#lib/ui/FoldGroup.svelte';
  import NumberField from '#lib/ui/NumberField.svelte';
  import ProgressBar from '#lib/ui/ProgressBar.svelte';
  import PlayerSlots from './PlayerSlots.svelte';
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
  let slotsOpen = $state(true);

  const w = $derived(t().together);
  const head = $derived(newSessionHead(t(), overview.overview));
  const ready = $derived(view.ready && !draft.generating && !head.full && !head.atLimit);
  const form = $derived(newSessionView(t(), session.form, overview.overview, administrator, ready));
  const groups = $derived(slotGroups(view, Array.from(form.slots)));
  const problems = $derived([
    ...(head.full ? [t().sessionAdmin.everyServerInUse] : []),
    ...(head.atLimit ? [t().sessionAdmin.atLimit] : []),
    ...(overview.problem && !overview.overview ? [overview.problem] : []),
    ...form.refused,
    ...form.problems,
    ...(form.noRelease != null ? [form.noRelease] : []),
  ]);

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

<div class="session" data-testid="draft-session">
  {#if session.busy}
    <div class="card status"><Generating {session} id={session.sentId ?? draft.id} {now} /></div>
  {:else}
    <div class="card status" data-testid="draft-status">
      <div class="top">
        <div class="progress">
          <p class="count">{view.subtitle}</p>
          <span class="bar"><ProgressBar fraction={view.fraction} height={6} label={view.subtitle} /></span>
        </div>
        <span data-testid="new-generate">
          <Button enabled={form.canGenerate} onclick={() => void settings.generate(draft)}>{form.generate}</Button>
        </span>
      </div>
      {#if view.waiting.length > 0}
        <div class="lines" data-testid="draft-waiting">
          {#each view.waiting as line, i (i)}<p class="warn">{line}</p>{/each}
        </div>
      {:else if view.ready}
        <p class="ok" data-testid="draft-ready">
          <Icon name="CHECK" size={12} color="var(--c-ok)" />
          <span>{w.everyoneReady}</span>
        </p>
      {/if}
      {#each problems as line, i (i)}<p class="trap" data-testid="new-problem">{line}</p>{/each}
      {#if form.missing != null}<p class="warn" data-testid="new-missing">{form.missing}</p>{/if}
      <GenerationEnd {session} />
      {#if session.failedId == null && session.error}
        <GenerationError message={session.error.message} detail={session.error.detail} />
      {/if}
    </div>
    <FoldGroup
      title={w.slotsAndLocks}
      summary="{form.summaries.slots} · {view.limit}"
      alert={form.lonely.length > 0}
      bind:open={slotsOpen}
      testid="draft-slots"
    >
      <span class="each">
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
      </span>
      <LockSettings {session} view={form} />
      {#each groups as group (group.person?.id ?? '')}
        <div class="divider"></div>
        <PlayerSlots {group} {session} />
      {/each}
    </FoldGroup>
    {#if form.slots.length > 0}
      <OptionGroups {session} view={form} />
    {:else}
      <p class="muted later">{w.settingsLater}</p>
    {/if}
  {/if}
</div>

<style>
  .session {
    display: flex;
    flex-direction: column;
    gap: 10px;
    min-width: 0;
  }

  .status {
    display: flex;
    flex-direction: column;
    gap: 12px;
    min-width: 0;
    padding: 16px;
  }

  /* The button beside how far it is, or below it on a narrow page */
  .top {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 12px 16px;
  }

  .progress {
    display: flex;
    flex: 1 1 220px;
    flex-direction: column;
    gap: 10px;
    min-width: 0;
  }

  .count {
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .bar {
    display: flex;
    max-width: 420px;
  }

  .lines {
    display: flex;
    flex-direction: column;
    gap: 6px;
  }

  .each {
    display: flex;
  }

  .muted,
  .warn,
  .trap,
  .ok {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .muted {
    color: var(--c-muted);
  }

  .later {
    padding: 0 16px;
  }

  .warn {
    color: var(--c-warn-text);
  }

  .trap {
    color: var(--c-trap);
  }

  .ok {
    display: flex;
    align-items: center;
    gap: 6px;
    color: var(--c-ok-text);
  }
</style>
