<!--
  Randogeddon Bridge's keys (account/BridgeKeys.kt, made under *Your connection*): each with when it was made, last
  used and until when it works, and *End*. Only shown if there are any (or they couldn't be loaded).
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { BridgeKeysState } from './account.svelte.ts';
  import SettingsCard from './SettingsCard.svelte';

  let { app }: { app: Requester } = $props();

  const keys = untrack(() => new BridgeKeysState(app));
  $effect(() => {
    void keys.load();
  });
</script>

{#if keys.keys.length > 0 || keys.problem}
  <Section title={t().account.bridgeKeys} subtitle={t().account.bridgeKeysSubtitle}>
    <SettingsCard>
      {#each keys.keys as key (key.id)}
        <div class="key" data-testid="bridge-key">
          <span class="line">{key.line(t())}</span>
          <SmallButton onclick={() => void keys.end(key.id)}>{t().account.endKey}</SmallButton>
        </div>
      {/each}
      {#if keys.problem}<p class="problem">{keys.problem}</p>{/if}
    </SettingsCard>
  </Section>
{/if}

<style>
  .key {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .line {
    flex: 1;
    min-width: 0;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
