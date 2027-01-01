<!--
  The panel's sessions: the ones the user manages (an Administrator: every one), asked for every 15 s and after every
  action. In a frame on top the running session picked in the switch ([picked], from the route; else the newest running
  one): its state with its game server, and the rest in tabs ([part] from the route, [onpart] goes to another); for a
  session the user only supports, support's view. *New
  session* at the switch's right (marked while its page is open, drawing the eye while none is running) opens the new
  session's page ([picked] `+new`, `#/manage/new`; the switch then shows none picked): the form, and once a session is
  made the sessions asked for again and its page. Below the frame the finished ones (not the ones the user only
  supports), with their actions. [onpage] goes to another session (or the new session's page), [onspoiler] to a spoiler
  log (`true`: its question answered here), [ondashboard] to a dashboard.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { managePage, newPage, type SessionPart } from '#lib/shared.ts';
  import PageButton from '#lib/ui/PageButton.svelte';
  import SearchableSelect from '#lib/ui/SearchableSelect.svelte';
  import { builds } from '#lib/ui/motion.ts';
  import { PastActions } from './actions.svelte.ts';
  import { browserPanelDeps, ManageCache, ManageOverview, type PanelDeps } from './manage.svelte.ts';
  import NewSessionSection from './new/NewSessionSection.svelte';
  import PastSessions from './PastSessions.svelte';
  import SelectedSession from './SelectedSession.svelte';
  import SupportedSession from './SupportedSession.svelte';

  /** The panel's headings (the session's), a little bigger than the sections' below them. */
  const HEADING = 20;
  /** How often the times are counted again (the uptime, the person's panel). */
  const TICK_MS = 30_000;

  let {
    app,
    administrator,
    picked,
    part,
    onpage,
    onpart,
    onspoiler,
    ondashboard,
    ontogether,
    deps = browserPanelDeps,
  }: {
    app: Requester;
    administrator: boolean;
    picked: string | null;
    part: SessionPart;
    onpage: (id: string) => void;
    onpart: (id: string, part: SessionPart) => void;
    onspoiler: (id: string, confirmed: boolean) => void;
    ondashboard: (id: string) => void;
    /** A session its players put together was started. */
    ontogether: (id: string) => void;
    deps?: PanelDeps;
  } = $props();

  const cache = untrack(() => new ManageCache(app, deps));
  const overview = untrack(
    () =>
      new ManageOverview(app, deps, (loaded) => {
        // What a Session-Manager sees of a session ahead; support gets its own (the session's page loads it)
        const running = Array.from(loaded.running);
        const managed = running.filter((id) => !loaded.entry(t(), id, administrator)?.supportOnly);
        cache.prefetch(managed, running);
      }),
  );
  const pastActions = untrack(() => new PastActions(app, () => void overview.load()));
  /** The new session's page (no session's ID looks like it). */
  const NEW_PAGE = newPage();
  let now = $state(Date.now());

  $effect(() => {
    overview.start();
    const timer = setInterval(() => (now = Date.now()), TICK_MS);
    return () => {
      overview.stop();
      cache.stop();
      clearInterval(timer);
    };
  });

  /** The sessions asked for again (an account was invited or changed). */
  export function reload() {
    void overview.load();
  }

  const loaded = $derived(overview.overview);
  // A deleted (or finished) session's page goes to the newest running one; with none running, to none
  const page = $derived(managePage(picked, loaded) ?? null);
  // The session shown: none on the new session's page
  const session = $derived(page === NEW_PAGE ? null : page);
  // The picked session's game server as its stream has it, above (the switch, the state's lines) as in its block
  const server = $derived(session ? cache.repository(session).state : null);
  const shown = $derived(loaded?.withServer(session, server) ?? null);
  const entry = $derived(session && shown ? (shown.entry(t(), session, administrator) ?? null) : null);
  // Support's view and the manager's sections only for looks: the tracker keeps `…/manage` to the managers
  const supportOnly = $derived(entry?.supportOnly ?? false);
  const options = $derived(
    shown ? Array.from(shown.options(t())).map((o) => ({ value: o.value, label: o.label, detail: o.detail })) : [],
  );
  const past = $derived(shown ? Array.from(shown.past(t(), administrator)) : []);
</script>

{#if overview.problem}<p class="problem" data-testid="manage-problem">{overview.problem}</p>{/if}
<div class="frame" data-testid="manage-frame" {@attach builds(() => (loaded ? (page ?? 'none') : null))}>
  <div class="switch" style:--heading="{HEADING}px">
    <h2 class="switch-title heading">{t().dashboard.session}</h2>
    {#if loaded && loaded.noneRunning}
      <span class="none heading" data-testid="none-running">{t().sessionAdmin.noneRunning}</span>
    {:else}
      <span class="picker">
        <SearchableSelect
          {options}
          selected={session ?? ''}
          onselect={(id) => {
            if (id) onpage(id);
          }}
          label={t().dashboard.session}
          placeholder={t().sessionAdmin.pickOne}
          heading={HEADING}
          testid="manage-switch"
        />
      </span>
    {/if}
    <span data-testid="new-session-button">
      <PageButton
        active={page === NEW_PAGE}
        attention={(loaded?.noneRunning ?? false) && page !== NEW_PAGE}
        onclick={() => onpage(NEW_PAGE)}>{t().sessionAdmin.newSession}</PageButton
      >
    </span>
  </div>
  {#if page === NEW_PAGE}
    <NewSessionSection
      {app}
      overview={loaded}
      {administrator}
      oncreated={(id) =>
        void overview.load().then(() => {
          onpage(id);
        })}
      {ontogether}
      {deps}
    />
  {:else if session === null}
    {#if loaded}<p class="muted">{t().sessionAdmin.nothingRunning}</p>{/if}
  {:else}
    {@const id = session}
    {#key `${id} ${supportOnly}`}
      {#if supportOnly && entry}
        <SupportedSession
          {app}
          {entry}
          {part}
          onpart={(to) => onpart(id, to)}
          ondashboard={() => ondashboard(id)}
          onspoiler={(confirmed) => onspoiler(id, confirmed)}
          {deps}
        />
      {:else}
        <SelectedSession
          {app}
          {id}
          {administrator}
          {entry}
          overview={shown}
          {cache}
          {now}
          {part}
          onpart={(to) => onpart(id, to)}
          onspoiler={(confirmed) => onspoiler(id, confirmed)}
          ondashboard={() => ondashboard(id)}
          onchanged={() => void overview.load()}
          {deps}
        />
      {/if}
    {/key}
  {/if}
</div>
<PastSessions sessions={past} {now} actions={pastActions} onspoiler={(id) => onspoiler(id, false)} />

<style>
  /* The session's space: framed and tinted, apart from what concerns every session below it */
  .frame {
    display: flex;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
    padding: 14px;
    border-radius: var(--r-20);
    /* Its border over the padding: it takes no room */
    box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--c-accent) 30%, transparent);
    background-color: color-mix(in srgb, var(--c-accent) 5%, transparent);
  }

  .switch {
    display: flex;
    align-items: center;
    gap: 6px;
    min-width: 0;
  }

  .switch-title {
    flex: none;
    font-size: calc(var(--heading) * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .none {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    padding-left: 8px;
    color: var(--c-muted);
    font-size: calc(var(--heading) * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .picker {
    display: flex;
    flex: 1;
    min-width: 0;
  }

  .muted {
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
  }
</style>
