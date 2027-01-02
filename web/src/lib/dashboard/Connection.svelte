<!--
  *Your connection*: how the logged-in user joins the game. The server
  (copied as shown, its host, its port or as a `wss://` address from its copy button's menu) and, for one of their
  slots, its name and its password (hidden until shown; copying works either way). With several slots a searchable
  dropdown picks the slot (by its short name, its game below); it starts on the one online now, else the one played
  last. For a player then the slot's files from the seed, to download, and Randogeddon Bridge (BridgePart.svelte):
  beside the rest where the card is wide enough ([twoColumns]) and the bridge is open, else below it. Someone who
  doesn't play gets a note instead (a Session-Manager still gets the hosted slots). [fillHeight]: the card fills the
  height it is given (beside the Overview's tiles). Everything shown is worked out in shared (`connectionCard`).
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import type { AppState } from '#lib/app/app.svelte.ts';
  import { connectionCard, type SessionConnectionJs, type SlotFilesJs, type SummaryJs } from '#lib/shared.ts';
  import CopyIconButton from '#lib/ui/CopyIconButton.svelte';
  import { Copying } from '#lib/ui/copying.svelte.ts';
  import GameChip from '#lib/ui/GameChip.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import MonoLine from '#lib/ui/MonoLine.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import SearchableSelect from '#lib/ui/SearchableSelect.svelte';
  import Section from '#lib/ui/Section.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import { builds } from '#lib/ui/motion.ts';
  import { onLayoutChange, placePopup } from '#lib/ui/popup.ts';
  import BridgePart from './BridgePart.svelte';
  import { dashboardSettings } from './settings.svelte.ts';

  let {
    app,
    name,
    id,
    connection,
    files,
    summary,
    mine,
    role,
    fillHeight = false,
    twoColumns = false,
  }: {
    app: AppState;
    /** Who is logged in. */
    name: string;
    /** The session. */
    id: string;
    connection: SessionConnectionJs | null;
    files: SlotFilesJs | null;
    summary: SummaryJs;
    /** [name] plays in this session (an Administrator, support or a watcher doesn't). */
    mine: boolean;
    /** What [name] is in it (`player`, `manager`, `support`, `watcher`); `null`: an Administrator without a part. */
    role: string | null;
    fillHeight?: boolean;
    twoColumns?: boolean;
  } = $props();

  /** The slot picked in the dropdown; `null`: the one played last. */
  let picked = $state<string | null>(null);
  /** The password is shown (for this slot only). */
  let passwordShown = $state(false);
  let menuOpen = $state(false);
  let menuAnchor: HTMLElement | undefined = $state();
  let menu: HTMLElement | undefined = $state();
  const serverCopying = new Copying();

  const c = $derived(t().connection);
  const card = $derived(connectionCard(t(), name, id, connection, files, summary, mine, role, picked));
  const choices = $derived(
    card.choices ? Array.from(card.choices, (o) => ({
          value: o.value,
          label: o.label,
          detail: o.detail,
          chip: { initials: o.initials, hue: o.hue, game: o.detail },
        })) : null,
  );
  const besides = $derived(mine && twoColumns && dashboardSettings.bridgeOpen);

  // Another slot: its password hidden again (not with every new answer for the same one)
  const slotName = $derived(card.slot?.name ?? null);
  $effect(() => {
    void slotName;
    passwordShown = false;
  });

  // The copy menu: in the top layer, 26 px below the button's top
  $effect(() => {
    if (!menu || !menuAnchor) return;
    if (!menuOpen) {
      if (menu.matches(':popover-open')) menu.hidePopover();
      return;
    }
    if (!menu.matches(':popover-open')) menu.showPopover();
    const at = menuAnchor;
    const popup = menu;
    placePopup(at, popup, -2);
    return onLayoutChange(() => placePopup(at, popup, -2));
  });

  $effect(() => () => serverCopying.dispose());

  function outside(event: PointerEvent) {
    const target = event.target as Node | null;
    if (menuOpen && !menuAnchor?.contains(target) && !menu?.contains(target)) menuOpen = false;
  }

  function copyPart(text: string) {
    void serverCopying.copy(text);
    menuOpen = false;
  }
</script>

<svelte:window
  onpointerdown={outside}
  onkeydown={(event) => {
    if (event.key === 'Escape') menuOpen = false;
  }}
/>

{#snippet label(text: string)}
  <span class="label">{text}</span>
{/snippet}

{#snippet field(value: string, tip: string | null, buttons: Snippet)}
  <div class="field">
    <div class="value">
      {#if tip !== null}
        <Tip text={tip}><MonoLine text={value} /></Tip>
      {:else}
        <MonoLine text={value} />
      {/if}
    </div>
    {@render buttons()}
  </div>
{/snippet}

{#snippet connect()}
  <div class="row">
    {@render label(c.server)}
    {#snippet serverButtons()}
      <span class="menu-anchor" bind:this={menuAnchor}>
        <CopyIconButton copying={serverCopying} onclick={() => (menuOpen = !menuOpen)} testid="copy-server" />
      </span>
      <div class="menu card popup" popover="manual" bind:this={menu} data-testid="copy-menu">
        {#each card.copies as copy (copy.label)}
          <button type="button" class="menu-row hand press" onclick={() => copyPart(copy.target)}>
            <span class="menu-label">{copy.label}</span>
            <span class="menu-text">{copy.target}</span>
          </button>
        {/each}
      </div>
    {/snippet}
    {@render field(card.server, card.server, serverButtons)}
  </div>
  {#if card.note}
    <p class="note">{card.note}</p>
  {:else if card.slot}
    {@const slot = card.slot}
    {#if choices}
      <SearchableSelect
        options={choices}
        selected={slot.name}
        onselect={(value) => (picked = value)}
        label={c.slot}
        testid="connection-slot"
      />
    {:else}
      <div class="game">
        <GameChip initials={slot.initials} hue={slot.hue} size={24} game={slot.game} />
        <span class="game-name">{slot.game}</span>
      </div>
    {/if}
    {#if slot.note}<p class="slot-note" class:warn={slot.warn}>{slot.note}</p>{/if}
    {#if slot.fields}
      <div class="row">
        {@render label(c.slot)}
        {#snippet slotButtons()}<CopyIconButton text={() => slot.name} />{/snippet}
        {@render field(slot.name, slot.name, slotButtons)}
      </div>
      <div class="row" data-testid="password">
        {@render label(c.password)}
        {#snippet passwordButtons()}
          <IconButton
            icon={passwordShown ? 'EYE_OFF' : 'EYE'}
            label={passwordShown ? c.hide : c.show}
            onclick={() => (passwordShown = !passwordShown)}
            size={28}
            testid="show-password"
          />
          <CopyIconButton text={() => slot.password} />
        {/snippet}
        {@render field(
          passwordShown ? slot.password : '•'.repeat(12),
          passwordShown ? slot.password : null,
          passwordButtons,
        )}
      </div>
    {/if}
    {#if slot.files}
      <h3 class="small-heading">{c.patchFiles}</h3>
      {#if slot.files.length === 0}<p class="small-note">{c.noPatchFiles}</p>{/if}
      {#each slot.files as file (file.name)}
        <div class="row file" data-testid="slot-file">
          <div class="value"><Tip text={file.name}><MonoLine text={file.name} /></Tip></div>
          <span class="size">{file.size}</span>
          <InfoTip text={c.patchHowTo} />
          <!-- A name the browser would resolve as a path (`..`) can't be asked for: no button -->
          {#if file.path}
            <a class="small-button press hand" href={file.path} download={file.name}>{c.download}</a>
          {/if}
        </div>
      {/each}
    {/if}
  {/if}
{/snippet}

<Section title={c.title} subtitle={card.subtitle} fill={fillHeight}>
  {#snippet actions()}
    {#if card.role}<Pill text={card.role.text} color={card.role.color} />{/if}
  {/snippet}
  <div class="card body" class:fill={fillHeight} data-testid="connection">
    {#if besides}
      <div class="columns">
        <div class="column" {@attach builds(() => true, { late: true })}>{@render connect()}</div>
        <div class="column" {@attach builds(() => true, { late: true })}><BridgePart {app} /></div>
      </div>
    {:else}
      <div class="column" {@attach builds(() => true, { late: true })}>
        {@render connect()}
        {#if mine}<BridgePart {app} />{/if}
      </div>
    {/if}
  </div>
</Section>

<style>
  .body {
    padding: 16px;
  }

  .body.fill {
    flex: 1;
  }

  .columns {
    display: flex;
    gap: 24px;
  }

  .column {
    display: flex;
    flex: 1;
    flex-direction: column;
    gap: 10px;
    min-width: 0;
  }

  .row {
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
  }

  /* Same width for every label, so the values line up */
  .label {
    flex: none;
    width: 62px;
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  /* A value shown like a text field that can't be changed, its buttons inside it at the right */
  .field {
    display: flex;
    flex: 1;
    align-items: center;
    gap: 6px;
    min-width: 0;
    min-height: 34px;
    padding: 3px 4px 3px 10px;
    border-radius: var(--r-10);
    background-color: var(--c-panel-alt);
    box-shadow: inset 0 0 0 1px var(--c-border);
  }

  .value {
    display: flex;
    flex: 1;
    min-width: 0;
  }

  .value :global(> *) {
    min-width: 0;
    max-width: 100%;
  }

  .note {
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .game {
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
  }

  .game-name {
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .slot-note,
  .small-note {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .slot-note.warn {
    color: var(--c-warn-text);
  }

  .small-heading {
    padding-top: 2px;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .file .value {
    padding-right: 2px;
  }

  .size {
    flex: none;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  /* A download as a small button that is a link */
  .small-button {
    display: inline-flex;
    flex: none;
    align-items: center;
    padding: 5px 10px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
    color: var(--c-accent);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-decoration: none;
    white-space: nowrap;
  }

  .menu-anchor {
    display: inline-flex;
  }

  .menu {
    padding: 4px;
  }

  .menu-row {
    display: flex;
    align-items: center;
    gap: 10px;
    width: 100%;
    padding: 6px 10px;
    border-radius: var(--r-6);
    text-align: left;
  }

  .menu-label {
    flex: none;
    width: 110px;
    overflow: hidden;
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .menu-text {
    color: var(--c-text);
    font-family: var(--font-mono);
    font-size: 12px;
    line-height: 1.4;
  }
</style>
