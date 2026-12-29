// The app installable, at the addresses earlier versions had (a phone or desktop that installed one of them opens
// this one): the manifest with its fields and icons, the page's head (the manifest, the bar's colour by the
// device's mode and then the theme's, the home-screen tags, the touch icon), /sw.js served, registered by the page
// with the scope / and keeping the app's own files (not the API), and the page opening offline from them. The other
// tests block service workers (playwright.config.ts); these allow them where the worker is the test.
import { expect, test } from '@playwright/test';
import { problems, serve, unexpected } from './server.ts';

const ICONS = ['icons/icon-192.png', 'icons/icon-512.png', 'icons/icon-maskable-512.png'];

test('serves the manifest with its fields and its icons', async ({ request }) => {
  const response = await request.get('manifest.webmanifest');
  expect(response.status()).toBe(200);
  const manifest = await response.json();
  expect(manifest).toMatchObject({
    name: 'Randogeddon',
    short_name: 'Randogeddon',
    start_url: './',
    scope: './',
    display: 'standalone',
    background_color: '#07070c',
    theme_color: '#7c5cff',
  });
  // No `id`: the app's identity is its start_url, as for the ones installed from earlier versions
  expect(manifest.id).toBeUndefined();
  expect(manifest.icons.map((icon: { src: string }) => icon.src)).toEqual(ICONS);
  expect(manifest.icons[2].purpose).toBe('maskable');
  for (const icon of [...ICONS, 'icons/apple-touch-icon.png']) {
    const image = await request.get(icon);
    expect(image.status(), icon).toBe(200);
    expect(image.headers()['content-type'], icon).toBe('image/png');
    // A PNG's signature
    expect([...(await image.body()).subarray(0, 4)], icon).toEqual([0x89, 0x50, 0x4e, 0x47]);
  }
  for (const icon of ['icons/icon.svg', 'favicon.svg']) {
    expect((await request.get(icon)).status(), icon).toBe(200);
  }
});

test('has the head tags of an installable app', async ({ page }) => {
  const errors = problems(page);
  await serve(page, (s) => (s.loggedIn = false));
  await page.goto('./');
  await expect(page.getByTestId('login-form')).toBeVisible();
  const head = page.locator('head');
  const absolute = (selector: string, attribute: string) =>
    head
      .locator(selector)
      .evaluate((element, name) => new URL(element.getAttribute(name)!, document.baseURI).href, attribute);
  const origin = new URL(page.url()).origin;
  expect(await absolute('link[rel="manifest"]', 'href')).toBe(`${origin}/manifest.webmanifest`);
  expect(await absolute('link[rel="apple-touch-icon"]', 'href')).toBe(`${origin}/icons/apple-touch-icon.png`);
  expect(await absolute('link[rel="icon"]', 'href')).toBe(`${origin}/favicon.svg`);
  await expect(head.locator('meta[name="apple-mobile-web-app-capable"]')).toHaveAttribute('content', 'yes');
  await expect(head.locator('meta[name="mobile-web-app-capable"]')).toHaveAttribute('content', 'yes');
  const statusBar = head.locator('meta[name="apple-mobile-web-app-status-bar-style"]');
  await expect(statusBar).toHaveAttribute('content', 'default');
  await expect(head.locator('meta[name="apple-mobile-web-app-title"]')).toHaveAttribute('content', 'Randogeddon');
  // The bar's colour: one for each mode of the device, both set to the shown theme's background by theme-head.js
  const colours = head.locator('meta[name="theme-color"]');
  await expect(colours).toHaveCount(2);
  await expect(colours.nth(0)).toHaveAttribute('media', '(prefers-color-scheme: light)');
  await expect(colours.nth(1)).toHaveAttribute('media', '(prefers-color-scheme: dark)');
  const background = await page.evaluate(() =>
    getComputedStyle(document.documentElement).getPropertyValue('--c-background').trim(),
  );
  expect(background).not.toBe('');
  await expect(colours.nth(0)).toHaveAttribute('content', background);
  await expect(colours.nth(1)).toHaveAttribute('content', background);
  expect(unexpected(errors)).toEqual([]);
});

test('serves its service worker at /sw.js', async ({ request }) => {
  const response = await request.get('sw.js');
  expect(response.status()).toBe(200);
  expect(response.headers()['content-type']).toMatch(/javascript/);
  expect(await response.text()).toContain("'randogeddon-v3'");
});

test.describe('with its service worker', () => {
  test.use({ serviceWorkers: 'allow' });

  test('registers it for the whole site, keeps the app’s files and opens offline', async ({ page, context }) => {
    await serve(page, (s) => (s.loggedIn = false));
    await page.goto('./');
    await expect(page.getByTestId('login-form')).toBeVisible();
    const origin = new URL(page.url()).origin;
    const registration = await page.evaluate(async () => {
      const ready = await navigator.serviceWorker.ready;
      return { scope: ready.scope, script: ready.active?.scriptURL };
    });
    expect(registration).toEqual({ scope: `${origin}/`, script: `${origin}/sw.js` });

    // Loaded again under the worker: the page and its files are kept, the API isn't (the worker leaves its requests
    // to the browser, which may pass them by page.route: then the app says the server is away)
    const running = page.getByTestId('login-form').or(page.getByTestId('unreachable'));
    await page.reload();
    await expect(running).toBeVisible();
    const kept = () =>
      page.evaluate(async () => {
        const cache = await caches.open('randogeddon-v3');
        return (await cache.keys()).map((request) => new URL(request.url).pathname);
      });
    await page.waitForLoadState('networkidle');
    // Every file of its own the page loaded (no API, no query) is kept, once the worker has put it
    const loaded = () =>
      page.evaluate(() =>
        performance
          .getEntriesByType('resource')
          .map((entry) => new URL(entry.name))
          .filter((url) => url.origin === location.origin && !url.search && !url.pathname.startsWith('/api/'))
          .map((url) => url.pathname),
      );
    await expect
      .poll(async () => {
        const paths = await kept();
        return (await loaded()).filter((path) => !paths.includes(path));
      })
      .toEqual([]);
    const paths = await kept();
    expect(paths).toEqual(
      expect.arrayContaining([
        '/',
        '/app.css',
        '/theme-head.js',
        '/shared/themes.css',
        expect.stringMatching(/^\/_app\/immutable\/entry\//),
      ]),
    );
    expect(paths.filter((path) => path.startsWith('/api/'))).toEqual([]);
    expect(await page.evaluate(() => caches.keys())).toEqual(['randogeddon-v3']);

    // Offline: the page and its own files from the cache
    const failed: string[] = [];
    page.on('requestfailed', (request) => {
      const url = new URL(request.url());
      if (url.origin === origin && !url.pathname.startsWith('/api/')) failed.push(url.pathname);
    });
    await context.setOffline(true);
    await page.reload();
    await expect(page).toHaveTitle('Randogeddon');
    // The app runs: its login, or its line that the server is away
    await expect(running).toBeVisible();
    expect(failed).toEqual([]);
    await context.setOffline(false);
  });
});
