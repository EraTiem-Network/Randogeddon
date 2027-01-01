<!--
  An option of the new session's form under its label: the label in muted text, its tip (with what each choice means),
  then the field, all as high as a field so the rows line up. With [number] the field is a whole number of 0 to 999
  (empty, it keeps the last one; [onnumber] each one typed); otherwise [children] (a dropdown, or nothing). [above]: the
  label above the field, in a cell of a grid.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import NumberField from '#lib/ui/NumberField.svelte';

  let {
    label,
    tip = null,
    meanings = [],
    number,
    onnumber,
    above = false,
    testid,
    children,
  }: {
    label: string;
    tip?: string | null;
    meanings?: { name: string; meaning: string }[];
    number?: number;
    onnumber?: (value: number) => void;
    above?: boolean;
    testid?: string;
    children?: Snippet;
  } = $props();

  // As typed; a new number from the form (kept within what it may be) comes into it
  let text = $derived(number === undefined ? '' : String(number));

  function typed(value: string) {
    text = value;
    if (/^\d+$/.test(value)) onnumber?.(Number(value));
  }
</script>

<span class="labeled" class:above data-testid={testid}>
  <span class="named">
    <span class="label">{label}</span>
    {#if tip != null}<InfoTip text={tip} options={meanings} />{/if}
  </span>
  {#if number !== undefined}
    <NumberField value={text} placeholder="0" min={0} max={999} minHeight={34} {label} onchange={typed} />
  {/if}
  {@render children?.()}
</span>

<style>
  .labeled {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    min-height: var(--field-h);
  }

  .above {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 8px;
    min-width: 0;
  }

  .named {
    display: inline-flex;
    align-items: center;
    gap: 6px;
  }

  .label {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
