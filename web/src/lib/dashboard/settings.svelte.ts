// What the dashboard keeps in this browser, under the old app's keys (dashboard/Feed.kt's FeedSettings,
// Connection.kt's BridgeFold), so both apps read the same: whether the live feed shows and where (right, left or below
// the players), whether it is pinned (a window floating over the pages instead) and folded there and where it was
// moved to, and whether the bridge is open in *Your connection*. A logout forgets them (look.ts).
import { feedPosition } from '#lib/shared.ts';

const FEED_VISIBLE = 'ap-feed-visible';
const FEED_POSITION = 'ap-feed-position';
const FEED_PINNED = 'ap-feed-pinned';
const FEED_FOLDED = 'ap-feed-folded';
const FEED_AT = 'ap-feed-at';
const BRIDGE = 'ap-bridge';

function load(key: string): string | null {
  try {
    return globalThis.localStorage?.getItem(key) ?? null;
  } catch {
    return null;
  }
}

function save(key: string, value: string | null) {
  try {
    if (value === null) globalThis.localStorage?.removeItem(key);
    else globalThis.localStorage?.setItem(key, value);
  } catch {
    // Storage refused: kept for this page only
  }
}

/**
 * The feed shows (unless hidden), on the right (unless placed elsewhere), not pinned and not folded (unless so set), at
 * the window's bottom right while pinned (`feedAt`: `x,y` once moved); the bridge is open (unless folded).
 */
export const dashboardSettings = $state({
  feedVisible: load(FEED_VISIBLE) !== 'false',
  feedPosition: feedPosition(load(FEED_POSITION)),
  feedPinned: load(FEED_PINNED) === 'true',
  feedFolded: load(FEED_FOLDED) === 'true',
  feedAt: load(FEED_AT),
  bridgeOpen: load(BRIDGE) !== 'folded',
});

export function showFeed(visible: boolean) {
  dashboardSettings.feedVisible = visible;
  save(FEED_VISIBLE, String(visible));
}

/** [position]: `RIGHT`, `LEFT`, `BELOW`. */
export function placeFeed(position: string) {
  dashboardSettings.feedPosition = feedPosition(position);
  save(FEED_POSITION, dashboardSettings.feedPosition);
}

export function pinFeed(pinned: boolean) {
  dashboardSettings.feedPinned = pinned;
  save(FEED_PINNED, String(pinned));
}

export function foldFeed(folded: boolean) {
  dashboardSettings.feedFolded = folded;
  save(FEED_FOLDED, String(folded));
}

/** The floating feed moved to [at] (`x,y`): kept for this page while it is dragged, in this browser once [keep]. */
export function moveFeed(at: string, keep: boolean) {
  dashboardSettings.feedAt = at;
  if (keep) save(FEED_AT, at);
}

export function toggleBridge() {
  dashboardSettings.bridgeOpen = !dashboardSettings.bridgeOpen;
  save(BRIDGE, dashboardSettings.bridgeOpen ? null : 'folded');
}

/** Back to the defaults (without a login; the keys themselves are removed with the others). */
export function resetDashboardSettings() {
  dashboardSettings.feedVisible = true;
  dashboardSettings.feedPosition = feedPosition(null);
  dashboardSettings.feedPinned = false;
  dashboardSettings.feedFolded = false;
  dashboardSettings.feedAt = null;
  dashboardSettings.bridgeOpen = true;
}
