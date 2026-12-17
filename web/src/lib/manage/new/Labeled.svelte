<!--
  An option of the new session's form under its label (manage/Fields.kt's Labeled and LabeledNumber): the label in
  muted text, its tip (with what each choice means), then the field, all as high as a field so the rows line up. With
  [number] the field is a whole number of 0 to 999 (empty, it keeps the last one; [onnumber] each one typed);
  otherwise [children] (a dropdown, or nothing).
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
    testid,
    children,
  }: {
    label: string;
    tip?: string | null;
    meanings?: { name: string; meaning: string }[];
    number?: number;
    onnumber?: (value: number) => void;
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

<span class="labeled" data-testid={testid}>
  <span class="label">{label}</span>
  {#if tip != null}<InfoTip text={tip} options={meanings} />{/if}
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

  .label {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
