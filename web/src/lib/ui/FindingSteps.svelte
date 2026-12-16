<!--
  A search's count and its arrows beside its field (dashboard/SpoilerLog.kt's FullLog, ui/LogView.kt): [text] (in the
  failure's colour where [failed]), and while there is something to go to ([steps]), the arrows to the one before (up)
  and after (down). Enter and Shift+Enter in the field do the same (its owner's).
-->
<script lang="ts">
  import IconButton from './IconButton.svelte';

  let {
    text,
    failed = false,
    steps,
    previous,
    next,
    onstep,
  }: {
    text: string;
    failed?: boolean;
    steps: boolean;
    /** The arrows' names. */
    previous: string;
    next: string;
    onstep: (by: number) => void;
  } = $props();
</script>

<span class="count" class:failed data-testid="finding-count">{text}</span>
{#if steps}
  <span class="turn"><IconButton icon="CHEVRON" label={previous} size={30} onclick={() => onstep(-1)} /></span>
  <IconButton icon="CHEVRON" label={next} size={30} onclick={() => onstep(1)} testid="finding-next" />
{/if}

<style>
  .count {
    flex: none;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .count.failed {
    color: var(--c-trap);
  }

  .turn {
    display: inline-flex;
    transform: rotate(180deg);
  }
</style>
