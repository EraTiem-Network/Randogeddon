<!--
  The logged-in page under the top card, by the route lib/shared's Route reads from the hash: the sessions' page, *Your
  account*, an address's confirmation; an invitation's or a reset link opened while logged in (what it needs is done
  logged out); a session the list doesn't have; a session's dashboard, its spoiler log; the Session-Management panel;
  the games' pages; a session its players put together.
-->
<script lang="ts">
  import ConfirmEmail from '#lib/account/ConfirmEmail.svelte';
  import Settings from '#lib/account/Settings.svelte';
  import Dashboard from '#lib/dashboard/Dashboard.svelte';
  import GamesPage from '#lib/games/GamesPage.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import ManagePage from '#lib/manage/ManagePage.svelte';
  import {
    dashboardHash,
    gamesHash,
    generalHash,
    knownSession,
    panelHash,
    panelSpoilerHash,
    spoilerBack,
    togetherHash,
    toSessions,
  } from '#lib/shared.ts';
  import { giveConsent } from '#lib/spoiler/spoiler.svelte.ts';
  import SpoilerPage from '#lib/spoiler/SpoilerPage.svelte';
  import TogetherPage from '#lib/together/TogetherPage.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import { frame } from './frame.ts';
  import Home from './Home.svelte';
  import { go, route } from './nav.svelte.ts';

  const f = frame();
  const r = $derived(route());
  const me = $derived(f.app.me);
  const sessions = $derived(f.app.sessions);
  const back = $derived(toSessions(t(), sessions ?? []));

  function home() {
    go('#/');
  }

  /**
   * Whether session [id] runs, for its spoiler log's warning: `null` while the sessions load; one the list doesn't
   * have counts as running (it asks first).
   */
  function running(id: string): boolean | null {
    if (!sessions) return null;
    return sessions.find((s) => s.id === id)?.running ?? true;
  }
</script>

{#if me}
  {#if r.kind === 'settings'}
    <Settings
      app={f.app}
      onback={() => go(f.selected ? dashboardHash(f.selected) : '#/')}
      onrenamed={() => void f.app.reloadMe()}
    />
  {:else if r.kind === 'email' && r.token}
    <ConfirmEmail app={f.app} token={r.token} onsettings={() => go('#/settings')} />
  {:else if r.kind === 'invite'}
    <p class="note" data-testid="note">{t().frame.loggedInAs(me.name)}</p>
    <div class="buttons">
      <SmallButton onclick={() => f.logOut()}>{t().common.logOut}</SmallButton>
      <SmallButton onclick={home}>{back}</SmallButton>
    </div>
  {:else if r.kind === 'reset'}
    <p class="note" data-testid="note">{t().account.resetLoggedIn(me.name)}</p>
    <div class="buttons">
      <SmallButton onclick={() => f.logOutToReset(r.hash)}>{t().account.logOutToReset}</SmallButton>
      <SmallButton onclick={home}>{back}</SmallButton>
    </div>
  {:else if r.kind === 'dashboard'}
    {#if sessions && r.id && !knownSession(sessions, r.id)}
      <p class="note" data-testid="note">{t().frame.noSuchSession(r.id)}</p>
      <span><SmallButton onclick={home}>{back}</SmallButton></span>
    {:else if sessions && r.id}
      <Dashboard id={r.id} />
    {/if}
  {:else if r.kind === 'spoiler' && r.id}
    {@const id = r.id}
    {@const fromAdmin = r.fromAdmin}
    {#key id}
      <SpoilerPage
        app={f.app}
        {id}
        running={running(id)}
        checks={f.session?.id === id ? (f.session.summary?.data.totals.checked ?? null) : null}
        onback={() => go(spoilerBack(id, fromAdmin))}
      />
    {/key}
  {:else if r.kind === 'games'}
    <GamesPage
      app={f.app}
      administrator={me.administrator}
      game={r.game}
      part={r.gamePart}
      ongame={(game) => go(gamesHash(game))}
      onpart={(part) => go(gamesHash(r.game, part), { stay: true })}
      onback={() => go(f.selected ? dashboardHash(f.selected) : '#/')}
    />
  {:else if r.kind === 'manage'}
    <ManagePage
      app={f.app}
      administrator={me.administrator}
      picked={r.id ?? null}
      general={r.general}
      part={r.part}
      onpage={(id, part) => go(panelHash(id, part))}
      ontab={(id, part, general) => go(general ? generalHash(general) : panelHash(id, part), { stay: true })}
      onspoiler={(id, confirmed) => {
        // Asked (a running session) and answered: the spoiler page doesn't ask again in this tab
        if (confirmed) giveConsent(id);
        go(panelSpoilerHash(id));
      }}
      ondashboard={(id) => go(dashboardHash(id))}
      ontogether={(id) => go(togetherHash(id))}
      onback={() => go(f.selected ? dashboardHash(f.selected) : '#/')}
    />
  {:else if r.kind === 'together' && r.id}
    {@const id = r.id}
    {#key id}
      <TogetherPage
        app={f.app}
        {id}
        administrator={me.administrator}
        onmade={async () => {
          await f.app.refreshSessions();
          const made = knownSession(f.app.sessions ?? [], id);
          if (made) go(dashboardHash(id), { replace: true });
          return made;
        }}
        onback={() => {
          void f.app.refreshSessions();
          home();
        }}
      />
    {/key}
  {:else if sessions}
    <Home
      {sessions}
      drafts={f.app.drafts}
      onopen={(id) => go(dashboardHash(id))}
      ontogether={(id) => go(togetherHash(id))}
    />
  {/if}
{/if}

<style>
  .note {
    padding: 8px 0;
    color: var(--c-muted);
    line-height: 1.4;
  }

  .buttons {
    display: flex;
    gap: 8px;
  }
</style>
