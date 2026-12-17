<!--
  A one-line text field (ui/Inputs.kt's FilterField): its border in the accent colour while it has the focus (a click
  into it as well as Tab). [clearable] (a search): an × at its end empties it while there is something in it (the
  mouse's; from the keyboard, select all and delete). [onsubmit]: what Enter in it does.
-->
<script lang="ts">
  import type { HTMLInputAttributes } from 'svelte/elements';
  import Icon from '#lib/icons/Icon.svelte';

  let {
    value = $bindable(''),
    placeholder = '',
    label,
    clearable = false,
    minHeight = 0,
    type = 'text',
    autocomplete,
    onsubmit,
    oninput,
    onkeydown,
    input = $bindable(),
  }: {
    value?: string;
    placeholder?: string;
    /** What the field is for, for assistive tools (when no label stands beside it). */
    label?: string;
    clearable?: boolean;
    minHeight?: number;
    type?: 'text' | 'search' | 'password' | 'email';
    autocomplete?: HTMLInputAttributes['autocomplete'];
    onsubmit?: () => void;
    oninput?: (value: string) => void;
    /** Keys pressed in it, before its own (Enter). */
    onkeydown?: (event: KeyboardEvent) => void;
    /** The field itself (to focus it). */
    input?: HTMLInputElement;
  } = $props();

  function key(event: KeyboardEvent) {
    onkeydown?.(event);
    if (event.defaultPrevented) return;
    if (onsubmit && event.key === 'Enter') {
      event.preventDefault();
      onsubmit();
    }
  }

  function clear() {
    value = '';
    oninput?.('');
    input?.focus();
  }
</script>

<div class="field fades" class:clearable style:min-height={minHeight ? `${minHeight}px` : undefined}>
  <input
    bind:this={input}
    bind:value
    {type}
    {placeholder}
    {autocomplete}
    aria-label={label}
    spellcheck="false"
    oninput={() => oninput?.(value)}
    onkeydown={key}
  />
  {#if clearable && value}
    <!-- Not a stop of its own for Tab, between the field and what follows it -->
    <button type="button" class="clear hand" tabindex="-1" aria-hidden="true" onclick={clear}>
      <Icon name="CLOSE" size={10} />
    </button>
  {/if}
</div>

<style>
  .field {
    display: flex;
    align-items: center;
    min-width: 0;
    padding: 0 10px;
    border-radius: var(--r-10);
    background-color: var(--c-panel-alt);
    box-shadow: inset 0 0 0 1px var(--c-border);
  }

  .field.clearable {
    padding-right: 4px;
  }

  .field:focus-within {
    box-shadow: inset 0 0 0 2px var(--c-accent);
  }

  input {
    flex: 1;
    min-width: 0;
    padding: 7px 0;
    border: 0;
    background: transparent;
    color: var(--c-text);
    caret-color: var(--c-accent);
    font-size: calc(13px * var(--font-text-scale));
    /* The font's own line, as Compose's field has it (no line height of its own): 29 px with its padding, not 32 */
    line-height: normal;
  }

  input:focus-visible {
    outline: none;
  }

  input::placeholder {
    color: var(--c-muted);
    opacity: 1;
  }

  input[type='search']::-webkit-search-cancel-button {
    appearance: none;
  }

  .clear {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 22px;
    height: 22px;
    flex: none;
    border-radius: 50%;
    color: var(--c-muted);
  }
</style>
