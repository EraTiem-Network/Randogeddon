<!--
  The accounts (manage/AdminUsers.kt's UsersAdmin): an invitation by address with a suggested name (one at a time;
  what it said below), the settings for everyone, then every account as a pill in a box that scrolls once there are
  many; a click opens the account's panel over the page ([ondashboard]: a session of theirs). [onchanged]: the panel's
  list asked for again (the new session's form gets the new accounts).
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { adminTexts, inviteForm, usersSubtitle } from '#lib/shared.ts';
  import AvatarPill from '#lib/ui/AvatarPill.svelte';
  import Button from '#lib/ui/Button.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import Section from '#lib/ui/Section.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import { UsersState } from './admin.svelte.ts';
  import SettingsRow from './SettingsRow.svelte';
  import UserPanel from './UserPanel.svelte';

  let {
    app,
    onchanged,
    ondashboard,
  }: { app: Requester; onchanged: () => void; ondashboard: (id: string) => void } = $props();

  const users = untrack(() => new UsersState(app, () => onchanged()));
  let email = $state('');
  let name = $state('');
  let opened = $state<string | null>(null);

  $effect(() => {
    void users.load();
  });

  const a = $derived(adminTexts(t()));
  const list = $derived(users.users ?? []);
  const form = $derived(inviteForm(t(), email, name, users.inviting.busy));
  const line = $derived(form.nameProblem ?? users.invited);
  const shown = $derived(list.find((user) => user.id === opened) ?? null);

  async function invite() {
    if (!form.ready) return;
    if (await users.invite(email, name)) {
      email = '';
      name = '';
    }
  }

  function typed() {
    users.invited = null;
  }
</script>

<Section title={a.users.title} subtitle={usersSubtitle(t(), list)}>
  <div class="card users" data-testid="admin-users">
    <div class="invite">
      <span class="email">
        <TextField
          bind:value={email}
          placeholder={a.users.email}
          label={a.users.email}
          minHeight={34}
          oninput={typed}
          onsubmit={() => void invite()}
        />
      </span>
      <span class="name">
        <TextField
          bind:value={name}
          placeholder={a.users.suggestedName}
          label={a.users.suggestedName}
          minHeight={34}
          oninput={typed}
          onsubmit={() => void invite()}
        />
      </span>
      <span class="with-tip">
        <span data-testid="admin-invite">
          <Button enabled={form.ready} onclick={() => void invite()}>{a.users.invite}</Button>
        </span>
        <InfoTip text={a.tips.invite} />
      </span>
    </div>
    {#if line}
      <p class="line" class:trap={form.nameProblem != null} data-testid="admin-invite-said">{line}</p>
    {/if}
    {#if users.problem}<p class="line trap" data-testid="admin-users-problem">{users.problem}</p>{/if}
    <!-- The limit of running sessions for accounts without a number of their own -->
    <div class="divider"></div>
    <SettingsRow {app} onloaded={(perUser) => (users.defaultLimit = perUser)} />
    {#if list.length > 0}
      <div class="divider"></div>
      <div class="box">
        <div class="pills">
          {#each list as user (user.id)}
            <AvatarPill
              initial={user.initial}
              hue={user.hue}
              label={user.label}
              onclick={() => (opened = user.id)}
              testid="admin-user"
            >
              <span class="user-name" class:invited={user.invited}>{user.label}</span>
              {#each user.pills(t()) as pill, i (i)}<Pill text={pill.text} color={pill.color} />{/each}
            </AvatarPill>
          {/each}
        </div>
      </div>
    {/if}
  </div>
</Section>

{#if shown}
  {#key shown.id}
    <UserPanel
      {app}
      user={shown}
      defaultLimit={users.defaultLimit}
      onchanged={() => void users.reload()}
      ondashboard={(id) => {
        opened = null;
        ondashboard(id);
      }}
      onclose={() => (opened = null)}
    />
  {/key}
{/if}

<style>
  .users {
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 16px;
  }

  .invite {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
  }

  .email {
    display: flex;
    flex-direction: column;
    width: 240px;
  }

  .name {
    display: flex;
    flex-direction: column;
    width: 200px;
  }

  .with-tip {
    display: inline-flex;
    align-items: center;
    gap: 6px;
  }

  .line {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .line.trap {
    color: var(--c-trap);
  }

  /* A box that scrolls once there are many */
  .box {
    max-height: 260px;
    overflow-y: auto;
  }

  .pills {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .user-name {
    overflow: hidden;
    color: var(--c-text);
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .user-name.invited {
    color: var(--c-muted);
  }
</style>
