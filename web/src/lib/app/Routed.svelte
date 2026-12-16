<!--
  The logged-in page under the top card, by the route shared's Route reads from the hash (app/App.kt's TrackerApp):
  the sessions' page, *Your account*, an address's confirmation; an invitation's or a reset link opened while logged
  in (what it needs is done logged out); a session the list doesn't have; a session's dashboard. Its spoiler log and
  the panel aren't built here yet: they say so.
-->
<script lang="ts">
  import ConfirmEmail from '#lib/account/ConfirmEmail.svelte';
  import Settings from '#lib/account/Settings.svelte';
  import Dashboard from '#lib/dashboard/Dashboard.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { dashboardHash, knownSession, toSessions } from '#lib/shared.ts';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import Building from './Building.svelte';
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
  {:else if r.kind === 'spoiler' || r.kind === 'manage'}
    <Building />
  {:else if sessions}
    <Home {sessions} onopen={(id) => go(dashboardHash(id))} />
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
