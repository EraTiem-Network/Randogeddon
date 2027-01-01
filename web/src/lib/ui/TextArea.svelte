<!-- A field of several lines, [rows] high at first; [mono]: code. [onchange]: what is typed, as it is. -->
<script lang="ts">
  let {
    value,
    label,
    rows = 4,
    mono = false,
    placeholder = '',
    onchange,
    testid,
  }: {
    value: string;
    /** What the field is for, for assistive tools. */
    label: string;
    rows?: number;
    mono?: boolean;
    placeholder?: string;
    onchange: (value: string) => void;
    testid?: string;
  } = $props();
</script>

<textarea
  class:mono
  {value}
  {rows}
  {placeholder}
  aria-label={label}
  spellcheck="false"
  wrap={mono ? 'off' : 'soft'}
  oninput={(event) => onchange(event.currentTarget.value)}
  data-testid={testid}
></textarea>

<style>
  textarea {
    box-sizing: border-box;
    width: 100%;
    min-width: 0;
    padding: 8px 10px;
    border: 0;
    border-radius: var(--r-10);
    background-color: var(--c-panel-alt);
    box-shadow: inset 0 0 0 1px var(--c-border);
    color: var(--c-text);
    caret-color: var(--c-accent);
    font: inherit;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.5;
    resize: vertical;
  }

  .mono {
    font-family: ui-monospace, Consolas, monospace;
    font-size: 12.5px;
  }

  textarea:focus-visible {
    outline: none;
    box-shadow: inset 0 0 0 2px var(--c-accent);
  }

  textarea::placeholder {
    color: var(--c-muted);
    opacity: 1;
  }
</style>
