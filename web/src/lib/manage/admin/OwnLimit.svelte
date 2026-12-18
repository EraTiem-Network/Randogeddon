<!--
  An account's own limit of running sessions (manage/AdminUsers.kt's OwnLimit): empty, the default shows (and the
  default for everyone applies); *Save* once it changed and fits 0 to 20 (Enter does the same), *Use the default*
  where it has its own; why not below.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { adminTexts, ownLimitForm, type AdminUserJs } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import NumberField from '#lib/ui/NumberField.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import { limits, type UserActions } from './admin.svelte.ts';

  let {
    user,
    defaultLimit,
    actions,
  }: { user: AdminUserJs; defaultLimit: number | null; actions: UserActions } = $props();

  let text = $state(untrack(() => (user.sessionLimit != null ? String(user.sessionLimit) : '')));

  const u = $derived(adminTexts(t()).users);
  const form = $derived(ownLimitForm(t(), text, user.sessionLimit, actions.saving.busy));

  function save() {
    const value = form.value;
    if (form.ready && value != null) void actions.saveLimit(value);
  }
</script>

<div class="limit" data-testid="admin-own-limit">
  <span class="label">{u.ownLimit}</span>
  <NumberField
    value={text}
    placeholder={defaultLimit != null ? String(defaultLimit) : ''}
    min={limits.sessionsPerUserMin}
    max={limits.sessionsPerUserMax}
    minHeight={34}
    label={u.ownLimit}
    onchange={(value) => {
      text = value;
      actions.saving.problem = null;
    }}
    onsubmit={save}
    testid="admin-own-limit-field"
  />
  <span data-testid="admin-own-limit-save">
    <Button enabled={form.ready} onclick={save}>{t().common.save}</Button>
  </span>
  {#if user.sessionLimit != null}
    <span data-testid="admin-use-default">
      <SmallButton onclick={() => void actions.saveLimit(null)}>{u.useDefault}</SmallButton>
    </span>
  {/if}
  <InfoTip text={u.sessionsPerUserTip} />
</div>
{#if form.problem != null}<p class="problem wide">{form.problem}</p>{/if}
{#if actions.saving.problem}<p class="problem" data-testid="admin-own-limit-problem">{actions.saving.problem}</p>{/if}

<style>
  .limit {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .label {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .problem.wide {
    font-size: calc(12.5px * var(--font-text-scale));
  }
</style>
