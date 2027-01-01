// The login in a real browser against a made-up server: its form as the password manager knows it, a login with and
// without the second factor, a wrong password, an Administrator's setup, the sign-up from an invitation, a forgotten
// password and the reset link, the CLI's login link, the provider's problem, the provider's way back to this app, the
// language chooser; the account's theme and language after the login; no errors.
import { expect, test } from '@playwright/test';
import { fixture, NOT_LOGGED_IN, PASSWORD, problems, serve, TOKEN, unexpected } from './server.ts';

test('logs in with the name and password, then shows the account’s theme', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => (s.loggedIn = false));
  await page.goto('./');
  const form = page.getByTestId('login-form');
  await expect(form.getByRole('heading', { name: 'Randogeddon' })).toBeVisible();
  await expect(form.locator('input[name=username]')).toHaveAttribute('autocomplete', 'username');
  await expect(form.locator('input[name=password]')).toHaveAttribute('autocomplete', 'current-password');
  await expect(form.locator('input[name=password]')).toHaveAttribute('type', 'password');
  // The eye shows what was typed, and hides it again
  await form.getByRole('button', { name: 'Show password' }).click();
  await expect(form.locator('input[name=password]')).toHaveAttribute('type', 'text');
  await form.getByRole('button', { name: 'Hide password' }).click();

  await form.locator('input[name=username]').fill('Alice');
  await form.locator('input[name=password]').fill(PASSWORD);
  await form.getByRole('button', { name: 'Log in' }).click();
  await expect(page.getByTestId('hero')).toBeVisible();
  expect(server.bodies('POST /api/login')).toEqual([{ username: 'Alice', password: PASSWORD }]);
  await expect(page.locator('html')).toHaveAttribute('data-theme', 'ocean');
  await expect(page.locator('html')).toHaveAttribute('data-mode', 'dark');
  await expect(page.getByTestId('login-form')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('says a wrong password as the server words it', async ({ page }) => {
  await serve(page, (s) => (s.loggedIn = false));
  await page.goto('./');
  await page.locator('input[name=username]').fill('Alice');
  await page.locator('input[name=password]').fill('not the password');
  await page.getByRole('button', { name: 'Log in' }).click();
  await expect(page.getByTestId('login-message')).toHaveText('Wrong name or password.');
  await expect(page.getByTestId('hero')).toHaveCount(0);
});

test('asks for the code after the password', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => {
    s.loggedIn = false;
    s.on('POST /api/login', { status: 200, body: fixture('login-step-code.json') });
    s.on('POST /api/login/code', () => {
      s.loggedIn = true;
      return { status: 204 };
    });
  });
  await page.goto('./');
  await page.locator('input[name=username]').fill('Bob');
  await page.locator('input[name=password]').fill(PASSWORD);
  await page.getByRole('button', { name: 'Log in' }).click();
  const code = page.getByTestId('code-form');
  await expect(code.locator('input[name=code]')).toBeFocused();
  await expect(code.locator('input[name=code]')).toHaveAttribute('autocomplete', 'one-time-code');
  await code.locator('input[name=code]').fill('123456');
  await code.locator('input[name=code]').press('Enter');
  await expect(page.getByTestId('hero')).toBeVisible();
  expect(server.bodies('POST /api/login/code')).toEqual([{ code: '123456', pending: 'Pendinglogin-0123456789' }]);
  expect(unexpected(errors)).toEqual([]);
});

test('sets up an Administrator’s second factor and shows the recovery codes', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => {
    s.loggedIn = false;
    s.on('POST /api/login', { status: 200, body: fixture('login-step-setup.json') });
    s.on('POST /api/login/setup', { status: 200, body: fixture('totp-setup.json') });
    s.on('POST /api/login/setup/confirm', () => {
      s.loggedIn = true;
      return { status: 200, body: fixture('recovery-codes.json') };
    });
  });
  await page.goto('./');
  await page.locator('input[name=username]').fill('Alice');
  await page.locator('input[name=password]').fill(PASSWORD);
  await page.getByRole('button', { name: 'Log in' }).click();
  const setup = page.getByTestId('setup-form');
  await expect(setup.getByRole('img')).toBeVisible();
  await expect(setup.getByTestId('secret')).toHaveText('JBSW Y3DP EHPK 3PXP JBSW Y3DP EHPK 3PXP');
  await setup.locator('input[name=code]').fill('654321');
  await setup.getByRole('button', { name: 'Turn it on' }).click();
  const codes = page.getByTestId('codes-form');
  await expect(codes.locator('li')).toHaveCount(8);
  expect(server.bodies('POST /api/login/setup')).toEqual([{ pending: 'Pendinglogin-9876543210' }]);
  await codes.getByRole('button', { name: 'I have saved them' }).click();
  await expect(page.getByTestId('hero')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test('signs up from an invitation, its link out of the address bar after', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => {
    s.loggedIn = false;
    s.on(`GET /api/invitations/${TOKEN}`, { status: 200, body: fixture('invitation.json') });
    s.on('POST /api/signup', () => {
      s.loggedIn = true;
      return { status: 204 };
    });
  });
  await page.goto(`./#/invite/${TOKEN}`);
  const form = page.getByTestId('signup-form');
  await expect(form.locator('input[name=username]')).toHaveValue('Testplayer');
  await expect(form.locator('input[name=password]')).toHaveAttribute('autocomplete', 'new-password');
  await form.locator('input[name=password]').fill(PASSWORD);
  await form.locator('input[name=repeat]').fill(PASSWORD);
  await form.locator('select[name=autoDelete]').selectOption('3m');
  await form.getByRole('button', { name: 'Sign up' }).click();
  await expect(page.getByTestId('hero')).toBeVisible();
  expect(server.bodies('POST /api/signup')).toEqual([
    { token: TOKEN, name: 'Testplayer', password: PASSWORD, autoDelete: '3m', sessions: ['friday-chaos'] },
  ]);
  expect(new URL(page.url()).hash).not.toContain(TOKEN);
  expect(unexpected(errors)).toEqual([]);
});

test('declines an invitation: no account is made', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => {
    s.loggedIn = false;
    s.on(`GET /api/invitations/${TOKEN}`, { status: 200, body: fixture('invitation.json') });
    s.on(`DELETE /api/invitations/${TOKEN}`, { status: 204 });
  });
  await page.goto(`./#/invite/${TOKEN}`);
  await expect(page.getByTestId('invited-to')).toContainText('Alice asks you to take part in the session friday-chaos');
  await page.getByTestId('decline').click();
  await page.getByTestId('decline-confirm-yes').getByRole('button').click();
  await expect(page.getByText('You declined the invitation. No account was made.')).toBeVisible();
  expect(server.calls.filter(({ method }) => method === 'DELETE')).toHaveLength(1);
  expect(unexpected(errors)).toEqual([]);
});

test('walks a forgotten password to the mail, and sets a new one from the link', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => {
    s.loggedIn = false;
    s.on('POST /api/login/forgot', { status: 200, body: fixture('forgot-hint.json') });
    s.on('POST /api/login/forgot/send', { status: 204 });
    s.on(`GET /api/login/reset/${TOKEN}`, { status: 200, body: fixture('reset-view.json') });
    s.on('POST /api/login/reset', { status: 204 });
  });
  await page.goto('./');
  await page.getByRole('link', { name: 'Forgot your password?' }).click();
  await page.locator('input[name=account]').fill('Bob');
  await page.getByRole('button', { name: 'Next' }).click();
  await expect(page.getByTestId('verify-form')).toContainText('a•••@e•••.org');
  await page.locator('input[name=email]').fill('bob@example.org');
  await page.getByRole('button', { name: 'Send the link' }).click();
  await expect(page.getByTestId('sent-form')).toContainText('Check your mail');
  expect(server.bodies('POST /api/login/forgot/send')).toEqual([{ account: 'Bob', email: 'bob@example.org' }]);

  await page.goto(`./#/reset/${TOKEN}`);
  const reset = page.getByTestId('reset-form');
  await expect(reset).toContainText('Bob');
  expect(new URL(page.url()).hash).toBe('#/');
  await reset.locator('input[name=password]').fill('a new long password');
  await reset.locator('input[name=repeat]').fill('a new long password');
  await reset.getByRole('button', { name: 'Set the password' }).click();
  await page.getByRole('button', { name: 'To the login' }).click();
  await expect(page.locator('input[name=username]')).toHaveValue('Bob');
  await expect(page.locator('input[name=password]')).toBeFocused();
  expect(server.bodies('POST /api/login/reset')).toEqual([{ token: TOKEN, password: 'a new long password' }]);
  expect(unexpected(errors)).toEqual([]);
});

test('says a reset link no longer works', async ({ page }) => {
  await serve(page, (s) => {
    s.loggedIn = false;
    s.on(`GET /api/login/reset/${TOKEN}`, { status: 404, body: '{"message":"Gone."}' });
  });
  await page.goto(`./#/reset/${TOKEN}`);
  await expect(page.getByTestId('gone-form')).toContainText('This link no longer works');
});

test('logs in with the CLI’s link', async ({ page }) => {
  const server = await serve(page, (s) => {
    s.loggedIn = false;
    s.on('POST /api/login/link', () => {
      s.loggedIn = true;
      return { status: 204 };
    });
  });
  await page.goto(`./#/login/${TOKEN}`);
  await expect(page.getByTestId('hero')).toBeVisible();
  expect(server.bodies('POST /api/login/link')).toEqual([{ token: TOKEN }]);
});

test('says why the provider’s login didn’t work, from its cookie', async ({ page, context }) => {
  await serve(page, (s) => (s.loggedIn = false));
  await context.addCookies([
    { name: 'randogeddon_login_problem', value: 'Your+account+is+not+an+Administrator.', url: 'http://localhost:4173' },
  ]);
  await page.goto('./#/login-problem');
  await expect(page.getByTestId('login-message')).toHaveText('Your account is not an Administrator.');
  expect(new URL(page.url()).hash).toBe('#/');
  const left = await context.cookies();
  expect(left.find((c) => c.name === 'randogeddon_login_problem')).toBeUndefined();
});

test('offers the provider’s login, back to this app', async ({ page }) => {
  await serve(page, (s) => (s.loggedIn = false));
  await page.goto('./');
  const sso = page.getByRole('link', { name: 'Administrators: log in with Testprovider' });
  await expect(sso).toHaveAttribute('href', '/api/login/oidc');
});

test('changes the language and tells the server', async ({ page, context }) => {
  await serve(page, (s) => (s.loggedIn = false));
  await page.goto('./');
  await page.getByRole('link', { name: 'Deutsch' }).click();
  await expect(page.getByRole('button', { name: 'Anmelden' })).toBeVisible();
  await expect(page.locator('html')).toHaveAttribute('lang', 'de');
  expect((await context.cookies()).find((c) => c.name === 'ap-language')?.value).toBe('de');
  // A reload without a login forgets it again (the 401 at the start resets the local settings before the login form
  // reads them): the next person on this browser starts in the browser's language
});

test('shows the account’s language after the login', async ({ page }) => {
  await serve(page, (s) => {
    s.me = JSON.stringify({ ...JSON.parse(s.me), language: 'de' });
  });
  await page.goto('./');
  await expect(page.getByTestId('hero-logout')).toHaveAccessibleName('Abmelden');
  await expect(page.locator('html')).toHaveAttribute('lang', 'de');
});

test('the login’s 401 is no error of the page', async ({ page }) => {
  const errors = problems(page);
  await serve(page, (s) => s.on('GET /api/me', { status: 401, body: NOT_LOGGED_IN }));
  await page.goto('./');
  await expect(page.getByTestId('login-form')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});
