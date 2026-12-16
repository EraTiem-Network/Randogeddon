<!--
  The whole log as text (dashboard/SpoilerLog.kt's FullLog), monospace, a windowed list loaded a range at a time (a big
  seed's log is too long for a browser to show at once). The search asks the server a moment after the last key: it
  counts the lines found, and the arrows beside it, or Enter and Shift+Enter, jump from one to the next, wherever it is
  in the log (the finding a couple of lines below the top). What is found is marked.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { spoilerFindings, spoilerSearchCount } from '#lib/shared.ts';
  import FindingSteps from '#lib/ui/FindingSteps.svelte';
  import MarkedText from '#lib/ui/MarkedText.svelte';
  import Section from '#lib/ui/Section.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import type { ScrollingList } from '#lib/ui/windowed.svelte.ts';
  import { logLines, SpoilerSearch } from './spoiler.svelte.ts';

  let { app, id, narrow }: { app: Requester; id: string; narrow: boolean } = $props();

  let problem = $state<string | null>(null);
  let column: ScrollingList | undefined = $state();
  const rows = untrack(() => logLines(app, id, (p) => (problem = p)));
  const search = untrack(() => new SpoilerSearch(app, id, () => column?.firstShown() ?? 0));
  $effect(() => () => search.stop());

  const s = $derived(t().spoiler);
  const q = $derived(search.query.trim());
  const count = $derived(
    spoilerSearchCount(t(), search.query, search.found, search.current, search.searching, search.problem),
  );
  const lines = $derived(search.found ? Array.from(search.found.lines) : []);
  const currentLine = $derived(search.line);

  // The current finding a couple of lines below the top
  $effect(() => {
    const line = currentLine;
    if (line !== undefined) untrack(() => column?.scrollToRow(Math.max(0, line - 2)));
  });

  function key(event: KeyboardEvent) {
    if (event.key !== 'Enter') return;
    event.preventDefault();
    search.step(event.shiftKey ? -1 : 1);
  }
</script>

{#snippet searchField(wide: boolean)}
  <div class="search" class:wide>
    <span class="field" class:wide data-testid="log-search">
      <TextField
        value={search.query}
        oninput={(text) => search.type(text)}
        placeholder={t().common.search}
        label={t().common.search}
        clearable
        onkeydown={key}
      />
    </span>
    {#if count}
      <FindingSteps
        text={count.text}
        failed={count.failed}
        steps={lines.length > 0}
        previous={s.previousFinding}
        next={s.nextFinding}
        onstep={(by) => search.step(by)}
      />
    {/if}
  </div>
{/snippet}

{#snippet actions()}{@render searchField(false)}{/snippet}

<Section title={s.fullLog} subtitle={s.fullLogSubtitle} actions={narrow ? undefined : actions}>
  {#if narrow}{@render searchField(true)}{/if}
  {#if problem}<p class="problem">{problem}</p>{/if}
  <div class="card log" data-testid="full-log">
    <WindowedColumn bind:this={column} {rows} maxHeight={560} label={s.fullLog}>
      {#snippet empty()}<p class="none">{s.none}</p>{/snippet}
      {#snippet row(line, index)}
        <div class="line" data-testid="log-text-line">
          {#if search.found}
            <MarkedText
              text={line}
              marks={Array.from(spoilerFindings(line, q))}
              length={q.length}
              current={index === currentLine}
            />
          {:else}
            {line}
          {/if}
        </div>
      {/snippet}
    </WindowedColumn>
  </div>
</Section>

<style>
  .search {
    display: flex;
    align-items: center;
    gap: 6px;
  }

  .field {
    display: flex;
    flex-direction: column;
    width: 220px;
  }

  .field.wide {
    flex: 1;
    width: auto;
    min-width: 0;
  }

  .log {
    padding: 6px 12px;
  }

  .line {
    color: var(--c-text);
    font-family: var(--font-mono);
    font-size: 12px;
    line-height: 1.4;
    white-space: pre-wrap;
    overflow-wrap: anywhere;
    min-height: 1.4em;
  }

  .none {
    padding: 6px;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
  }
</style>
