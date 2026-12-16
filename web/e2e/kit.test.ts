// The kit page (#/kit) in a real browser: it loads without an error, and the theme and the mode it picks change the
// page's colours and hold after a reload, kept as the old app keeps them (ap-theme). A question takes the focus (Enter
// says yes, Escape cancels) in front of a check that shows what is saved; the player picker picks and invites.
import { expect, test, type Page } from '@playwright/test';

/** Every console error and uncaught error of [page] from now on. */
function problems(page: Page): string[] {
  const seen: string[] = [];
  page.on('console', (message) => {
    if (message.type() === 'error') seen.push(message.text());
  });
  page.on('pageerror', (error) => seen.push(error.message));
  return seen;
}

const html = (page: Page) => page.locator('html');
const background = (page: Page) => page.evaluate(() => getComputedStyle(document.body).backgroundColor);
const stored = (page: Page) => page.evaluate(() => localStorage.getItem('ap-theme'));

test('the kit page loads without errors', async ({ page }) => {
  const errors = problems(page);
  await page.goto('./#/kit');
  await expect(page.getByTestId('theme')).toBeVisible();
  await expect(page.locator('svg.icon').first()).toBeVisible();
  await expect(html(page)).toHaveAttribute('data-theme', 'randogeddon');
  expect(errors).toEqual([]);
});

test('a closed popup (a list, a tip) takes no room and shows nothing', async ({ page }) => {
  await page.goto('./#/kit');
  await expect(page.getByTestId('theme')).toBeVisible();
  const popups = page.locator('[popover].popup');
  expect(await popups.count()).toBeGreaterThan(0);
  for (const popup of await popups.all()) await expect(popup).toBeHidden();
});

test('a question answers to Enter and Escape; a controlled check shows what is saved', async ({ page }) => {
  const errors = problems(page);
  await page.goto('./#/kit');
  const check = page.getByRole('checkbox', { name: 'Check controlled (asks first)' });
  await page.getByText('Check controlled (asks first)').click();
  await expect(page.getByTestId('kit-confirm')).toBeFocused();
  await expect(check).not.toBeChecked();
  await page.keyboard.press('Escape');
  await expect(page.getByTestId('kit-confirm-answer')).toHaveText('Cancelled');
  await expect(check).not.toBeChecked();
  await page.getByText('Check controlled (asks first)').click();
  await page.keyboard.press('Enter');
  await expect(page.getByTestId('kit-confirm-answer')).toHaveText('Switched');
  await expect(check).toBeChecked();
  expect(errors).toEqual([]);
});

test('the player picker picks an account, invites an address, and its chips take them off', async ({ page }) => {
  const errors = problems(page);
  await page.goto('./#/kit');
  const picker = page.getByTestId('kit-picker');
  await expect(picker).toHaveText('Add a player…');
  await picker.click();
  await page.locator('[popover]:popover-open').getByRole('textbox').fill('bo');
  await page.getByRole('option', { name: 'Bob' }).click();
  await expect(page.getByTestId('user-chip')).toHaveText(['Bob']);
  await expect(picker).toHaveText('Add another…');
  await picker.click();
  await page.locator('[popover]:popover-open').getByRole('textbox').fill('nobody');
  await expect(page.getByText('No account matches')).toBeVisible();
  await page.locator('[popover]:popover-open').getByRole('textbox').fill('new@example.org');
  await page.getByRole('button', { name: 'Invite new@example.org' }).click();
  await expect(page.getByTestId('user-chip')).toHaveText(['Bob', 'new@example.org (invited)']);
  await page.getByRole('button', { name: 'Remove Bob' }).click();
  await expect(page.getByTestId('user-chip')).toHaveText(['new@example.org (invited)']);
  expect(errors).toEqual([]);
});

test('the first page is the login without one', async ({ page }) => {
  const errors = problems(page);
  await page.route('**/api/**', (route) =>
    route.fulfill({
      status: route.request().url().endsWith('/api/login/options') ? 200 : 401,
      contentType: 'application/json',
      body: '{"message":"Not logged in.","code":"NOT_LOGGED_IN"}',
    }),
  );
  await page.goto('./');
  await expect(page.locator('h1')).toHaveText('Randogeddon');
  // The browser's own note of the 401 is no error of the page
  expect(errors.filter((error) => !error.includes('status of 401'))).toEqual([]);
});

test('automatic follows the device', async ({ page }) => {
  await page.emulateMedia({ colorScheme: 'dark' });
  await page.goto('./#/kit');
  await expect(html(page)).toHaveAttribute('data-mode', 'dark');
  await page.emulateMedia({ colorScheme: 'light' });
  await expect(html(page)).toHaveAttribute('data-mode', 'light');
});

test('the older bare mode is the default theme in it', async ({ page }) => {
  await page.goto('./#/kit');
  await page.evaluate(() => localStorage.setItem('ap-theme', 'dark'));
  await page.reload();
  await expect(html(page)).toHaveAttribute('data-theme', 'randogeddon');
  await expect(html(page)).toHaveAttribute('data-mode', 'dark');
});

test('the theme and the mode change the page and hold after a reload', async ({ page }) => {
  const errors = problems(page);
  // No fading between the colours: each read is the theme's own
  await page.emulateMedia({ colorScheme: 'light', reducedMotion: 'reduce' });
  await page.goto('./#/kit');
  await expect(html(page)).toHaveAttribute('data-mode', 'light');
  const before = await background(page);

  // Another theme from the dropdown: the second one offered
  await page.getByTestId('theme').click();
  const option = page.getByRole('option').nth(1);
  await expect(option).toBeVisible();
  await option.click();
  const theme = await html(page).getAttribute('data-theme');
  expect(theme).not.toBe('randogeddon');
  expect(await stored(page)).toBe(`${theme}:auto`);
  await expect.poll(() => background(page)).not.toBe(before);

  // The mode button: automatic, then light, then dark
  const mode = page.getByTestId('mode');
  await mode.click();
  expect(await stored(page)).toBe(`${theme}:light`);
  await mode.click();
  expect(await stored(page)).toBe(`${theme}:dark`);
  await expect(html(page)).toHaveAttribute('data-mode', 'dark');
  const dark = await background(page);

  await page.reload();
  await expect(html(page)).toHaveAttribute('data-theme', theme!);
  await expect(html(page)).toHaveAttribute('data-mode', 'dark');
  await expect.poll(() => background(page)).toBe(dark);
  expect(errors).toEqual([]);
});
