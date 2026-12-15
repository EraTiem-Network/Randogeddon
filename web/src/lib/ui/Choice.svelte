<!--
  One of a few choices as buttons side by side (ui/Inputs.kt's Choice): only one is chosen, filled. [options]: value,
  label and maybe an icon before it. The arrow keys move the choice, as radio buttons do.
-->
<script lang="ts" generics="T">
  import Icon from '#lib/icons/Icon.svelte';
  import type { IconName } from '#lib/icons/icons.ts';

  let {
    options,
    selected,
    onselect,
    label,
  }: {
    options: { value: T; label: string; icon?: IconName }[];
    selected: T;
    onselect: (value: T) => void;
    /** What is chosen, for assistive tools. */
    label: string;
  } = $props();

  let row: HTMLElement | undefined = $state();

  function key(event: KeyboardEvent, at: number) {
    const step = event.key === 'ArrowRight' || event.key === 'ArrowDown' ? 1
      : event.key === 'ArrowLeft' || event.key === 'ArrowUp' ? -1
      : 0;
    if (step === 0) return;
    event.preventDefault();
    const to = (at + step + options.length) % options.length;
    const option = options[to];
    if (!option) return;
    onselect(option.value);
    row?.querySelectorAll<HTMLElement>('[role="radio"]')[to]?.focus();
  }
</script>

<div class="choice" role="radiogroup" aria-label={label} bind:this={row}>
  {#each options as option, at (at)}
    {@const active = option.value === selected}
    <button
      type="button"
      role="radio"
      aria-checked={active}
      class="option press fades"
      class:hand={!active}
      class:active
      tabindex={active ? 0 : -1}
      onclick={() => {
        if (!active) onselect(option.value);
      }}
      onkeydown={(event) => key(event, at)}
    >
      {#if option.icon}<Icon name={option.icon} size={14} />{/if}
      <span>{option.label}</span>
    </button>
  {/each}
</div>

<style>
  .choice {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .option {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    min-height: var(--field-h);
    padding: 6px 12px;
    border-radius: var(--r-10);
    background-color: var(--c-panel-alt);
    box-shadow: inset 0 0 0 1px var(--c-border);
    color: var(--c-text);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .option.active {
    background-color: var(--c-accent);
    box-shadow: inset 0 0 0 1px var(--c-accent);
    color: var(--c-on-brand);
    font-weight: 600;
  }
</style>
