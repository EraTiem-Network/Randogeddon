// The service worker (static/sw.js) registered as the old app's page.js did: `sw.js` next to the page (so /sw.js,
// scope /), once the page has loaded, only where the browser has service workers, any error ignored. A browser that
// had the old app's worker at that address takes this one in its place. Not in `vite dev` (its files change under
// it); the Playwright tests block service workers (playwright.config.ts) but where one is the test.

/** What registering needs of the window: the tests give their own. */
export interface WorkerHost {
  navigator: { serviceWorker?: { register(url: string): Promise<unknown> } };
  document: { readyState: string };
  addEventListener(type: 'load', listener: () => void, options: { once: boolean }): void;
}

/** Registers `sw.js` once [host] has loaded (at once if it has); nothing where [enabled] is false. */
export function registerWorker(host: WorkerHost, enabled: boolean): void {
  if (!enabled) return;
  const workers = host.navigator.serviceWorker;
  if (!workers) return;
  const register = () => {
    try {
      workers.register('sw.js').catch(() => {});
    } catch {
      // A browser that refuses it here (a private window's limits): the app works without it
    }
  };
  if (host.document.readyState === 'complete') register();
  else host.addEventListener('load', register, { once: true });
}
