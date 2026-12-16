<!--
  A log as it grows (ui/LogView.kt): the newest line on top, as a windowed list [height] px high (only the lines near
  what is shown are drawn). Shown on top, new lines come in on top; scrolled down, the lines stay where they are while
  more come. The search (in what is here) counts the lines found, and its arrows, or Enter and Shift+Enter, go from one
  to the next, wherever it is; what is found is marked. [accentGateway]: the gateway's own lines in the accent's
  colour (the game server's log). [empty]: said while it has no line.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { logMarks, panelLimits, type LogJs } from '#lib/shared.ts';
  import FindingSteps from './FindingSteps.svelte';
  import MarkedText from './MarkedText.svelte';
  import TextField from './TextField.svelte';
  import WindowedColumn from './WindowedColumn.svelte';
  import type { ScrollingList } from './windowed.svelte.ts';

  let {
    log,
    empty,
    height = 420,
    accentGateway = false,
  }: { log: LogJs; empty: string; height?: number; accentGateway?: boolean } = $props();

  const limits = panelLimits();
  let query = $state('');
  let current = $state(0);
  let column: ScrollingList | undefined = $state();

  const q = $derived(query.trim());
  const searching = $derived(q.length >= limits.minQuery);
  const lines = $derived(log.newestFirst());
  // The lines found, newest first (as they are shown), as places in [lines]
  const found = $derived(searching ? Array.from(log.findings(q)) : []);
  const currentLine = $derived(found.length > 0 ? lines[found[current] ?? -1]?.n : undefined);

  // A new search starts at its first finding
  $effect(() => {
    void q;
    untrack(() => (current = 0));
  });

  function jump(by: number) {
    if (found.length === 0) return;
    current = (current + by + found.length) % found.length;
    column?.scrollToRow(found[current]!);
  }

  function key(event: KeyboardEvent) {
    if (event.key !== 'Enter') return;
    event.preventDefault();
    jump(event.shiftKey ? -1 : 1);
  }
</script>

<div class="card log" data-testid="log">
  <div class="search">
    <span class="field">
      <TextField
        bind:value={query}
        oninput={(value) => (query = value.slice(0, limits.maxQuery))}
        placeholder={t().common.search}
        label={t().common.search}
        clearable
        onkeydown={key}
      />
    </span>
    {#if searching}
      <FindingSteps
        text={found.length === 0 ? t().spoiler.none : `${current + 1} / ${found.length}`}
        failed={found.length === 0}
        steps={found.length > 0}
        previous={t().dialogs.previousPage}
        next={t().dialogs.nextPage}
        onstep={jump}
      />
    {/if}
  </div>
  <div class="lines" style:height="{height}px">
    {#if lines.length === 0}
      <p class="empty">{empty}</p>
    {:else}
      <WindowedColumn bind:this={column} items={lines} windowed key={(line) => line.n} maxHeight={null}>
        {#snippet row(line)}
          <div class="line" class:gateway={accentGateway && line.gateway} data-testid="log-line">
            {#if searching}
              <MarkedText
                text={line.text}
                marks={Array.from(logMarks(line.text, q))}
                length={q.length}
                current={line.n === currentLine}
              />
            {:else}
              {line.text}
            {/if}
          </div>
        {/snippet}
      </WindowedColumn>
    {/if}
  </div>
</div>

<style>
  .log {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .search {
    display: flex;
    align-items: center;
    gap: 6px;
    padding: 8px 8px 0 12px;
  }

  .field {
    display: flex;
    flex-direction: column;
    width: 220px;
    max-width: 100%;
  }

  .lines {
    display: flex;
    flex-direction: column;
    min-height: 0;
    padding: 6px 12px;
  }

  .line {
    color: var(--c-text);
    font-family: var(--font-mono);
    font-size: 12px;
    line-height: 1.4;
    white-space: pre-wrap;
    overflow-wrap: anywhere;
  }

  .line.gateway {
    color: var(--c-accent);
  }

  .empty {
    padding: 6px 0;
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
  }
</style>
