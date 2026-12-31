<!--
  `#/watch/<token>`: the page of a share link, the session's dashboard read-only and without a login (for a stream): the
  headline and the theme picker, the top card (the session, its progress, the live state), once it is finished the
  banner with its replay (and its finishing animation), the Overview's tiles, the
  players, the hints and the live feed below them; a person's and a slot's panel on a click. Live: the summary first,
  then the stream, followed again after each drop while the link works. A token that can't be one goes to the first
  page.
-->
<script lang="ts">
  import { page } from '$app/state';
  import { setAvatars } from '#lib/app/avatars.ts';
  import Appearance from '#lib/Appearance.svelte';
  import Feed from '#lib/dashboard/Feed.svelte';
  import FinishBanner from '#lib/dashboard/FinishBanner.svelte';
  import Headline from '#lib/dashboard/Headline.svelte';
  import Hints from '#lib/dashboard/Hints.svelte';
  import Moments from '#lib/dashboard/Moments.svelte';
  import People from '#lib/dashboard/People.svelte';
  import PersonDialog from '#lib/dashboard/PersonDialog.svelte';
  import PlayerDetail from '#lib/dashboard/PlayerDetail.svelte';
  import Stats from '#lib/dashboard/Stats.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import FinishShow from '#lib/replay/FinishShow.svelte';
  import { themes as sharedThemes, watchToken } from '#lib/shared.ts';
  import PageFrame from '#lib/ui/PageFrame.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import { builds } from '#lib/ui/motion.ts';
  import { WatchRepository } from '#lib/watch/watch.svelte.ts';

  /** How often the times shown (played, ago) move on between changes. */
  const TICK_MS = 30_000;

  const themes = sharedThemes();
  const token = $derived(watchToken(`#/watch/${page.params.token ?? ''}`));

  let repository = $state.raw<WatchRepository | null>(null);
  let now = $state(Date.now());
  let width = $state(0);
  let detailSlot = $state<number | null>(null);
  let detailPerson = $state<string | null>(null);
  let show: ReturnType<typeof FinishShow> | undefined = $state();

  // A repository for each token, stopped with the page
  $effect(() => {
    const current = token;
    if (current == null) {
      location.replace('#/');
      return;
    }
    const watched = new WatchRepository(current);
    repository = watched;
    detailSlot = null;
    detailPerson = null;
    void watched.start();
    return () => watched.stop();
  });

  const summary = $derived(repository?.summary ?? null);
  // The players' avatars, through the link too
  setAvatars(() => `${repository?.base ?? ''}/avatars/`);

  // The clock the times are counted to: every 30 seconds, and with every change of the session
  $effect(() => {
    void summary?.version;
    now = Date.now();
    const timer = setInterval(() => (now = Date.now()), TICK_MS);
    return () => clearInterval(timer);
  });

  const liveState = $derived.by(() => {
    if (!repository?.streamOpen) return t().frame.reconnecting;
    if (summary?.finished) return t().frame.finished;
    if (summary?.connected) return t().frame.live;
    return t().frame.serverOffline;
  });
  const stateColor = $derived(repository?.streamOpen && summary?.connected ? 'var(--c-ok)' : 'var(--c-muted)');
</script>

<PageFrame spacing={16}>
  <Headline />
  <Appearance {themes} />
  <div
    class="content"
    bind:clientWidth={width}
    {@attach builds(() => (repository?.gone ? 'gone' : summary && repository ? 'session' : 'loading'))}
  >
    {#if repository?.gone}
      <p class="message" data-testid="gone">{t().watch.linkGone}</p>
    {:else if !summary || !repository}
      <p class="message">{t().dialogs.loading}</p>
    {:else}
      <div class="card top" data-testid="session">
        <div class="titles">
          <h1 class="name heading">{summary.name}</h1>
          <p class="progress">{t().watch.progress(t().decimal(summary.percent), t().number(summary.total))}</p>
        </div>
        <span data-testid="live-state"><Pill text={liveState} color={stateColor} /></span>
      </div>
      <FinishBanner {summary} admin={false} onfinale={() => show?.finale()} onreplay={() => show?.replay()} />
      <Stats {summary} {now} />
      <People
        {summary}
        {now}
        logicRunning={summary.logicRunning}
        onopen={(slot) => (detailSlot = slot)}
        onopenperson={(name) => (detailPerson = name)}
      />
      {#if summary.showHints}<Hints {summary} compact={width < 700} />{/if}
      <Feed {summary} {repository} />
    {/if}
  </div>
</PageFrame>

{#if summary && repository}
  {#key repository}
    <Moments where={repository.base} {summary} />
    <FinishShow bind:this={show} where={repository.base} {summary} source={repository} />
  {/key}
  {#if detailPerson !== null}
    <PersonDialog
      name={detailPerson}
      {summary}
      {now}
      {repository}
      logicRunning={summary.logicRunning}
      onclose={() => (detailPerson = null)}
    />
  {/if}
  {#if detailSlot !== null}
    <PlayerDetail
      slot={detailSlot}
      {summary}
      {now}
      {repository}
      logicRunning={summary.logicRunning}
      onclose={() => (detailSlot = null)}
    />
  {/if}
{/if}

<style>
  .content {
    display: flex;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
  }

  .message {
    align-self: center;
    padding-top: 40px;
    color: var(--c-muted);
  }

  .top {
    display: flex;
    align-items: center;
    gap: 12px;
    padding: 16px 20px;
  }

  .titles {
    flex: 1;
    min-width: 0;
  }

  .name {
    font-size: calc(22px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
    overflow-wrap: anywhere;
  }

  .progress {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
