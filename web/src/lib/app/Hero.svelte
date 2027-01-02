<!--
  The top card: light, on the brand's full gradient; dark, a dark card with the gradient's glow. The heading is the
  session switch (the user sees more than one session: *All sessions* goes to the sessions' page), else what there is to
  pick; the lines under it (a session shown: its seed, Archipelago's version, its hint mode, or *Connecting…* until its
  summary is there; stacked, one a line). On the right the session's pills (its spoiler log being completed, the game
  server's state, its logic's), the feed's button (on a dashboard), the mode (light, dark, automatic, saved for the
  account), the games' pages, the panel (with the bubble where a new session starts), *Your account* (with one's avatar) and the logout;
  brighter while their page is open. Below, the session's progress: its number and bar, both going to their values
  (from nothing when the session first shows). [stacked] (a phone): the buttons go below the heading, onto more lines
  where they don't fit.
-->
<script lang="ts">
  import { appearance } from '#lib/appearance.svelte.ts';
  import type { IconName } from '#lib/icons/icons.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { heroConnecting, heroPercent, heroSummary, hue, type HeroJs, type SummaryJs } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import Dot from '#lib/ui/Dot.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import { following } from '#lib/ui/motion.svelte.ts';
  import { fills, pops } from '#lib/ui/motion.ts';
  import SearchableSelect from '#lib/ui/SearchableSelect.svelte';
  import Spinner from '#lib/ui/Spinner.svelte';
  import Tip from '#lib/ui/Tip.svelte';

  let {
    hero,
    shown,
    connecting = true,
    summary = null,
    streamOpen = false,
    feedVisible = true,
    onfeed,
    stacked,
    settingsOpen,
    gamesOpen,
    me,
    adminOpen,
    onsession,
    onallsessions,
    onmode,
    ongames,
    onadmin,
    onsettings,
    onlogout,
  }: {
    hero: HeroJs;
    /** The session shown; `null`: none. */
    shown: string | null;
    /** Its summary is on its way (not for one this login doesn't follow). */
    connecting?: boolean;
    /** The shown session's summary; `null`: none (yet). */
    summary?: SummaryJs | null;
    /** Its live stream is open (else it reconnects). */
    streamOpen?: boolean;
    /** The live feed shows on the dashboard. */
    feedVisible?: boolean;
    /** Shows or hides the feed; absent: no feed on this page, no button. */
    onfeed?: () => void;
    stacked: boolean;
    settingsOpen: boolean;
    gamesOpen: boolean;
    /** Who is logged in: their avatar on the account's button. */
    me: { name: string; avatar: string | null };
    adminOpen: boolean;
    onsession: (id: string) => void;
    onallsessions: () => void;
    onmode: () => void;
    ongames: () => void;
    onadmin: () => void;
    onsettings: () => void;
    onlogout: () => void;
  } = $props();

  let width = $state(0);
  let height = $state(0);
  // The gradient runs corner to corner: its angle is the diagonal's
  const angle = $derived(width > 0 ? 90 + (Math.atan2(height, width) * 180) / Math.PI : 135);

  const ON = 'var(--on-hero)';
  const tint = (percent: number) => `color-mix(in srgb, var(--on-hero) ${percent}%, transparent)`;
  const modeIcon: IconName = $derived(
    appearance.mode === 'light' ? 'SUN'
    : appearance.mode === 'dark' ? 'MOON'
    : 'THEME',
  );
  const options = $derived(Array.from(hero.options, (o) => ({ value: o.value, label: o.label, detail: o.detail })));
  const session = $derived(summary ? heroSummary(summary, t(), streamOpen) : null);
  /** The percentage on its way to the session's. */
  const percent = following(() => summary?.data.totals.percent ?? null);
  /** A session shown: its lines (or that it connects); else the line saying what to do. */
  const lines = $derived(
    session ? Array.from(session.meta)
    : shown !== null ? (connecting ? Array.from(heroConnecting(t())) : [])
    : hero.line ? [hero.line]
    : [],
  );
</script>

{#snippet pill(text: string, dot: string | null | undefined, working: boolean)}
  <span class="pill">
    {#if working}<Spinner color={ON} />{:else if dot}<Dot color={dot} />{/if}
    <span class="pill-text">{text}</span>
  </span>
{/snippet}

{#snippet face()}
  <Avatar initial={me.name.slice(0, 1).toUpperCase()} hue={hue(me.name)} avatar={me.avatar} size={26} />
{/snippet}

<div
  class="hero card"
  class:stacked
  style:--angle="{angle}deg"
  bind:clientWidth={width}
  bind:clientHeight={height}
  data-testid="hero"
>
  <div class="top">
    <div class="heading-column">
      {#if hero.switches}
        <SearchableSelect
          {options}
          selected={shown ?? ''}
          onselect={(id) => (id === '' ? onallsessions() : onsession(id))}
          label={t().frame.pickASession}
          placeholder={hero.placeholder}
          heading={24}
          headingColor={ON}
          testid="session-switch"
        />
      {:else}
        <h1 class="title heading" data-testid="hero-heading">{hero.heading}</h1>
      {/if}
      {#if stacked}
        {#each lines as line, i (i)}<p class="line">{line}</p>{/each}
      {:else if lines.length > 0}
        <!-- Its parts two spaces from the dot: kept, not collapsed -->
        <p class="line spaced">{lines.join('  ·  ')}</p>
      {/if}
    </div>
    <div class="controls">
      {#if session}
        {#each session.pills as p, i (i)}
          <span class="state" data-testid="hero-pill" {@attach pops(() => p.text)}>
            {#if p.tip}
              <Tip text={p.tip}>{@render pill(p.text, p.dot, p.working)}</Tip>
            {:else}
              {@render pill(p.text, p.dot, p.working)}
            {/if}
          </span>
        {/each}
      {/if}
      {#if onfeed}
        <IconButton
          icon="FEED"
          label={feedVisible ? t().feed.hide : t().feed.show}
          onclick={() => onfeed?.()}
          tint={ON}
          background={tint(feedVisible ? 32 : 12)}
          testid="hero-feed"
        />
      {/if}
      <IconButton
        icon={modeIcon}
        label="{t().account.modeLabel}: {t().account.mode(appearance.mode)}"
        onclick={onmode}
        tint={ON}
        background={tint(20)}
        testid="hero-mode"
      />
      <IconButton
        icon="BOOK"
        label={t().games.title}
        onclick={ongames}
        tint={ON}
        background={tint(gamesOpen ? 32 : 12)}
        testid="hero-games"
      />
      <span class="admin">
        <IconButton
          icon="ADMIN"
          label={t().panel.title}
          onclick={onadmin}
          tint={ON}
          background={tint(adminOpen ? 32 : 12)}
          testid="hero-admin"
        />
        {#if hero.newSessionHint}
          <button type="button" class="bubble hand" onclick={onadmin} data-testid="new-session-hint">
            <svg class="point" viewBox="0 0 16 8" width="16" height="8" aria-hidden="true">
              <path d="M8 0L16 8H0Z" />
            </svg>
            <span class="bubble-text">{t().frame.newSessionQuestion}</span>
          </button>
        {/if}
      </span>
      <IconButton
        icon="USER"
        label={t().account.yourAccount}
        onclick={onsettings}
        tint={ON}
        background={tint(settingsOpen ? 32 : 12)}
        testid="hero-settings"
        face={me.avatar === null ? undefined : face}
      />
      <IconButton
        icon="LOGOUT"
        label={t().common.logOut}
        onclick={onlogout}
        tint={ON}
        background={tint(20)}
        testid="hero-logout"
      />
    </div>
  </div>
  {#if session}
    <div class="progress" data-testid="hero-progress">
      <span class="percent heading" data-to={session.percent}>{heroPercent(t(), percent.shown ?? 0)}</span>
      <span class="checks">{'  ' + session.checks}</span>
    </div>
    <div class="bar">
      {#if session.fraction > 0}
        <div class="fill" style:width="{session.fraction * 100}%" {@attach fills}></div>
      {/if}
    </div>
  {/if}
</div>

<style>
  .spaced {
    white-space: pre-wrap;
  }

  .hero {
    --on-hero: var(--c-on-brand);
    padding: 18px 20px;
    border-radius: var(--r-20);
    background: linear-gradient(var(--angle), var(--c-brand-start), var(--c-brand-end));
    color: var(--on-hero);
  }

  /* Dark: a dark card with the gradient's glow, so the page stays dark */
  :global(:root[data-mode='dark']) .hero {
    --on-hero: var(--c-text);
    background:
      linear-gradient(
        var(--angle),
        color-mix(in srgb, var(--c-brand-start) 30%, transparent),
        color-mix(in srgb, var(--c-brand-end) 34%, transparent)
      ),
      var(--c-panel);
  }

  /* The keyboard's ring in the colour of its texts: the accent is its background */
  .hero :global(:focus-visible) {
    outline-color: var(--on-hero);
  }

  .top {
    display: flex;
    align-items: center;
    gap: 12px;
  }

  .stacked .top {
    flex-direction: column;
    align-items: stretch;
    gap: 12px;
  }

  .heading-column {
    display: flex;
    flex: 1;
    flex-direction: column;
    align-items: flex-start;
    min-width: 0;
  }

  .stacked .heading-column {
    flex: none;
  }

  .title {
    max-width: 100%;
    overflow: hidden;
    font-size: calc(24px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .line {
    color: color-mix(in srgb, var(--on-hero) 85%, transparent);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  /* In the heading's row 12 px apart, as everything in it; stacked (a phone) 8, wrapping onto more lines */
  .controls {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 12px;
  }

  .stacked .controls {
    gap: 8px;
  }

  /* As tall as the buttons beside it */
  .pill {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    height: 34px;
    padding: 0 12px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--on-hero) 20%, transparent);
  }

  .state {
    display: inline-flex;
  }

  .pill-text {
    color: var(--on-hero);
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .progress {
    display: flex;
    align-items: flex-end;
    margin-top: 16px;
  }

  .percent {
    display: inline-flex;
    flex-direction: column;
    font-size: calc(34px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  /* As wide as where it counts to, from the start: nothing beside it moves meanwhile */
  .percent::before {
    content: attr(data-to);
    height: 0;
    visibility: hidden;
  }

  .checks {
    padding-bottom: 7px;
    color: color-mix(in srgb, var(--on-hero) 85%, transparent);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    white-space: pre;
  }

  .bar {
    height: 10px;
    overflow: hidden;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--on-hero) 25%, transparent);
  }

  .fill {
    height: 100%;
    border-radius: var(--r-pill);
    background-color: var(--on-hero);
    transform-origin: 0 50%;
    transition: width var(--t-slow) var(--ease-out);
  }

  :global(:root[data-mode='dark']) .fill {
    background: var(--g-brand);
  }

  .admin {
    position: relative;
    display: inline-flex;
  }

  /* Below the card, pointing up at the panel's button; over the page there */
  .bubble {
    position: absolute;
    top: 56px;
    left: 50%;
    z-index: 5;
    display: flex;
    flex-direction: column;
    align-items: center;
    transform: translateX(-50%);
    border-radius: var(--r-10);
  }

  .point {
    display: block;
    fill: var(--c-accent);
  }

  .bubble-text {
    padding: 7px 12px;
    border-radius: var(--r-10);
    background: var(--c-accent);
    color: var(--c-on-brand);
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }
</style>
