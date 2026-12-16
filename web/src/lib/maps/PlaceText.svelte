<!--
  A place's name (dashboard/PackMap.kt's PlaceText): its area above it, muted (a place without a name is called by its
  area's last part), then its checks one a line, each with a dot in its state's colour; a note lists a dozen at the
  most and how many more.
-->
<script lang="ts">
  import type { PlaceNoteJs } from '#lib/shared.ts';
  import CheckLine from './CheckLine.svelte';

  let { note }: { note: PlaceNoteJs } = $props();
</script>

{#if note.area !== ''}<span class="area">{note.area}</span>{/if}
<span class="name">{note.name}</span>
{#each note.checks as line, i (i)}<CheckLine {line} />{/each}
{#if note.more}<span class="more">{note.more}</span>{/if}

<style>
  .area {
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .name {
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .more {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
