<!--
  What an Administrator does to an account: a time-out (its time chosen) or a suspension with a reason, or letting it in
  again; its avatar removed, or uploading one switched off; deleting it asks once more (a reason there too where it is
  kept out). One at a time; a reason too long, or why it didn't go, below.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import {
    type AdminUserJs,
    adminTexts,
    defaultTimeOut,
    reasonProblem,
    type TimeOut,
    timeOutChoices,
  } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Select from '#lib/ui/Select.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import type { UserActions } from './admin.svelte.ts';

  let { user, actions }: { user: AdminUserJs; actions: UserActions } = $props();

  let reason = $state('');
  let time = $state<string>(defaultTimeOut());
  let deleting = $state(false);

  const u = $derived(adminTexts(t()).users);
  const tooLong = $derived(reasonProblem(t(), reason));
  const enabled = $derived(tooLong == null && !actions.action.busy);

  async function block(timeOut: string | null) {
    if (await actions.block(timeOut, reason)) reason = '';
  }

  async function letIn() {
    if (await actions.letIn()) reason = '';
  }

  function typed() {
    actions.action.problem = null;
  }
</script>

{#snippet reasonField()}
  <TextField bind:value={reason} placeholder={u.reason} label={u.reason} minHeight={34} oninput={typed} />
{/snippet}

<div class="actions" data-testid="admin-account-actions">
  {#if !user.invited}
    {#if user.blocked}
      <span class="row" data-testid="admin-let-in">
        <SmallButton onclick={() => void letIn()}>{u.letInButton}</SmallButton>
      </span>
    {:else}
      {@render reasonField()}
      <div class="row wrap">
        <Select
          options={Array.from(timeOutChoices(t()), (option) => ({ value: option.value, label: option.label }))}
          selected={time}
          onselect={(value) => (time = value)}
          label={u.timeOut(time as TimeOut)}
          minHeight={34}
          testid="admin-time-out-choice"
        />
        <span class="with-tip">
          <span data-testid="admin-time-out">
            <Button {enabled} onclick={() => void block(time)}>{u.timeOutButton}</Button>
          </span>
          <span data-testid="admin-suspend">
            <Button {enabled} onclick={() => void block(null)}>{u.suspendButton}</Button>
          </span>
          <InfoTip text={u.keptOutTip} />
        </span>
      </div>
    {/if}
  {/if}
  {#if !user.invited}
    <div class="row wrap with-tip">
      {#if user.avatar !== null}
        <span data-testid="admin-avatar-remove">
          <SmallButton onclick={() => void actions.removeAvatar()}>{u.removeAvatar}</SmallButton>
        </span>
      {/if}
      <span data-testid="admin-avatar-block">
        <SmallButton onclick={() => void actions.blockAvatar(!user.avatarBlocked)}>
          {user.avatarBlocked ? u.allowAvatar : u.blockAvatar}
        </SmallButton>
      </span>
      <InfoTip text={u.avatarTip} />
    </div>
  {/if}
  <!-- Deleting asks once more -->
  {#if !deleting}
    <span class="row" data-testid="admin-delete">
      <SmallButton onclick={() => (deleting = true)}>{u.deleteButton}</SmallButton>
    </span>
  {:else}
    <p class="question">{u.reallyDelete(user.label)}</p>
    {#if !user.invited && user.blocked}{@render reasonField()}{/if}
    <div class="row">
      <span data-testid="admin-delete-now">
        <Button {enabled} onclick={() => void actions.remove(reason)}>{u.deleteNow}</Button>
      </span>
      <span data-testid="admin-delete-cancel">
        <SmallButton onclick={() => (deleting = false)}>{t().common.cancel}</SmallButton>
      </span>
    </div>
  {/if}
  {#if tooLong != null}<p class="problem">{tooLong}</p>{/if}
  {#if actions.action.problem}<p class="problem" data-testid="admin-action-problem">{actions.action.problem}</p>{/if}
</div>

<style>
  .actions {
    display: flex;
    flex-direction: column;
    gap: 8px;
  }

  .row {
    display: flex;
    gap: 8px;
  }

  .row.wrap {
    flex-wrap: wrap;
  }

  .with-tip {
    display: inline-flex;
    align-items: center;
    gap: 6px;
  }

  .question {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
