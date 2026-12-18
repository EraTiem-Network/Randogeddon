<!--
  The link of the mail confirming a new address (`#/email/<token>`, account/OwnAccount.kt's ConfirmEmailView):
  confirmed once the user is logged in; says how it went, with the way to *Your account*.
-->
<script lang="ts">
  import { call, unexpected, type Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { decodeConfirmedEmail, tokenBody } from '#lib/shared.ts';
  import SmallButton from '#lib/ui/SmallButton.svelte';

  let { app, token, onsettings }: { app: Requester; token: string; onsettings: () => void } = $props();

  let result = $state<string | null>(null);
  let ok = $state(false);

  $effect(() => {
    const asked = token;
    result = null;
    ok = false;
    void call(app, 'POST', '/api/email/confirm', tokenBody(asked)).then((answer) => {
      if (asked !== token) return;
      if (!answer.ok) {
        result = answer.message;
        return;
      }
      const email = decodeConfirmedEmail(answer.body);
      ok = email != null;
      result = email != null ? t().account.addressIsNow(email) : unexpected();
    });
  });
</script>

<div class="confirm">
  <p class:problem={result !== null && !ok} data-testid="email-confirm">{result ?? t().account.confirmingAddress}</p>
  {#if result !== null}
    <span><SmallButton onclick={onsettings}>{t().account.yourAccount}</SmallButton></span>
  {/if}
</div>

<style>
  .confirm {
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 8px 0;
  }

  .problem {
    color: var(--c-trap);
  }
</style>
