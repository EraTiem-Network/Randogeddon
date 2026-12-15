// The share link's page (#/watch/<token>) in a real browser against a made-up server (page.route): it shows the
// session, its numbers, people, hints and feed; a pushed state changes it; a person's and a slot's panel open and
// close; a link the server doesn't know says so; the theme and the mode hold after a reload; no errors.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { expect, test, type Page, type Route } from '@playwright/test';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`./fixtures/${name}`, import.meta.url)), 'utf8');

const SUMMARY = fixture('summary.json');
const UPDATED = fixture('summary-updated.json');
const PLAYER = JSON.parse(fixture('player-1.json')) as Record<string, unknown>;
const SLOTS = (JSON.parse(SUMMARY) as { players: { slot: number; name: string; game: string }[] }).players;

const TOKEN = 'Testtoken-0123456789';
const GONE = 'Gonetoken-0123456789';

/** Every console error and uncaught error of [page] from now on. */
function problems(page: Page): string[] {
  const seen: string[] = [];
  page.on('console', (message) => {
    if (message.type() === 'error') seen.push(message.text());
  });
  page.on('pageerror', (error) => seen.push(error.message));
  return seen;
}

const json = (route: Route, body: string, status = 200) =>
  route.fulfill({ status, contentType: 'application/json', body });

/** A stream that sends [summary] as its `state` and ends (the page follows it again a little later). */
const stream = (route: Route, summary: string) =>
  route.fulfill({
    status: 200,
    headers: { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store' },
    body: `event: state\ndata: ${JSON.stringify(JSON.parse(summary))}\n\n`,
  });

/**
 * The share link's routes under /api/watch/: [streamed] is what the stream sends, once [release] (if given) let it.
 * Every slot has the fixture's detail under its own number and name.
 */
async function serve(page: Page, options: { streamed?: string; release?: Promise<void> } = {}) {
  await page.route('**/api/watch/**', async (route) => {
    const url = new URL(route.request().url());
    const path = url.pathname;
    if (path === `/api/watch/${GONE}/state`) return json(route, '{"error":"not found"}', 404);
    const base = `/api/watch/${TOKEN}`;
    if (!path.startsWith(`${base}/`)) return json(route, '{}', 404);
    const rest = path.slice(base.length);
    const list = url.searchParams.get('list');
    if (rest === '/state') return json(route, SUMMARY);
    if (rest === '/stream') {
      await options.release;
      return stream(route, options.streamed ?? SUMMARY);
    }
    if (rest === '/events') return json(route, fixture('events.json'));
    const slot = /^\/player\/(\d+)(\/.*)?$/.exec(rest);
    if (slot) {
      const n = Number(slot[1]);
      if (slot[2] === '/checks') {
        return json(route, fixture(`checks-${list === 'missing' ? 'missing' : 'available'}.json`));
      }
      if (slot[2] === '/items') return json(route, fixture(`items-${list === 'received' ? 'received' : 'sent'}.json`));
      const own = SLOTS.find((s) => s.slot === n);
      return json(route, JSON.stringify({ ...PLAYER, slot: n, name: own?.name, game: own?.game }));
    }
    return json(route, '{}', 404);
  });
}

test('the share link shows the session, its numbers, people, hints and feed', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto(`./#/watch/${TOKEN}`);
  const session = page.getByTestId('session');
  await expect(session).toContainText('Testrun');
  await expect(session).toContainText('30.0 % of 200 checks done');
  await expect(page.getByRole('heading', { name: 'Overview' })).toBeVisible();
  for (const name of ['Alice', 'Bob', 'Testplayer']) await expect(page.getByTestId(`person-${name}`)).toBeVisible();
  await expect(page.getByTestId('world-1')).toContainText('Hollow Knight');
  await expect(page.getByTestId('world-4')).toContainText('Ocarina of Time');
  const hints = page.getByTestId('hints');
  await expect(hints).toContainText('Crystal Heart');
  await expect(hints).toContainText('Morph Ball Room');
  const feed = page.getByTestId('feed');
  await expect(feed).toContainText('Mothwing Cloak');
  await expect(feed).toContainText('Testing the share link');
  expect(errors).toEqual([]);
});

test('a state pushed by the stream changes the page', async ({ page }) => {
  const errors = problems(page);
  let release = () => {};
  const released = new Promise<void>((done) => (release = done));
  await serve(page, { streamed: UPDATED, release: released });
  await page.goto(`./#/watch/${TOKEN}`);
  const session = page.getByTestId('session');
  await expect(session).toContainText('30.0 %');
  release();
  await expect(session).toContainText('30.5 %');
  await expect(page.getByTestId('world-3')).toContainText('25 / 40');
  expect(errors).toEqual([]);
});

test('a person\'s panel and a slot\'s panel open and close', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto(`./#/watch/${TOKEN}`);

  // A person, then one of their slots inside their panel, and back
  await page.getByTestId('person-Alice').getByText('Alice', { exact: true }).click();
  const person = page.getByTestId('person-detail');
  await expect(person).toBeVisible();
  await expect(person).toContainText('A Link to the Past');
  await person.getByText('Hollow Knight', { exact: true }).click();
  const slot = page.getByTestId('player-detail');
  await expect(slot).toBeVisible();
  await expect(slot).toContainText('Greenpath Stag');
  await expect(slot).toContainText('Crystal Peak Chest');
  await page.getByRole('tab', { name: 'Transported items' }).click();
  await expect(slot).toContainText('Mothwing Cloak');
  await expect(slot).toContainText('Mantis Claw');
  await page.getByRole('tab', { name: 'Connections' }).click();
  await expect(slot.locator('.connection')).toHaveCount(1);
  await page.getByRole('button', { name: 'Back' }).click();
  await expect(person).toBeVisible();
  await page.getByRole('button', { name: 'Close' }).click();
  await expect(person).toBeHidden();

  // A slot from its row, closed by Escape
  await page.getByTestId('world-3').getByText('Super Metroid', { exact: true }).click();
  await expect(slot).toBeVisible();
  await expect(page.getByRole('dialog', { name: 'Bob' })).toContainText('Super Metroid');
  await page.keyboard.press('Escape');
  await expect(slot).toBeHidden();
  expect(errors).toEqual([]);
});

test('a link that no longer works says so', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto(`./#/watch/${GONE}`);
  await expect(page.getByTestId('gone')).toHaveText(
    'This link no longer works: it was turned off or replaced by a new one.',
  );
  await expect(page.getByTestId('session')).toHaveCount(0);
  // The browser reports the 404 of the state itself; nothing else
  expect(errors.filter((error) => !error.includes('404'))).toEqual([]);
});

test('the theme and the mode picked on the page hold after a reload', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.emulateMedia({ colorScheme: 'light', reducedMotion: 'reduce' });
  await page.goto(`./#/watch/${TOKEN}`);
  await expect(page.getByTestId('session')).toContainText('Testrun');

  await page.getByTestId('theme').click();
  const option = page.getByRole('option').nth(1);
  await expect(option).toBeVisible();
  await option.click();
  const html = page.locator('html');
  const theme = await html.getAttribute('data-theme');
  expect(theme).not.toBe('randogeddon');
  // Automatic, then light, then dark
  await page.getByTestId('mode').click();
  await page.getByTestId('mode').click();
  await expect(html).toHaveAttribute('data-mode', 'dark');

  await page.reload();
  await expect(page.getByTestId('session')).toContainText('Testrun');
  await expect(html).toHaveAttribute('data-theme', theme!);
  await expect(html).toHaveAttribute('data-mode', 'dark');
  expect(await page.evaluate(() => localStorage.getItem('ap-theme'))).toBe(`${theme}:dark`);
  expect(errors).toEqual([]);
});
