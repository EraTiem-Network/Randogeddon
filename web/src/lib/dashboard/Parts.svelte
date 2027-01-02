<!-- A line of parts lib/shared worked out (its TextPart): each in its weight and colour, maybe in italics. -->
<script lang="ts">
  import type { PartJs } from '#lib/shared.ts';

  let { parts }: { parts: PartJs[] } = $props();
</script>

{#each parts as part, i (i)}<span
    style:font-weight={part.weight === 400 ? undefined : part.weight}
    style:color={part.color ? `color-mix(in srgb, ${part.color} var(--ink), var(--c-text))` : undefined}
    style:font-style={part.italic ? 'italic' : undefined}>{part.text}</span
  >{/each}
