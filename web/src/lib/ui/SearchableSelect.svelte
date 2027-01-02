<!--
  A dropdown whose options have a line under their name (an option's [chip]: its game's chip before it, in the field
  too): with [heading] its label is a heading of that size in [headingColor] with a chevron beside it (the top card's
  session switch), else a field. The list in a popup below it, a search field on top when there are more than ten (it
  finds the names and the lines). [placeholder]: shown while nothing of the list is selected. The keyboard as in Select.
  An option that is [off] shows and can't be picked.
  A field [width] px wide and at least [minHeight] px high where given.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import GameChip from './GameChip.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import TextField from './TextField.svelte';
  import { lingering } from './motion.svelte.ts';
  import { onLayoutChange, placePopup, touchScreen } from './popup.ts';

  let {
    options,
    selected,
    onselect,
    label,
    placeholder = '',
    heading,
    headingColor,
    testid,
    width,
    minHeight,
  }: {
    options: {
      value: string;
      label: string;
      detail: string;
      chip?: { initials: string; hue: string; game?: string };
      off?: boolean;
    }[];
    selected: string;
    onselect: (value: string) => void;
    /** What is chosen, for assistive tools. */
    label: string;
    placeholder?: string;
    /** The label's size as a heading (px). */
    heading?: number;
    headingColor?: string;
    testid?: string;
    width?: number;
    minHeight?: number;
  } = $props();

  const SEARCH_FROM = 10;
  /** At most this many options show at once (a search finds the others). */
  const SHOWN_AT_MOST = 300;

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
  const shown = $derived.by(() => {
    const q = query.trim().toLowerCase();
    const found =
      !searchable || q === ''
        ? options
        : options.filter((o) => o.label.toLowerCase().includes(q) || o.detail.toLowerCase().includes(q));
    return found.slice(0, SHOWN_AT_MOST);
  });
  const current = $derived(options.find((option) => option.value === selected));
  const color = $derived(headingColor ?? 'var(--c-text)');
  const chevron = $derived(headingColor ? `color-mix(in srgb, ${headingColor} 85%, transparent)` : 'var(--c-muted)');

  function optionButtons(): HTMLElement[] {
    return Array.from(list?.querySelectorAll<HTMLElement>('[role="option"]:not(:disabled)') ?? []);
  }

  $effect(() => {
    const box = popup;
    if (!box) return;
    const listener = (event: Event) => {
      open = (event as ToggleEvent).newState === 'open';
      if (!open) return;
      query = '';
      requestAnimationFrame(() => {
        if (popup && trigger) placePopup(trigger, popup, 6);
        if (searchable && !touchScreen()) search?.focus();
        else (optionButtons().find((b) => b.getAttribute('aria-selected') === 'true') ?? optionButtons()[0])?.focus();
      });
    };
    box.addEventListener('toggle', listener);
    return () => box.removeEventListener('toggle', listener);
  });

  $effect(() => {
    if (!open || !popup || !trigger) return;
    const anchor = trigger;
    const box = popup;
    return onLayoutChange(() => placePopup(anchor, box, 6));
  });

  function pick(value: string) {
    popup?.hidePopover();
    trigger?.focus();
    onselect(value);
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
  class:heading-trigger={heading !== undefined}
  aria-haspopup="listbox"
  aria-expanded={open}
  aria-label="{label}: {current?.label ?? placeholder}"
  popovertarget={id}
  data-testid={testid}
  style:width={width ? `${width}px` : undefined}
  style:min-height={minHeight ? `${minHeight}px` : undefined}
  bind:this={trigger}
>
  {#if heading !== undefined}
    <span
      class="heading-label heading"
      style:font-size="calc({heading}px * var(--font-heading-scale))"
      style:color={current ? color : `color-mix(in srgb, ${color} 70%, transparent)`}
    >
      {current?.label ?? placeholder}
    </span>
    <Icon name="CHEVRON" size={16} color={chevron} />
  {:else}
    {#if current?.chip}
      <GameChip initials={current.chip.initials} hue={current.chip.hue} size={24} game={current.chip.game} />
    {/if}
    <span class="field-texts">
      <span class="field-label" class:empty={!current}>{current?.label ?? placeholder}</span>
      {#if current?.detail}<span class="detail">{current.detail}</span>{/if}
    </span>
    <Icon name="CHEVRON" size={14} color="var(--c-muted)" />
  {/if}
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
          disabled={option.off}
          onclick={() => pick(option.value)}
        >
          {#if option.chip}
            <GameChip initials={option.chip.initials} hue={option.chip.hue} size={24} game={option.chip.game} />
          {/if}
          <span class="option-texts">
            <span class="option-label">{option.label}</span>
            {#if option.detail}<span class="detail">{option.detail}</span>{/if}
          </span>
        </button>
      {/each}
    </div>
  {/if}
</div>

<style>
  .trigger {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
    max-width: 100%;
    padding: 6px 8px 6px 10px;
    border-radius: var(--r-10);
    background-color: var(--c-panel-alt);
    box-shadow: inset 0 0 0 1px var(--c-border);
    color: var(--c-text);
    text-align: start;
  }

  .heading-trigger {
    padding: 2px 4px;
    background: transparent;
    box-shadow: none;
  }

  .heading-label {
    min-width: 0;
    overflow: hidden;
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .field-texts {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .field-label {
    overflow: hidden;
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .field-label.empty {
    color: var(--c-muted);
  }

  .menu {
    z-index: var(--z-popup);
    display: flex;
    flex-direction: column;
    gap: 4px;
    min-width: 220px;
    max-width: 320px;
    padding: 6px;
    border-radius: var(--r-12);
  }

  .search {
    display: flex;
    flex-direction: column;
  }

  .list {
    display: flex;
    flex-direction: column;
    max-height: 280px;
    overflow-y: auto;
  }

  .option {
    display: flex;
    flex: none;
    gap: 8px;
    align-items: center;
    padding: 6px 8px;
    border-radius: var(--r-8);
    color: var(--c-text);
    text-align: start;
  }

  .option-texts {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    min-width: 0;
  }

  .option:focus-visible {
    outline-offset: -2px;
  }

  .option.active {
    background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
  }

  .option:disabled {
    cursor: default;
  }

  .option:disabled :is(.option-label, :global(.chip)) {
    opacity: 0.5;
  }

  .option-label {
    display: -webkit-box;
    overflow: hidden;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
  }

  .option.active .option-label {
    color: var(--c-accent);
    font-weight: 600;
  }

  .detail {
    overflow: hidden;
    max-width: 100%;
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .none {
    padding: 10px;
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
  }
</style>
