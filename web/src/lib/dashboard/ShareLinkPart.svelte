<!--
  The session's share link (manage/People.kt's ShareLinkPart), at the end of the players' *Watchers* card and of the
  panel's *People*: on (since when, by whom) or off; a new one (shown here once, to copy; the old one stops working),
  turning it off (after a question). Whoever has it sees the session's dashboard without a login: no passwords, no
  spoiler. Its state: the card's (watchers.svelte.ts), which asks for it.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { shareLinkUnknown } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import CopyTextButton from '#lib/ui/CopyTextButton.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Mono from '#lib/ui/Mono.svelte';
  import type { WatchersState } from './watchers.svelte.ts';

  let { card }: { card: WatchersState } = $props();

  let confirmOff = $state(false);

  const p = $derived(t().people);
  const shareLine = $derived(card.share ? card.share.line(t()) : shareLinkUnknown(t()));
  const on = $derived(card.share?.on ?? false);

  /**
   * The site's page without the new app's `next/`: a share link goes to others and must keep working, and
   * `/#/watch/…` opens whichever app is at `/` (the old one now, this one once it moves there).
   */
  function page(): string {
    return window.location.origin + window.location.pathname.replace(/next\/$/, '');
  }
</script>

<div class="share" data-testid="share-link">
  <div class="share-head">
    <span class="share-title">{p.shareLink}</span>
    <InfoTip text={p.shareLinkTip} />
    <span class="share-line" data-testid="share-line">{shareLine}</span>
    <span data-testid="share-make">
      <Button enabled={!card.linking.busy} onclick={() => void card.makeLink(page())}>
        {on ? p.newLink : p.makeLink}
      </Button>
    </span>
    {#if on}
      {#if confirmOff}
        <span data-testid="share-off-yes">
          <Button
            danger
            enabled={!card.linking.busy}
            onclick={() => {
              confirmOff = false;
              void card.turnOff();
            }}
          >
            {p.yesOff}
          </Button>
        </span>
        <Button onclick={() => (confirmOff = false)}>{t().common.cancel}</Button>
      {:else}
        <span data-testid="share-off">
          <Button danger onclick={() => (confirmOff = true)}>{p.turnOff}</Button>
        </span>
      {/if}
    {/if}
  </div>
  {#if card.link}
    {@const link = card.link}
    <div class="link">
      <span class="link-text" data-testid="share-url"><Mono text={link} /></span>
      <CopyTextButton text={() => link} />
    </div>
    <p class="note">{p.shownOnlyNow}</p>
  {/if}
  {#if card.linking.problem}<p class="problem" data-testid="share-problem">{card.linking.problem}</p>{/if}
</div>

<style>
  .share {
    display: flex;
    flex-direction: column;
    gap: 8px;
  }

  .share-head {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .share-title {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
  }

  .share-line {
    flex: 1;
    min-width: 0;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
  }

  .link {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .link-text {
    flex: 1;
    min-width: 0;
  }

  .note {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
  }
</style>
