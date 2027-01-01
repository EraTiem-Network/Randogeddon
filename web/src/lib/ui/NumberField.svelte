<!--
  A field for a whole number from [min] to [max]: digits only, no more of them than [max] has; an arrow up and down
  inside it (the mouse's: no stops of their own for Tab), the keyboard's arrow keys do the same in the field. Empty, it
  shows [placeholder] (the number that applies without one of its own), which is also where the arrows start from (none:
  [min]). [onchange]: what is typed, as it is; [onsubmit]: what Enter in it does.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';

  let {
    value,
    placeholder = '',
    min,
    max,
    width = 76,
    minHeight = 0,
    label,
    onchange,
    onsubmit,
    testid,
  }: {
    value: string;
    placeholder?: string;
    min: number;
    max: number;
    width?: number;
    minHeight?: number;
    /** What the field is for, for assistive tools (when no label stands beside it). */
    label?: string;
    onchange: (value: string) => void;
    onsubmit?: () => void;
    testid?: string;
  } = $props();

  const digits = $derived(Math.max(String(max).length, String(min).length));

  /** [text] as a whole number; `null`: it isn't one ("", "∞"). */
  function whole(text: string): number | null {
    return /^-?\d+$/.test(text) ? Number(text) : null;
  }

  function step(by: number) {
    const from = whole(value.trim()) ?? whole(placeholder);
    const next = from === null ? min : from + by;
    onchange(String(Math.min(max, Math.max(min, next))));
  }

  function typed(event: Event & { currentTarget: HTMLInputElement }) {
    const text = event.currentTarget.value;
    // Digits only (and a minus where the range has one), no more than the range's ends have: else it is taken back
    if (text.length > digits || !(min < 0 ? /^-?\d*$/ : /^\d*$/).test(text)) {
      event.currentTarget.value = value;
      return;
    }
    onchange(text);
  }

  function key(event: KeyboardEvent) {
    if (event.key === 'ArrowUp' || event.key === 'ArrowDown') {
      event.preventDefault();
      step(event.key === 'ArrowUp' ? 1 : -1);
    } else if (event.key === 'Enter' && onsubmit) {
      event.preventDefault();
      onsubmit();
    }
  }
</script>

<div class="field fades" style:width="{width}px" style:min-height={minHeight ? `${minHeight}px` : undefined}>
  <input
    {value}
    {placeholder}
    inputmode="numeric"
    aria-label={label}
    spellcheck="false"
    oninput={typed}
    onkeydown={key}
    data-testid={testid}
  />
  <span class="arrows">
    <button type="button" class="arrow up hand" tabindex="-1" aria-hidden="true" onclick={() => step(1)}>
      <Icon name="CHEVRON" size={12} color="var(--c-muted)" />
    </button>
    <button type="button" class="arrow hand" tabindex="-1" aria-hidden="true" onclick={() => step(-1)}>
      <Icon name="CHEVRON" size={12} color="var(--c-muted)" />
    </button>
  </span>
</div>

<style>
  .field {
    display: flex;
    flex: none;
    align-items: center;
    min-width: 0;
    padding: 0 4px 0 10px;
    border-radius: var(--r-10);
    background-color: var(--c-panel-alt);
    box-shadow: inset 0 0 0 1px var(--c-border);
  }

  .field:focus-within {
    box-shadow: inset 0 0 0 2px var(--c-accent);
  }

  input {
    flex: 1;
    width: 0;
    min-width: 0;
    padding: 7px 0;
    border: 0;
    background: transparent;
    color: var(--c-text);
    caret-color: var(--c-accent);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  input:focus-visible {
    outline: none;
  }

  input::placeholder {
    color: var(--c-muted);
    opacity: 1;
  }

  .arrows {
    display: flex;
    flex: none;
    flex-direction: column;
  }

  .arrow {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 18px;
    height: 14px;
  }

  .arrow.up {
    transform: rotate(180deg);
  }
</style>
