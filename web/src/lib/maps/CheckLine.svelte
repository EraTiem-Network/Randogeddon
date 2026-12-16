<!--
  A check with a dot in its state's colour by the view's logic (dashboard/PackMap.kt's CheckLine), a word after it
  muted (a sequence break, one to inspect); a checked one muted, with what it held and for whom where that is known.
-->
<script lang="ts">
  import type { CheckLineJs } from '#lib/shared.ts';
  import Dot from '#lib/ui/Dot.svelte';

  let { line }: { line: CheckLineJs } = $props();
</script>

<div class="check" data-testid="check-line" data-state={line.state}>
  <span class="dot"><Dot color={line.paint.css} size={7} /></span>
  <span class="texts">
    <span class="name" class:checked={line.checked}
      >{line.check}{#if line.word}<span class="word"> · {line.word}</span>{/if}</span
    >
    {#if line.checked && line.found}<span class="found">{line.found}</span>{/if}
  </span>
</div>

<style>
  .check {
    display: flex;
    gap: 6px;
  }

  .dot {
    flex: none;
    padding-top: 5px;
  }

  .texts {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .name {
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    overflow-wrap: anywhere;
  }

  .name.checked,
  .word,
  .found {
    color: var(--c-muted);
  }

  .found {
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
