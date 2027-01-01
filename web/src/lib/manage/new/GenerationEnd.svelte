<!--
  How a generation ended without a session: cancelled, lost, or failed with why and its output, to read or download,
  and *Back to the form*. Nothing while none did.
-->
<script lang="ts">
  import { download } from '#lib/app/download.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { creationLogFile, newSessionTexts } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import GenerationError from './GenerationError.svelte';
  import GenerationLog from './GenerationLog.svelte';
  import type { NewSession } from './newsession.svelte.ts';

  let { session }: { session: NewSession } = $props();

  const n = $derived(newSessionTexts(t()));
</script>

{#if session.cancelledNote}<p class="muted" data-testid="new-cancelled">{n.generationCancelled}</p>{/if}
{#if session.lostNote}<p class="trap" data-testid="new-lost">{n.generationLost}</p>{/if}
{#if session.failedId != null}
  {@const failed = session.failedId}
  {#if session.error}<GenerationError message={session.error.message} detail={session.error.detail} />{/if}
  {#if session.log.size > 0}<GenerationLog log={session.log} />{/if}
  <div class="buttons">
    <span data-testid="new-download-log">
      <Button onclick={() => download(creationLogFile(failed))}>{n.downloadLog}</Button>
    </span>
    <span data-testid="new-back">
      <Button onclick={() => session.backToForm()}>{n.backToForm}</Button>
    </span>
  </div>
{/if}

<style>
  .muted,
  .trap {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .muted {
    color: var(--c-muted);
  }

  .trap {
    color: var(--c-trap);
  }

  .buttons {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }
</style>
