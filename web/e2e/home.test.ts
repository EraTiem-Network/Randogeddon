// The sessions' page and the top card in a real browser against a made-up server: the user's sessions by group, one
// opened by a click, the only one opened by itself, a session the list doesn't have; the top card's buttons (the
// switch, the mode saved for the account, the panel, Your account, the logout and its failure); the mode's change as
// one cross-fade; the headline on a phone; the bubble where a new session starts; moving between pages without
// loading the app again; the server away; the time zone told to the account; no errors.
import { expect, test } from '@playwright/test';
import { problems, serve, unexpected } from './server.ts';

const hash = (url: string) => new URL(url).hash;

test('lists the user’s sessions, the running ones first, and opens one', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./');
  const sessions = page.getByTestId('sessions');
  await expect(sessions.getByRole('heading', { name: 'Running' })).toBeVisible();
  await expect(sessions.getByRole('heading', { name: 'Finished' })).toBeVisible();
  await expect(page.getByTestId('session-card')).toHaveCount(4);
  await expect(page.getByTestId('session-card').first()).toContainText('Thursday Testrun');
  await expect(page.getByTestId('session-card').first()).toContainText('30.0%');
  // Two running sessions with her slots: the list stays (no hash or `#/`, both the sessions' page)
  expect(['', '#/']).toContain(hash(page.url()));
  await page.getByTestId('session-card').first().getByRole('button').click();
  await expect.poll(() => hash(page.url())).toBe('#/Testrun');
  await expect(page.getByTestId('connection')).toContainText('testrun.example.org:443');
  await expect(page.getByTestId('session-switch')).toContainText('Testrun');
  expect(unexpected(errors)).toEqual([]);
});

test('opens the user’s only session by itself', async ({ page }) => {
  await serve(page, (s) => {
    s.sessions = JSON.stringify(JSON.parse(s.sessions).slice(0, 1));
  });
  await page.goto('./');
  await expect.poll(() => hash(page.url())).toBe('#/Testrun');
  await expect(page.getByTestId('dashboard')).toBeVisible();
  await expect(page.getByTestId('hero-heading')).toHaveText('Testrun');
});

test('an Administrator with one session of their own switches to the others', async ({ page }) => {
  await serve(page, (s) => {
    const sessions = JSON.parse(s.sessions) as { id: string; myRole?: string }[];
    s.sessions = JSON.stringify(sessions.map((one, i) => (i === 0 ? one : { ...one, myRole: null })));
  });
  await page.goto('./');
  await expect.poll(() => hash(page.url())).toBe('#/Testrun');
  await page.getByTestId('session-switch').click();
  await expect(page.getByRole('option')).toHaveCount(5);
  await page.getByRole('option', { name: /All sessions/ }).click();
  await expect(page.getByTestId('session-card')).toHaveCount(4);
});

test('says a session isn’t there, with the way back', async ({ page }) => {
  await serve(page);
  await page.goto('./#/Nosuchrun');
  await expect(page.getByTestId('note')).toHaveText('There is no session Nosuchrun, or you aren\'t part of it.');
  await page.getByRole('button', { name: 'All your sessions' }).click();
  await expect.poll(() => hash(page.url())).toBe('#/');
  await expect(page.getByTestId('session-card')).toHaveCount(4);
});

test('switches sessions in the top card', async ({ page }) => {
  await serve(page);
  await page.goto('./');
  await page.getByTestId('session-switch').click();
  await page.getByRole('option', { name: /Nightrun/ }).click();
  await expect.poll(() => hash(page.url())).toBe('#/Nightrun');
  await page.getByTestId('session-switch').click();
  await page.getByRole('option', { name: /All sessions/ }).click();
  await expect.poll(() => hash(page.url())).toBe('#/');
});

test('the top card’s buttons: the mode, the panel, your account', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./');
  await expect(page.locator('html')).toHaveAttribute('data-mode', 'dark');
  // Dark, then automatic: saved for the account
  await page.getByTestId('hero-mode').click();
  await expect.poll(() => server.bodies('PUT /api/account/theme')).toEqual([{ theme: 'ocean', mode: 'auto' }]);
  await page.getByTestId('hero-admin').click();
  await expect.poll(() => hash(page.url())).toBe('#/manage');
  await expect(page.getByTestId('manage')).toBeVisible();
  await page.getByTestId('hero-admin').click();
  await expect.poll(() => hash(page.url())).toBe('#/');
  await page.getByTestId('hero-settings').click();
  await expect.poll(() => hash(page.url())).toBe('#/settings');
  await expect(page.getByTestId('settings')).toBeVisible();
  await page.getByTestId('hero-settings').click();
  await expect.poll(() => hash(page.url())).toBe('#/');
  expect(unexpected(errors)).toEqual([]);
});

test('the headline shrinks to a phone’s width, whole and above the top card', async ({ page }) => {
  const errors = problems(page);
  await page.setViewportSize({ width: 390, height: 800 });
  await serve(page);
  await page.goto('./');
  await expect(page.getByTestId('hero-mode')).toBeVisible();
  // Settled: the row's size is measured after it is drawn
  await page.waitForTimeout(300);
  const box = async (selector: string) => (await page.locator(selector).first().boundingBox())!;
  const headline = await box('.headline');
  const word = await box('.headline .word');
  const mark = await box('.headline .mark');
  // 44 px a little shrunk (the word is wider than the page), 4 px above
  expect(headline.height).toBeGreaterThan(36);
  expect(headline.height).toBeLessThan(48);
  expect(mark.y).toBeGreaterThanOrEqual(headline.y + 3);
  expect(word.y).toBeGreaterThanOrEqual(headline.y);
  expect(word.x + word.width).toBeLessThanOrEqual(390);
  expect(mark.x).toBeGreaterThanOrEqual(0);
  const hero = await box('[data-testid="hero-mode"]');
  expect(hero.y).toBeGreaterThan(headline.y + headline.height);
  expect(unexpected(errors)).toEqual([]);
});

test('the mode changes as one cross-fade of the page, the elements’ own fades off meanwhile', async ({ page }) => {
  const errors = problems(page);
  // With motion (the tests run without): reduced motion has no fades to turn off
  await page.emulateMedia({ reducedMotion: 'no-preference' });
  await serve(page);
  await page.goto('./');
  await expect(page.locator('html')).toHaveAttribute('data-mode', 'dark');
  // Counts the view transitions and what the fades were while each one's new picture was painted
  await page.evaluate(() => {
    const seen: string[] = [];
    (window as unknown as { seen: string[] }).seen = seen;
    const start = document.startViewTransition.bind(document);
    document.startViewTransition = ((update: () => void) =>
      start(() => {
        update();
        seen.push(getComputedStyle(document.body).transitionDuration);
      })) as typeof document.startViewTransition;
  });
  // Dark, then automatic: light on this device
  await page.getByTestId('hero-mode').click();
  await expect(page.locator('html')).toHaveAttribute('data-mode', 'light');
  await expect.poll(() => page.evaluate(() => (window as unknown as { seen: string[] }).seen)).toEqual(['0s, 0s']);
  await expect(page.locator('html')).not.toHaveClass(/theme-change/);
  await expect
    .poll(() => page.evaluate(() => getComputedStyle(document.body).transitionDuration))
    .toBe('0.3s, 0.3s');
  expect(unexpected(errors)).toEqual([]);
});

test('goes from page to page without loading the app again, the browser’s back too', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  let loads = 0;
  page.on('request', (request) => {
    if (request.resourceType() === 'document') loads++;
  });
  await page.goto('./');
  await page.getByTestId('session-card').first().click();
  await expect.poll(() => hash(page.url())).toBe('#/Testrun');
  await expect(page.getByTestId('hero-progress')).toBeVisible();
  await page.getByTestId('hero-settings').click();
  await expect(page.getByTestId('settings')).toBeVisible();
  // Back to the session's dashboard: Your account kept it
  await page.getByTestId('hero-settings').click();
  await expect.poll(() => hash(page.url())).toBe('#/Testrun');
  await page.goBack();
  await expect.poll(() => hash(page.url())).toBe('#/settings');
  await expect(page.getByTestId('settings')).toBeVisible();
  expect(loads).toBe(1);
  expect(unexpected(errors)).toEqual([]);
});

test('logs out to the login, this browser’s look forgotten', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/settings');
  await expect(page.locator('html')).toHaveAttribute('data-theme', 'ocean');
  await page.getByTestId('hero-logout').click();
  await expect(page.getByTestId('login-form')).toBeVisible();
  expect(server.bodies('POST /api/logout')).toHaveLength(1);
  await expect(page.locator('html')).toHaveAttribute('data-theme', 'randogeddon');
  await expect.poll(() => hash(page.url())).toBe('#/');
  expect(unexpected(errors)).toEqual([]);
});

test('says a logout that didn’t reach the server, still logged in', async ({ page }) => {
  await serve(page, (s) => s.on('POST /api/logout', { status: 503, body: '' }));
  await page.goto('./');
  await page.getByTestId('hero-logout').click();
  await expect(page.getByTestId('banner')).toHaveText(
    "The server can't be reached, so you are still logged in. Please try again.",
  );
  await expect(page.getByTestId('hero')).toBeVisible();
});

test('says the server can’t be reached', async ({ page }) => {
  await serve(page, (s) => s.on('GET /api/me', { status: 502, body: '' }));
  await page.goto('./');
  await expect(page.getByTestId('unreachable')).toBeVisible();
});

test('shows the bubble where a new session starts', async ({ page }) => {
  await serve(page, (s) => {
    s.me = JSON.stringify({ ...JSON.parse(s.me), createsSessions: true, manages: [] });
    s.sessions = '[]';
  });
  await page.goto('./');
  await expect(page.getByTestId('hero-heading')).toHaveText('No session');
  await page.getByTestId('new-session-hint').click();
  await expect.poll(() => hash(page.url())).toBe('#/manage');
});

test.describe('in another time zone', () => {
  test.use({ timezoneId: 'America/New_York' });

  test('tells the account the browser’s time zone', async ({ page }) => {
    const server = await serve(page);
    await page.goto('./');
    await expect.poll(() => server.bodies('PUT /api/account/time-zone')).toEqual([{ zone: 'America/New_York' }]);
  });
});
