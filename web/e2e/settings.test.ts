// *Your account* in a real browser against a made-up server: every section, and what each sends: the name, the new
// password in the login's form, the second factor with its recovery codes, a new address, the language, a theme,
// the deletion, a bridge key ended; an Administrator with single sign-on; an address's confirmation link; no errors.
import { expect, test } from '@playwright/test';
import { fixture, PASSWORD, problems, serve, TOKEN, unexpected } from './server.ts';

test('shows every section of the account', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/settings');
  const settings = page.getByTestId('settings');
  await expect(settings.getByRole('heading', { name: 'Your account', exact: true })).toBeVisible();
  for (const title of [
    'Name',
    'Password',
    'Two-factor login',
    'E-mail address',
    'Language',
    'Appearance',
    'Bridge keys',
    'Deleting your account',
  ]) {
    await expect(settings.getByRole('heading', { name: title, exact: true })).toBeVisible();
  }
  await expect(page.getByTestId('email')).toHaveText('alice@example.org');
  await expect(page.getByTestId('bridge-key')).toHaveCount(2);
  await expect(page.getByTestId('theme-card')).not.toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('saves a new name, and asks who is logged in again', async ({ page }) => {
  const server = await serve(page);
  await page.goto('./#/settings');
  const field = page.getByRole('textbox', { name: 'Your name' });
  await expect(field).toHaveValue('Alice');
  await field.fill('Al');
  await expect(page.getByTestId('name-state')).toBeVisible();
  await field.fill('Alice_2');
  await page.getByRole('button', { name: 'Save' }).click();
  await expect(page.getByTestId('name-state')).toContainText('Saved.');
  expect(server.bodies('PUT /api/account/name')).toEqual([{ name: 'Alice_2' }]);
  await expect.poll(() => server.bodies('GET /api/me').length).toBeGreaterThan(1);
});

test('changes the password in the login’s form', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/settings');
  await page.getByRole('button', { name: 'Change password' }).click();
  const form = page.getByTestId('password-form');
  await expect(form.locator('input[name=current]')).toHaveAttribute('autocomplete', 'current-password');
  await expect(form.locator('input[name=username]')).toHaveValue('Alice');
  await form.locator('input[name=current]').fill(PASSWORD);
  await form.locator('input[name=password]').fill('a new long password');
  await form.locator('input[name=repeat]').fill('another password');
  await form.getByRole('button', { name: 'Change password' }).click();
  await expect(form.locator('.message')).not.toBeEmpty();
  expect(server.bodies('PUT /api/account/password')).toEqual([]);
  await form.locator('input[name=repeat]').fill('a new long password');
  await form.getByRole('button', { name: 'Change password' }).click();
  await expect(page.getByTestId('password-form')).toHaveCount(0);
  await expect(page.getByText('Changed. Your other logins have ended.')).toBeVisible();
  expect(server.bodies('PUT /api/account/password')).toEqual([
    { current: PASSWORD, password: 'a new long password' },
  ]);
  expect(unexpected(errors)).toEqual([]);
});

test('sets up the second factor and shows the recovery codes once', async ({ page }) => {
  const server = await serve(page);
  await page.goto('./#/settings');
  const section = page.getByTestId('two-factor');
  await section.getByRole('button', { name: 'Set it up' }).click();
  await expect(section.getByRole('img')).toBeVisible();
  await expect(section).toContainText('JBSW Y3DP EHPK 3PXP');
  await section.getByRole('textbox').fill('123456');
  await section.getByRole('button', { name: 'Turn it on' }).click();
  await expect(page.getByTestId('recovery-codes')).toContainText('abcd-efgh-ijkl');
  expect(server.bodies('POST /api/account/2fa/enable')).toEqual([{ code: '123456' }]);
  await section.getByRole('button', { name: 'I have saved them' }).click();
  await expect(page.getByTestId('recovery-codes')).toHaveCount(0);
});

test('sends a confirmation to a new address', async ({ page }) => {
  const server = await serve(page);
  await page.goto('./#/settings');
  await page.getByRole('textbox', { name: 'New address' }).fill('alice@example.net');
  await page.getByRole('button', { name: 'Send confirmation' }).click();
  await expect(page.getByTestId('email-state')).toBeVisible();
  expect(server.bodies('POST /api/account/email')).toEqual([{ email: 'alice@example.net' }]);
});

test('saves the language, the theme and the deletion', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/settings');
  await page.getByRole('radio', { name: 'Deutsch' }).click();
  await expect.poll(() => server.bodies('PUT /api/account/language')).toEqual([{ language: 'de' }]);
  await expect(page.locator('html')).toHaveAttribute('lang', 'de');

  const card = page.locator('[data-testid=theme-card][data-theme-id=randogeddon]');
  await card.click();
  await expect(page.locator('html')).toHaveAttribute('data-theme', 'randogeddon');
  await expect(card).toHaveAttribute('aria-checked', 'true');
  expect(server.bodies('PUT /api/account/theme')).toContainEqual({ theme: 'randogeddon', mode: 'dark' });

  await page.getByTestId('auto-delete').click();
  await page.getByRole('option').first().click();
  await expect.poll(() => server.bodies('PUT /api/account/auto-delete')).toEqual([{ autoDelete: '2w' }]);
  expect(unexpected(errors)).toEqual([]);
});

test('ends a bridge key', async ({ page }) => {
  const server = await serve(page);
  await page.goto('./#/settings');
  await page.getByTestId('bridge-key').first().getByRole('button').click();
  await expect
    .poll(() => server.calls.filter((c) => c.method === 'DELETE').map((c) => c.path))
    .toEqual(['/api/account/bridge-keys/Bridgekey-0123456789']);
});

test('an Administrator with single sign-on changes the rest at the provider', async ({ page }) => {
  await serve(page, (s) => {
    s.account = JSON.stringify({
      ...JSON.parse(fixture('account.json')),
      administrator: true,
      singleSignOn: 'Testprovider',
      singleSignOnAccount: 'https://provider.example/account',
    });
  });
  await page.goto('./#/settings');
  const settings = page.getByTestId('settings');
  await expect(settings.getByRole('button', { name: /Testprovider/ })).toBeVisible();
  await expect(settings.getByRole('heading', { name: 'Name', exact: true })).toHaveCount(0);
  await expect(settings.getByRole('heading', { name: 'Deleting your account' })).toHaveCount(0);
});

test('back goes to the sessions', async ({ page }) => {
  await serve(page);
  await page.goto('./#/settings');
  await page.getByTestId('settings-back').click();
  await expect(page.getByTestId('session-card')).toHaveCount(4);
});

test('confirms a new address from its link', async ({ page }) => {
  const server = await serve(page, (s) =>
    s.on('POST /api/email/confirm', { status: 200, body: '{"email":"alice@example.net"}' }),
  );
  await page.goto(`./#/email/${TOKEN}`);
  await expect(page.getByTestId('email-confirm')).toHaveText('Your address is alice@example.net now.');
  expect(server.bodies('POST /api/email/confirm')).toEqual([{ token: TOKEN }]);
  await page.getByRole('button', { name: 'Your account' }).last().click();
  await expect(page.getByTestId('settings')).toBeVisible();
});

test.describe('on a small phone, in German', () => {
  test.use({ locale: 'de-DE', viewport: { width: 360, height: 780 } });

  test('has nothing beyond the screen’s edge', async ({ page }) => {
    await serve(page);
    await page.goto('./#/settings');
    await page.getByTestId('moment-sound-setting').scrollIntoViewIfNeeded();
    // What builds up comes in from beside its place
    await expect
      .poll(() =>
        page.evaluate(
          () =>
            [...document.querySelectorAll('[data-testid=settings] *')].filter(
              (e) => e.getBoundingClientRect().right > 360,
            ).length,
        ),
      )
      .toBe(0);
  });
});
