<!--
  The account's own name, password, two-factor login and address (account/OwnAccount.kt; not for an Administrator
  with single sign-on, whose provider has them). The name: saved when it is changed and allowed (a rename shows in
  the running sessions; [onrenamed]). The password: the login's form opens for it, so the password manager saves the
  new one. The address: a new one is confirmed by a link mailed to it. Each form one request at a time.
-->
<script lang="ts">
  import { Action } from '#lib/app/action.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import PasswordChange from '#lib/login/PasswordChange.svelte';
  import { emailBody, emailReady, nameBody, nameProblem, nameReady, type AccountJs } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Section from '#lib/ui/Section.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import type { AccountPage } from './account.svelte.ts';
  import SettingsCard from './SettingsCard.svelte';
  import TwoFactor from './TwoFactor.svelte';

  let { page, account, onrenamed }: { page: AccountPage; account: AccountJs; onrenamed: () => void } = $props();

  const acc = $derived(t().account);

  // The name: the account's again whenever the account's changes
  let name = $state('');
  const accountName = $derived(account.name);
  $effect(() => {
    name = accountName;
  });
  let nameState = $state<string | null>(null);
  const naming = new Action();
  const problem = $derived(nameProblem(t(), name, account.name) ?? null);
  const nameOk = $derived(nameReady(name, account.name) && !naming.busy);

  function saveName() {
    void naming.run(async () => {
      const wrong = await page.change('PUT', '/api/account/name', nameBody(name.trim()));
      if (wrong === null) onrenamed();
      nameState = wrong ?? acc.nameSaved;
      return null;
    });
  }

  // The password
  let changing = $state(false);
  let passwordState = $state<string | null>(null);

  // The address
  let email = $state('');
  let emailState = $state<string | null>(null);
  const mailing = new Action();
  const emailOk = $derived(emailReady(email) && !mailing.busy);

  function sendEmail() {
    void mailing.run(async () => {
      const wrong = await page.change('POST', '/api/account/email', emailBody(email.trim()));
      if (wrong === null) email = '';
      emailState = wrong ?? acc.confirmationSent;
      return null;
    });
  }
</script>

<Section title={acc.name} subtitle={acc.nameSubtitle}>
  <SettingsCard>
    <div class="row">
      <span class="field">
        <TextField
          bind:value={name}
          placeholder={acc.yourName}
          label={acc.yourName}
          minHeight={34}
          autocomplete="username"
          oninput={() => (nameState = null)}
          onsubmit={() => {
            if (nameOk) saveName();
          }}
        />
      </span>
      <Button enabled={nameOk} onclick={saveName}>{t().common.save}</Button>
    </div>
    {#if problem ?? nameState}
      <p class={problem ? 'problem' : 'state'} data-testid="name-state">{problem ?? nameState}</p>
    {/if}
    <span class="tip"><Tip text={acc.idTip}><span class="small">{acc.id(account.id)}</span></Tip></span>
  </SettingsCard>
</Section>

<Section title={acc.password}>
  <SettingsCard>
    <div class="row">
      <Button onclick={() => (changing = true)}>{acc.changePassword}</Button>
    </div>
    {#if passwordState}<p class="state">{passwordState}</p>{/if}
  </SettingsCard>
</Section>

<TwoFactor {page} {account} />

<Section title={acc.email} subtitle={acc.emailSubtitle}>
  <SettingsCard>
    <p class="address" class:none={!account.email} data-testid="email">{account.email ?? acc.noAddress}</p>
    {#if account.pendingEmail}<p class="state">{acc.waitingForConfirmation(account.pendingEmail)}</p>{/if}
    <div class="row">
      <span class="field">
        <TextField
          bind:value={email}
          type="email"
          placeholder={acc.newAddress}
          label={acc.newAddress}
          minHeight={34}
          autocomplete="email"
          oninput={() => (emailState = null)}
          onsubmit={() => {
            if (emailOk) sendEmail();
          }}
        />
      </span>
      <Button enabled={emailOk} onclick={sendEmail}>{acc.sendConfirmation}</Button>
    </div>
    {#if emailState}<p class="state" data-testid="email-state">{emailState}</p>{/if}
  </SettingsCard>
</Section>

{#if changing}
  <PasswordChange
    name={account.name}
    onclose={(changed) => {
      changing = false;
      if (changed) passwordState = acc.passwordChanged;
    }}
  />
{/if}

<style>
  .field {
    display: flex;
    flex-direction: column;
    width: 240px;
    max-width: 100%;
  }

  .tip {
    display: flex;
  }

  .address {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    overflow-wrap: anywhere;
  }

  .address.none {
    color: var(--c-muted);
  }
</style>
