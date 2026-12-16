<!--
  The top card without a session's summary (dashboard/Header.kt's Hero): light, on the brand's full gradient; dark, a
  dark card with the gradient's glow. The heading is the session switch (more than one session of the user's: *All
  sessions* goes to the sessions' page), else what there is to pick; the line under it. On the right the mode (light,
  dark, automatic, saved for the account), the panel (with the bubble where a new session starts), *Your account*
  and the logout; brighter while their page is open. [stacked] (a phone): the buttons go below the heading.
-->
<script lang="ts">
  import { appearance } from '#lib/appearance.svelte.ts';
  import type { IconName } from '#lib/icons/icons.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import type { HeroJs } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';
  import SearchableSelect from '#lib/ui/SearchableSelect.svelte';

  let {
    hero,
    shown,
    stacked,
    settingsOpen,
    adminOpen,
    onsession,
    onallsessions,
    onmode,
    onadmin,
    onsettings,
    onlogout,
  }: {
    hero: HeroJs;
    /** The session shown; `null`: none. */
    shown: string | null;
    stacked: boolean;
    settingsOpen: boolean;
    adminOpen: boolean;
    onsession: (id: string) => void;
    onallsessions: () => void;
    onmode: () => void;
    onadmin: () => void;
    onsettings: () => void;
    onlogout: () => void;
  } = $props();

  let width = $state(0);
  let height = $state(0);
  // Compose's gradient runs corner to corner: its angle is the diagonal's
  const angle = $derived(width > 0 ? 90 + (Math.atan2(height, width) * 180) / Math.PI : 135);

  const ON = 'var(--on-hero)';
  const tint = (percent: number) => `color-mix(in srgb, var(--on-hero) ${percent}%, transparent)`;
  const modeIcon: IconName = $derived(
    appearance.mode === 'light' ? 'SUN'
    : appearance.mode === 'dark' ? 'MOON'
    : 'THEME',
  );
  const options = $derived(Array.from(hero.options, (o) => ({ value: o.value, label: o.label, detail: o.detail })));
</script>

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
      {#if hero.line}<p class="line">{hero.line}</p>{/if}
    </div>
    <div class="controls">
      <IconButton
        icon={modeIcon}
        label="{t().account.modeLabel}: {t().account.mode(appearance.mode)}"
        onclick={onmode}
        tint={ON}
        background={tint(20)}
        testid="hero-mode"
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
</div>

<style>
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
