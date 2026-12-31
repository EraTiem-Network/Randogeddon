<!--
  The session ends or has ended: every slot done, the countdown to its end (moving every second) with *End now* and
  *Cancel* for an Administrator or a Session-Manager ([admin]); ended or paused, when, its finishing animation (once
  every slot was done), its replay and its spoiler log (not by a share link: without [onspoiler]); what it means
  in its "i". Shown only while it says something (lib/shared's `finishBanner`): it comes in when it starts to, and
  fades away.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { finishBanner, type SummaryJs } from '#lib/shared.ts';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import { appears, fades } from '#lib/ui/motion.ts';

  let {
    summary,
    admin,
    onend,
    oncancel,
    onspoiler,
    onfinale,
    onreplay,
  }: {
    summary: SummaryJs;
    admin: boolean;
    onend?: () => void;
    oncancel?: () => void;
    onspoiler?: () => void;
    onfinale: () => void;
    onreplay: () => void;
  } = $props();

  // Its own clock: the countdown moves every second
  let now = $state(Date.now());
  $effect(() => {
    if (summary.finishesAt == null) return;
    now = Date.now();
    const timer = setInterval(() => (now = Date.now()), 1000);
    return () => clearInterval(timer);
  });

  const banner = $derived(finishBanner(summary, t(), now, admin));
</script>

{#if banner}
  <div class="finish" style:--finish={banner.color} data-testid="finish-banner" in:appears out:fades>
    <div class="texts">
      <p class="title">{banner.title}</p>
      <p class="line">{banner.line}</p>
    </div>
    {#if banner.finished}
      {#if banner.finale}<SmallButton onclick={onfinale}>{t().finish.animation}</SmallButton>{/if}
      <SmallButton onclick={onreplay}>{t().finish.replay}</SmallButton>
      {#if onspoiler}<SmallButton onclick={onspoiler}>{t().finish.spoilerLog}</SmallButton>{/if}
    {:else if banner.endable && onend && oncancel}
      <SmallButton onclick={onend}>{t().finish.endNow}</SmallButton>
      <SmallButton onclick={oncancel}>{t().common.cancel}</SmallButton>
    {/if}
    <InfoTip text={t().finish.tip} />
  </div>
{/if}

<style>
  .finish {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 10px;
    padding: 12px 16px;
    border-radius: 14px;
    background-color: color-mix(in srgb, var(--finish) 14%, transparent);
  }

  .texts {
    flex: 1 1 240px;
    min-width: 0;
  }

  .title {
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .line {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
