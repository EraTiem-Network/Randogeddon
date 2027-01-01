<!--
  A session's dashboard for the logged-in user: the notices (its game server asleep, the tracker unable to follow it, a
  Session-Manager away), the finish banner, the Overview's tiles beside *Your connection* where the page is wide enough
  (else the connection above them), the players, the hints and the live feed: beside players and hints (right or left,
  as tall as they are together, at least 420 px) on a wide page, else right after the players or at the very end; hidden
  by its button or the top card's, pinned by its pin (a window over the pages then, FloatingFeed in the frame; all kept
  in this browser). Last, for the session's players, its watchers and its share link (WatchersSection). A person's and a
  slot's panel on a click. The session's live data is the frame's repository (session.svelte.ts): nothing shows until
  its summary is there (the top card says *Connecting…*); then its parts build up, once for a session. Where it stands
  is lib/shared's `dashboardLayout`.
-->
<script lang="ts">
  import { Action } from '#lib/app/action.svelte.ts';
  import { call } from '#lib/app/call.ts';
  import { frame } from '#lib/app/frame.ts';
  import { go } from '#lib/app/nav.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import FinishShow from '#lib/replay/FinishShow.svelte';
  import { dashboardLayout, dashboardNotices, feedDocked, finishPath, spoilerHash } from '#lib/shared.ts';
  import { builds } from '#lib/ui/motion.ts';
  import Banner from './Banner.svelte';
  import Connection from './Connection.svelte';
  import Feed from './Feed.svelte';
  import FinishBanner from './FinishBanner.svelte';
  import Hints from './Hints.svelte';
  import Moments from './Moments.svelte';
  import OwnHintDialog from './OwnHintDialog.svelte';
  import People from './People.svelte';
  import PersonDialog from './PersonDialog.svelte';
  import PlayerDetail from './PlayerDetail.svelte';
  import { dashboardSettings, pinFeed, placeFeed, showFeed } from './settings.svelte.ts';
  import Stats from './Stats.svelte';
  import WatchersSection from './WatchersSection.svelte';

  let { id }: { id: string } = $props();

  /** How often the times shown (played, ago) move on between changes. */
  const TICK_MS = 30_000;

  const f = frame();
  const me = $derived(f.app.me);
  const repository = $derived(f.session && f.session.id === id ? f.session : null);
  const summary = $derived(repository?.summary ?? null);
  const entry = $derived(f.app.sessions?.find((s) => s.id === id) ?? null);
  const mine = $derived((entry?.mySlots.length ?? 0) > 0);
  const role = $derived(entry?.myRole ?? null);
  const admin = $derived((me?.administrator ?? false) || role === 'manager');

  let now = $state(Date.now());
  let contentWidth = $state(0);
  let detailSlot = $state<number | null>(null);
  let detailPerson = $state<string | null>(null);
  let picking = $state(false);
  let show: ReturnType<typeof FinishShow> | undefined = $state();
  // Finishing now or cancelling it: once at a time, a refusal shown below
  const finishing = new Action();

  // Another session: its panels closed (its slots have other numbers)
  $effect(() => {
    void id;
    detailSlot = null;
    detailPerson = null;
    picking = false;
  });

  // The clock the times are counted to: every 30 seconds, and with every change of the session
  $effect(() => {
    void summary?.version;
    now = Date.now();
    const timer = setInterval(() => (now = Date.now()), TICK_MS);
    return () => clearInterval(timer);
  });

  const layout = $derived(
    dashboardLayout(
      f.width,
      contentWidth,
      mine,
      dashboardSettings.bridgeOpen,
      // Pinned, the feed is a window over the page, not in the dashboard's layout
      feedDocked(dashboardSettings.feedVisible, dashboardSettings.feedPinned),
      dashboardSettings.feedPosition,
    ),
  );
  const notices = $derived(summary ? Array.from(dashboardNotices(summary, t())) : []);
  /** Players with slots pick hints of their own, in a session made with them. */
  const onpick = $derived(
    summary && mine && summary.hintPicks > 0 && !summary.finished ? () => (picking = true) : undefined,
  );
  const logicRunning = $derived(summary?.logicRunning ?? false);

  function finish(action: string) {
    void finishing.run(async () => {
      const answer = await call(f.app, 'POST', finishPath(id, action));
      return answer.ok ? null : answer.message;
    });
  }
</script>

<div
  class="dashboard"
  bind:clientWidth={contentWidth}
  data-testid="dashboard"
  {@attach builds(() => (summary && repository && me ? id : null))}
>
  {#if summary && repository && me}
    {#each notices as notice, i (i)}<Banner text={notice} />{/each}
    <FinishBanner
      {summary}
      {admin}
      onend={() => finish('end')}
      oncancel={() => finish('cancel')}
      onspoiler={() => go(spoilerHash(id))}
      onfinale={() => show?.finale()}
      onreplay={() => show?.replay()}
    />
    {#if finishing.problem}<Banner text={finishing.problem} />{/if}

    {#snippet connection(fill: boolean, twoColumns: boolean)}
      <Connection
        app={f.app}
        name={me!.name}
        {id}
        connection={repository!.connection}
        files={repository!.files}
        summary={summary!}
        {mine}
        {role}
        fillHeight={fill}
        {twoColumns}
      />
    {/snippet}
    {#if layout.statsBeside}
      <!-- The tiles and the connection share a row and its height -->
      <div class="beside">
        <div class="stats"><Stats {summary} {now} fillHeight /></div>
        <div class="connection" style:width="{layout.connectionWidth}px">
          {@render connection(true, layout.connectionTwoColumns)}
        </div>
      </div>
    {:else}
      {@render connection(false, layout.connectionTwoColumns)}
      <Stats {summary} {now} />
    {/if}

    {#snippet feed(fill: boolean)}
      <!-- Its place is only offered where it can be beside the players -->
      <Feed
        summary={summary!}
        repository={repository!}
        position={dashboardSettings.feedPosition}
        fillHeight={fill}
        pinned={dashboardSettings.feedPinned}
        onpin={pinFeed}
        onposition={layout.feedPlaceable ? placeFeed : undefined}
        onhide={() => showFeed(false)}
      />
    {/snippet}
    {#snippet people()}
      <People
        summary={summary!}
        {now}
        {logicRunning}
        me={me!.id}
        onopen={(slot) => (detailSlot = slot)}
        onopenperson={(name) => (detailPerson = name)}
      />
    {/snippet}
    {#if layout.feedSide}
      <!-- The feed beside players and hints, exactly as tall as they are together; its list scrolls inside -->
      <div class="side-by-side" class:first={layout.feedFirst}>
        <div class="main">
          {@render people()}
          {#if summary.showHints}<Hints {summary} compact={false} {onpick} />{/if}
        </div>
        <div class="side" style:width="{layout.feedWidth}px" style:min-height="{layout.minSideHeight}px">
          <div class="side-fill">{@render feed(true)}</div>
        </div>
      </div>
    {:else}
      <!-- Narrow: left or right means right after the players, below at the very end -->
      {@render people()}
      {#if layout.feedAfterPeople}{@render feed(false)}{/if}
      {#if summary.showHints}<Hints {summary} compact={layout.hintsCompact} {onpick} />{/if}
      {#if layout.feedAtEnd}{@render feed(false)}{/if}
    {/if}
    <!-- Players add watchers (support helps in the panel) -->
    {#if role === 'player'}
      {#key id}<WatchersSection app={f.app} {id} />{/key}
    {/if}
  {/if}
</div>

{#if picking}<OwnHintDialog app={f.app} {id} onclose={() => (picking = false)} />{/if}
{#if summary && repository}
  {#key id}
    <Moments where={id} {summary} />
    <FinishShow bind:this={show} where={id} {summary} source={repository} />
  {/key}
  {#if detailPerson !== null}
    <PersonDialog
      name={detailPerson}
      {summary}
      {now}
      {repository}
      {logicRunning}
      onclose={() => (detailPerson = null)}
    />
  {/if}
  {#if detailSlot !== null}
    <PlayerDetail
      slot={detailSlot}
      {summary}
      {now}
      {repository}
      {logicRunning}
      onclose={() => (detailSlot = null)}
    />
  {/if}
{/if}

<style>
  .dashboard {
    display: flex;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
  }

  .beside {
    display: flex;
    gap: 16px;
  }

  .stats {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .connection {
    display: flex;
    flex: none;
    flex-direction: column;
  }

  .side-by-side {
    display: flex;
    gap: 16px;
  }

  .side-by-side.first {
    flex-direction: row-reverse;
  }

  .main {
    display: flex;
    flex: 1;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
  }

  /* As tall as the players and hints beside it (at least its least): the feed takes no height of its own */
  .side {
    position: relative;
    flex: none;
  }

  .side-fill {
    position: absolute;
    inset: 0;
    display: flex;
    flex-direction: column;
  }
</style>
