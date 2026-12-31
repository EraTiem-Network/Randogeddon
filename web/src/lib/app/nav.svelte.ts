// Where the page is: the URL's hash (`#/settings`; back, forward and links move it too), and a way to go elsewhere, as
// a new entry of the history or in place of the one there. SvelteKit's hash router follows the same changes to draw the
// page; the hash read here is what lib/shared's Route makes the route of.
import { goto } from '$app/navigation';
import { parseRoute, type RouteJs } from '#lib/shared.ts';

export const nav = $state({ hash: '' });

/** The route of the hash last followed. */
export function route(): RouteJs {
  return parseRoute(nav.hash);
}

/** Takes the hash in the address bar as where the page is. */
export function readHash() {
  nav.hash = location.hash;
}

/** Follows the hash from now on; the answer stops it. */
export function followHash(): () => void {
  readHash();
  window.addEventListener('hashchange', readHash);
  window.addEventListener('popstate', readHash);
  return () => {
    window.removeEventListener('hashchange', readHash);
    window.removeEventListener('popstate', readHash);
  };
}

/**
 * Goes to [hash]; [replace]: in place of the page in the history (no way back to it); [stay]: the focus and the
 * scrolling stay where they are (another tab of the same page).
 */
export function go(hash: string, { replace = false, stay = false } = {}) {
  if (location.hash !== hash && !(hash === '#/' && location.hash === '')) {
    // Through SvelteKit's router, which writes the history's entry itself: a hash set by hand is to its hash router
    // one typed into the address bar, and it loads the whole page again (its popstate handler)
    void goto(hash, { replace, reset: !stay });
  }
  nav.hash = hash;
}

/**
 * Puts [hash] into the address bar in place of the one there, telling nobody: the page shows what it showed (a link
 * that shouldn't stay in the history, while its note stays).
 */
export function quietHash(hash: string) {
  history.replaceState(history.state, '', `${location.pathname}${location.search}${hash}`);
}
