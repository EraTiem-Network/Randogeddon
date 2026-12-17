<!--
  A failed generation, or a refused form (manage/GenerationViews.kt's GenerationError): why (the suspected games) in
  the trap colour; with another program's output ([detail], Generate.py's) that below it in monospace, or else the
  words themselves in monospace.
-->
<script lang="ts">
  let { message, detail = null }: { message: string; detail?: string | null } = $props();
</script>

<div class="error" data-testid="new-error">
  {#if detail == null}
    <p class="mono trap">{message}</p>
  {:else}
    <p class="message">{message}</p>
    <p class="mono">{detail}</p>
  {/if}
</div>

<style>
  .error {
    display: flex;
    flex-direction: column;
    gap: 12px;
    min-width: 0;
  }

  .message {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .mono {
    color: var(--c-text);
    font-family: var(--font-mono);
    font-size: 12.5px;
    line-height: 1.4;
    overflow-wrap: anywhere;
    white-space: pre-wrap;
  }

  .trap {
    color: var(--c-trap);
  }
</style>
