<!--
  A password field with its eye inside it at the right (page.js' reveal): a real button, reached by Tab and named for
  screen readers, shows what was typed (the eye struck through then). Hidden by default, and again whenever [hides]
  moves (a form sent, another one opened). The field keeps its label's words as its name, not the eye's.
-->
<script lang="ts">
  import type { HTMLInputAttributes } from 'svelte/elements';
  import { t } from '#lib/i18n.svelte.ts';

  let {
    value = $bindable(''),
    label,
    name,
    autocomplete,
    field,
    hides,
    minlength,
    describedby,
  }: {
    value?: string;
    label: string;
    name: string;
    autocomplete: HTMLInputAttributes['autocomplete'];
    /** Its `data-field`, by which the form focuses it. */
    field: string;
    hides: number;
    minlength?: number;
    describedby?: string;
  } = $props();

  const id = $props.id();
  let shown = $state(false);

  $effect(() => {
    void hides;
    shown = false;
  });
</script>

<label>
  <span id="{id}-name">{label}</span>
  <span class="reveal">
    <input
      {name}
      type={shown ? 'text' : 'password'}
      {autocomplete}
      {minlength}
      required
      aria-labelledby="{id}-name"
      aria-describedby={describedby}
      data-field={field}
      bind:value
    />
    <button
      type="button"
      class="eye"
      class:shown
      aria-label={shown ? t().login.hide : t().login.show}
      title={shown ? t().login.hide : t().login.show}
      onclick={() => (shown = !shown)}
    >
      <svg viewBox="0 0 100 100" aria-hidden="true" focusable="false">
        <path d="M6 50Q50 8 94 50Q50 92 6 50Z" />
        <circle cx="50" cy="50" r="13" />
        <line x1="14" y1="86" x2="86" y2="14" />
      </svg>
    </button>
  </span>
</label>

<style>
  .reveal {
    position: relative;
    display: flex;
  }

  .reveal input {
    flex: 1;
    min-width: 0;
    padding-right: 44px;
  }

  .eye {
    position: absolute;
    top: 50%;
    right: 4px;
    display: flex;
    align-items: center;
    justify-content: center;
    width: 34px;
    height: 34px;
    padding: 0;
    border-radius: 8px;
    background: transparent;
    color: var(--c-muted);
    transform: translateY(-50%);
    cursor: pointer;
  }

  .eye:hover {
    color: var(--c-text);
  }

  .eye:focus-visible {
    outline: 2px solid var(--c-accent);
    outline-offset: -2px;
  }

  .eye svg {
    width: 18px;
    height: 18px;
    fill: none;
    stroke: currentColor;
    stroke-width: 9;
    stroke-linejoin: round;
    stroke-linecap: round;
  }

  .eye circle {
    fill: currentColor;
    stroke: none;
  }

  .eye line {
    display: none;
  }

  .eye.shown line {
    display: inline;
  }
</style>
