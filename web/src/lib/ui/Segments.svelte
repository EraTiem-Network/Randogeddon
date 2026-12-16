<!--
  A few ways side by side in one frame, the one in use filled (dashboard/PackMap.kt's SegmentedChoice): on the
  accent's tint, the one in use on the accent. [small]: lower and narrower (the map's strip).
-->
<script lang="ts" generics="T">
  let {
    options,
    selected,
    onselect,
    label,
    small = false,
    testid,
  }: {
    options: { value: T; label: string }[];
    selected: T;
    onselect: (value: T) => void;
    /** What is chosen, for assistive tools. */
    label: string;
    small?: boolean;
    testid?: string;
  } = $props();

  let row: HTMLElement | undefined = $state();

  function key(event: KeyboardEvent, at: number) {
    const step = event.key === 'ArrowRight' ? 1 : event.key === 'ArrowLeft' ? -1 : 0;
    if (step === 0) return;
    event.preventDefault();
    const to = (at + step + options.length) % options.length;
    row?.querySelectorAll<HTMLElement>('[role="tab"]')[to]?.focus();
  }
</script>

<div class="segments" class:small role="tablist" aria-label={label} bind:this={row} data-testid={testid}>
  {#each options as option, at (at)}
    {@const active = option.value === selected}
    <button
      type="button"
      role="tab"
      aria-selected={active}
      class="segment fades"
      class:hand={!active}
      class:active
      tabindex={active ? 0 : -1}
      onclick={() => {
        if (!active) onselect(option.value);
      }}
      onkeydown={(event) => key(event, at)}
    >
      {option.label}
    </button>
  {/each}
</div>

<style>
  .segments {
    display: inline-flex;
    flex: none;
    overflow: hidden;
    border-radius: var(--r-10);
    background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
  }

  .segment {
    min-height: var(--field-h);
    padding: 8px 12px;
    border-radius: var(--r-10);
    color: var(--c-accent);
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .segment.active {
    background-color: var(--c-accent);
    color: var(--c-on-brand);
  }

  .small {
    border-radius: var(--r-8);
  }

  .small .segment {
    min-height: 26px;
    padding: 5px 9px;
    border-radius: var(--r-8);
    font-size: calc(12px * var(--font-text-scale));
  }
</style>
