<!--
  The logged-in app's frame: who is logged in is asked first; without a login the login shows (with its links: an
  invitation, the CLI's, a reset link, the provider's problem), with the server away a line says so. Logged in: the
  headline, the top card and the page; the account's language, theme and font applied, and the browser's time zone told
  to the account. The sessions' page may open the user's session by itself (homeTarget); a login, invitation or reset
  link opened while logged in goes out of the address bar (its note stays). The session the dashboard shows is followed
  here (its repository: one stream at a time, stopped when another or none is shown), kept while the panel or *Your
  account* is open: the top card shows its summary. The pinned feed floats over the dashboard (unless the feed is hidden
  there), the panel, a spoiler log and *Your account* with that session's feed (FloatingFeed). The panel opened or
  closed asks for the sessions again. The games' uploaded icons are asked for once someone is logged in (GameIcons) and
  forgotten at a logout.
-->
<script lang="ts">
  import { untrack, type Snippet } from 'svelte';
  import { afterNavigate } from '$app/navigation';
  import { appearance } from '#lib/appearance.svelte.ts';
  import { Action } from '#lib/app/action.svelte.ts';
  import { AppState, browserDeps } from '#lib/app/app.svelte.ts';
  import { setFrame } from '#lib/app/frame.ts';
  import { GameIcons, setGameIcons } from '#lib/app/gameicons.svelte.ts';
  import Hero from '#lib/app/Hero.svelte';
  import { browserFetch } from '#lib/app/http.ts';
  import { applyLanguage } from '#lib/app/locale.ts';
  import { applyFont, applyTheme, resetLocalSettings } from '#lib/app/look.ts';
  import { go, nav, quietHash, readHash, route } from '#lib/app/nav.svelte.ts';
  import Banner from '#lib/dashboard/Banner.svelte';
  import FloatingFeed from '#lib/dashboard/FloatingFeed.svelte';
  import Headline from '#lib/dashboard/Headline.svelte';
  import { dashboardSettings, pinFeed, showFeed } from '#lib/dashboard/settings.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import Login from '#lib/login/Login.svelte';
  import { browserLoginDeps, LoginFlow } from '#lib/login/login.svelte.ts';
  import { browserSessionDeps, SessionRepository } from '#lib/session/session.svelte.ts';
  import {
    dashboardHash,
    floatingFeedOn,
    gamesHash,
    hero as heroOf,
    homeTarget,
    knownSession,
    loginLink,
    nextMode,
    panelHash,
    panelTarget,
    themeBody,
    timeZoneBody,
    timeZoneToTell,
  } from '#lib/shared.ts';
  import PageFrame from '#lib/ui/PageFrame.svelte';

  let { children }: { children: Snippet } = $props();

  /** Narrower than this (a phone), the top card's buttons go below its heading. */
  const NARROW = 600;

  const flow: LoginFlow = new LoginFlow(browserLoginDeps(browserFetch, t), () => app.loggedIn());
  const app = new AppState(
    browserDeps({ resetLocalSettings, texts: t, showLogin: (message) => flow.show(message) }),
  );

  /** The session the dashboard showed last. */
  let selected = $state<string | null>(null);
  /** Its summary, stream, connection and files. */
  let session = $state.raw<SessionRepository | null>(null);
  /** The first route after the page loaded or the login has been taken (homeTarget's arriving). */
  let arrived = false;
  let width = $state(0);
  const leaving = new Action();

  /** Logs out: once at a time; a logout that didn't reach the server says so (the login stays valid). */
  function logOut() {
    void leaving.run(async () => {
      if (!(await app.logout())) return t().frame.notLoggedOut;
      go('#/', { replace: true });
      return null;
    });
  }

  /** Back in the address bar for the login to take, then logged out; still logged in: out of it again. */
  function logOutToReset(hash: string) {
    void leaving.run(async () => {
      quietHash(hash);
      if (await app.logout()) {
        go('#/', { replace: true });
        return null;
      }
      quietHash('#/');
      return t().frame.notLoggedOut;
    });
  }

  const icons = new GameIcons((method, path) => app.request(method, path));
  setGameIcons(icons);

  setFrame({
    app,
    get selected() {
      return selected;
    },
    get session() {
      return session;
    },
    get width() {
      return width;
    },
    leaving,
    logOut,
    logOutToReset,
  });

  // Who is logged in. A link opened while the login shows takes effect at once
  $effect(() => {
    app.start();
    const followed = () => flow.hashChanged();
    window.addEventListener('hashchange', followed);
    return () => {
      window.removeEventListener('hashchange', followed);
      app.stop();
    };
  });

  // SvelteKit's own moves (a link it followed) count as the hash's changes too
  afterNavigate(() => readHash());

  const r = $derived(route());
  const me = $derived(app.me);

  $effect(() => {
    if (me === null) {
      arrived = false;
      selected = null;
      untrack(() => icons.forget());
    } else {
      untrack(() => icons.ensure());
    }
  });

  // The account's language (none: the browser's)
  const languageKey = $derived(me ? `${me.name}|${me.language ?? ''}` : null);
  $effect(() => {
    if (languageKey === null) return;
    untrack(() => applyLanguage(app.me?.language ?? null));
  });

  // The account's theme; an account without one takes what this browser had
  const themeKey = $derived(me ? `${me.name}|${me.theme ?? ''}|${me.themeMode ?? ''}` : null);
  $effect(() => {
    if (themeKey === null) return;
    untrack(() => {
      const user = app.me;
      if (!user) return;
      if (user.theme == null && user.themeMode == null) {
        void app.request('PUT', '/api/account/theme', themeBody(appearance.theme, appearance.mode));
      } else {
        applyTheme(user.theme ?? null, user.themeMode ?? null);
      }
    });
  });

  // The account's font
  const fontKey = $derived(me ? `${me.name}|${me.font ?? ''}|${me.fontScope}` : null);
  $effect(() => {
    if (fontKey === null) return;
    untrack(() => {
      if (app.me) applyFont(app.me.font ?? null, app.me.fontScope);
    });
  });

  // The browser's time zone, told to the account when it isn't the one it has: the mails give their times in it
  const zoneKey = $derived(me ? `${me.name}|${me.timeZone ?? ''}` : null);
  $effect(() => {
    if (zoneKey === null) return;
    untrack(() => {
      let browser: string | null = null;
      try {
        browser = Intl.DateTimeFormat().resolvedOptions().timeZone ?? null;
      } catch {
        // No time zone to tell
      }
      const zone = timeZoneToTell(browser, app.me?.timeZone ?? null);
      if (zone) void app.request('PUT', '/api/account/time-zone', timeZoneBody(zone));
    });
  });

  // The route picks the session followed (a dashboard's, a spoiler log's); the sessions' page may open one by itself
  $effect(() => {
    const list = app.sessions;
    const current = r;
    if (!list || !me) return;
    untrack(() => {
      // A login link, an invitation or a reset link opened while logged in: out of the address bar and the history,
      // where it would still work, unused, for whoever comes next (the note stays: the route is kept)
      if (loginLink(nav.hash) || current.kind === 'invite' || current.kind === 'reset') quietHash('#/');
      if (current.kind === 'home') {
        const target = homeTarget(list, !arrived, app.drafts.length);
        if (target != null) go(dashboardHash(target), { replace: true });
        else selected = null;
      } else if ((current.kind === 'dashboard' || current.kind === 'spoiler') && current.id) {
        selected = knownSession(list, current.id) ? current.id : null;
      }
      arrived = true;
    });
  });

  // A repository for each session shown, stopped when another one or none is
  $effect(() => {
    const id = selected;
    if (id === null) {
      session = null;
      return;
    }
    const followed = new SessionRepository(id, browserSessionDeps(app));
    session = followed;
    untrack(() => followed.start());
    return () => followed.stop();
  });

  // The session a session list no longer has stops being the dashboard's
  $effect(() => {
    const list = app.sessions;
    untrack(() => {
      if (list && selected && !knownSession(list, selected)) selected = null;
    });
  });

  const adminOpen = $derived(r.kind === 'manage' || (r.kind === 'spoiler' && r.fromAdmin));
  // The panel may have created, finished or deleted one: the sessions again once it opens or closes (the first list is
  // asked for with the login anyway)
  let wasAdminOpen: boolean | null = null;
  $effect(() => {
    const open = adminOpen;
    untrack(() => {
      if (wasAdminOpen !== null && wasAdminOpen !== open && app.me) void app.refreshSessions();
      wasAdminOpen = open;
    });
  });
  const keepsSession = $derived(adminOpen || r.kind === 'settings' || r.kind === 'games');
  const shown = $derived(
    r.kind === 'dashboard' || r.kind === 'spoiler' ? (r.id ?? null) : keepsSession ? selected : null,
  );
  const hero = $derived(me ? heroOf(t(), me, app.sessions, shown, r.kind === 'home') : null);
  /** The top card's session summary: the shown session's, while it is the one followed. */
  const shownSession = $derived(session && session.id === shown ? session : null);
  /** The feed's button: only on a session's dashboard, once its summary is there. */
  const feedButton = $derived(r.kind === 'dashboard' && shownSession?.summary != null);
  /** The pinned feed floating over the page: the followed session's, once its summary is there. */
  const floating = $derived(
    session?.summary != null &&
      floatingFeedOn(r, dashboardSettings.feedVisible, dashboardSettings.feedPinned),
  );
  /** Where back from the panel and *Your account* goes: the dashboard's session, or the sessions' page. */
  const back = $derived(selected ? dashboardHash(selected) : '#/');

  function toggleMode() {
    const next = nextMode(appearance.mode);
    const theme = appearance.theme;
    applyTheme(theme, next);
    void app.request('PUT', '/api/account/theme', themeBody(theme, next));
  }

  function openPanel() {
    const user = app.me;
    if (!user) return;
    go(adminOpen ? back : panelHash(panelTarget(user, app.sessions ?? [], selected) ?? null));
  }
</script>

{#if app.login}
  <Login {flow} />
{:else if me && hero}
  <div class="frame" bind:clientWidth={width}>
    <PageFrame spacing={16}>
      <Headline onhome={() => go('#/')} />
      <Hero
        {hero}
        {shown}
        connecting={shownSession !== null || app.sessions === null}
        summary={shownSession?.summary ?? null}
        streamOpen={shownSession?.streamOpen ?? false}
        feedVisible={dashboardSettings.feedVisible}
        onfeed={feedButton ? () => showFeed(!dashboardSettings.feedVisible) : undefined}
        stacked={width > 0 && width < NARROW}
        settingsOpen={r.kind === 'settings'}
        gamesOpen={r.kind === 'games'}
        {me}
        {adminOpen}
        onsession={(id) => go(dashboardHash(id))}
        onallsessions={() => go('#/')}
        onmode={toggleMode}
        ongames={() => go(r.kind === 'games' ? back : gamesHash(null))}
        onadmin={openPanel}
        onsettings={() => go(r.kind === 'settings' ? back : '#/settings')}
        onlogout={logOut}
      />
      {#if leaving.problem}<Banner text={leaving.problem} />{/if}
      {@render children()}
    </PageFrame>
  </div>
  {#if floating && session?.summary}
    {#key session.id}
      <FloatingFeed summary={session.summary} repository={session} onunpin={() => pinFeed(false)} />
    {/key}
  {/if}
{:else if app.unreachable}
  <PageFrame>
    <p class="unreachable" data-testid="unreachable">{t().frame.cantReachServer}</p>
  </PageFrame>
{/if}

<style>
  .unreachable {
    align-self: center;
    padding-top: 120px;
    color: var(--c-muted);
  }
</style>
