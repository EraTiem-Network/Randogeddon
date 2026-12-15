<!--
  A pill the library worked out (shared's PillView): its text, colour and icon, what it means as its tip. A warning
  (the logic's rebuild doesn't fit the seed, dashboard/Players.kt's MismatchPill) is framed in the warning's colour,
  its sign first, its tip wide (the reason can be long).
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import type { IconName } from '#lib/icons/icons.ts';
  import type { PillJs } from '#lib/shared.ts';
  import Pill from '#lib/ui/Pill.svelte';
  import Tip from '#lib/ui/Tip.svelte';

  let { pill }: { pill: PillJs } = $props();

  const icon = $derived((pill.icon ?? undefined) as IconName | undefined);
  const mark = $derived((pill.mark ?? undefined) as IconName | undefined);
</script>

{#snippet drawn()}
  {#if pill.warning}
    <span class="warning">
      <Icon name="TRAP" size={11} />
      {#if mark}<Icon name={mark} size={11} />{/if}
      {#if icon}<Icon name={icon} size={11} />{/if}
      <span class="text">{pill.text}</span>
    </span>
  {:else}
    <Pill text={pill.text} color={pill.color} {icon} {mark} />
  {/if}
{/snippet}

{#if pill.tip}
  <Tip text={pill.tip} wide={pill.warning}>{@render drawn()}</Tip>
{:else}
  {@render drawn()}
{/if}

<style>
  .warning {
    display: inline-flex;
    align-items: center;
    flex: none;
    gap: 4px;
    padding: 3px 9px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--c-warn) 22%, transparent);
    box-shadow: inset 0 0 0 1px var(--c-warn);
    color: var(--c-warn);
    font-size: calc(11.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }
</style>
