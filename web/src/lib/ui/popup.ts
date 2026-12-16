// Popups (a dropdown's list, a tip) live in the browser's top layer (`popover`), above dialogs and never cut by a
// card's edges; this places one at its anchor as the old app's popups sit: [gap] px below its start, moved in from the
// window's edges, above the anchor where there is no room below.

/**
 * Shows [popup] unless it is shown. The browser refuses a show while another popup is being shown (Escape closing a
 * dropdown hands the focus back to a button with a tip, whose tip then shows): the error ended the page. Then it is
 * tried again a frame later, while [wanted] still holds.
 */
export function showPopup(popup: HTMLElement, wanted: () => boolean) {
  if (popup.matches(':popover-open')) return;
  try {
    popup.showPopover();
  } catch {
    requestAnimationFrame(() => {
      if (!wanted() || !popup.isConnected || popup.matches(':popover-open')) return;
      try {
        popup.showPopover();
      } catch {
        // Shown at its next change instead
      }
    });
  }
}

/** How far a popup keeps from the window's edges. */
const EDGE = 8;

export function placePopup(anchor: Element, popup: HTMLElement, gap: number) {
  const at = anchor.getBoundingClientRect();
  const width = popup.offsetWidth;
  const height = popup.offsetHeight;
  const room = window.innerWidth;
  const left = Math.max(EDGE, Math.min(at.left, room - width - EDGE));
  const below = at.bottom + gap;
  const above = at.top - gap - height;
  const top = below + height <= window.innerHeight - EDGE || above < EDGE ? below : above;
  popup.style.left = `${Math.round(left)}px`;
  popup.style.top = `${Math.round(top)}px`;
}

/** Calls [onMove] while the page or anything in it scrolls, or the window changes size; answers how to stop it. */
export function onLayoutChange(onMove: () => void): () => void {
  window.addEventListener('scroll', onMove, true);
  window.addEventListener('resize', onMove);
  return () => {
    window.removeEventListener('scroll', onMove, true);
    window.removeEventListener('resize', onMove);
  };
}

/** Whether this is a touch screen without a mouse (no keyboard popping up over a list for it). */
export function touchScreen(): boolean {
  return window.matchMedia?.('(pointer: coarse)').matches ?? false;
}
