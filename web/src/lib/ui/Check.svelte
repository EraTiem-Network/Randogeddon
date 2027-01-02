<!--
  A check box with its [label]: a click on either, or Space from the keyboard, turns it. [tip]: an "i" beside it saying
  more. [controlled]: it shows [checked] as it is given, a click only says what was wanted ([onchange]), as for one
  showing what is saved until it is saved otherwise.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import InfoTip from './InfoTip.svelte';

  let {
    label,
    checked = $bindable(false),
    tip,
    enabled = true,
    controlled = false,
    wraps = false,
    fills = false,
    onchange,
  }: {
    label: string;
    checked?: boolean;
    tip?: string;
    enabled?: boolean;
    controlled?: boolean;
    /** A long label takes more lines where one is too short. */
    wraps?: boolean;
    /** As wide as its place, a click anywhere on it counts (a list's row). */
    fills?: boolean;
    onchange?: (checked: boolean) => void;
  } = $props();

  function changed(event: Event & { currentTarget: HTMLInputElement }) {
    const wanted = event.currentTarget.checked;
    if (controlled) event.currentTarget.checked = checked;
    else checked = wanted;
    onchange?.(wanted);
  }
</script>

<span class="row" class:fills>
  <label class="check" class:hand={enabled} class:off={!enabled}>
    <input type="checkbox" class="visually-hidden" {checked} disabled={!enabled} onchange={changed} />
    <span class="box fades" class:checked>
      {#if checked}<Icon name="CHECK" size={12} color="var(--c-on-brand)" />{/if}
    </span>
    <span class="label" class:wraps>{label}</span>
  </label>
  {#if tip}<InfoTip text={tip} />{/if}
</span>

<style>
  .row {
    display: inline-flex;
    align-items: center;
    gap: 4px;
  }

  .row.fills {
    display: flex;
  }

  .fills .check {
    flex: 1;
    min-height: 24px;
  }

  .check {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    padding: 2px;
    border-radius: var(--r-8);
  }

  /* The ring on the row, 1 px out, when the keyboard has put the focus on the box in it */
  .check:has(input:focus-visible) {
    outline: var(--ring) solid var(--c-accent);
    outline-offset: 1px;
  }

  .check.off {
    opacity: 0.45;
  }

  .box {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 16px;
    height: 16px;
    flex: none;
    border-radius: var(--r-4);
    box-shadow: inset 0 0 0 1.5px var(--c-muted);
  }

  .box.checked {
    background-color: var(--c-accent);
    box-shadow: inset 0 0 0 1.5px var(--c-accent);
  }

  .label {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .label.wraps {
    white-space: normal;
  }
</style>
