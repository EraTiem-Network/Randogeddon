<!--
  A small "i" next to an option or a button (ui/Tips.kt's InfoTip): what it does, on hover, on a tap (tap again or
  anywhere else to close), or while the keyboard has put the focus on it (Tab; Enter or Space closes it).
-->
<script lang="ts">
  import { onLayoutChange, placePopup } from './popup.ts';

  let { text }: { text: string } = $props();

  /** How long a tip stays after the pointer left it and its anchor. */
  const GRACE_MS = 200;

  const id = $props.id();
  let anchor: HTMLButtonElement | undefined = $state();
  let tip: HTMLElement | undefined = $state();
  let hovered = $state(false);
  let tapped = $state(false);
  let keyFocus = $state(false);
  let leaveTimer: ReturnType<typeof setTimeout> | undefined;

  function enter() {
    clearTimeout(leaveTimer);
    hovered = true;
  }

  function leave() {
    clearTimeout(leaveTimer);
    leaveTimer = setTimeout(() => (hovered = false), GRACE_MS);
  }

  function press() {
    tapped = !(tapped || keyFocus);
    keyFocus = false;
  }

  function outside(event: PointerEvent) {
    const target = event.target as Node | null;
    if (tapped && !anchor?.contains(target) && !tip?.contains(target)) tapped = false;
  }

  const open = $derived(hovered || tapped || keyFocus);

  $effect(() => {
    if (!tip || !anchor) return;
    if (!open) {
      if (tip.matches(':popover-open')) tip.hidePopover();
      return;
    }
    if (!tip.matches(':popover-open')) tip.showPopover();
    const at = anchor;
    const popup = tip;
    // 20 px below its top: 4 px below the 16 px "i"
    placePopup(at, popup, 4);
    return onLayoutChange(() => placePopup(at, popup, 4));
  });

  $effect(() => () => clearTimeout(leaveTimer));
</script>

<svelte:window onpointerdown={outside} />

<button
  type="button"
  class="info hand"
  class:open
  aria-describedby={id}
  aria-expanded={open}
  bind:this={anchor}
  onpointerenter={enter}
  onpointerleave={leave}
  onfocus={(event) => (keyFocus = event.currentTarget.matches(':focus-visible'))}
  onblur={() => {
    keyFocus = false;
    tapped = false;
  }}
  onclick={press}
>
  i
</button>
<div
  {id}
  class="popup card tip"
  popover="manual"
  role="tooltip"
  bind:this={tip}
  onpointerenter={enter}
  onpointerleave={leave}
>
  {text}
</div>

<style>
  .info {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 16px;
    height: 16px;
    flex: none;
    border-radius: 50%;
    box-shadow: inset 0 0 0 1.2px var(--c-muted);
    color: var(--c-muted);
    font-size: 10px;
    font-weight: 700;
    line-height: 1;
  }

  .info:focus-visible {
    outline-offset: 2px;
  }

  .info.open {
    box-shadow: inset 0 0 0 1.2px var(--c-accent);
    color: var(--c-accent);
  }

  .tip {
    z-index: var(--z-popup);
    max-width: 340px;
    padding: 8px 12px;
    border-radius: var(--r-10);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    white-space: pre-line;
    user-select: text;
  }
</style>
