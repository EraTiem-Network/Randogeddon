<!--
  The players' *Watchers* card at the end of a session's dashboard (manage/People.kt's WatchersSection; support helps
  in the panel): who watches the session with them, adding watchers (by name, or a new address: an invitation) and
  taking them away (after a question), and the session's share link: on (since when, by whom) or off, a new one
  (shown here once, to copy; the old one stops working), turning it off (after a question). Whoever has the link
  sees the session's dashboard without a login: no passwords, no spoiler. Its state: watchers.svelte.ts. [readonly]
  (the new panel, which changes nothing yet): who watches and the link's state, without adding, taking away or a link.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    shareLinkUnknown,
    watcherAdd,
    watcherAdded,
    watcherRoleTip,
    watchersSubtitle,
  } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import Button from '#lib/ui/Button.svelte';
  import CopyTextButton from '#lib/ui/CopyTextButton.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Mono from '#lib/ui/Mono.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import SearchableSelect from '#lib/ui/SearchableSelect.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import { WatchersState } from './watchers.svelte.ts';

  /** The old app's field height (manage/Fields.kt's FIELD_HEIGHT). */
  const FIELD_HEIGHT = 34;

  let { app, id, readonly = false }: { app: Requester; id: string; readonly?: boolean } = $props();

  // One for the card: another session's is another card ({#key} around it)
  const card = untrack(() => new WatchersState(app, id));

  // Adding: the account picked or a new address (typing one drops the pick, picking one the address)
  let user = $state<string | null>(null);
  let email = $state('');
  let busy = $state(false);
  /** What adding said: `[true, text]` added, `[false, text]` refused; `null`: nothing yet. */
  let said = $state<[boolean, string] | null>(null);
  /** The watcher whose part is asked to be taken; the share link's turning off asked. */
  let confirmRemove = $state<string | null>(null);
  let confirmOff = $state(false);

  const p = $derived(t().people);
  const add = $derived(watcherAdd(t(), user, email, busy));
  const rows = $derived(card.watchers ? Array.from(card.watchers.rows(t())) : []);
  const options = $derived(
    Array.from(card.choices?.options ?? []).map((o) => ({ value: o.value, label: o.label, detail: '' })),
  );
  const shareLine = $derived(card.share ? card.share.line(t()) : shareLinkUnknown(t()));
  const on = $derived(card.share?.on ?? false);

  $effect(() => {
    void card.load();
    void card.loadShare();
  });

  async function addWatcher() {
    if (!add.ready) return;
    busy = true;
    const picked = user;
    const typed = email;
    const message = watcherAdded(t(), card.choices, picked, typed);
    const problem = await card.add(add.body);
    said = problem ? [false, problem] : [true, message];
    if (!problem) {
      user = null;
      email = '';
    }
    busy = false;
  }

  /**
   * The site's page without the new app's `next/`: a share link goes to others and must keep working, and `/#/watch/…`
   * opens whichever app is at `/` (the old one now, this one once it moves there).
   */
  function page(): string {
    return window.location.origin + window.location.pathname.replace(/next\/$/, '');
  }
</script>

{#snippet tip()}<InfoTip text={watcherRoleTip(t())} />{/snippet}

<Section title={p.watchers} subtitle={watchersSubtitle(t(), card.watchers)} actions={tip}>
  <div class="card watchers" data-testid="watchers">
    {#if !readonly}
      <div class="adding">
        <SearchableSelect
          {options}
          selected={user ?? ''}
          onselect={(value) => {
            user = value;
            email = '';
          }}
          label={p.someone}
          placeholder={options.length === 0 ? p.nobodyLeft : p.someone}
          width={200}
          minHeight={FIELD_HEIGHT}
          testid="watcher-pick"
        />
        <span class="muted">{p.or}</span>
        <div class="address" data-testid="watcher-address">
          <TextField
            bind:value={email}
            oninput={() => {
              user = null;
              said = null;
            }}
            placeholder={p.newAddress}
            label={p.newAddress}
            type="email"
            minHeight={FIELD_HEIGHT}
            onsubmit={() => void addWatcher()}
          />
        </div>
        <span class="with-tip">
          <span data-testid="watcher-add">
            <Button enabled={add.ready} onclick={() => void addWatcher()}>{add.label}</Button>
          </span>
          <InfoTip text={p.inviteTip} />
        </span>
      </div>
    {/if}
    {#if said}
      <p class="said" class:ok={said[0]} data-testid="watcher-said">{said[1]}</p>
    {/if}
    {#if card.problem}<p class="said" data-testid="watchers-problem">{card.problem}</p>{/if}
    {#each rows as row (row.id)}
      <div class="divider"></div>
      <div class="person" data-testid="watcher">
        <Avatar initial={row.initial} hue={row.hue} size={28} />
        <div class="person-main">
          <div class="person-head">
            <Tip text={row.account}>
              <span class="name" class:deleted={row.deleted}>{row.name}</span>
            </Tip>
            <Pill text={row.role} color={row.roleColor} />
          </div>
          {#if row.slots}<p class="slots">{row.slots}</p>{/if}
        </div>
        {#if readonly}
          <!-- Taken away in the old panel -->
        {:else if confirmRemove === row.id}
          <span class="question">{row.takeAway}</span>
          <span data-testid="watcher-remove-yes">
            <Button
              danger
              onclick={() => {
                confirmRemove = null;
                void card.remove(row.id);
              }}
            >
              {p.yes}
            </Button>
          </span>
          <Button onclick={() => (confirmRemove = null)}>{t().common.cancel}</Button>
        {:else}
          <span data-testid="watcher-remove">
            <SmallButton onclick={() => (confirmRemove = row.id)}>{p.remove}</SmallButton>
          </span>
        {/if}
      </div>
    {/each}
    <div class="divider"></div>
    <div class="share" data-testid="share-link">
      <div class="share-head">
        <span class="share-title">{p.shareLink}</span>
        <InfoTip text={p.shareLinkTip} />
        <span class="share-line" data-testid="share-line">{shareLine}</span>
        {#if !readonly}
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
      {#if card.linking.problem}<p class="said">{card.linking.problem}</p>{/if}
    </div>
  </div>
</Section>

<style>
  .watchers {
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 16px;
  }

  .adding {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .address {
    width: 220px;
  }

  .muted {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
  }

  .with-tip {
    display: inline-flex;
    align-items: center;
    gap: 6px;
  }

  .said {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
  }

  .said.ok {
    color: var(--c-ok);
  }

  .person {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  .person-main {
    flex: 1;
    min-width: 0;
  }

  .person-head {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .name {
    overflow: hidden;
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 700;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .name.deleted {
    color: var(--c-muted);
  }

  .slots {
    display: -webkit-box;
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
  }

  .question {
    font-size: calc(12.5px * var(--font-text-scale));
  }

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
</style>
