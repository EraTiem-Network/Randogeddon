// The Session-Management panel's Administrator sections in a real browser against a made-up server, each with the
// request it sends (method, path, body): only for an Administrator (nobody else sees them or asks for them), in the
// panel's *General* tab, a tab each, in the address, asked for once shown and kept from then on; an invitation; an
// account's panel (its time-out with a reason and a chosen time, letting it in, its own limit and the default again,
// its deletion asked first, an invited one's link again or to another address, a session of theirs opening its
// dashboard); the settings for everyone (saved once changed, waiting while saved, a refusal's words); the APWorlds'
// upload of several files (a file that would replace one asked first: skipped or replaced), their removal (picked,
// asked first), another release's file tried; the game icons' upload (a large picture compacted to 128 px first, a
// small one sent as it is), their removal (asked first); the tracker packs' upload (one already there asked first),
// their game and use, their deletion (asked first). Uploads through the page's file input; a cancelled question sends
// nothing; no errors. Made-up people and files only.
import { expect, test, type Page } from '@playwright/test';
import { png, problems, serve, unexpected, type FakeServer } from './server.ts';
import { adminSections } from './server-admin.ts';

const REFUSED = { status: 409, body: JSON.stringify({ message: 'Not now.' }) };

/** The requests that change something of the Administrator's (not `GET`), as `METHOD /path`. */
const changes = (server: FakeServer) =>
  server.calls
    .filter((c) => c.method !== 'GET' && c.path.startsWith('/api/admin/'))
    .map((c) => `${c.method} ${c.path}`);

/** The *General* tab's sections and their cards. */
const CARDS = {
  users: 'admin-users',
  server: 'admin-settings',
  archipelago: 'admin-apworlds',
  icons: 'admin-game-icons',
  packs: 'admin-packs',
};

/**
 * The panel for an Administrator at a [section] of its *General* tab; the browser's own file dialog left out (the
 * input's instead).
 */
async function open(
  page: Page,
  section: keyof typeof CARDS = 'users',
  setup: (server: FakeServer) => void = () => {},
): Promise<FakeServer> {
  await page.addInitScript(() => {
    Object.defineProperty(window, 'showOpenFilePicker', { value: undefined, configurable: true });
  });
  const server = await serve(page, (s) => {
    s.me = JSON.stringify({ ...JSON.parse(s.me), administrator: true });
    s.use(adminSections());
    setup(s);
  });
  await page.goto(`./#/manage/+general/${section}`);
  await expect(page.getByTestId(CARDS[section])).toBeVisible();
  return server;
}

/** Picks [files] in the dialog [click] opens. */
async function pick(
  page: Page,
  click: () => Promise<void>,
  files: { name: string; mimeType: string; buffer: Buffer }[],
) {
  const [chooser] = await Promise.all([page.waitForEvent('filechooser'), click()]);
  await chooser.setFiles(files);
}

const madeUp = (name: string) => Buffer.from(`made-up ${name}`);
const apworld = (name: string) => ({ name, mimeType: 'application/octet-stream', buffer: madeUp(name) });
const base64 = (name: string) => madeUp(name).toString('base64');

/** A PNG's width and height (its header's), from its base64. */
function pngSize(data: string): [number, number] {
  const bytes = Buffer.from(data, 'base64');
  return [bytes.readUInt32BE(16), bytes.readUInt32BE(20)];
}

test('nothing of it for someone who is no Administrator, not even a request', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => s.use(adminSections()));
  // Not by the tab's address either: the sessions, without a lone tab above them
  await page.goto('./#/manage/+general/server');
  await expect(page.getByTestId('session-sentence').or(page.getByTestId('session-actions'))).toBeVisible();
  await expect(page.getByTestId('past-sessions')).toBeVisible();
  await expect(page.getByRole('tab', { name: 'Session Management' })).toHaveCount(0);
  await expect(page.getByRole('tab', { name: 'General' })).toHaveCount(0);
  await expect(page.getByTestId('admin-general')).toHaveCount(0);
  await expect(page.getByTestId('admin-users')).toHaveCount(0);
  await expect(page.getByTestId('admin-versions')).toHaveCount(0);
  expect(server.calls.filter((c) => c.path.startsWith('/api/admin/'))).toEqual([]);
  expect(unexpected(errors)).toEqual([]);
});

test("an Administrator's sections, a tab each: in the address, asked for once shown", async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  const asked = () => [...new Set(server.calls.map((c) => c.path).filter((path) => path.startsWith('/api/admin/')))];
  const tabs = page.getByRole('tablist', { name: 'General' }).getByRole('tab');
  await expect(tabs).toHaveText(['Users', 'Server', 'Archipelago', 'Game icons', 'Tracker packs']);
  await expect(page.getByRole('tabpanel', { name: 'Users' })).toBeVisible();
  await expect(page.getByTestId('admin-user')).toHaveCount(4);
  // The settings too: an account's panel shows the limit without one of its own; the backup's notice is above every
  // tab. No session's data
  await expect.poll(() => asked().sort()).toEqual(['/api/admin/backup', '/api/admin/settings', '/api/admin/users']);
  expect(server.calls.filter((c) => c.path.startsWith('/api/manage'))).toEqual([]);
  // The arrow keys go on, the focus with them
  await tabs.first().focus();
  await page.keyboard.press('ArrowRight');
  await expect(page).toHaveURL(/#\/manage\/\+general\/server$/);
  await expect(page.getByTestId('admin-version')).toHaveCount(4);
  await expect(page.getByTestId('admin-version').first()).toContainText('0.25.9');
  await expect(page.getByTestId('admin-users')).toBeHidden();
  await expect(tabs.nth(1)).toBeFocused();
  await tabs.nth(3).click();
  await expect(page.getByTestId('admin-game-icon')).toHaveCount(1);
  await tabs.nth(4).click();
  await expect(page.getByTestId('admin-pack')).toHaveCount(2);
  expect(asked()).not.toContain('/api/admin/apworlds');
  await page.reload();
  await expect(page.getByTestId('admin-packs')).toBeVisible();
  await page.goBack();
  await expect(page.getByTestId('admin-game-icons')).toBeVisible();
  await expect(page.getByTestId('admin-packs')).toBeHidden();
  expect(unexpected(errors)).toEqual([]);
});

test('a nightly backup that failed is told above the tabs', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  await expect(page.getByTestId('admin-users')).toBeVisible();
  await expect(page.getByTestId('banner')).toHaveCount(0);
  server.on('GET /api/admin/backup', { status: 200, body: '{"state":"failed","at":null}' });
  await page.reload();
  await expect(page.getByTestId('banner')).toContainText('Last night\'s backup of the database failed');
  expect(unexpected(errors)).toEqual([]);
});

test('the two tabs keep what is typed and picked; back goes from one to the other', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  const email = page.getByTestId('admin-users').getByRole('textbox', { name: 'E-mail address' });
  await email.fill('half@example');
  const sessions = page.getByRole('tab', { name: 'Session Management' });
  const general = page.getByRole('tab', { name: 'General' });
  await sessions.click();
  await expect(page).toHaveURL(/#\/manage$/);
  await expect(page.getByTestId('session-state')).toBeVisible();
  await expect(page.getByTestId('past-sessions')).toBeVisible();
  await expect(email).toBeHidden();
  await page.getByTestId('manage-switch').click();
  await page.getByRole('option', { name: /Morningrun/ }).click();
  await expect(page).toHaveURL(/#\/manage\/Morningrun$/);
  await page.getByRole('tab', { name: 'Console and logs' }).click();
  await expect(page).toHaveURL(/#\/manage\/Morningrun\/logs$/);
  await page.getByTestId('logs').getByRole('textbox').fill('joined');
  await general.click();
  await expect(email).toHaveValue('half@example');
  await expect(page.getByTestId('session-state')).toBeHidden();
  await sessions.click();
  await expect(page).toHaveURL(/#\/manage\/Morningrun\/logs$/);
  await expect(page.getByTestId('logs').getByRole('textbox')).toHaveValue('joined');
  await page.goBack();
  await expect(general).toHaveAttribute('aria-selected', 'true');
  await expect(email).toBeVisible();
  expect(server.calls.filter((c) => c.path === '/api/admin/users')).toHaveLength(1);
  expect(unexpected(errors)).toEqual([]);
});

test('an account panel open as back leaves its tab closes, and the page can be used', async ({ page }) => {
  const errors = problems(page);
  await open(page, 'server');
  await page.getByRole('tab', { name: 'Users' }).click();
  await page.getByTestId('admin-user').filter({ hasText: 'Bob' }).click();
  await expect(page.getByTestId('admin-user-panel')).toBeVisible();
  await page.goBack();
  await expect(page.getByTestId('admin-settings')).toBeVisible();
  await expect(page.getByTestId('admin-user-panel')).toHaveCount(0);
  await page.getByRole('tab', { name: 'Users' }).click();
  await expect(page.getByTestId('admin-users')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test('an upload goes on while the other tab shows', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, 'archipelago');
  const release = server.hold('POST /api/admin/apworlds');
  const section = page.getByTestId('admin-apworlds');
  await pick(page, () => section.getByTestId('admin-apworlds-upload').getByRole('button').click(), [
    apworld('newgame.apworld'),
  ]);
  await expect.poll(() => changes(server)).toEqual(['POST /api/admin/apworlds']);
  await page.getByRole('tab', { name: 'Session Management' }).click();
  await expect(page.getByTestId('session-state')).toBeVisible();
  release();
  await page.getByRole('tab', { name: 'General' }).click();
  await expect(section.getByTestId('admin-apworld-chip').filter({ hasText: 'Newgame' })).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

for (const theme of ['randogeddon', 'nes']) {
  test(`fits a phone, nothing wider than the page: ${theme}`, async ({ page }) => {
    const errors = problems(page);
    await page.setViewportSize({ width: 400, height: 860 });
    await open(page, 'users', (s) => (s.me = JSON.stringify({ ...JSON.parse(s.me), theme, language: 'de' })));
    await expect(page.locator('html')).toHaveAttribute('data-theme', theme);
    const tabs = page.getByRole('tablist', { name: 'Allgemein' }).getByRole('tab');
    for (const [at, card] of Object.values(CARDS).entries()) {
      await tabs.nth(at).click();
      await expect(page.getByTestId(card)).toBeVisible();
      const over = await page.getByTestId('manage').evaluate((el) =>
        [...el.querySelectorAll('button, input, h2, h3, .label')]
          .filter((part) => part.getBoundingClientRect().right > document.documentElement.clientWidth)
          .map((part) => part.textContent),
      );
      expect(over, card).toEqual([]);
    }
    expect(unexpected(errors)).toEqual([]);
  });
}

test('invites an address with a suggested name; the list and the panel are asked again', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  // The panel's sessions only once they were shown
  await page.getByRole('tab', { name: 'Session Management' }).click();
  await expect(page.getByTestId('session-state')).toBeVisible();
  await page.getByRole('tab', { name: 'General' }).click();
  const users = page.getByTestId('admin-users');
  const invite = page.getByTestId('admin-invite').getByRole('button');
  await expect(invite).toBeDisabled();
  await users.getByRole('textbox', { name: 'E-mail address' }).fill('newbie@example.org');
  await users.getByRole('textbox', { name: 'Suggested name' }).fill('Newbie');
  const lists = server.calls.filter((c) => c.path === '/api/manage').length;
  await invite.click();
  await expect
    .poll(() => server.bodies('POST /api/admin/users'))
    .toEqual([{ email: 'newbie@example.org', suggestedName: 'Newbie' }]);
  await expect(page.getByTestId('admin-invite-said')).toHaveText(
    'Invited newbie@example.org: the link works for 7 days.',
  );
  await expect(page.getByTestId('admin-user')).toHaveCount(5);
  await expect(users.getByRole('textbox', { name: 'E-mail address' })).toHaveValue('');
  await expect.poll(() => server.calls.filter((c) => c.path === '/api/manage').length).toBeGreaterThan(lists);
  expect(unexpected(errors)).toEqual([]);
});

test("an account's panel: a time-out for a chosen time with a reason, then letting it in", async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  await page.getByTestId('admin-user').filter({ hasText: 'Bob' }).click();
  const panel = page.getByTestId('admin-user-panel');
  await expect(panel.getByTestId('admin-user-fact').filter({ hasText: 'u-bob' })).toBeVisible();
  await panel.getByRole('textbox', { name: 'Reason (optional; shown to them)' }).fill('Spamming the chat');
  await panel.getByTestId('admin-time-out-choice').click();
  await page.getByRole('option', { name: '1 week' }).click();
  await panel.getByTestId('admin-time-out').getByRole('button').click();
  await expect
    .poll(() => server.bodies('POST /api/admin/users/u-bob/block'))
    .toEqual([{ timeOut: '7d', reason: 'Spamming the chat' }]);
  await expect(panel.getByTestId('admin-user-said')).toHaveText('Bob is timed out and was told by mail.');
  await panel.getByTestId('admin-let-in').getByRole('button').click();
  await expect
    .poll(() => changes(server))
    .toEqual(['POST /api/admin/users/u-bob/block', 'DELETE /api/admin/users/u-bob/block']);
  await expect(panel.getByTestId('admin-user-said')).toHaveText('Bob can log in again and was told by mail.');
  await expect(panel.getByTestId('admin-time-out')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test("an account's own limit, saved, and the default again", async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  await page.getByTestId('admin-user').filter({ hasText: 'Testplayer' }).click();
  const panel = page.getByTestId('admin-user-panel');
  const field = panel.getByTestId('admin-own-limit-field');
  const save = panel.getByTestId('admin-own-limit-save').getByRole('button');
  await expect(field).toHaveValue('2');
  await expect(save).toBeDisabled();
  await field.fill('3');
  await expect(save).toBeEnabled();
  await save.click();
  await expect.poll(() => server.bodies('PUT /api/admin/users/u-testplayer/session-limit')).toEqual([{ limit: 3 }]);
  await expect(panel.getByTestId('admin-user-said')).toHaveText('Saved for Testplayer.');
  await panel.getByTestId('admin-use-default').getByRole('button').click();
  await expect
    .poll(() => server.bodies('PUT /api/admin/users/u-testplayer/session-limit'))
    .toEqual([{ limit: 3 }, {}]);
  await expect(panel.getByTestId('admin-use-default')).toHaveCount(0);
  await expect(field).toHaveValue('');
  expect(unexpected(errors)).toEqual([]);
});

test('deletes an account after its question; a cancelled one sends nothing', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  await page.getByTestId('admin-user').filter({ hasText: 'Bob' }).click();
  const panel = page.getByTestId('admin-user-panel');
  await panel.getByTestId('admin-delete').getByRole('button').click();
  await expect(panel).toContainText('Really delete Bob?');
  await panel.getByTestId('admin-delete-cancel').getByRole('button').click();
  await expect(panel.getByTestId('admin-delete-now')).toHaveCount(0);
  expect(changes(server)).toEqual([]);
  await panel.getByTestId('admin-delete').getByRole('button').click();
  await panel.getByTestId('admin-delete-now').getByRole('button').click();
  await expect.poll(() => server.bodies('POST /api/admin/users/u-bob/delete')).toEqual([{}]);
  await expect(panel).toHaveCount(0);
  await expect(page.getByTestId('admin-user')).toHaveCount(3);
  expect(unexpected(errors)).toEqual([]);
});

test("an invited account's link again, or to another address", async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  await page.getByTestId('admin-user').filter({ hasText: 'newcomer@example.org' }).click();
  const panel = page.getByTestId('admin-user-panel');
  // Never an Administrator's actions for it, no own limit: it has no account yet
  await expect(panel.getByTestId('admin-own-limit')).toHaveCount(0);
  await panel.getByTestId('admin-send-again').getByRole('button').click();
  await expect.poll(() => server.bodies('POST /api/admin/users/u-invited/invite')).toEqual([null]);
  await expect(panel.getByTestId('admin-user-said')).toHaveText(
    'A new link went to newcomer@example.org; the old one stops working.',
  );
  await panel.getByTestId('admin-other-address').getByRole('button').click();
  const send = panel.getByTestId('admin-send-there').getByRole('button');
  await expect(send).toBeDisabled();
  await panel.getByRole('textbox', { name: 'E-mail address' }).fill('later@example.org');
  await send.click();
  await expect
    .poll(() => server.bodies('PUT /api/admin/users/u-invited/email'))
    .toEqual([{ email: 'later@example.org' }]);
  await expect(panel.getByTestId('admin-user-said')).toHaveText('A new link went to later@example.org.');
  await expect(panel.getByTestId('admin-send-there')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test("a session of an account's opens its dashboard", async ({ page }) => {
  const errors = problems(page);
  await open(page);
  await page.getByTestId('admin-user').filter({ hasText: 'Bob' }).click();
  await page.getByTestId('admin-user-session').filter({ hasText: 'Testrun' }).click();
  await expect(page.getByTestId('admin-user-panel')).toHaveCount(0);
  await expect(page).not.toHaveURL(/#\/manage/);
  await expect(page).toHaveURL(/Testrun/);
  expect(unexpected(errors)).toEqual([]);
});

test('the settings for everyone: saved once changed, the arrow keys step, a field out of range stops it', async ({
  page,
}) => {
  const errors = problems(page);
  const server = await open(page, 'server');
  const save = page.getByTestId('admin-settings-save').getByRole('button');
  await expect(page.getByTestId('admin-game-servers')).toHaveValue('8');
  await expect(page.getByTestId('admin-watch')).toHaveValue('');
  await expect(save).toBeDisabled();
  await page.getByTestId('admin-game-servers').fill('0');
  await expect(page.getByTestId('admin-settings-problem')).toBeVisible();
  await expect(save).toBeDisabled();
  await page.getByTestId('admin-game-servers').fill('12');
  await page.getByTestId('admin-per-user').focus();
  await page.keyboard.press('ArrowUp');
  await expect(page.getByTestId('admin-per-user')).toHaveValue('2');
  await save.click();
  await expect
    .poll(() => server.bodies('PUT /api/admin/settings'))
    .toEqual([{ sessionsPerUser: 2, gameServers: 12, idleMinutes: 30, minecraftIdleMinutes: 5, watchStreams: 0 }]);
  await expect(page.getByTestId('admin-settings-said')).toHaveText('Saved.');
  await expect(save).toBeDisabled();
  expect(unexpected(errors)).toEqual([]);
});

test('the settings wait while they are saved, and say why they were refused', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, 'server', (s) => s.on('PUT /api/admin/settings', REFUSED));
  const save = page.getByTestId('admin-settings-save').getByRole('button');
  await page.getByTestId('admin-idle').fill('45');
  const release = server.hold('PUT /api/admin/settings');
  await save.click();
  await expect.poll(() => changes(server)).toEqual(['PUT /api/admin/settings']);
  await expect(save).toBeDisabled();
  release();
  await expect(page.getByTestId('admin-settings-said')).toHaveText('Not now.');
  await expect(save).toBeEnabled();
  expect(unexpected(errors)).toEqual([]);
});

test('uploads APWorlds together; one that would replace a file is asked about, skipped or replaced', async ({
  page,
}) => {
  const errors = problems(page);
  const server = await open(page, 'archipelago');
  const section = page.getByTestId('admin-apworlds');
  await expect(section.getByTestId('admin-apworld-chip')).toHaveCount(4);
  const upload = () => section.getByTestId('admin-apworlds-upload').getByRole('button').click();
  await pick(page, upload, [apworld('newgame.apworld'), apworld('testgame.apworld')]);
  await expect
    .poll(() => server.bodies('POST /api/admin/apworlds'))
    .toEqual([
      {
        release: '0.6.2',
        files: [
          { fileName: 'newgame.apworld', base64: base64('newgame.apworld') },
          { fileName: 'testgame.apworld', base64: base64('testgame.apworld') },
        ],
        replace: false,
      },
    ]);
  const question = section.getByTestId('admin-apworlds-question');
  await expect(question).toContainText('testgame.apworld');
  await expect(section.locator('[data-state="ASKING"]')).toHaveCount(1);
  await question.getByTestId('admin-apworlds-skip').getByRole('button').click();
  await expect(section.locator('[data-state="SKIPPED"]')).toHaveCount(1);
  await expect(section.locator('[data-state="ADDED"]')).toHaveCount(1);
  expect(server.bodies('POST /api/admin/apworlds')).toHaveLength(1);
  await expect(section.getByTestId('admin-apworld-chip').filter({ hasText: 'Newgame' })).toBeVisible();
  // What it said stays until cleared
  await section.getByTestId('admin-apworlds-clear').getByRole('button').click();
  await expect(section.getByTestId('admin-upload-pill')).toHaveCount(0);

  await pick(page, upload, [apworld('testgame.apworld')]);
  await question.getByTestId('admin-apworlds-replace').getByRole('button').click();
  await expect.poll(() => server.bodies('POST /api/admin/apworlds').length).toBe(3);
  expect(server.bodies('POST /api/admin/apworlds')[2]).toEqual({
    release: '0.6.2',
    files: [{ fileName: 'testgame.apworld', base64: base64('testgame.apworld') }],
    replace: true,
  });
  await expect(section.locator('[data-state="ADDED"]')).toHaveCount(1);
  expect(unexpected(errors)).toEqual([]);
});

test('removes picked APWorlds after their question, and tries another release file', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, 'archipelago');
  const section = page.getByTestId('admin-apworlds');
  await section.getByTestId('admin-apworlds-remove-some').getByRole('button').click();
  const count = section.getByTestId('admin-apworlds-remove-count').getByRole('button');
  await expect(count).toBeDisabled();
  await section.getByRole('checkbox', { name: /Testgame/ }).click();
  await expect(count).toHaveText('Remove (1)');
  await count.click();
  await section.getByTestId('admin-apworlds-remove-cancel').getByRole('button').click();
  expect(changes(server)).toEqual([]);
  await count.click();
  await section.getByTestId('admin-apworlds-yes-remove').getByRole('button').click();
  await expect
    .poll(() => server.bodies('POST /api/admin/apworlds/remove'))
    .toEqual([{ release: '0.6.2', files: ['testgame.apworld'], versions: [] }]);
  await expect(section.getByTestId('admin-apworlds-said')).toContainText('testgame.apworld');
  await expect(section.getByTestId('admin-apworld-chip').filter({ hasText: 'Testgame' })).toHaveCount(0);

  const release = server.hold('POST /api/admin/apworlds/try');
  await section.getByTestId('admin-apworld-try').getByRole('button').click();
  await expect(section.getByTestId('admin-apworlds-busy')).toContainText('oldgame.apworld');
  await expect(section.getByTestId('admin-apworld-try')).toHaveCount(0);
  release();
  await expect
    .poll(() => server.bodies('POST /api/admin/apworlds/try'))
    .toEqual([{ release: '0.6.2', from: '0.6.1', file: 'oldgame.apworld' }]);
  await expect(section.getByTestId('admin-apworlds-said')).toContainText('Oldgame');
  expect(unexpected(errors)).toEqual([]);
});

test('lists the older APWorld versions; an unused one goes after its question', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, 'archipelago');
  const older = page.getByTestId('admin-apworld-older');
  await expect(older).toHaveText([
    /Testgame 1\.1\.0 20.* · used by friday-chaos, morning-run\s*$/,
    /handmade\.apworld \(a0a0a0a\) 4.* · unused\s+delete$/,
  ]);
  await older.getByTestId('admin-apworld-delete-older').getByRole('button').click();
  await expect(page.getByTestId('admin-apworld-delete')).toContainText('Delete handmade.apworld (a0a0a0a) for good?');
  expect(changes(server)).toEqual([]);
  await page.getByTestId('admin-apworld-delete-yes').click();
  await expect
    .poll(() => server.bodies('POST /api/admin/apworlds/remove'))
    .toEqual([{ release: '0.6.2', files: [], versions: ['a0'.repeat(32)] }]);
  await expect(page.getByTestId('admin-apworlds-said')).toContainText('handmade.apworld (a0a0a0a) removed');
  expect(unexpected(errors)).toEqual([]);
});

test('uploads a game icon compacted to 128 px, a small one as it is; removes one after its question', async ({
  page,
}) => {
  const errors = problems(page);
  const server = await open(page, 'icons');
  const section = page.getByTestId('admin-game-icons');
  const icons = () => server.calls.filter((c) => c.path === '/api/gameicons').length;
  const before = icons();
  const large = png(256, 128, () => [200, 40, 40]);
  const missing = section.getByTestId('admin-game-icon-missing').filter({ hasText: 'Super Metroid' });
  await pick(page, () => missing.getByRole('button').click(), [
    { name: 'metroid.png', mimeType: 'image/png', buffer: large },
  ]);
  await expect.poll(() => server.bodies('POST /api/admin/gameicons').length).toBe(1);
  const sent = server.bodies('POST /api/admin/gameicons')[0] as { game: string; base64: string };
  expect(sent.game).toBe('Super Metroid');
  expect(pngSize(sent.base64)).toEqual([128, 64]);
  await expect(section.getByTestId('admin-game-icons-said')).toHaveText('The icon of Super Metroid is taken');
  await expect(section.getByTestId('admin-game-icon')).toHaveCount(2);
  // Every chip on the page asks for the icons again
  await expect.poll(icons).toBeGreaterThan(before);

  const small = png(32, 32, () => [40, 200, 40]);
  await section.getByRole('textbox', { name: "The game's name, as the sessions have it" }).fill('Testgame');
  await pick(page, () => section.getByTestId('admin-game-icon-other-upload').getByRole('button').click(), [
    { name: 'testgame.png', mimeType: 'image/png', buffer: small },
  ]);
  await expect.poll(() => server.bodies('POST /api/admin/gameicons').length).toBe(2);
  expect(server.bodies('POST /api/admin/gameicons')[1]).toEqual({ game: 'Testgame', base64: small.toString('base64') });
  await expect(section.getByRole('textbox', { name: "The game's name, as the sessions have it" })).toHaveValue('');

  const row = section.getByTestId('admin-game-icon').filter({ hasText: 'Hollow Knight' });
  await row.getByTestId('admin-game-icon-remove').getByRole('button').click();
  await section.getByTestId('admin-game-icons-cancel').getByRole('button').click();
  expect(server.bodies('POST /api/admin/gameicons/remove')).toEqual([]);
  await row.getByTestId('admin-game-icon-remove').getByRole('button').click();
  await section.getByTestId('admin-game-icons-yes-remove').getByRole('button').click();
  await expect.poll(() => server.bodies('POST /api/admin/gameicons/remove')).toEqual([{ game: 'Hollow Knight' }]);
  await expect(section.getByTestId('admin-game-icons-said')).toHaveText('The icon of Hollow Knight is removed');
  expect(unexpected(errors)).toEqual([]);
});

test('a file that is no picture is not sent as a game icon', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, 'icons');
  const section = page.getByTestId('admin-game-icons');
  const missing = section.getByTestId('admin-game-icon-missing').filter({ hasText: 'Ocarina of Time' });
  await pick(page, () => missing.getByRole('button').click(), [
    { name: 'notes.png', mimeType: 'image/png', buffer: madeUp('notes.png') },
  ]);
  await expect(section.getByTestId('admin-game-icons-said')).toHaveText(
    "The icon of Ocarina of Time was not taken: The browser can't read it as an image",
  );
  expect(server.bodies('POST /api/admin/gameicons')).toEqual([]);
  expect(unexpected(errors)).toEqual([]);
});

test("uploads a tracker pack (one already there asked first), sets a pack's game and use, deletes one", async ({
  page,
}) => {
  const errors = problems(page);
  const server = await open(page, 'packs');
  const section = page.getByTestId('admin-packs');
  const zip = { name: 'testpack-1.0.0.zip', mimeType: 'application/zip', buffer: madeUp('testpack-1.0.0.zip') };
  await pick(page, () => page.getByTestId('admin-packs-upload').getByRole('button').click(), [zip]);
  const question = section.getByTestId('admin-packs-question');
  await expect(question).toContainText('Testpack');
  await question.getByTestId('admin-packs-replace').getByRole('button').click();
  await expect
    .poll(() => server.bodies('POST /api/admin/trackerpacks'))
    .toEqual([
      { fileName: zip.name, base64: base64(zip.name), replace: false },
      { fileName: zip.name, base64: base64(zip.name), replace: true },
    ]);
  await expect(section.locator('[data-state="ADDED"]')).toHaveCount(1);

  const metroid = section.getByTestId('admin-pack').filter({ hasText: 'Metroid Pack' });
  await metroid.getByTestId('admin-pack-game').click();
  await page.getByRole('option', { name: 'Hollow Knight' }).click();
  await expect
    .poll(() => server.bodies('PUT /api/admin/trackerpacks/metroidpack-0.3'))
    .toEqual([{ game: 'Hollow Knight', variant: '', inUse: false }]);
  await metroid.getByTestId('admin-pack-in-use').getByText('in use').click();
  await expect
    .poll(() => server.bodies('PUT /api/admin/trackerpacks/metroidpack-0.3'))
    .toEqual([
      { game: 'Hollow Knight', variant: '', inUse: false },
      { game: 'Hollow Knight', variant: '', inUse: true },
    ]);

  const testpack = section.getByTestId('admin-pack').filter({ hasText: 'Testpack' });
  await testpack.getByTestId('admin-pack-delete').getByRole('button').click();
  await testpack.getByTestId('admin-pack-delete-question').getByRole('button', { name: 'Cancel' }).click();
  expect(server.calls.filter((c) => c.method === 'DELETE')).toEqual([]);
  await testpack.getByTestId('admin-pack-delete').getByRole('button').click();
  await testpack.getByTestId('admin-pack-delete-question-yes').getByRole('button').click();
  await expect
    .poll(() => changes(server).filter((change) => change.startsWith('DELETE')))
    .toEqual(['DELETE /api/admin/trackerpacks/testpack-1.0.0']);
  await expect(section.getByTestId('admin-pack')).toHaveCount(1);
  expect(unexpected(errors)).toEqual([]);
});
