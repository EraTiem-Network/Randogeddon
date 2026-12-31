<!--
  A slot's map over the whole window, and in full screen: the slot's game, name and heading above it, the mismatch
  banner where its logic doesn't fit its seed, then the map at [size]; its own buttons take it back, as does Escape
  (from full screen the browser's Escape leaves full screen first). It arrives and leaves as app.css' `dialog.sheet`.
-->
<script lang="ts">
  import WarningBanner from '#lib/dashboard/WarningBanner.svelte';
  import type { PlayerDetailJs } from '#lib/shared.ts';
  import GameChip from '#lib/ui/GameChip.svelte';
  import { leaves } from '#lib/ui/motion.ts';
  import type { SlotMapState } from './maps.svelte.ts';
  import SlotMap from './SlotMap.svelte';

  let {
    detail,
    heading,
    mismatch,
    state: mapState,
    size,
    onsize,
  }: {
    detail: PlayerDetailJs;
    heading: string;
    mismatch: string | null;
    state: SlotMapState;
    size: string;
    onsize: (size: string) => void;
  } = $props();

  let dialog: HTMLDialogElement | undefined = $state();

  /** Shown (again, if its owner wants it back while it leaves). */
  function show() {
    if (dialog && !dialog.open) dialog.showModal();
  }

  $effect(show);

  function cancel(event: Event) {
    event.preventDefault();
    onsize('PANEL');
  }
</script>

<dialog
  bind:this={dialog}
  class="window sheet"
  aria-label={detail.name}
  oncancel={cancel}
  data-testid="map-window"
  in:leaves|global
  out:leaves|global
  onintrostart={show}
  onoutrostart={() => dialog?.close()}
>
  <div class="head">
    <GameChip initials={detail.initials} hue={detail.hue} size={30} game={detail.game} />
    <span class="name">{detail.name}</span>
    <span class="line">{heading}</span>
  </div>
  {#if mismatch}<WarningBanner text={mismatch} />{/if}
  <SlotMap {detail} state={mapState} {size} {onsize} />
</dialog>

<style>
  .window {
    width: 100vw;
    max-width: 100vw;
    height: 100dvh;
    max-height: 100dvh;
    margin: 0;
    padding: 12px;
    border: 0;
    background-color: var(--c-panel);
    color: var(--c-text);
  }

  .window[open] {
    display: flex;
    flex-direction: column;
    gap: 10px;
  }

  .window::backdrop {
    background-color: rgb(0 0 0 / 32%);
  }

  .head {
    display: flex;
    flex: none;
    align-items: center;
    gap: 10px;
    min-width: 0;
  }

  .name {
    flex: none;
    max-width: 50%;
    overflow: hidden;
    font-size: calc(15px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .line {
    min-width: 0;
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
</style>
