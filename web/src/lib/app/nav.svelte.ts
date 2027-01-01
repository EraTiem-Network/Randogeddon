// Where the page is: the URL's hash (`#/settings`; back, forward and links move it too), and a way to go elsewhere, as
// a new entry of the history or in place of the one there. SvelteKit's hash router follows the same changes to draw the
// page; the hash read here is what lib/shared's Route makes the route of. A change of the view tells the motion where
// it heads (deeper, back): the new view comes from there.
import { goto } from '$app/navigation';
import { parseRoute, type RouteJs } from '#lib/shared.ts';
import { heads } from '#lib/ui/motion.ts';

export const nav = $state({ hash: '' });
/** The hash has been read once: from then on a change of it is a change of the view. */
let read = false;

/**
 * How deep a view is: the sessions 0, a session's dashboard, one being put together and the games 1, a game 2, what is
 * opened from one 2, from the panel 3.
 */
function depth(route: RouteJs): number {
  if (route.kind === 'home') return 0;
  if (route.kind === 'spoiler') return route.fromAdmin ? 3 : 2;
  if (route.kind === 'games') return route.game === null ? 1 : 2;
  return route.kind === 'manage' || route.kind === 'settings' ? 2 : 1;
}

/** The view shown changes from the one at the hash followed to [hash]'s (not: another tab of the same view). */
function turn(hash: string) {
  const from = route();
  const to = parseRoute(hash);
  if (from.kind !== to.kind || from.id !== to.id || from.game !== to.game) heads(depth(from), depth(to));
}

/** The route of the hash last followed. */
export function route(): RouteJs {
  return parseRoute(nav.hash);
}

/** Takes the hash in the address bar as where the page is. */
export function readHash() {
  if (read && nav.hash !== location.hash) turn(location.hash);
  read = true;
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
  if (nav.hash !== hash) turn(hash);
  nav.hash = hash;
}

/**
 * Puts [hash] into the address bar in place of the one there, telling nobody: the page shows what it showed (a link
 * that shouldn't stay in the history, while its note stays).
 */
export function quietHash(hash: string) {
  history.replaceState(history.state, '', `${location.pathname}${location.search}${hash}`);
}
