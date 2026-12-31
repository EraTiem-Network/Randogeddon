// A finished session's end in a real browser against a made-up server: the finishing animation by itself once in a
// browser, at once where the dashboard is open; the replay in its three views, moved by its timeline, played to the
// animation; a session whose slots are all done with checks left, one paused before (no animation); the share link's page; a replay that doesn't load
import { expect, test, type Page } from '@playwright/test';
import { DASHBOARD_SUMMARY, type FakeServer, fixture, problems, serve, unexpected } from './server.ts';

const SESSION = '/api/sessions/Testrun';
const TOKEN = 'Testtoken-0123456789';
const FINISHED = 1765886400000;

type Slot = Record<string, unknown> & { total: number; lock?: Record<string, unknown> };

function finished(percent = 100): string {
  const summary = JSON.parse(DASHBOARD_SUMMARY) as Record<string, unknown> & {
    totals: Record<string, unknown>;
    players: Slot[];
  };
  const players = summary.players.map((slot) =>
    percent < 100
      ? slot
      : {
          ...slot, checked: slot.total, percent: 100, status: 'complete', online: false,
          lock: slot.lock ? { ...slot.lock, unlocked: true } : null,
        },
  );
  const totals = { ...summary.totals, percent, checked: percent < 100 ? 60 : 200, goals: percent < 100 ? 0 : 4 };
  return JSON.stringify({
    ...summary, players, totals, connected: false, finishedAt: FINISHED, sessionRunningSince: null, version: 40,
  });
}

/** The dashboard of the session, `state` first and then `streamed`. */
async function open(page: Page, state: string, streamed = state): Promise<FakeServer> {
  const server = await serve(page, (s) => {
    s.on(`GET ${SESSION}/state`, { status: 200, body: state });
    s.on(`GET ${SESSION}/replay`, { status: 200, body: fixture('replay.json') });
    s.streamed = streamed;
  });
  await page.goto('./#/Testrun');
  return server;
}

test('an ended session shows its animation once, then its replay by a button', async ({ page }) => {
  const errors = problems(page);
  await open(page, finished());
  const finale = page.getByTestId('finale');
  await expect(finale).toBeVisible();
  await expect(finale).toContainText('Randogeddon survived');
  await expect(finale).toContainText('200 checks');
  await finale.getByRole('button', { name: 'Close' }).click();
  await expect(finale).toBeHidden();

  // Not again by itself, but by its button
  await page.reload();
  const banner = page.getByTestId('finish-banner');
  await expect(banner).toContainText('The session has ended');
  await expect(finale).toBeHidden();
  await banner.getByRole('button', { name: 'Finale' }).click();
  await finale.getByRole('button', { name: 'Watch the replay' }).click();
  await expect(finale).toBeHidden();
  await expect(page.getByTestId('replay-orbit')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.getByTestId('replay')).toBeHidden();
  expect(unexpected(errors)).toEqual([]);
});

test('the animation comes at once where the dashboard is open as the session ends', async ({ page }) => {
  let release = () => {};
  const released = new Promise<void>((done) => (release = done));
  await serve(page, (s) => {
    s.streamed = finished();
    s.release = released;
  });
  await page.goto('./#/Testrun');
  await expect(page.getByTestId('dashboard')).toContainText('Hollow Knight');
  await expect(page.getByTestId('finale')).toBeHidden();
  release();
  await expect(page.getByTestId('finale')).toBeVisible();
});

test('the replay has three views, its timeline moves it', async ({ page }) => {
  const errors = problems(page);
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await open(page, finished());
  await page.getByTestId('finale').getByRole('button', { name: 'Watch the replay' }).click();
  const replay = page.getByTestId('replay');
  await expect(replay).toContainText('Day 1 of 2');
  await replay.getByTestId('replay-play').click();
  await expect(replay.getByRole('button', { name: 'Play', exact: true })).toBeVisible();

  const timeline = replay.getByTestId('replay-position');
  await timeline.focus();
  await page.keyboard.press('Home');
  await replay.getByRole('tab', { name: 'Race' }).click();
  const lanes = replay.locator('.lane');
  await expect(lanes).toHaveCount(4);
  await expect(lanes.nth(3)).toContainText('Locked');
  await page.keyboard.press('Tab');
  await timeline.focus();
  await page.keyboard.press('End');
  await expect(lanes.nth(3)).toContainText('Goal');
  await expect(replay).toContainText('Day 2 of 2');
  // By the mouse too
  const box = (await timeline.boundingBox())!;
  await page.mouse.click(box.x + 12, box.y + box.height / 2);
  await expect(replay).toContainText('Day 1 of 2');
  await expect(lanes.nth(3)).toContainText('Locked');
  await page.keyboard.press('End');

  await replay.getByRole('tab', { name: 'Dashboard' }).click();
  const board = replay.getByTestId('replay-board');
  await expect(board).toContainText('Testplayer is unlocked');
  await expect(board).toContainText('Alice sent Morph Ball to Bob');
  await expect(board.locator('.person')).toHaveCount(3);
  // A jump to the end isn't its end: only what was played ends with the animation
  await expect(page.getByTestId('finale')).toBeHidden();
  await replay.getByTestId('replay-close').click();
  await expect(replay).toBeHidden();
  expect(unexpected(errors)).toEqual([]);
});

test('played to its end, the replay ends with the animation', async ({ page }) => {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await open(page, finished());
  await page.getByTestId('finale').getByRole('button', { name: 'Watch the replay' }).click();
  const replay = page.getByTestId('replay');
  await replay.getByRole('tab', { name: '1 min' }).click();
  await replay.getByTestId('replay-position').focus();
  await page.keyboard.press('End');
  await page.keyboard.press('ArrowLeft');
  await expect(page.getByTestId('finale')).toBeVisible();
  await expect(replay).toBeVisible();
});

test('every slot at its goal is enough for the animation, with checks left', async ({ page }) => {
  const summary = JSON.parse(finished()) as { totals: Record<string, unknown>; players: Slot[] };
  const players = summary.players.map((slot) => ({ ...slot, checked: slot.total - 5, percent: 80, status: 'goal' }));
  await open(page, JSON.stringify({ ...summary, players, totals: { ...summary.totals, percent: 90.2, checked: 180 } }));
  const finale = page.getByTestId('finale');
  await expect(finale).toContainText('180 checks');
  await finale.getByRole('button', { name: 'Close' }).click();
  await expect(page.getByTestId('finish-banner').getByRole('button', { name: 'Finale' })).toBeVisible();
});

test('a paused session has its replay, no animation', async ({ page }) => {
  await open(page, finished(30));
  const banner = page.getByTestId('finish-banner');
  await expect(banner).toContainText('The session is paused');
  await expect(banner.getByRole('button', { name: 'Finale' })).toHaveCount(0);
  await banner.getByRole('button', { name: 'Replay' }).click();
  await expect(page.getByTestId('replay-orbit')).toBeVisible();
  await expect(page.getByTestId('finale')).toBeHidden();
});

test('a replay that does not load says so and can be asked for again', async ({ page }) => {
  const server = await open(page, finished(30));
  server.on(`GET ${SESSION}/replay`, { status: 500 });
  await page.getByTestId('finish-banner').getByRole('button', { name: 'Replay' }).click();
  const replay = page.getByTestId('replay');
  await expect(replay).toContainText('The replay could not be loaded.');
  server.on(`GET ${SESSION}/replay`, { status: 200, body: fixture('replay.json') });
  await replay.getByRole('button', { name: 'Try again' }).click();
  await expect(replay.getByTestId('replay-orbit')).toBeVisible();
});

test('the share link has both too', async ({ page }) => {
  const errors = problems(page);
  await page.route('**/api/watch/**', (route) => {
    const path = new URL(route.request().url()).pathname.slice(`/api/watch/${TOKEN}`.length);
    const answer = { '/state': finished(), '/replay': fixture('replay.json'), '/events': fixture('events.json') }[path];
    if (path === '/stream') {
      return route.fulfill({
        status: 200, headers: { 'Content-Type': 'text/event-stream' }, body: `event: state\ndata: ${finished()}\n\n`,
      });
    }
    return route.fulfill({ status: answer ? 200 : 404, contentType: 'application/json', body: answer ?? '{}' });
  });
  await page.goto(`./#/watch/${TOKEN}`);
  const finale = page.getByTestId('finale');
  await expect(finale).toBeVisible();
  await finale.getByRole('button', { name: 'Close' }).click();
  const banner = page.getByTestId('finish-banner');
  await expect(banner.getByRole('button', { name: 'Spoiler log' })).toHaveCount(0);
  await banner.getByRole('button', { name: 'Replay' }).click();
  await expect(page.getByTestId('replay-orbit')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});
