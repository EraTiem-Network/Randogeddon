// The Session-Management panel's actions in a real browser against a made-up server, each with the request it sends
// (method, path, body): a running session's (pause asked first, delete asked first, an Administrator's Keep running),
// its game server's (start, stop and restart asked first) and its console's (with its history); people given a part by
// name or address, another part, theirs taken; the share link; a slot's players, Open to all and Hosted (asked once on,
// twice off), Save red and asked when someone loses it, an address invited from its picker; the spoiler log's run tried
// again, the logic built again, the Minecraft servers' buttons (Host here an Administrator's only); the finished
// sessions' reopen, auto-deletion and delete. A cancelled question sends nothing, a button waits while its request
// goes, a refusal's words show; no errors.
import { expect, test, type Page } from '@playwright/test';
import { fixture, problems, serve, unexpected, type FakeServer } from './server.ts';

const SESSION = '/api/sessions/Testrun';
const REFUSED = { status: 409, body: JSON.stringify({ message: 'Not now.' }) };

/** The requests that change a session (not `GET`), as `METHOD /path`. */
const changes = (server: FakeServer) =>
  server.calls
    .filter((c) => c.method !== 'GET' && /^\/api\/(sessions|admin)\//.test(c.path))
    .map((c) => `${c.method} ${c.path}`);

/** The panel with its first session's state shown. */
async function open(page: Page, setup: (server: FakeServer) => void = () => {}): Promise<FakeServer> {
  const server = await serve(page, setup);
  await page.goto('./#/manage');
  await expect(page.getByTestId('session-sentence').or(page.getByTestId('session-actions'))).toBeVisible();
  return server;
}

test('pauses a running session after its question, then asks for it and the list again', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  const finish = page.getByTestId('session-finish');
  await expect(finish).toHaveText('Pause session');
  // Cancelled: nothing sent
  await finish.click();
  const question = page.getByTestId('session-finish-confirm');
  await expect(question).toBeVisible();
  await question.getByRole('button', { name: 'Cancel' }).click();
  await expect(question).toHaveCount(0);
  // Escape cancels too, from the question's own focus
  await finish.click();
  await expect(question).toBeFocused();
  await page.keyboard.press('Escape');
  await expect(question).toHaveCount(0);
  expect(changes(server)).toEqual([]);
  // Yes: sent, then the session's view and the panel's list asked for again
  const views = server.calls.filter((c) => c.path === `${SESSION}/manage`).length;
  const lists = server.calls.filter((c) => c.path === '/api/manage').length;
  await finish.click();
  await page.getByTestId('session-finish-confirm-yes').getByRole('button').click();
  await expect.poll(() => changes(server)).toEqual([`POST ${SESSION}/manage/finish`]);
  await expect.poll(() => server.calls.filter((c) => c.path === `${SESSION}/manage`).length).toBeGreaterThan(views);
  await expect.poll(() => server.calls.filter((c) => c.path === '/api/manage').length).toBeGreaterThan(lists);
  expect(unexpected(errors)).toEqual([]);
});

test("waits while a session's action goes, and says why it was refused", async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, (s) => s.on(`POST ${SESSION}/manage/finish`, REFUSED));
  const release = server.hold(`POST ${SESSION}/manage/finish`);
  await page.getByTestId('session-finish').click();
  await expect(page.getByTestId('session-finish-confirm')).toBeFocused();
  await page.keyboard.press('Enter');
  await expect.poll(() => changes(server)).toEqual([`POST ${SESSION}/manage/finish`]);
  // One at a time: every button of the line waits
  await expect(page.getByTestId('session-finish').getByRole('button')).toBeDisabled();
  await expect(page.getByTestId('session-delete').getByRole('button')).toBeDisabled();
  release();
  await expect(page.getByTestId('session-problem')).toHaveText('Not now.');
  await expect(page.getByTestId('session-delete').getByRole('button')).toBeEnabled();
  expect(unexpected(errors)).toEqual([]);
});

test('deletes a running session after its question', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  await page.getByTestId('session-delete').click();
  const question = page.getByTestId('session-delete-confirm');
  await expect(question).toContainText('Delete');
  await question.getByRole('button', { name: 'Cancel' }).click();
  expect(changes(server)).toEqual([]);
  await page.getByTestId('session-delete').click();
  await page.getByTestId('session-delete-confirm-yes').getByRole('button').click();
  await expect.poll(() => changes(server)).toEqual([`DELETE ${SESSION}/manage`]);
  expect(unexpected(errors)).toEqual([]);
});

test('changes how many hints of their own players pick', async ({ page }) => {
  const server = await open(page, (s) => {
    const view = JSON.parse(s.manageSession);
    view.session.options = { ...view.session.options, pointHints: false, hintPicks: 2 };
    s.manageSession = JSON.stringify(view);
    s.on('PUT /api/sessions/Testrun/manage/hint-picks', { status: 204 });
  });
  const picks = page.getByTestId('session-hint-picks');
  await expect(picks.getByRole('textbox')).toHaveValue('2');
  await picks.getByRole('textbox').fill('4');
  await picks.getByRole('button', { name: 'Save' }).click();
  await expect
    .poll(() => server.bodies('PUT /api/sessions/Testrun/manage/hint-picks'))
    .toEqual([{ count: 4 }]);
});

test("keeps an Administrator's session's game server running; nobody else sees it", async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, (s) => {
    s.me = JSON.stringify({ ...JSON.parse(s.me), administrator: true });
  });
  const check = page.getByTestId('session-keep-running');
  await expect(check.getByRole('checkbox')).not.toBeChecked();
  await check.locator('label').click();
  await expect.poll(() => server.bodies('PUT /api/admin/sessions/Testrun/keep-running')).toEqual([
    { keepRunning: true },
  ]);
  // Shown as saved: the session's view says it doesn't (yet)
  await expect(check.getByRole('checkbox')).not.toBeChecked();
  expect(unexpected(errors)).toEqual([]);
});

test('starts, stops and restarts the game server, stop and restart after a question', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, (s) => s.on(`POST ${SESSION}/manage/server/stop`, REFUSED));
  await expect(page.getByTestId('game-server-state')).toHaveText('running');
  // Running: no start
  await expect(page.getByTestId('server-start').getByRole('button')).toBeDisabled();
  await page.getByTestId('server-stop').click();
  const question = page.getByTestId('server-confirm');
  await expect(question).toContainText('Every player is disconnected.');
  await question.getByRole('button', { name: 'Cancel' }).click();
  expect(changes(server)).toEqual([]);
  await page.getByTestId('server-stop').click();
  await page.getByTestId('server-confirm-yes').getByRole('button').click();
  await expect(page.getByTestId('server-problem')).toHaveText('Not now.');
  await page.getByTestId('server-restart').click();
  await expect(page.getByTestId('server-confirm-yes')).toHaveText('Yes, restart');
  await page.getByTestId('server-confirm-yes').getByRole('button').click();
  await expect
    .poll(() => changes(server))
    .toEqual([`POST ${SESSION}/manage/server/stop`, `POST ${SESSION}/manage/server/restart`]);
  await expect(page.getByTestId('server-problem')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('sends console lines, one at a time, and walks back through them', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  await page.goto('./#/manage/Testrun/logs');
  const line = page.getByTestId('console-line').getByRole('textbox');
  await line.fill('/players');
  await line.press('Enter');
  await expect.poll(() => server.bodies(`POST ${SESSION}/manage/command`)).toEqual([{ line: '/players' }]);
  await expect(line).toHaveValue('');
  const release = server.hold(`POST ${SESSION}/manage/command`);
  await line.fill('/status');
  await page.getByTestId('console-send').click();
  await expect(page.getByTestId('console-send').getByRole('button')).toBeDisabled();
  release();
  await expect(page.getByTestId('console-send').getByRole('button')).toBeEnabled();
  await line.press('ArrowUp');
  await expect(line).toHaveValue('/status');
  await line.press('ArrowUp');
  await expect(line).toHaveValue('/players');
  await line.press('ArrowDown');
  await line.press('ArrowDown');
  await expect(line).toHaveValue('');
  expect(server.bodies(`POST ${SESSION}/manage/command`)).toEqual([{ line: '/players' }, { line: '/status' }]);
  expect(unexpected(errors)).toEqual([]);
});

test('gives someone a part by name or by address, changes and takes it', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  const people = page.getByTestId('people');
  await expect(people.getByTestId('person')).toHaveCount(5);
  // Support for Eve, an account
  await page.getByTestId('person-role').click();
  await page.getByRole('option', { name: 'Support' }).click();
  await page.getByTestId('person-pick').click();
  await page.getByRole('option', { name: 'Eve' }).click();
  await page.getByTestId('person-add').click();
  await expect(page.getByTestId('person-said')).toHaveText('Eve is support now.');
  await expect(people.getByTestId('person')).toHaveCount(6);
  // A new address: an invitation
  await page.getByTestId('person-address').getByRole('textbox').fill(' new@Example.org ');
  await expect(page.getByTestId('person-add')).toHaveText('Invite');
  await page.getByTestId('person-add').click();
  await expect(page.getByTestId('person-said')).toContainText('Invited new@example.org as support');
  expect(server.bodies(`POST ${SESSION}/people`)).toEqual([
    { role: 'support', userId: 'u-eve' },
    { role: 'support', email: 'new@example.org' },
  ]);
  // Carol: another part, then hers taken (asked first)
  await people.getByTestId('person').filter({ hasText: 'Carol' }).click();
  const panel = page.getByTestId('person-panel');
  await expect(panel.getByTestId('person-make-support')).toHaveCount(0);
  await panel.getByTestId('person-make-watcher').click();
  await expect.poll(() => server.bodies(`PUT ${SESSION}/people/u-carol`)).toEqual([{ role: 'watcher' }]);
  await panel.getByTestId('person-remove').click();
  await panel.getByRole('button', { name: 'Cancel' }).click();
  expect(changes(server).filter((c) => c.startsWith('DELETE'))).toEqual([]);
  await panel.getByTestId('person-remove').click();
  await panel.getByTestId('person-remove-yes').getByRole('button').click();
  await expect.poll(() => changes(server)).toContain(`DELETE ${SESSION}/people/u-carol`);
  // Gone from the list: the panel closes
  await expect(panel).toHaveCount(0);
  // The only Session-Manager: nothing to change
  await people.getByTestId('person').filter({ hasText: 'Alice' }).click();
  await expect(page.getByTestId('person-parts')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test("changes the share link in the panel's people", async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  const share = page.getByTestId('people').getByTestId('share-link');
  await share.getByTestId('share-make').click();
  await expect(share.getByTestId('share-url')).toBeVisible();
  await share.getByTestId('share-off').click();
  await share.getByTestId('share-off-yes').getByRole('button').click();
  await expect
    .poll(() => changes(server))
    .toEqual([`POST ${SESSION}/share`, `DELETE ${SESSION}/share`]);
  expect(unexpected(errors)).toEqual([]);
});

test("saves a slot's players, red and asked first when someone loses it", async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  const slot = page.getByTestId('slot');
  await page.getByTestId('slot-pick').click();
  await page.getByRole('option', { name: 'Bob' }).click();
  await expect(slot.getByTestId('slot-save')).toHaveCount(0);
  // Bob taken off: he loses it
  await slot.getByTestId('user-chip').filter({ hasText: 'Bob' }).getByRole('button', { name: 'Remove Bob' }).click();
  await slot.getByTestId('slot-save').click();
  const question = page.getByTestId('slot-loses-confirm');
  await question.getByRole('button', { name: 'Cancel' }).click();
  expect(changes(server)).toEqual([]);
  await slot.getByTestId('slot-save').click();
  await page.getByTestId('slot-loses-confirm-yes').getByRole('button').click();
  await expect
    .poll(() => server.bodies(`POST ${SESSION}/manage/slots/Bob`))
    .toEqual([{ userIds: ['u-erin'], open: false }]);
  expect(unexpected(errors)).toEqual([]);
});

test('adds a player from the picker, invites an address, and saves at once', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  const slot = page.getByTestId('slot');
  await expect(slot).toContainText('Alice');
  await slot.getByTestId('slot-picker').click();
  await page.getByRole('option', { name: 'Bob' }).click();
  await expect(slot.getByTestId('user-chip')).toHaveText(['Alice', 'Bob']);
  await slot.getByTestId('slot-picker').click();
  await page.locator('[popover]:popover-open').getByRole('textbox').fill('new@example.org');
  await page.getByRole('button', { name: 'Invite new@example.org' }).click();
  await expect(slot.getByTestId('user-chip')).toHaveText(['Alice', 'Bob', 'new@example.org (invited)']);
  expect(server.bodies(`POST ${SESSION}/manage/invite`)).toEqual([{ email: 'new@example.org' }]);
  // Nobody loses it: saved without a question
  await slot.getByTestId('slot-save').click();
  await expect
    .poll(() => server.bodies(`POST ${SESSION}/manage/slots/Alice`))
    .toEqual([{ userIds: ['u-alice', 'u-bob', 'u-invited-new@example.org'], open: false }]);
  expect(unexpected(errors)).toEqual([]);
});

test('makes a slot hosted after one question, no longer hosted after two', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  const slot = page.getByTestId('slot');
  await expect(slot).toContainText('Alice');
  await slot.getByTestId('slot-hosted').locator('label').click();
  const question = page.getByTestId('slot-hosted-confirm');
  await question.getByRole('button', { name: 'Cancel' }).click();
  // Shown as saved until it is
  await expect(slot.getByTestId('slot-hosted').getByRole('checkbox')).not.toBeChecked();
  await slot.getByTestId('slot-hosted').locator('label').click();
  await page.getByTestId('slot-hosted-confirm-yes').getByRole('button').click();
  await expect
    .poll(() => server.bodies(`POST ${SESSION}/manage/slots/Alice`))
    .toEqual([{ userIds: ['u-alice'], open: false, hosted: true }]);
  // Off: twice
  await page.getByTestId('slot-pick').click();
  await page.getByRole('option', { name: 'Testplayer' }).click();
  await slot.getByTestId('slot-hosted').locator('label').click();
  await page.getByTestId('slot-hosted-confirm-yes').getByRole('button').click();
  await expect(question).toContainText('Sure?');
  expect(server.bodies(`POST ${SESSION}/manage/slots/Testplayer`)).toEqual([]);
  await page.getByTestId('slot-hosted-confirm-yes').getByRole('button').click();
  await expect
    .poll(() => server.bodies(`POST ${SESSION}/manage/slots/Testplayer`))
    .toEqual([{ userIds: [], open: true, hosted: false }]);
  expect(unexpected(errors)).toEqual([]);
});

test('tries a stopped run again and builds the logic again', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, (s) => {
    s.on(`GET ${SESSION}/manage/spoiler-run`, {
      status: 200,
      body: JSON.stringify({ progress: { level: 2, stopped: 'out of memory' } }),
    });
    s.on(`POST ${SESSION}/manage/logic/rebuild`, REFUSED);
  });
  // What went wrong there shows on its tab while another one is open
  const files = page.getByRole('tab', { name: 'Logic and files' });
  await expect(files).toHaveText('Logic and files 1');
  await files.click();
  await page.getByTestId('spoiler-retry').click();
  await page.getByTestId('logic-rebuild').click();
  await expect(page.getByTestId('logic-problem')).toHaveText('Not now.');
  expect(changes(server)).toEqual([`POST ${SESSION}/manage/spoiler-run/retry`, `POST ${SESSION}/manage/logic/rebuild`]);
  expect(unexpected(errors)).toEqual([]);
});

test("a Minecraft server's buttons: stop, then don't host here, why one was refused", async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, (s) => s.on(`POST ${SESSION}/manage/minecraft/Testplayer/stop`, REFUSED));
  await page.goto('./#/manage/Testrun/files');
  await page.getByTestId('minecraft-stop').click();
  await expect(page.getByTestId('minecraft-problem')).toHaveText('Not now.');
  await page.getByTestId('minecraft-dont_host').click();
  await expect(page.getByTestId('minecraft-problem')).toHaveCount(0);
  expect(server.bodies(`POST ${SESSION}/manage/minecraft/Testplayer/direct`)).toEqual([{ direct: false }]);
  expect(unexpected(errors)).toEqual([]);
});

/** The Minecraft server hosted elsewhere, asleep. */
const ELSEWHERE = JSON.stringify({
  ...JSON.parse(fixture('minecraft.json')),
  servers: [{ slot: 'Testplayer', status: 'asleep', direct: false }],
});

test('offers Host here to an Administrator', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, (s) => {
    s.me = JSON.stringify({ ...JSON.parse(s.me), administrator: true });
    s.on(`GET ${SESSION}/manage/minecraft`, { status: 200, body: ELSEWHERE });
  });
  await page.goto('./#/manage/Testrun/files');
  await page.getByTestId('minecraft-host_here').click();
  await expect
    .poll(() => server.bodies(`POST ${SESSION}/manage/minecraft/Testplayer/direct`))
    .toEqual([{ direct: true }]);
  expect(unexpected(errors)).toEqual([]);
});

test('offers a Session-Manager no Host here', async ({ page }) => {
  const errors = problems(page);
  await open(page, (s) => s.on(`GET ${SESSION}/manage/minecraft`, { status: 200, body: ELSEWHERE }));
  await page.goto('./#/manage/Testrun/files');
  await expect(page.getByTestId('minecraft-server')).toBeVisible();
  await expect(page.getByTestId('minecraft-host_here')).toHaveCount(0);
  await expect(page.getByTestId('minecraft-dont_host')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('reopens a finished session, switches its auto-deletion and deletes one, asked first', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  const [lastWeek, friday] = [
    page.getByTestId('past-session').filter({ hasText: 'Lastweekrun' }),
    page.getByTestId('past-session').filter({ hasText: 'Fridayrun' }),
  ];
  // Fridayrun was completed: no reopening
  await expect(friday.getByTestId('past-reopen')).toHaveCount(0);
  await lastWeek.getByTestId('past-reopen').click();
  await lastWeek.getByTestId('past-keep').click();
  await page.getByTestId('past-keep-confirm-yes').getByRole('button').click();
  await friday.getByTestId('past-delete').click();
  await page.getByTestId('past-delete-confirm').getByRole('button', { name: 'Cancel' }).click();
  await friday.getByTestId('past-delete').click();
  await page.getByTestId('past-delete-confirm-yes').getByRole('button').click();
  await expect
    .poll(() => changes(server))
    .toEqual([
      'POST /api/sessions/Lastweekrun/manage/reopen',
      'POST /api/sessions/Lastweekrun/manage/keep',
      'DELETE /api/sessions/Fridayrun/manage',
    ]);
  expect(server.bodies('POST /api/sessions/Lastweekrun/manage/keep')).toEqual([{ keep: false }]);
  expect(unexpected(errors)).toEqual([]);
});
