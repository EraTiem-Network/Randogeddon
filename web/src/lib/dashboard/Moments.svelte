<!--
  A slot was unlocked, is done or was released: a banner at the window's top says so while the slot's row shows its
  effect, with a sound (unless turned off, here or in the settings). At once on an open page; what happened meanwhile
  at the next visit or once the tab is looked at. A few one after the other, more in one banner. This browser's first
  visit of a session shows none, a finished session neither (it has its finale). [where]: the session, by its ID or its
  share link's path. The banner stays while the pointer or the focus is on it; a click shows the slot.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import Icon from '#lib/icons/Icon.svelte';
  import type { IconName } from '#lib/icons/icons.ts';
  import {
    momentBanner,
    momentMarks,
    MOMENTS_APART,
    momentsKey,
    newMoments,
    type MomentJs,
    type SummaryJs,
  } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';
  import { appears, fades } from '#lib/ui/motion.ts';
  import { chime } from './chime.ts';
  import { celebrate, keepMomentsSeen, momentsSeen, showRow } from './effects.svelte.ts';
  import { dashboardSettings, setMomentSound } from './settings.svelte.ts';

  let { where, summary }: { where: string; summary: SummaryJs } = $props();

  /** How long a banner stays, one of several moments longer; the first waits for the page's build-up. */
  const STAY_MS = 5500;
  const STAY_LONG_MS = 8000;
  const SETTLE_MS = 1400;

  interface Shown {
    moments: MomentJs[];
    late: boolean;
  }

  let visible = $state(document.visibilityState === 'visible');
  let waiting = $state.raw<Shown[]>([]);
  let shown = $state.raw<Shown | null>(null);
  let held = $state(false);
  let settled = $state(false);

  /** The marks seen; `null`: not looked yet. */
  let seen: Set<string> | null = null;
  /** The next look is the first since the page was opened or its tab hidden. */
  let late = true;

  $effect(() => {
    const now = summary;
    // Before the tracker knows the slots there is nothing to compare with
    if (!visible || now.players.length === 0) {
      if (!visible) late = true;
      return;
    }
    untrack(() => look(now));
  });

  function look(now: SummaryJs) {
    const key = momentsKey(where, now);
    // What another tab showed meanwhile, too
    const kept = late ? momentsSeen(key) : null;
    const before = seen || kept ? new Set([...(seen ?? []), ...(kept ?? [])]) : null;
    const marks = momentMarks(now);
    const fresh = before && !now.finished ? newMoments(now, before) : [];
    // Only ever more: a tracker that starts again knows its slots step by step
    seen = new Set([...(before ?? []), ...marks]);
    if (!before || seen.size > before.size) keepMomentsSeen(key, [...seen]);
    if (fresh.length > 0) waiting = [...waiting, ...fresh.map((one) => ({ moments: [one], late }))];
    late = false;
  }

  $effect(() => {
    const timer = setTimeout(() => (settled = true), SETTLE_MS);
    return () => clearTimeout(timer);
  });

  // The next one, once the last has gone
  $effect(() => {
    if (shown || !settled || !visible || waiting.length === 0) return;
    const together = waiting.length > MOMENTS_APART;
    const next = together
      ? { moments: waiting.flatMap(({ moments }) => moments), late: waiting.some((one) => one.late) }
      : waiting[0]!;
    waiting = together ? [] : waiting.slice(1);
    held = false;
    shown = next;
    untrack(() => {
      for (const { slot, kind } of next.moments) celebrate(slot, kind);
      if (dashboardSettings.momentSound) chime(next.moments.at(-1)!.kind);
    });
  });

  $effect(() => {
    if (!shown || held || !visible) return;
    const timer = setTimeout(() => (shown = null), shown.moments.length > 1 ? STAY_LONG_MS : STAY_MS);
    return () => clearTimeout(timer);
  });

  const banner = $derived(shown && momentBanner(shown.moments, summary, t(), shown.late));

  function show() {
    const first = shown?.moments[0];
    if (!first) return;
    showRow(first.slot);
    celebrate(first.slot, first.kind);
    shown = null;
  }

  function sound(on: boolean) {
    setMomentSound(on);
    if (on && shown) chime(shown.moments.at(-1)!.kind);
  }
</script>

<svelte:document onvisibilitychange={() => (visible = document.visibilityState === 'visible')} />

{#if banner}
  {#key shown}
    <div
      class="banner card"
      popover="manual"
      role="status"
      style:--moment={banner.color}
      data-testid="moment-banner"
      in:appears
      out:fades
      {@attach (node: HTMLElement) => node.showPopover()}
      onpointerenter={() => (held = true)}
      onpointerleave={() => (held = false)}
      onfocusin={() => (held = true)}
      onfocusout={() => (held = false)}
    >
      <button type="button" class="said hand" title={t().moments.show} onclick={show}>
        <span class="icon"><Icon name={banner.icon as IconName} size={20} color="var(--moment)" /></span>
        <span class="texts">
          <span class="title">{banner.title}</span>
          <span class="line">{banner.line}</span>
        </span>
      </button>
      <IconButton
        icon={dashboardSettings.momentSound ? 'SOUND' : 'SOUND_OFF'}
        label={dashboardSettings.momentSound ? t().moments.soundOff : t().moments.soundOn}
        onclick={() => sound(!dashboardSettings.momentSound)}
        size={28}
        testid="moment-sound"
      />
      <IconButton
        icon="CLOSE"
        label={t().dialogs.close}
        onclick={() => (shown = null)}
        size={28}
        testid="moment-close"
      />
    </div>
  {/key}
{/if}

<style>
  .banner {
    inset: 14px 0 auto;
    align-items: center;
    gap: 6px;
    width: fit-content;
    max-width: min(460px, calc(100vw - 24px));
    margin: 0 auto;
    padding: 8px 10px 8px 8px;
    border: 0;
    outline: 1.5px solid var(--moment);
    box-shadow: 0 10px 30px rgb(0 0 0 / 28%);
    color: var(--c-text);
  }

  .banner:popover-open {
    display: flex;
  }

  .said {
    display: flex;
    flex: 1;
    align-items: center;
    gap: 12px;
    min-width: 0;
    padding: 2px;
    border-radius: var(--r-10);
    background: none;
    color: inherit;
    text-align: start;
  }

  .icon {
    display: flex;
    flex: none;
    align-items: center;
    justify-content: center;
    width: 40px;
    height: 40px;
    border-radius: var(--r-10);
    background-color: color-mix(in srgb, var(--moment) 18%, transparent);
  }

  .texts {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .title {
    font-size: calc(14.5px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
    overflow-wrap: anywhere;
  }

  .line {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
