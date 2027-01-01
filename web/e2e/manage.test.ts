// The Session-Management panel in a real browser against a made-up server: as a Session-Manager (the session's state
// with its game server from its stream, people and a person's panel, the slots, the spoiler log's run, the logic, the
// Minecraft servers, the files, the logs' tabs newest first with their search); as an Administrator (the logs only they
// may read); another session by the switch; the game server given up with why; support's view; the finished sessions
// with their overview and spoiler log; a running session's spoiler log asked first; to the panel and back without
// loading the app again. Its actions (manage-actions.test.ts): none here unless clicked; no errors.
import { expect, test, type Page } from '@playwright/test';
import { fixture, problems, serve, unexpected } from './server.ts';

const hash = (url: string) => new URL(url).hash;
/** One of the session's tabs. */
const tab = (page: Page, name: string) =>
  page.getByRole('tablist', { name: 'This session' }).getByRole('tab', { name });

test('changes nothing by itself, and has no new session for who may not create one', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/manage');
  await expect(page.getByTestId('manage-title')).toHaveText('Management panel');
  await expect(page.getByTestId('session-state')).toBeVisible();
  await expect(page.getByText('old management panel')).toHaveCount(0);
  await expect(page.getByRole('button', { name: 'New session', exact: true })).toHaveCount(0);
  // Nothing changes unless asked
  expect(server.calls.filter((c) => c.method !== 'GET' && /\/(manage|people|share|watchers)/.test(c.path))).toEqual([]);
  expect(unexpected(errors)).toEqual([]);
});

test('shows a session to its Session-Manager', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/manage');
  // The newest running session, its state and game server
  const state = page.getByTestId('session-state');
  await expect(state).toContainText('Live · 30.0%');
  await expect(state).toContainText('3 sessions running · 2 of 4 game servers in use');
  await expect(page.getByTestId('game-server-state')).toHaveText('running');
  await expect(page.getByTestId('game-server')).toContainText('seed file AP_12345678901234567890.zip');
  await expect(page.getByTestId('session-dashboard')).toBeVisible();
  // People: everyone as a pill, a person's panel
  const people = page.getByTestId('people');
  await expect(people.getByTestId('person')).toHaveCount(5);
  await expect(page.getByText('2 players · 1 Session-Manager', { exact: false })).toBeVisible();
  await people.getByTestId('person').filter({ hasText: 'Alice' }).click();
  const panel = page.getByTestId('person-panel');
  await expect(panel).toContainText('Alice-2');
  await expect(panel).toContainText('The session\'s only Session-Manager');
  await page.keyboard.press('Escape');
  await expect(panel).toHaveCount(0);
  await expect(people.getByTestId('share-line')).not.toHaveText('…');
  // The slots: one at a time, its players and how it is played
  const slot = page.getByTestId('slot');
  await expect(slot).toContainText('Alice');
  await page.getByTestId('slot-pick').click();
  await page.getByRole('option', { name: 'Bob' }).click();
  await expect(slot.getByTestId('user-chip')).toHaveText(['Bob', 'erin@example.org (invited)']);
  await page.getByTestId('slot-pick').click();
  await page.getByRole('option', { name: 'Testplayer' }).click();
  await expect(slot.getByTestId('user-chip')).toHaveCount(0);
  await expect(slot.getByTestId('slot-picker')).toHaveCount(0);
  await expect(slot.getByRole('checkbox')).toHaveCount(2);
  for (const check of await slot.getByRole('checkbox').all()) await expect(check).toBeChecked();
  // The sections that ask by themselves, and the files, in a tab of their own
  await tab(page, 'Logic and files').click();
  await expect(page).toHaveURL(/#\/manage\/Testrun\/files$/);
  await expect(people).toBeHidden();
  await expect(page.getByTestId('spoiler-run')).toContainText('working · 80 % CPU');
  await expect(page.getByTestId('logic-line')).toBeVisible();
  await expect(page.getByTestId('minecraft-server')).toContainText('Testplayer');
  await expect(page.getByTestId('patch-file')).toHaveCount(1);
  await expect(page.getByTestId('patch-file').getByRole('link')).toHaveAttribute('href', /\/files\//);
  await tab(page, 'Console and logs').click();
  await expect(page.getByTestId('console')).toBeVisible();
  // A Session-Manager: no Administrator's check, no Host here
  await expect(page.getByTestId('session-keep-running')).toHaveCount(0);
  await expect(page.getByTestId('minecraft-host_here')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('shows the logs as tabs, newest first, searchable; the Administrator’s too', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/manage/Testrun/logs');
  const logs = page.getByTestId('logs');
  // A Session-Manager: the game server's and the spoiler log's run
  await expect(logs.getByTestId('log-tab')).toHaveText(['Game server', 'Spoiler log']);
  await expect(logs.getByTestId('log-line')).toHaveCount(5);
  await expect(logs.getByTestId('log-line').first()).toContainText('Moon Pearl');
  await expect(logs.getByTestId('log-line').last()).toContainText('[gateway]');
  await logs.getByRole('textbox').fill('joined');
  await expect(logs.getByTestId('finding-count')).toHaveText('1 / 2');
  await expect(logs.locator('mark')).toHaveCount(2);
  await logs.getByTestId('finding-next').click();
  await expect(logs.getByTestId('finding-count')).toHaveText('2 / 2');
  await logs.getByTestId('log-tab').nth(1).click();
  await expect(logs.getByTestId('log-line').first()).toContainText('Calculating playthrough');
  expect(unexpected(errors)).toEqual([]);
});

test('shows an Administrator the logs only they may read', async ({ page }) => {
  const errors = problems(page);
  await serve(page, (s) => {
    s.me = JSON.stringify({ ...JSON.parse(s.me), administrator: true });
  });
  await page.goto('./#/manage');
  await expect(page.getByTestId('manage-title')).toHaveText('Management panel · Administrator');
  await tab(page, 'Console and logs').click();
  const logs = page.getByTestId('logs');
  await expect(logs.getByTestId('log-tab')).toHaveText([
    'Game server',
    'Spoiler log',
    'Logic',
    'Minecraft: Testplayer',
  ]);
  await logs.getByTestId('log-tab').filter({ hasText: 'Logic' }).click();
  await expect(logs.getByTestId('log-line').first()).toContainText('Logic built for 4 slots');
  await logs.getByTestId('log-tab').filter({ hasText: 'Testplayer' }).click();
  await expect(logs.getByTestId('log-line').first()).toContainText('Done');
  expect(unexpected(errors)).toEqual([]);
});

test('switches sessions, and says why a game server gave up', async ({ page }) => {
  const errors = problems(page);
  await serve(page, (s) => {
    s.serverState = fixture('server-state-failed.json');
  });
  await page.goto('./#/manage');
  await expect(page.getByTestId('game-server-state')).toHaveText('gave up (crashed again and again)');
  await expect(page.getByTestId('game-server-failed')).toContainText('Its last line says why: Notice (all)');
  await expect(page.getByTestId('game-server')).toContainText('last exit code 1 · 3 restarts after crashes');
  // Its tab stays with the next session
  await tab(page, 'Cheats').click();
  await page.getByTestId('manage-switch').click();
  await page.getByRole('option', { name: /Morningrun/ }).click();
  await expect.poll(() => hash(page.url())).toBe('#/manage/Morningrun/cheats');
  await expect(page.getByTestId('cheats')).toBeVisible();
  await expect(page.getByTestId('session-state')).toContainText('Live · 5.0%');
  await expect(page.getByTestId('game-server-state')).toHaveText('gave up (crashed again and again)');
  expect(unexpected(errors)).toEqual([]);
});

test('shows a supported session as its support sees it', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/manage/Helprun');
  const card = page.getByTestId('supported-session');
  await expect(card).toContainText('Help Run');
  await expect(card).toContainText('Support');
  await expect(card).toContainText('Helprun · 40.0% · 2 slots');
  await expect(page.getByTestId('session-state')).toHaveCount(0);
  await expect(page.getByTestId('spoiler-run')).toBeVisible();
  // Support's spoiler log's run: by its own path; its log here (no tabs)
  await expect(page.getByTestId('spoiler-run').getByTestId('log-line')).toHaveCount(2);
  // Support looks on at the run: no Try again
  await expect(page.getByTestId('spoiler-retry')).toHaveCount(0);
  // Who watches: support adds and takes away watchers and changes the share link
  const watchers = page.getByTestId('watchers');
  await expect(watchers.getByTestId('watcher')).not.toHaveCount(0);
  await expect(watchers.getByTestId('watcher-add')).toBeVisible();
  await expect(watchers.getByTestId('watcher-remove')).not.toHaveCount(0);
  await expect(watchers.getByTestId('share-make')).toBeVisible();
  await expect(page.getByTestId('console')).toHaveCount(0);
  await expect(page.getByTestId('people')).toHaveCount(0);
  await expect(page.getByRole('tablist', { name: 'This session' }).getByRole('tab')).toHaveText([
    'Watchers', 'Cheats', 'Blocked check',
  ]);
  await tab(page, 'Cheats').click();
  await expect(page.getByTestId('support-cheats')).toBeVisible();
  await expect(watchers).toBeHidden();
  expect(unexpected(errors)).toEqual([]);
});

test('lists the finished sessions with their overview and spoiler log', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/manage');
  const past = page.getByTestId('past-session');
  await expect(past).toHaveCount(2);
  await expect(past.first()).toContainText('Lastweekrun');
  await past.first().getByRole('button', { name: 'Lastweekrun' }).click();
  const overview = page.getByTestId('past-overview');
  // The percentage in the dialog's head
  await expect(page.getByRole('dialog')).toContainText('64.0%');
  await expect(overview).toContainText('Alice');
  await expect(overview).toContainText('Bob');
  await page.keyboard.press('Escape');
  await expect(overview).toHaveCount(0);
  // Finished: its spoiler log at once, and back to the panel
  await past.nth(1).getByTestId('past-spoiler').click();
  await expect.poll(() => hash(page.url())).toBe('#/manage/Fridayrun/spoiler');
  await expect(page.getByTestId('spoiler-question')).toHaveCount(0);
  await expect(page.getByTestId('placements')).toBeVisible();
  await page.getByTestId('spoiler-back').click();
  await expect.poll(() => hash(page.url())).toBe('#/manage/Fridayrun');
  // Not running any more: the newest running one's page
  await expect(page.getByTestId('session-state')).toContainText('Live · 30.0%');
  expect(server.calls.some((c) => c.method !== 'GET' && /\/(manage|people|spoiler)/.test(c.path))).toBe(false);
  expect(unexpected(errors)).toEqual([]);
});

test('asks before a running session’s spoiler log, then opens it without asking again', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/manage');
  await page.getByTestId('session-spoiler').click();
  await expect(page.getByTestId('spoiler-confirm')).toContainText('A full spoiler');
  await page.getByRole('button', { name: 'Cancel' }).click();
  await expect(page.getByTestId('spoiler-confirm')).toHaveCount(0);
  await page.getByTestId('session-spoiler').click();
  await page.getByTestId('spoiler-confirm-yes').getByRole('button').click();
  await expect.poll(() => hash(page.url())).toBe('#/manage/Testrun/spoiler');
  await expect(page.getByTestId('spoiler-question')).toHaveCount(0);
  await expect(page.getByTestId('placements')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test('goes from the dashboard to the panel and back without loading the app again', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  let loads = 0;
  page.on('request', (request) => {
    if (request.resourceType() === 'document') loads++;
  });
  await page.goto('./');
  await page.getByTestId('session-card').first().click();
  await expect.poll(() => hash(page.url())).toBe('#/Testrun');
  const before = server.calls.filter((c) => c.path === '/api/sessions').length;
  await page.getByTestId('hero-admin').click();
  await expect.poll(() => hash(page.url())).toBe('#/manage/Testrun');
  await expect(page.getByTestId('session-state')).toBeVisible();
  // The panel opened: the sessions asked for again
  await expect.poll(() => server.calls.filter((c) => c.path === '/api/sessions').length).toBeGreaterThan(before);
  await page.getByTestId('session-dashboard').click();
  await expect.poll(() => hash(page.url())).toBe('#/Testrun');
  await expect(page.getByTestId('hero-progress')).toBeVisible();
  await page.goBack();
  await expect(page.getByTestId('manage')).toBeVisible();
  await page.getByTestId('manage-back').click();
  await expect.poll(() => hash(page.url())).toBe('#/Testrun');
  expect(loads).toBe(1);
  expect(unexpected(errors)).toEqual([]);
});
