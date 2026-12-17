<!--
  An account's information panel over the page (manage/AdminUsers.kt's UserPanel): everything about it, each with its
  label (*n/a* for what it doesn't have), its ID to copy, the sessions it plays in (a click opens one's dashboard:
  [ondashboard]), for an invited one its link sent again or to another address; then, never for an Administrator's
  account, its own limit and what an Administrator does to it (UserActions.svelte). What happened on its line below.
  [onchanged] after each change; the panel closes once it is deleted ([onclose]).
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { addressReady, adminTexts, type AdminUserJs } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import Button from '#lib/ui/Button.svelte';
  import CopyTextButton from '#lib/ui/CopyTextButton.svelte';
  import Dialog from '#lib/ui/Dialog.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import { UserActions } from './admin.svelte.ts';
  import AccountActions from './AccountActions.svelte';
  import OwnLimit from './OwnLimit.svelte';

  let {
    app,
    user,
    defaultLimit,
    onchanged,
    ondashboard,
    onclose,
  }: {
    app: Requester;
    user: AdminUserJs;
    defaultLimit: number | null;
    onchanged: () => void;
    ondashboard: (id: string) => void;
    onclose: () => void;
  } = $props();

  const actions = untrack(
    () =>
      new UserActions(
        app,
        () => user,
        () => onchanged(),
        () => onclose(),
      ),
  );
  let editing = $state(false);
  let address = $state(untrack(() => user.email ?? ''));

  const u = $derived(adminTexts(t()).users);
  const facts = $derived(user.facts(t(), defaultLimit, Date.now()));
  const ready = $derived(addressReady(address, user.email, actions.sending.busy));

  async function sendThere() {
    if (!ready) return;
    if (await actions.sendThere(address)) editing = false;
  }
</script>

<Dialog open title={user.label} {onclose} maxWidth={560}>
  {#snippet head()}
    <Avatar initial={user.initial} hue={user.hue} size={40} />
    <div class="titles">
      <h2 class="name heading">{user.label}</h2>
      <span class="pills">
        {#each user.pills(t()) as pill, i (i)}<Pill text={pill.text} color={pill.color} />{/each}
      </span>
    </div>
  {/snippet}
  <div class="panel" data-testid="admin-user-panel">
    {#each facts as fact, i (i)}
      <div class="fact" data-testid="admin-user-fact">
        <span class="label">{fact.label}</span>
        <span class="value">{fact.value}</span>
        {#if fact.copy}<CopyTextButton text={() => fact.value} />{/if}
      </div>
    {/each}
    <div class="fact sessions">
      <span class="label">{u.sessionsLabel}</span>
      {#if user.sessions.length === 0}<span class="value">{u.notAvailable}</span>{/if}
      <span class="chips">
        {#each user.sessions as id (id)}
          <button
            type="button"
            class="session press hand"
            onclick={() => {
              onclose();
              ondashboard(id);
            }}
            data-testid="admin-user-session"
          >
            {id}
          </button>
        {/each}
      </span>
    </div>
    {#if user.invited}
      <div class="divider"></div>
      <div class="row">
        <span data-testid="admin-send-again">
          <SmallButton onclick={() => void actions.sendAgain()}>{u.sendAgain}</SmallButton>
        </span>
        <span data-testid="admin-other-address">
          <SmallButton
            onclick={() => {
              editing = !editing;
              address = user.email ?? '';
            }}
          >
            {editing ? t().common.cancel : u.otherAddress}
          </SmallButton>
        </span>
      </div>
      {#if editing}
        <div class="row wrap">
          <span class="address">
            <TextField
              bind:value={address}
              placeholder={u.email}
              label={u.email}
              minHeight={34}
              onsubmit={() => void sendThere()}
            />
          </span>
          <span data-testid="admin-send-there">
            <Button enabled={ready} onclick={() => void sendThere()}>{u.sendThere}</Button>
          </span>
        </div>
      {/if}
    {/if}
    {#if actions.said}<p class="said" data-testid="admin-user-said">{actions.said}</p>{/if}
    <!-- Keeping it out, letting it in again, deleting it: never an Administrator's account -->
    <div class="divider"></div>
    {#if user.administrator}
      <p class="said">{u.managedElsewhere}</p>
    {:else}
      <!-- Its field starts again from what is saved once that changes -->
      {#if !user.invited}{#key user.sessionLimit}<OwnLimit {user} {defaultLimit} {actions} />{/key}{/if}
      <AccountActions {user} {actions} />
    {/if}
  </div>
</Dialog>

<style>
  .titles {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .name {
    display: -webkit-box;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    font-size: calc(18px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .pills {
    display: flex;
    gap: 6px;
  }

  .panel {
    display: flex;
    flex-direction: column;
    gap: 8px;
  }

  .fact {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  .fact.sessions {
    align-items: flex-start;
  }

  .label {
    width: 150px;
    flex: none;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .value {
    min-width: 0;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    overflow-wrap: anywhere;
  }

  .chips {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .session {
    display: inline-block;
    padding: 3px 10px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--c-accent) 12%, transparent);
    color: var(--c-accent);
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .row {
    display: flex;
    gap: 8px;
  }

  .row.wrap {
    flex-wrap: wrap;
  }

  .address {
    display: flex;
    flex-direction: column;
    width: 240px;
  }

  .said {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
