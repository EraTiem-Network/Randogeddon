// A slot's moments (dashboard/Moments.svelte) in a real browser: told at once on an open page, by a banner and the
// row's effect, with reduced motion by the banner alone; at the next visit what happened meanwhile, more than three
// in one banner; each once, none at the first visit; the sound's switch, on at first, in the banner and the settings.
import { expect, test, type Page } from '@playwright/test';
import { DASHBOARD_UPDATED, problems, serve, unexpected } from './server.ts';

type Slot = Record<string, unknown> & { slot: number; status: string };
type Summary = { players: Slot[]; version: number };

/** The updated state with [changes] to its slots, by their numbers. */
function changed(changes: Record<number, Record<string, unknown>>): string {
  const summary = JSON.parse(DASHBOARD_UPDATED) as Summary;
  summary.version += 10;
  summary.players = summary.players.map((slot) => ({ ...slot, ...changes[slot.slot] }));
  return JSON.stringify(summary);
}

const KEY = { key: 'Key to Testplayer', unlocked: true, foundBy: 'Alice' };
const banner = (page: Page) => page.getByTestId('moment-banner');

/** The session open, then its slots changed over the live stream. */
async function open(page: Page, streamed: string) {
  let release = () => {};
  const released = new Promise<void>((done) => (release = done));
  await serve(page, (s) => {
    s.streamed = streamed;
    s.release = released;
  });
  await page.goto('./#/Testrun');
  await expect(page.getByTestId('person-Alice')).toBeVisible();
  return release;
}

test.describe('with motion', () => {
  test.use({ reducedMotion: 'no-preference' });

  test('a slot unlocked on an open page: the banner and its row’s effect, once', async ({ page }) => {
    const errors = problems(page);
    // Slot 3's goal is in the updated state too: as it was
    const release = await open(page, changed({ 3: { status: 'idle' }, 4: { status: 'not_started', lock: KEY } }));
    await expect(banner(page)).toHaveCount(0);
    release();
    await expect(banner(page)).toContainText('Testplayer is unlocked!');
    await expect(banner(page)).toContainText('Ocarina of Time · key found by Alice');
    await expect(page.getByTestId('world-4').getByTestId('moment-unlocked')).toBeAttached();
    // A click shows the slot, its effect once more, the banner gone; then nothing of it is left
    await banner(page).getByRole('button', { name: 'Testplayer' }).click();
    await expect(banner(page)).toHaveCount(0);
    await expect(page.getByTestId('world-4')).toBeInViewport();
    await expect(page.getByTestId('moment-unlocked')).toHaveCount(0);
    expect(unexpected(errors)).toEqual([]);
  });
});

test('done and released are told one after the other; the next visit tells nothing again', async ({ page }) => {
  const errors = problems(page);
  const release = await open(page, changed({ 1: { status: 'released' } }));
  release();
  await expect(banner(page)).toContainText('Alice was released');
  // Reduced motion: no effect
  await expect(page.getByTestId('moment-released')).toHaveCount(0);
  await page.getByTestId('moment-close').click();
  await expect(banner(page)).toContainText('Bob reached the goal!');
  await page.getByTestId('moment-close').click();
  await expect(banner(page)).toHaveCount(0);

  // The sound: on at first, turned off in the settings, kept
  await page.getByTestId('hero-settings').click();
  const setting = page.getByTestId('moment-sound-setting');
  const sound = setting.getByRole('checkbox');
  await expect(sound).toBeChecked();
  await setting.locator('label').click();
  await expect(sound).not.toBeChecked();
  expect(await page.evaluate(() => localStorage.getItem('ap-moment-sound'))).toBe('false');
  await page.goBack();
  await expect(page.getByTestId('person-Alice')).toBeVisible();
  // Longer than the first banner waits
  await page.waitForTimeout(1800);
  await expect(banner(page)).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('the next visit tells what happened meanwhile, many in one banner', async ({ page }) => {
  const errors = problems(page);
  await open(page, DASHBOARD_UPDATED);
  await expect.poll(() => page.evaluate(() => localStorage.getItem('ap-moments-seen'))).not.toBeNull();
  await page.unrouteAll({ behavior: 'ignoreErrors' });
  await serve(page, (s) => {
    s.summary = changed({
      1: { status: 'complete' }, 2: { status: 'released' }, 4: { status: 'not_started', lock: KEY },
    });
    s.streamed = s.summary;
  });
  await page.reload();
  await expect(banner(page)).toContainText('Since your last visit');
  await expect(banner(page)).toContainText('1 unlocked · 2 done · 1 released');
  // Its sound's switch
  await page.getByTestId('moment-sound').click();
  expect(await page.evaluate(() => localStorage.getItem('ap-moment-sound'))).toBe('false');
  expect(unexpected(errors)).toEqual([]);
});
