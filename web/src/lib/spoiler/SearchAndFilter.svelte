<!--
  A list's search and its slot (ui/Lists.kt's SearchAndFilter): the search field (220 px, or the whole line's on a
  phone: [wide]) and the slot's dropdown ([chosen]; [filters]: every slot first, its value empty).
-->
<script lang="ts">
  import type { OptionJs } from '#lib/shared.ts';
  import Select from '#lib/ui/Select.svelte';
  import TextField from '#lib/ui/TextField.svelte';

  let {
    query,
    onquery,
    placeholder,
    chosen,
    filters,
    onslot,
    wide = false,
    testid,
  }: {
    query: string;
    onquery: (text: string) => void;
    placeholder: string;
    chosen: string | null;
    filters: OptionJs[];
    onslot: (slot: string | null) => void;
    wide?: boolean;
    testid?: string;
  } = $props();

  const options = $derived(filters.map((f) => ({ value: f.value, label: f.label })));
</script>

<span class="field" class:wide data-testid={testid}>
  <TextField value={query} oninput={onquery} {placeholder} label={placeholder} clearable />
</span>
<Select
  {options}
  selected={chosen ?? ''}
  onselect={(value) => onslot(value === '' ? null : value)}
  label={options[0]?.label ?? ''}
  testid={testid ? `${testid}-slot` : undefined}
/>

<style>
  .field {
    display: flex;
    flex-direction: column;
    width: 220px;
  }

  /* A phone's: a line of its own, the slot's dropdown below it (in a column or a wrapping row) */
  .field.wide {
    flex: none;
    width: 100%;
    min-width: 0;
  }
</style>
