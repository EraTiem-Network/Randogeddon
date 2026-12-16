<!--
  The game server's console (manage/Admin.kt's ConsoleSection): a command at a time (Send waits while one is sent),
  Enter sends it too; up and down walk through the commands sent before; why the last one wasn't sent. The requests:
  [actions] (actions.svelte.ts).
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import Button from '#lib/ui/Button.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Section from '#lib/ui/Section.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import { ConsoleHistory, type SessionActions } from './actions.svelte.ts';

  let { actions }: { actions: SessionActions } = $props();

  const history = new ConsoleHistory();

  function send() {
    if (actions.console.busy) return;
    const line = history.take();
    if (line !== null) void actions.command(line);
  }

  function key(event: KeyboardEvent) {
    if (event.key === 'ArrowUp') {
      event.preventDefault();
      history.up();
    } else if (event.key === 'ArrowDown') {
      event.preventDefault();
      history.down();
    }
  }
</script>

{#snippet tip()}<InfoTip text={t().panel.consoleTip} />{/snippet}

<Section title={t().panel.console} subtitle={t().panel.consoleSubtitle} actions={tip}>
  <div class="card console" data-testid="console">
    <div class="row">
      <div class="field" data-testid="console-line">
        <TextField
          bind:value={history.input}
          placeholder="/players"
          label={t().panel.console}
          onkeydown={key}
          onsubmit={send}
        />
      </div>
      <span data-testid="console-send">
        <Button enabled={!actions.console.busy} onclick={send}>{t().panel.send}</Button>
      </span>
    </div>
    {#if actions.console.problem}<p class="problem" data-testid="console-problem">{actions.console.problem}</p>{/if}
  </div>
</Section>

<style>
  .console {
    display: flex;
    flex-direction: column;
    gap: 8px;
    padding: 12px;
  }

  .row {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .field {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
