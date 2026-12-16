<!--
  The session's latest cheats under the cheats' form (manage/AdminCheats.kt): a divider, its title, then each cheat
  in a line (at most two lines of text). A cheat for several with more than three of them opens below it on a click
  to show all of them (a windowed list), and closes again; it stays open while the section is shown.
-->
<script lang="ts">
  import type { CheatLogLineJs, CheatTextsJs } from '#lib/shared.ts';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';

  /** The list of a cheat's values at its tallest, as the list with ticks. */
  const LIST_HEIGHT = 230;

  let { c, lines, support }: { c: CheatTextsJs; lines: CheatLogLineJs[]; support: boolean } = $props();

  let open = $state<string[]>([]);

  function turn(key: string) {
    open = open.includes(key) ? open.filter((k) => k !== key) : [...open, key];
  }
</script>

<div class="divider"></div>
<p class="title">{c.logTitle(support)}</p>
{#each lines as line, i (`${line.key}\u0000${i}`)}
  {#if line.several && line.more}
    {@const shown = open.includes(line.key)}
    <button
      type="button"
      class="entry hand"
      aria-expanded={shown}
      onclick={() => turn(line.key)}
      data-testid="cheat-log-entry"
    >
      <span class="text">{line.text}</span>
      <span class="more">{shown ? c.hideAll : c.showAll(line.values.length)}</span>
    </button>
    {#if shown}
      <div class="values">
        <WindowedColumn items={Array.from(line.values)} maxHeight={LIST_HEIGHT}>
          {#snippet row(value: string)}
            <span class="text">{value}</span>
          {/snippet}
        </WindowedColumn>
      </div>
    {/if}
  {:else}
    <p class="text line" data-testid="cheat-log-entry">{line.text}</p>
  {/if}
{/each}

<style>
  .title {
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .entry {
    display: flex;
    gap: 6px;
    align-self: flex-start;
    max-width: 100%;
    border-radius: var(--r-6);
    text-align: start;
  }

  .text {
    display: -webkit-box;
    min-width: 0;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .more {
    flex: none;
    color: var(--c-accent);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .values {
    padding-left: 12px;
  }
</style>
