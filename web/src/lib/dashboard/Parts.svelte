<!-- A line of parts the library worked out (shared's TextPart): each in its weight and colour, maybe in italics. -->
<script lang="ts">
  import type { PartJs } from '#lib/shared.ts';

  let { parts }: { parts: PartJs[] } = $props();
</script>

{#each parts as part, i (i)}<span
    style:font-weight={part.weight === 400 ? undefined : part.weight}
    style:color={part.color ?? undefined}
    style:font-style={part.italic ? 'italic' : undefined}>{part.text}</span
  >{/each}
