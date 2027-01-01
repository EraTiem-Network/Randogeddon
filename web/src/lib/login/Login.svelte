<!--
  The login and its forms, run by [flow]: one form at a time, real `<form>`s with the fields a password manager knows
  (`username`, `current-password`, `new-password`, `one-time-code`); its message under the fields. The language chooser
  under the login changes the page's language and keeps it for the next visit.
-->
<script lang="ts">
  import { tick } from 'svelte';
  import { i18n, t } from '#lib/i18n.svelte.ts';
  import { chooseLanguage } from '#lib/app/locale.ts';
  import { languageOf } from '#lib/language.ts';
  import {
    accountMaxLength,
    languages,
    nameMaxLength,
    nameMinLength,
    passwordMinLength,
    signupDeleteChoices,
  } from '#lib/shared.ts';
  import Confirm from '#lib/ui/Confirm.svelte';
  import Logo from '#lib/ui/Logo.svelte';
  import { arrives, refuses } from '#lib/ui/motion.ts';
  import QrCode from '#lib/account/QrCode.svelte';
  import LoginFrame from './LoginFrame.svelte';
  import PasswordField from './PasswordField.svelte';
  import type { LoginFlow } from './login.svelte.ts';

  let { flow }: { flow: LoginFlow } = $props();

  let root: HTMLElement | undefined = $state();
  const id = $props.id();
  const login = $derived(t().login);
  const minPassword = passwordMinLength();
  const accountMax = accountMaxLength();

  // The field the flow asks for takes the focus, once its form shows
  $effect(() => {
    const wanted = flow.focus;
    if (!wanted.field) return;
    void tick().then(() => root?.querySelector<HTMLElement>(`[data-field="${wanted.field}"]`)?.focus());
  });

  /** A form's submit: the page stays, the flow sends it. */
  function on(run: () => void) {
    return (event: SubmitEvent) => {
      event.preventDefault();
      run();
    };
  }

  function choose(event: MouseEvent, code: string) {
    event.preventDefault();
    const lang = languageOf(code);
    if (lang) chooseLanguage(lang);
  }
</script>

{#snippet message()}
  <p class="message" role="alert" data-testid="login-message" {@attach refuses(() => flow.message)}>
    {flow.message}
  </p>
{/snippet}

{#snippet back()}
  <button type="button" class="secondary" data-field="back" onclick={() => flow.backToLogin()}>
    {login.backToLogin}
  </button>
{/snippet}

<LoginFrame>
  <div class="forms" bind:this={root} {@attach arrives(() => flow.form)}>
    {#if flow.form === 'login'}
      <form method="post" onsubmit={on(() => flow.logIn())} data-testid="login-form">
        <h1 class="brand"><Logo size={30} />Randogeddon</h1>
        <label>
          <span>{login.nameOrEmail}</span>
          <input
            name="username"
            autocomplete="username"
            autocapitalize="off"
            spellcheck="false"
            required
            data-field="username"
            bind:value={flow.username}
          />
        </label>
        <PasswordField
          label={login.password}
          name="password"
          autocomplete="current-password"
          field="password"
          hides={flow.hides}
          bind:value={flow.password}
        />
        {@render message()}
        <button type="submit" class="primary" disabled={flow.busy}>{login.logIn}</button>
        {#if flow.resetOffered}
          <a
            class="forgot"
            href="#/"
            onclick={(event) => {
              event.preventDefault();
              flow.showForgot();
            }}>{login.forgot}</a
          >
        {/if}
        {#if flow.provider}
          <!-- Back to this app at `/` afterwards (its sessions, or #/login-problem) -->
          <a class="sso" href="/api/login/oidc" data-sveltekit-reload>{login.sso(flow.provider)}</a>
        {/if}
        <p class="languages">
          {#each languages() as language, at (language.value)}
            {#if at > 0}{' · '}{/if}
            <a
              href="#/"
              aria-current={i18n.lang === language.value ? 'true' : undefined}
              onclick={(event) => choose(event, language.value)}>{language.label}</a
            >
          {/each}
        </p>
      </form>
    {:else if flow.form === 'code'}
      <form method="post" onsubmit={on(() => flow.sendCode())} data-testid="code-form">
        <h1>{login.yourCode}</h1>
        <p class="hint">{login.codeHint}</p>
        <label>
          <span>{login.code}</span>
          <input
            name="code"
            autocomplete="one-time-code"
            inputmode="text"
            autocapitalize="off"
            spellcheck="false"
            required
            data-field="code"
            bind:value={flow.code}
          />
        </label>
        {@render message()}
        <button type="submit" class="primary" disabled={flow.busy}>{login.logIn}</button>
      </form>
    {:else if flow.form === 'setup'}
      <form method="post" onsubmit={on(() => flow.confirmSetup())} data-testid="setup-form">
        <h1>{login.twoFactor}</h1>
        <p class="hint">{login.setupHint}</p>
        {#if flow.setup}
          <div class="qr"><QrCode rows={Array.from(flow.setup.rows)} label={login.twoFactor} /></div>
          <code class="secret" data-testid="secret">{flow.setup.secret}</code>
        {/if}
        <label>
          <span>{login.code}</span>
          <input
            name="code"
            autocomplete="one-time-code"
            inputmode="numeric"
            required
            data-field="setupCode"
            bind:value={flow.setupCode}
          />
        </label>
        {@render message()}
        <button type="submit" class="primary" disabled={flow.busy}>{login.turnItOn}</button>
      </form>
    {:else if flow.form === 'codes'}
      <form method="post" onsubmit={on(() => flow.savedCodes())} data-testid="codes-form">
        <h1>{login.recoveryCodes}</h1>
        <p class="hint">{login.recoveryHint}</p>
        <ul class="codes">
          {#each flow.codes as code, at (at)}<li><code>{code}</code></li>{/each}
        </ul>
        {@render message()}
        <button type="button" class="secondary" onclick={() => flow.copyCodes()}>{login.copy}</button>
        <button type="submit" class="primary">{login.savedThem}</button>
      </form>
    {:else if flow.form === 'signup'}
      <form method="post" onsubmit={on(() => flow.signUp())} data-testid="signup-form">
        <h1>{login.welcome}</h1>
        <p class="hint">{flow.invitedAs !== null ? login.invited(flow.invitedAs) : ''}</p>
        {#each flow.invitedTo as session (session.id)}
          <p class="hint" data-testid="invited-to">{login.invitedTo(session.id, session.by)}</p>
        {/each}
        <!-- For the password manager: the account's address, entered by the admin -->
        <input name="email" type="email" autocomplete="email" hidden value={flow.signupEmail} />
        <label>
          <span>{login.name}</span>
          <input
            name="username"
            autocomplete="username"
            autocapitalize="off"
            spellcheck="false"
            required
            minlength={nameMinLength()}
            maxlength={nameMaxLength()}
            pattern="[A-Za-z0-9_]+"
            data-field="signupName"
            bind:value={flow.signupName}
          />
        </label>
        <PasswordField
          label={login.password}
          name="password"
          autocomplete="new-password"
          field="signupPassword"
          hides={flow.hides}
          minlength={minPassword}
          describedby="{id}-signup-rules"
          bind:value={flow.signupPassword}
        />
        <p class="hint" id="{id}-signup-rules">{login.passwordRules}</p>
        <PasswordField
          label={login.passwordAgain}
          name="repeat"
          autocomplete="new-password"
          field="signupRepeat"
          hides={flow.hides}
          minlength={minPassword}
          bind:value={flow.signupRepeat}
        />
        <label>
          <span>{login.deleteByItself}</span>
          <select name="autoDelete" bind:value={flow.signupDelete}>
            {#each signupDeleteChoices(t()) as choice (choice.value)}
              <option value={choice.value}>{choice.label}</option>
            {/each}
          </select>
        </label>
        {@render message()}
        <button type="submit" class="primary" disabled={flow.busy}>{login.signUp}</button>
        {#if flow.declining}
          <Confirm
            question={login.declineQuestion}
            yes={login.yesDecline}
            danger
            onyes={() => void flow.decline()}
            oncancel={() => (flow.declining = false)}
            testid="decline-confirm"
          />
        {:else}
          <button type="button" class="secondary" data-testid="decline" onclick={() => (flow.declining = true)}>
            {login.decline}
          </button>
        {/if}
      </form>
    {:else if flow.form === 'forgot'}
      <form method="post" onsubmit={on(() => flow.forgot())} data-testid="forgot-form">
        <h1>{login.forgotTitle}</h1>
        <p class="hint">{login.forgotHint}</p>
        <label>
          <span>{login.nameOrEmail}</span>
          <input
            name="account"
            autocomplete="username"
            autocapitalize="off"
            spellcheck="false"
            required
            maxlength={accountMax}
            data-field="forgotAccount"
            bind:value={flow.forgotAccount}
          />
        </label>
        {@render message()}
        <button type="submit" class="primary" disabled={flow.busy}>{login.next}</button>
        {@render back()}
      </form>
    {:else if flow.form === 'verify'}
      <form method="post" onsubmit={on(() => flow.verify())} data-testid="verify-form">
        <h1>{login.verifyTitle}</h1>
        <p class="hint">{flow.hiddenAddress !== null ? login.verifyHint(flow.hiddenAddress) : ''}</p>
        <label>
          <span>{login.email}</span>
          <input
            name="email"
            type="email"
            autocomplete="email"
            autocapitalize="off"
            spellcheck="false"
            required
            maxlength={accountMax}
            data-field="verifyEmail"
            bind:value={flow.verifyEmail}
          />
        </label>
        {@render message()}
        <button type="submit" class="primary" disabled={flow.busy}>{login.sendLink}</button>
        {@render back()}
      </form>
    {:else if flow.form === 'sent'}
      <form method="post" onsubmit={on(() => flow.backToLogin())} data-testid="sent-form">
        <h1>{login.sentTitle}</h1>
        <p class="hint">{login.sentHint}</p>
        {@render message()}
        <button type="submit" class="primary" data-field="sent">{login.backToLogin}</button>
      </form>
    {:else if flow.form === 'reset'}
      <form method="post" onsubmit={on(() => flow.reset())} data-testid="reset-form">
        <h1>{login.newPassword}</h1>
        <p class="hint">{flow.resetName !== null ? login.resetFor(flow.resetName) : ''}</p>
        <input name="username" autocomplete="username" hidden value={flow.resetName ?? ''} />
        <PasswordField
          label={login.newPassword}
          name="password"
          autocomplete="new-password"
          field="resetPassword"
          hides={flow.hides}
          minlength={minPassword}
          describedby="{id}-reset-rules"
          bind:value={flow.resetPassword}
        />
        <p class="hint" id="{id}-reset-rules">{login.passwordRules}</p>
        <PasswordField
          label={login.newPasswordAgain}
          name="repeat"
          autocomplete="new-password"
          field="resetRepeat"
          hides={flow.hides}
          minlength={minPassword}
          bind:value={flow.resetRepeat}
        />
        <p class="hint">{login.allLoginsEnd}</p>
        {@render message()}
        <button type="submit" class="primary" disabled={flow.busy}>{login.setPassword}</button>
      </form>
    {:else if flow.form === 'gone'}
      <form method="post" onsubmit={on(() => flow.showForgot())} data-testid="gone-form">
        <h1>{login.goneTitle}</h1>
        <p class="hint">{login.goneHint}</p>
        {@render message()}
        {#if flow.resetOffered}
          <button type="submit" class="primary" data-field="askAgain">{login.askAgain}</button>
        {/if}
        {@render back()}
      </form>
    {:else if flow.form === 'resetDone'}
      <form method="post" onsubmit={on(() => flow.toLogin())} data-testid="reset-done-form">
        <h1>{login.passwordSet}</h1>
        <p class="hint">{login.passwordSetHint}</p>
        {@render message()}
        <button type="submit" class="primary" data-field="resetDone">{login.toLogin}</button>
      </form>
    {/if}
  </div>
</LoginFrame>

<style>
  .forms {
    display: contents;
  }

  .brand :global(.logo) {
    width: 30px;
    height: 30px;
  }

  .qr {
    display: flex;
    justify-content: center;
  }

  .codes {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 4px 16px;
    margin: 0;
    padding: 12px;
    border: 1px solid var(--c-border);
    border-radius: 10px;
    background: var(--c-background);
    list-style: none;
  }

  /* The way to a forgotten password: a quiet link under the login's button */
  .forgot {
    color: var(--c-muted);
    font-size: 12.5px;
    text-align: center;
    text-decoration: none;
  }

  .forgot:hover,
  .forgot:focus-visible {
    color: var(--c-text);
    text-decoration: underline;
  }

  .languages {
    margin: 0;
    color: var(--c-muted);
    font-size: 12.5px;
    text-align: center;
  }

  .languages a {
    color: var(--c-muted);
    text-decoration: none;
  }

  .languages a[aria-current] {
    color: var(--c-text);
    font-weight: 600;
  }
</style>
