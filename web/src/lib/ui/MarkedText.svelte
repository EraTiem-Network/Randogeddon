<!--
  A line with what a search found in it marked (dashboard/SpoilerLog.kt's FullLog, ui/LogView.kt): each place of [marks]
  ([length] characters) on the warning's colour, faint; on the current finding's line ([current]) on the accent's.
-->
<script lang="ts">
  let { text, marks, length, current = false }: { text: string; marks: number[]; length: number; current?: boolean } =
    $props();

  const parts = $derived.by(() => {
    const out: { text: string; marked: boolean }[] = [];
    let at = 0;
    for (const start of marks) {
      if (start < at) continue;
      if (start > at) out.push({ text: text.slice(at, start), marked: false });
      out.push({ text: text.slice(start, start + length), marked: true });
      at = start + length;
    }
    if (at < text.length) out.push({ text: text.slice(at), marked: false });
    return out;
  });
</script>

{#each parts as part, i (i)}{#if part.marked}<mark class:current>{part.text}</mark>{:else}{part.text}{/if}{/each}

<style>
  mark {
    background-color: color-mix(in srgb, var(--c-warn) 35%, transparent);
    color: inherit;
  }

  mark.current {
    background-color: color-mix(in srgb, var(--c-accent) 55%, transparent);
  }
</style>
