<!--
  Two-factor login in *Your account* (account/TwoFactor.kt): off, *Set it up* (the QR code and the key, confirmed with
  a first code); on, new recovery codes or off (not for Administrators), each with a code. The recovery codes show
  once, right after, to be copied. Enter in a code's field presses its button.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import type { AccountJs } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import CopyTextButton from '#lib/ui/CopyTextButton.svelte';
  import Mono from '#lib/ui/Mono.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import { TwoFactorState, type AccountPage } from './account.svelte.ts';
  import QrCode from './QrCode.svelte';
  import SettingsCard from './SettingsCard.svelte';

  let { page, account }: { page: AccountPage; account: AccountJs } = $props();

  const acc = $derived(t().account);
  // One for the section's life: the page it changes stays the same
  const twoFactor = untrack(() => new TwoFactorState(page, () => t().account.twoFactorIsOff));
  const ready = $derived(twoFactor.code.trim() !== '' && !twoFactor.action.busy);
</script>

{#snippet codeRow(action: string, run: () => void)}
  <div class="row">
    <span class="code-field">
      <TextField
        bind:value={twoFactor.code}
        placeholder={acc.code}
        label={acc.code}
        minHeight={34}
        autocomplete="one-time-code"
        oninput={() => (twoFactor.state = null)}
        onsubmit={() => {
          if (ready) run();
        }}
      />
    </span>
    <Button enabled={ready} onclick={run}>{action}</Button>
  </div>
{/snippet}

<Section
  title={acc.twoFactor}
  subtitle={account.administrator ? acc.twoFactorSubtitleAdministrator : acc.twoFactorSubtitle}
>
  <SettingsCard>
    <div class="two-factor" data-testid="two-factor">
      {#if account.administrator && !account.twoFactor}
        <p class="problem">{acc.twoFactorAdministratorsNeedIt}</p>
      {/if}
      {#if twoFactor.codes}
        <p class="strong">{acc.recoveryCodes}</p>
        <p class="state">{acc.recoveryCodesHint}</p>
        <div class="codes" data-testid="recovery-codes">
          {#each twoFactor.codes as code, at (at)}<Mono text={code} />{/each}
        </div>
        <div class="row">
          <CopyTextButton text={() => (twoFactor.codes ?? []).join('\n')} />
          <Button onclick={() => twoFactor.saved()}>{acc.savedThem}</Button>
        </div>
      {:else if twoFactor.setup}
        <p class="text">{acc.scanThis}</p>
        <QrCode rows={Array.from(twoFactor.setup.rows)} label={acc.twoFactor} />
        <Mono text={twoFactor.setup.secret} />
        {@render codeRow(acc.turnItOn, () => void twoFactor.send('enable'))}
        <span><SmallButton onclick={() => twoFactor.cancel()}>{t().common.cancel}</SmallButton></span>
      {:else if !account.twoFactor}
        <p class="body">{acc.off}</p>
        <div class="row">
          <Button enabled={!twoFactor.action.busy} onclick={() => void twoFactor.start()}>{acc.setItUp}</Button>
        </div>
      {:else}
        <p class="body strong">{acc.on(account.recoveryCodesLeft)}</p>
        <p class="state">{acc.codeFor}</p>
        {@render codeRow(acc.newRecoveryCodes, () => void twoFactor.send('codes'))}
        {#if !account.administrator}
          <span><SmallButton onclick={() => void twoFactor.send('disable')}>{acc.turnItOff}</SmallButton></span>
        {/if}
      {/if}
      {#if !twoFactor.codes && twoFactor.state}
        <p class="state" data-testid="two-factor-state">{twoFactor.state}</p>
      {/if}
    </div>
  </SettingsCard>
</Section>

<style>
  .two-factor {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 10px;
  }

  .code-field {
    display: flex;
    flex-direction: column;
    width: 140px;
  }

  .text {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .body {
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .strong {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .body.strong {
    font-size: calc(13px * var(--font-text-scale));
  }

  .codes {
    display: flex;
    flex-wrap: wrap;
    gap: 4px 16px;
  }
</style>
