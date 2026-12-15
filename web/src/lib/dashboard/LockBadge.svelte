<!--
  A locked slot's badge under its game's chip (dashboard/Players.kt's LockBadge): a key once its key was found, a lock
  until then, on that colour's tint. What it means (who found the key, where it was hinted, which key it waits for)
  shows on hover, or on a tap (its own: the tap doesn't open the slot); again or anywhere else closes it.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import type { LockJs } from '#lib/shared.ts';
  import { onLayoutChange, placePopup } from '#lib/ui/popup.ts';

  let { lock }: { lock: LockJs } = $props();

  const id = $props.id();
  let anchor: HTMLButtonElement | undefined = $state();
  let tip: HTMLElement | undefined = $state();
  let hovered = $state(false);
  let tapped = $state(false);

  const color = $derived(lock.unlocked ? 'var(--c-key)' : 'var(--c-locked)');
  const open = $derived(hovered || tapped);

  function press(event: MouseEvent) {
    event.stopPropagation();
    tapped = !tapped;
  }

  function outside(event: PointerEvent) {
    const target = event.target as Node | null;
    if (tapped && !anchor?.contains(target) && !tip?.contains(target)) tapped = false;
  }

  $effect(() => {
    if (!tip || !anchor) return;
    if (!open) {
      if (tip.matches(':popover-open')) tip.hidePopover();
      return;
    }
    if (!tip.matches(':popover-open')) tip.showPopover();
    const at = anchor;
    const popup = tip;
    // 22 px below its top, as the old badge's popup
    const place = () => placePopup(at, popup, 22 - at.offsetHeight);
    place();
    return onLayoutChange(place);
  });
</script>

<svelte:window onpointerdown={outside} />

<button
  type="button"
  class="badge hand"
  style:--lock={color}
  aria-describedby={id}
  aria-expanded={open}
  aria-label={lock.text}
  bind:this={anchor}
  onpointerenter={() => (hovered = true)}
  onpointerleave={() => (hovered = false)}
  onclick={press}
  onkeydown={(event) => event.stopPropagation()}
>
  <Icon name={lock.unlocked ? 'KEY' : 'LOCK'} size={11} {color} />
</button>
<div {id} class="popup card text" popover="manual" role="tooltip" bind:this={tip}>{lock.text}</div>

<style>
  .badge {
    display: flex;
    flex: none;
    align-items: center;
    justify-content: center;
    width: 34px;
    height: 36px;
    min-height: 18px;
    padding: 0;
    border: 0;
    border-radius: var(--r-8);
    background-color: color-mix(in srgb, var(--lock) 18%, transparent);
  }

  .badge:focus-visible {
    outline-offset: 1px;
  }

  .text {
    z-index: var(--z-popup);
    display: -webkit-box;
    max-width: 260px;
    overflow: hidden;
    padding: 6px 10px;
    border-radius: var(--r-10);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 3;
    line-clamp: 3;
  }
</style>
