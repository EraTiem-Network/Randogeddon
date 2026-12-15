<!--
  A tip shown on what it wraps (a button, a dropdown), as the old app's Tip (ui/Tips.kt): once the pointer rests on it
  for a moment, below it; it stays while the pointer is on it or on the tip, and a moment after. A click hides it until
  the pointer comes back. On a touch screen a long press shows it; a tap anywhere closes it. The keyboard's focus on
  what it wraps (Tab) shows it at once, until the focus leaves or Enter or Space presses it. [wide]: as wide as the
  window allows (a long message).
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import { onLayoutChange, placePopup } from './popup.ts';

  let { text, wide = false, children }: { text: string; wide?: boolean; children: Snippet } = $props();

  /** How long the pointer rests on something before its tip shows. */
  const DELAY_MS = 600;
  /** How long a tip stays after the pointer left it and its anchor. */
  const GRACE_MS = 200;
  /** A press this long on a touch screen shows the tip. */
  const LONG_PRESS_MS = 500;

  const id = $props.id();
  let anchor: HTMLElement | undefined = $state();
  let tip: HTMLElement | undefined = $state();
  let hovered = $state(false);
  let clicked = $state(false);
  let held = $state(false);
  let keyFocus = $state(false);
  let shown = $state(false);

  let showTimer: ReturnType<typeof setTimeout> | undefined;
  let leaveTimer: ReturnType<typeof setTimeout> | undefined;
  let pressTimer: ReturnType<typeof setTimeout> | undefined;

  function enter() {
    clearTimeout(leaveTimer);
    hovered = true;
    if (!shown && !clicked) {
      clearTimeout(showTimer);
      showTimer = setTimeout(() => {
        if (hovered && !clicked) shown = true;
      }, DELAY_MS);
    }
  }

  function leave() {
    clearTimeout(leaveTimer);
    leaveTimer = setTimeout(() => {
      hovered = false;
      shown = false;
      clicked = false;
      clearTimeout(showTimer);
    }, GRACE_MS);
  }

  function down(event: PointerEvent) {
    clicked = true;
    shown = false;
    clearTimeout(showTimer);
    if (event.pointerType !== 'touch') return;
    clearTimeout(pressTimer);
    pressTimer = setTimeout(() => (held = true), LONG_PRESS_MS);
  }

  function up() {
    clearTimeout(pressTimer);
  }

  function focusIn(event: FocusEvent) {
    const target = event.target as HTMLElement | null;
    keyFocus = target?.matches(':focus-visible') ?? false;
  }

  function focusOut(event: FocusEvent) {
    if (!anchor?.contains(event.relatedTarget as Node | null)) keyFocus = false;
  }

  function key(event: KeyboardEvent) {
    if (event.key === 'Enter' || event.key === ' ') keyFocus = false;
    if (event.key === 'Escape') {
      keyFocus = false;
      held = false;
      shown = false;
    }
  }

  // A tap anywhere closes a tip a long press showed; the press that showed it doesn't click what it is on
  function outside(event: PointerEvent) {
    if (held && !tip?.contains(event.target as Node | null)) held = false;
  }

  function noMenu(event: Event) {
    if (held) event.preventDefault();
  }

  const open = $derived(shown || held || keyFocus);

  $effect(() => {
    if (!tip || !anchor) return;
    if (!open) {
      if (tip.matches(':popover-open')) tip.hidePopover();
      return;
    }
    if (!tip.matches(':popover-open')) tip.showPopover();
    const at = anchor;
    const popup = tip;
    placePopup(at, popup, 6);
    return onLayoutChange(() => placePopup(at, popup, 6));
  });

  $effect(() => () => {
    clearTimeout(showTimer);
    clearTimeout(leaveTimer);
    clearTimeout(pressTimer);
  });
</script>

<svelte:window onpointerdown={outside} />

<!-- Only watches what it wraps: the button or field in it is what takes the focus and the clicks -->
<!-- svelte-ignore a11y_no_static_element_interactions -->
<span
  class="anchor"
  bind:this={anchor}
  onpointerenter={enter}
  onpointerleave={leave}
  onpointerdown={down}
  onpointerup={up}
  onpointercancel={up}
  onfocusin={focusIn}
  onfocusout={focusOut}
  onkeydown={key}
  oncontextmenu={noMenu}
>
  {@render children()}
</span>
<div
  {id}
  class="popup card tip"
  class:wide
  popover="manual"
  role="tooltip"
  bind:this={tip}
  onpointerenter={enter}
  onpointerleave={leave}
>
  {text}
</div>

<style>
  .anchor {
    display: inline-flex;
    max-width: 100%;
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

  .tip.wide {
    max-width: max(340px, calc(100vw - 32px));
  }
</style>
