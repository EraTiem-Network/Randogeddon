<!--
  Adds a player: a field with its [placeholder] that opens a list of the accounts ([choices]; an invited one muted) with
  a search field on top; a typed address that no account has offers its invitation instead ([oninvite]: the new account,
  or `null`), which is then picked. Which accounts match is the library's (`playerPicker`). The keyboard: Enter or Space
  opens it, the arrow keys go from the search into the list and through it, Enter picks, Escape closes it.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { playerPicker, type UserRefJs } from '#lib/shared.ts';
  import TextField from './TextField.svelte';
  import { lingering } from './motion.svelte.ts';
  import { onLayoutChange, placePopup, touchScreen } from './popup.ts';

  let {
    choices,
    placeholder,
    onpick,
    oninvite,
    testid,
  }: {
    choices: UserRefJs[];
    placeholder: string;
    onpick: (user: UserRefJs) => void;
    oninvite: (address: string) => Promise<UserRefJs | null>;
    testid?: string;
  } = $props();

  const id = $props.id();
  let trigger: HTMLButtonElement | undefined = $state();
  let popup: HTMLElement | undefined = $state();
  let list: HTMLElement | undefined = $state();
  let search: HTMLInputElement | undefined = $state();
  let open = $state(false);
  /** The list is drawn while the popup is open, and while it fades away. */
  const drawn = lingering(() => open);
  let query = $state('');
  let inviting = $state(false);

  const view = $derived(playerPicker(choices, query));
  const rows = $derived(Array.from(view.rows));

  function rowButtons(): HTMLElement[] {
    return Array.from(list?.querySelectorAll<HTMLElement>('button') ?? []);
  }

  function toggled(event: ToggleEvent) {
    open = event.newState === 'open';
    if (!open) return;
    query = '';
    requestAnimationFrame(() => {
      if (popup && trigger) placePopup(trigger, popup, 6);
      if (!touchScreen()) search?.focus();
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

  function close() {
    popup?.hidePopover();
    query = '';
  }

  function pick(user: UserRefJs) {
    onpick(user);
    close();
    trigger?.focus();
  }

  async function invite(address: string) {
    if (inviting) return;
    inviting = true;
    const user = await oninvite(address);
    if (user) onpick(user);
    inviting = false;
    close();
  }

  function listKey(event: KeyboardEvent) {
    const buttons = rowButtons();
    const at = buttons.indexOf(document.activeElement as HTMLElement);
    const to =
      event.key === 'ArrowDown' ? Math.min(at + 1, buttons.length - 1)
      : event.key === 'ArrowUp' ? at - 1
      : null;
    if (to === null) return;
    event.preventDefault();
    if (to < 0) search?.focus();
    else buttons[to]?.focus();
  }

  function searchKey(event: KeyboardEvent) {
    if (event.key === 'ArrowDown') {
      event.preventDefault();
      rowButtons()[0]?.focus();
    } else if (event.key === 'Enter') {
      // The one row there is: what Enter in the search takes
      event.preventDefault();
      if (rows.length === 1) pick(rows[0]!);
      else if (rows.length === 0 && view.invite) void invite(view.invite);
    }
  }
</script>

<button
  type="button"
  class="trigger press hand fades"
  aria-haspopup="listbox"
  aria-expanded={open}
  popovertarget={id}
  data-testid={testid}
  bind:this={trigger}
>
  <span class="placeholder">{placeholder}</span>
  <Icon name="CHEVRON" size={14} color="var(--c-muted)" />
</button>
<div {id} class="popup card menu" popover="auto" bind:this={popup}>
  {#if drawn.on}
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
    <!-- svelte-ignore a11y_interactive_supports_focus -->
    <div class="list" role="listbox" aria-label={placeholder} bind:this={list} onkeydown={listKey}>
      {#each rows as user (user.id)}
        <button
          type="button"
          role="option"
          aria-selected="false"
          class="row press hand"
          class:invited={user.invited}
          onclick={() => pick(user)}
        >
          {user.label}
        </button>
      {/each}
      {#if rows.length === 0}
        {#if view.invite}
          {@const address = view.invite}
          <button type="button" class="row invite press hand" onclick={() => void invite(address)}>
            {inviting ? t().sessionAdmin.inviting : t().sessionAdmin.inviteAddress(address)}
          </button>
        {:else}
          <p class="none">{t().sessionAdmin.noAccountMatches}</p>
        {/if}
      {/if}
    </div>
  {/if}
</div>

<style>
  .trigger {
    display: inline-flex;
    align-items: center;
    gap: 4px;
    width: 190px;
    min-height: 34px;
    flex: none;
    padding: 0 8px 0 10px;
    border-radius: var(--r-10);
    background-color: var(--c-panel-alt);
    box-shadow: inset 0 0 0 1px var(--c-border);
    text-align: left;
  }

  .placeholder {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .menu {
    z-index: var(--z-popup);
    display: flex;
    flex-direction: column;
    gap: 4px;
    min-width: 240px;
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
    max-height: 260px;
    overflow-y: auto;
  }

  .row {
    flex: none;
    padding: 7px 8px;
    border-radius: var(--r-8);
    color: var(--c-text);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    overflow: hidden;
    text-align: left;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .row.invited {
    color: var(--c-muted);
  }

  .row.invite {
    color: var(--c-accent);
  }

  /* Inside: outside, the list's scrolling would cut it at its ends */
  .row:focus-visible {
    outline-offset: -2px;
  }

  .none {
    padding: 8px;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
