<!--
  A compact dropdown: shows the selected option's label, lists all options in a popup below it (with a search field on
  top when there are more than ten). [minHeight]: e.g. a form's field height; [maxLabel]: how wide the selected label
  gets before it is cut. The keyboard: Enter or Space opens it, the arrow keys go through the list, Enter takes one,
  Escape closes it.
-->
<script lang="ts" generics="T">
  import Icon from '#lib/icons/Icon.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import TextField from './TextField.svelte';
  import { lingering } from './motion.svelte.ts';
  import { onLayoutChange, placePopup, touchScreen } from './popup.ts';

  let {
    options,
    selected,
    onselect,
    label,
    minHeight = 0,
    maxLabel = 160,
    testid,
  }: {
    options: { value: T; label: string }[];
    selected: T;
    onselect: (value: T) => void;
    /** What is chosen, for assistive tools. */
    label: string;
    minHeight?: number;
    maxLabel?: number;
    testid?: string;
  } = $props();

  /** Lists longer than this get a search field on top. */
  const SEARCH_FROM = 10;

  const id = $props.id();
  let trigger: HTMLButtonElement | undefined = $state();
  let popup: HTMLElement | undefined = $state();
  let list: HTMLElement | undefined = $state();
  let search: HTMLInputElement | undefined = $state();
  let open = $state(false);
  /** The list is drawn while the popup is open, and while it fades away. */
  const drawn = lingering(() => open);
  let query = $state('');

  const searchable = $derived(options.length > SEARCH_FROM);
  const shown = $derived(
    !searchable || query.trim() === ''
      ? options
      : options.filter((option) => option.label.toLowerCase().includes(query.trim().toLowerCase())),
  );
  const current = $derived(options.find((option) => option.value === selected)?.label ?? '');

  function optionButtons(): HTMLElement[] {
    return Array.from(list?.querySelectorAll<HTMLElement>('[role="option"]') ?? []);
  }

  function toggled(event: ToggleEvent) {
    open = event.newState === 'open';
    if (!open) return;
    query = '';
    // Once the list is drawn: the search field, else the selected option takes the focus
    requestAnimationFrame(() => {
      if (popup && trigger) placePopup(trigger, popup, 6);
      if (searchable && !touchScreen()) search?.focus();
      else (optionButtons().find((b) => b.getAttribute('aria-selected') === 'true') ?? optionButtons()[0])?.focus();
    });
  }

  $effect(() => {
    const box = popup;
    if (!box) return;
    const listener = (event: Event) => toggled(event as ToggleEvent);
    box.addEventListener('toggle', listener);
    return () => box.removeEventListener('toggle', listener);
  });

  $effect(() => {
    if (!open || !popup || !trigger) return;
    const anchor = trigger;
    const box = popup;
    return onLayoutChange(() => placePopup(anchor, box, 6));
  });

  function pick(value: T) {
    onselect(value);
    popup?.hidePopover();
    trigger?.focus();
  }

  function listKey(event: KeyboardEvent) {
    const buttons = optionButtons();
    const at = buttons.indexOf(document.activeElement as HTMLElement);
    const to =
      event.key === 'ArrowDown' ? Math.min(at + 1, buttons.length - 1)
      : event.key === 'ArrowUp' ? Math.max(at - 1, 0)
      : event.key === 'Home' ? 0
      : event.key === 'End' ? buttons.length - 1
      : null;
    if (to === null) return;
    event.preventDefault();
    buttons[to]?.focus();
  }

  function searchKey(event: KeyboardEvent) {
    if (event.key !== 'ArrowDown') return;
    event.preventDefault();
    optionButtons()[0]?.focus();
  }
</script>

<button
  type="button"
  class="trigger press hand fades"
  aria-haspopup="listbox"
  aria-expanded={open}
  aria-label="{label}: {current}"
  popovertarget={id}
  data-testid={testid}
  style:min-height={minHeight ? `${minHeight}px` : undefined}
  bind:this={trigger}
>
  <span class="label" style:max-width="{maxLabel}px">{current}</span>
  <Icon name="CHEVRON" size={14} color="var(--c-muted)" />
</button>
<div {id} class="popup card menu" popover="auto" bind:this={popup}>
  {#if drawn.on}
    {#if searchable}
      <span class="search">
        <TextField
          bind:value={query}
          bind:input={search}
          placeholder={t().common.search}
          label={t().common.search}
          clearable
          onkeydown={searchKey}
        />
      </span>
    {/if}
    <!-- svelte-ignore a11y_interactive_supports_focus -->
    <div class="list" role="listbox" aria-label={label} bind:this={list} onkeydown={listKey}>
      {#if shown.length === 0}
        <p class="none">{t().common.nothingFound}</p>
      {/if}
      {#each shown as option, at (at)}
        {@const active = option.value === selected}
        <button
          type="button"
          role="option"
          aria-selected={active}
          class="option press hand"
          class:active
          onclick={() => pick(option.value)}
        >
          {option.label}
        </button>
      {/each}
    </div>
    {#if searchable}<span class="visually-hidden" aria-live="polite">{shown.length}</span>{/if}
  {/if}
</div>

<style>
  .trigger {
    display: inline-flex;
    align-items: center;
    gap: 4px;
    flex: none;
    min-height: 24px;
    padding: 4px 6px 4px 10px;
    border-radius: var(--r-10);
    background-color: var(--c-panel-alt);
    box-shadow: inset 0 0 0 1px var(--c-border);
    color: var(--c-text);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .label {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .menu {
    z-index: var(--z-popup);
    display: flex;
    flex-direction: column;
    gap: 4px;
    min-width: 150px;
    max-width: 260px;
    padding: 4px;
    border-radius: var(--r-12);
  }

  .search {
    display: flex;
    flex-direction: column;
  }

  .list {
    display: flex;
    flex-direction: column;
    max-height: 320px;
    overflow-y: auto;
  }

  .option {
    flex: none;
    padding: 7px 12px;
    border-radius: var(--r-8);
    color: var(--c-text);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  /* Inside: outside, the list's scrolling would cut it at its ends */
  .option:focus-visible {
    outline-offset: -2px;
  }

  .option.active {
    background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
    color: var(--c-accent);
    font-weight: 600;
  }

  .none {
    padding: 10px;
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
  }
</style>
