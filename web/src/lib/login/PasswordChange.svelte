<!--
  A new password, from *Your account* (the old index.html's password form): the current one, the new one twice, so the
  password manager saves it; the account's name in a hidden field for it. [onclose]: changed or not. The other
  logins end; this one stays. What was typed goes with the form.
-->
<script lang="ts">
  import { tick } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { browserFetch, send } from '#lib/app/http.ts';
  import { passwordChangeBody, passwordMinLength, passwordRefused } from '#lib/shared.ts';
  import LoginFrame from './LoginFrame.svelte';
  import PasswordField from './PasswordField.svelte';
  import { refusal } from './login.svelte.ts';

  let { name, onclose }: { name: string; onclose: (changed: boolean) => void } = $props();

  const id = $props.id();
  let current = $state('');
  let password = $state('');
  let repeat = $state('');
  let message = $state('');
  let busy = $state(false);
  let hides = $state(0);
  let form: HTMLFormElement | undefined = $state();

  function focus(field: string) {
    void tick().then(() => form?.querySelector<HTMLElement>(`[data-field="${field}"]`)?.focus());
  }

  $effect(() => focus('current'));

  async function submit(event: SubmitEvent) {
    event.preventDefault();
    if (busy) return;
    hides++;
    if (password !== repeat) {
      message = t().login.differ;
      focus('repeat');
      return;
    }
    busy = true;
    message = '';
    try {
      const answer = await send(browserFetch, 'PUT', '/api/account/password', passwordChangeBody(current, password));
      if (!answer) {
        message = t().login.unreachable;
        return;
      }
      if (answer.status >= 200 && answer.status < 300) {
        current = password = repeat = '';
        onclose(true);
        return;
      }
      message = refusal(t(), answer);
      if (answer.status !== 429 && passwordRefused(answer.body)) focus('password');
    } finally {
      busy = false;
    }
  }

  function cancel() {
    current = password = repeat = '';
    onclose(false);
  }
</script>

<LoginFrame>
  <form method="post" bind:this={form} onsubmit={submit} data-testid="password-form">
    <h1>{t().login.newPassword}</h1>
    <input name="username" autocomplete="username" hidden value={name} />
    <PasswordField
      label={t().login.currentPassword}
      name="current"
      autocomplete="current-password"
      field="current"
      {hides}
      bind:value={current}
    />
    <PasswordField
      label={t().login.newPassword}
      name="password"
      autocomplete="new-password"
      field="password"
      {hides}
      minlength={passwordMinLength()}
      describedby="{id}-rules"
      bind:value={password}
    />
    <p class="hint" id="{id}-rules">{t().login.passwordRules}</p>
    <PasswordField
      label={t().login.newPasswordAgain}
      name="repeat"
      autocomplete="new-password"
      field="repeat"
      {hides}
      minlength={passwordMinLength()}
      bind:value={repeat}
    />
    <p class="hint">{t().login.otherLoginsEnd}</p>
    <p class="message" role="alert">{message}</p>
    <button type="submit" class="primary" disabled={busy}>{t().login.changePassword}</button>
    <button type="button" class="secondary" onclick={cancel}>{t().login.cancel}</button>
  </form>
</LoginFrame>
