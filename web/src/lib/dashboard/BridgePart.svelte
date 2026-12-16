<!--
  Randogeddon Bridge in *Your connection* (dashboard/Connection.kt's BridgePart): its heading with its "i" (what it is,
  what it does, how to use it, starting it on each system), the fold button; open, *Create key*, the new key (shown
  once, hidden like a password until shown, until it is closed) and the downloads (once the server offers them), a row
  per system, with what to check them by: the checksums, their signature and key, and the key's fingerprint as this
  build knows it. Folded or open is kept in this browser (settings.svelte.ts).
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { Action } from '#lib/app/action.svelte.ts';
  import type { AppState } from '#lib/app/app.svelte.ts';
  import { call, unexpected } from '#lib/app/call.ts';
  import {
    bridgeTip,
    bridgeView,
    decodeBridgeDownloads,
    decodeBridgeKey,
    type BridgeViewJs,
    type NewBridgeKeyJs,
  } from '#lib/shared.ts';
  import CopyIconButton from '#lib/ui/CopyIconButton.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import MonoLine from '#lib/ui/MonoLine.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import { dashboardSettings, toggleBridge } from './settings.svelte.ts';

  let { app }: { app: AppState } = $props();

  let offered = $state.raw<BridgeViewJs | null>(null);
  let offeredProblem = $state<string | null>(null);
  let key = $state.raw<NewBridgeKeyJs | null>(null);
  let keyShown = $state(false);
  // A key is made once a press, however often it is pressed meanwhile
  const making = new Action();

  const c = $derived(t().connection);
  const open = $derived(dashboardSettings.bridgeOpen);
  const tip = $derived(Array.from(bridgeTip(t()), (part) => ({ name: part.name, meaning: part.meaning })));

  $effect(() => {
    void call(app, 'GET', '/downloads/bridge').then((answer) => {
      if (!answer.ok) {
        offeredProblem = answer.message;
        return;
      }
      const decoded = decodeBridgeDownloads(answer.body);
      if (decoded) offered = bridgeView(decoded, t());
      else offeredProblem = unexpected();
    });
  });

  function makeKey() {
    void making.run(async () => {
      const answer = await call(app, 'POST', '/api/account/bridge-keys');
      if (!answer.ok) return answer.message;
      const made = decodeBridgeKey(answer.body);
      if (!made) return unexpected();
      key = made;
      keyShown = false;
      return null;
    });
  }
</script>

<div class="head">
  <h3 class="title">{c.bridge}</h3>
  <InfoTip text="" options={tip} />
  <span class="grow"></span>
  <!-- Folded or open: a chevron, pointing where the part goes -->
  <span class="chevron" class:open>
    <IconButton
      icon="CHEVRON"
      label={open ? c.foldBridge : c.openBridge}
      onclick={toggleBridge}
      size={28}
      testid="bridge-fold"
    />
  </span>
</div>
{#if open}
  <div class="key-row">
    <SmallButton onclick={makeKey}>{c.makeKey}</SmallButton>
  </div>
  {#if key}
    {@const made = key}
    <div class="row" data-testid="bridge-key">
      <div class="field">
        <div class="value">
          {#if keyShown}
            <Tip text={made.key}><MonoLine text={made.key} /></Tip>
          {:else}
            <MonoLine text={'•'.repeat(12)} />
          {/if}
        </div>
        <IconButton
          icon={keyShown ? 'EYE_OFF' : 'EYE'}
          label={keyShown ? c.hide : c.show}
          onclick={() => (keyShown = !keyShown)}
          size={28}
        />
        <CopyIconButton text={() => made.key} />
      </div>
      <IconButton icon="CLOSE" label={t().dialogs.close} onclick={() => (key = null)} size={26} />
    </div>
    <p class="small-note">{made.line(t())}</p>
  {/if}
  {#if making.problem}<p class="problem">{making.problem}</p>{/if}
  <!-- The downloads couldn't be had: said where they would be -->
  {#if offeredProblem}<p class="problem">{offeredProblem}</p>{/if}
  {#if offered?.shown}
    <h3 class="small-heading">{offered.heading}</h3>
    {#each offered.rows as row (row.system)}
      <div class="row" data-testid="bridge-system">
        <span class="label">{row.system}</span>
        {#each row.builds as build (build.target)}
          <a class="small-button press hand" href={build.target} download>{build.label}</a>
        {/each}
      </div>
    {/each}
    <!-- To check a download: the builds' checksums, and (if this build was signed) their signature and its key -->
    <div class="row">
      {#each offered.checks as check (check.target)}
        <a class="small-button press hand" href={check.target} download>{check.label}</a>
      {/each}
    </div>
    <!-- The key's fingerprint from this build, not from the tracker that serves the key -->
    <div class="row">
      <span class="label">{c.signingKey}</span>
      <div class="field">
        <div class="value"><Tip text={offered.fingerprint}><MonoLine text={offered.fingerprint} /></Tip></div>
        <CopyIconButton text={() => offered?.fingerprint ?? ''} />
      </div>
    </div>
    <p class="small-note">{c.fingerprintHint}</p>
  {/if}
{/if}

<style>
  .head,
  .row,
  .key-row {
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
  }

  .row {
    gap: 6px;
  }

  .row:has(.field) {
    gap: 8px;
  }

  .title {
    overflow: hidden;
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .grow {
    flex: 1;
  }

  .chevron {
    display: inline-flex;
    transform: rotate(-90deg);
  }

  .chevron.open {
    transform: rotate(90deg);
  }

  .label {
    flex: none;
    width: 62px;
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .field {
    display: flex;
    flex: 1;
    align-items: center;
    gap: 6px;
    min-width: 0;
    min-height: 34px;
    padding: 3px 4px 3px 10px;
    border-radius: var(--r-10);
    background-color: var(--c-panel-alt);
    box-shadow: inset 0 0 0 1px var(--c-border);
  }

  .value {
    display: flex;
    flex: 1;
    min-width: 0;
  }

  .value :global(> *) {
    min-width: 0;
    max-width: 100%;
  }

  .small-heading {
    padding-top: 2px;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .small-note {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  /* A block, not a flex box: the text's line trimmed above and below (app.css), as Compose's Txt is */
  .small-button {
    display: inline-block;
    flex: none;
    padding: 4px 10px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
    color: var(--c-accent);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-decoration: none;
    white-space: nowrap;
  }
</style>
